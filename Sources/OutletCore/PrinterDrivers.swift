import Foundation

public enum PrinterSendResult: Equatable, Sendable {
    case printed
    case sentUnconfirmed
    case failed(PrinterFailure)
    case unknown
}

public enum PrinterFailure: Equatable, Sendable, Error {
    case timeout
    case refused
    case notOnNetwork
    case rejected
    case noPaper
    case coverOpen
    case busy
    case hostNotAllowed
    case message(String)

    public var plainMessage: String {
        switch self {
        case .timeout:
            return "The printer timed out."
        case .refused:
            return "The printer refused the connection."
        case .notOnNetwork:
            return "The printer is not on the network."
        case .rejected:
            return "The printer rejected the job."
        case .noPaper:
            return "The printer is out of paper."
        case .coverOpen:
            return "The printer cover is open."
        case .busy:
            return "The printer is busy."
        case .hostNotAllowed:
            return "That printer address is not on the local network."
        case .message(let text):
            return text
        }
    }
}

public protocol PrinterTransport: Sendable {
    func sendRaw(host: String, port: Int, payload: Data, timeout: TimeInterval) async throws
    func postXML(url: URL, body: Data, timeout: TimeInterval) async throws -> Data
}

public enum ESCPOSEncoder {
    public static let bandHeight = 256

    public static func encode(receipt: RenderedReceipt, cut: Bool, bandHeight: Int = ESCPOSEncoder.bandHeight) -> Data {
        var data = Data()
        var row = 0
        let band = max(8, bandHeight)
        while row < receipt.height {
            let rows = min(band, receipt.height - row)
            data.append(contentsOf: rasterBand(receipt: receipt, startRow: row, rowCount: rows))
            row += rows
        }
        if cut {
            // Feed and cut. No reset, drawer, or buzzer.
            data.append(contentsOf: [0x1D, 0x56, 0x41, 0x03])
        }
        return data
    }

    public static func rasterBand(receipt: RenderedReceipt, startRow: Int, rowCount: Int) -> [UInt8] {
        let widthBytes = receipt.bytesPerRow
        var band: [UInt8] = [
            0x1D, 0x76, 0x30, 0x00,
            UInt8(widthBytes & 0xFF),
            UInt8((widthBytes >> 8) & 0xFF),
            UInt8(rowCount & 0xFF),
            UInt8((rowCount >> 8) & 0xFF),
        ]
        let start = startRow * widthBytes
        let end = start + rowCount * widthBytes
        band.append(contentsOf: receipt.packedRows[start..<end])
        return band
    }

    public static func containsForbiddenCommands(_ data: Data) -> Bool {
        let bytes = [UInt8](data)
        // ESC @ reset, ESC p drawer, ESC B / ESC ( A buzzer-style commands.
        if contains(bytes, [0x1B, 0x40]) { return true }
        if contains(bytes, [0x1B, 0x70]) { return true }
        if contains(bytes, [0x1B, 0x42]) { return true }
        return false
    }

    private static func contains(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard haystack.count >= needle.count else { return false }
        for i in 0...(haystack.count - needle.count) {
            if Array(haystack[i..<(i + needle.count)]) == needle {
                return true
            }
        }
        return false
    }
}

public enum EPOSEncoder {
    public static func encode(receipt: RenderedReceipt, cut: Bool) -> Data {
        let payload = receipt.packedRows.base64EncodedString()
        var xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
        <s:Body>
        <epos-print xmlns="http://www.epson-pos.com/schemas/2011/03/epos-print">
        <image width="\(receipt.width)" height="\(receipt.height)" color="color_1" mode="mono">\(payload)</image>
        """
        if cut {
            xml += "<cut type=\"feed\"/>"
        }
        xml += """
        </epos-print>
        </s:Body>
        </s:Envelope>
        """
        return Data(xml.utf8)
    }

    public static func serviceURL(host: String, port: Int) -> URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = port
        components.path = PrinterCatalog.eposPath
        components.query = PrinterCatalog.eposQuery
        return components.url
    }

    public static func parseResponse(_ data: Data) -> PrinterSendResult {
        let text = String(decoding: data, as: UTF8.self)
        let lowered = text.lowercased()
        if lowered.contains("success=\"true\"") || lowered.contains("success='true'") {
            return .printed
        }
        if lowered.contains("eptr_rec_empty") || lowered.contains("paper") && lowered.contains("empty") {
            return .failed(.noPaper)
        }
        if lowered.contains("cover") {
            return .failed(.coverOpen)
        }
        if lowered.contains("busy") {
            return .failed(.busy)
        }
        if lowered.contains("success=\"false\"") || lowered.contains("success='false'") {
            return .failed(.rejected)
        }
        return .unknown
    }
}

public enum PrinterJobSender {
    public static func send(
        receipt: RenderedReceipt,
        printer: SavedPrinter,
        transport: PrinterTransport,
        allowLoopback: Bool,
        timeout: TimeInterval? = nil
    ) async -> PrinterSendResult {
        guard PrinterHostPolicy.isAllowed(printer.host, allowLoopback: allowLoopback) else {
            return .failed(.hostNotAllowed)
        }
        let limit = timeout ?? printer.timeoutSeconds
        do {
            switch printer.driver {
            case .escpos:
                let payload = ESCPOSEncoder.encode(receipt: receipt, cut: printer.cut, bandHeight: printer.bandHeight)
                try await transport.sendRaw(host: printer.host, port: printer.port, payload: payload, timeout: limit)
                return .sentUnconfirmed
            case .epos:
                guard let url = EPOSEncoder.serviceURL(host: printer.host, port: printer.port) else {
                    return .failed(.hostNotAllowed)
                }
                let body = EPOSEncoder.encode(receipt: receipt, cut: printer.cut)
                let response = try await transport.postXML(url: url, body: body, timeout: limit)
                return EPOSEncoder.parseResponse(response)
            }
        } catch let failure as PrinterFailure {
            return .failed(failure)
        } catch {
            return .failed(mapTransportError(error))
        }
    }

    public static func mapTransportError(_ error: Error) -> PrinterFailure {
        let text = String(describing: error).lowercased()
        if text.contains("timed out") || text.contains("timeout") {
            return .timeout
        }
        if text.contains("refused") || text.contains("connection refused") {
            return .refused
        }
        if text.contains("unreachable") || text.contains("not connected") || text.contains("network is down")
            || text.contains("offline") || text.contains("no route")
        {
            return .notOnNetwork
        }
        return .message("The printer could not be reached.")
    }
}
