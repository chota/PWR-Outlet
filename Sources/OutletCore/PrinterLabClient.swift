import Foundation
#if canImport(Dispatch)
import Dispatch
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum PrinterLabClient {
    public static func exchangeForProbe(host: String, port: Int) throws -> Data {
        try exchange(host: host, port: port, payload: ESCPOSStatus.dleEOTQuery(1), timeout: 2, maxBytes: 8)
    }

    public static func eposAnswers(host: String, port: Int) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        var answered = false
        Task {
            if let status = try? await queryEPOS(host: host, port: port, timeout: 2) {
                answered = !status.rawXML.isEmpty || status.success == true
            }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 3)
        return answered
    }

    public static func queryESCPOS(host: String, port: Int, timeout: TimeInterval) throws -> [String] {
        var lines: [String] = []
        for n in 1...4 {
            let reply = try exchange(host: host, port: port, payload: ESCPOSStatus.dleEOTQuery(UInt8(n)), timeout: timeout, maxBytes: 8)
            let decoded = ESCPOSStatus.decodeDLEEOT(n: n, bytes: reply)
            lines.append(contentsOf: decoded.plainLines)
        }
        for n in [1, 2, 3, 65, 66, 67, 68, 69] {
            let reply = try exchange(host: host, port: port, payload: ESCPOSStatus.gsIQuery(UInt8(n)), timeout: timeout, maxBytes: 80)
            let parsed = ESCPOSStatus.parseGSI(n: n, bytes: reply)
            lines.append("\(parsed.text) [\(parsed.rawHex)]")
        }
        return lines
    }

    public static func queryEPOS(host: String, port: Int, timeout: TimeInterval) async throws -> EPOSParsedStatus {
        guard let page = devicePageURL(host: host, port: port) else {
            throw PrinterFailure.hostNotAllowed
        }
        var get = URLRequest(url: page)
        get.timeoutInterval = timeout
        _ = try? await URLSession.shared.data(for: get)

        guard let service = EPOSEncoder.serviceURL(host: host, port: port) else {
            throw PrinterFailure.hostNotAllowed
        }
        var post = URLRequest(url: service)
        post.httpMethod = "POST"
        post.timeoutInterval = timeout
        post.setValue("text/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        post.setValue("\"\"", forHTTPHeaderField: "SOAPAction")
        post.httpBody = EPOSStatus.statusRequestXML()
        let (data, _) = try await URLSession.shared.data(for: post)
        return EPOSStatus.parse(data)
    }

    public static func sendJob(printer: SavedPrinter, payload: Data, allowLoopback: Bool) async -> PrinterSendResult {
        guard PrinterHostPolicy.isAllowed(printer.host, allowLoopback: allowLoopback) else {
            return .failed(.hostNotAllowed)
        }
        do {
            switch printer.driver {
            case .escpos:
                let fd = try TCPSupport.open(host: printer.host, port: printer.port, timeout: printer.timeoutSeconds)
                defer { closeFD(fd) }
                try TCPSupport.sendAll(fd, payload)
                return .sentUnconfirmed
            case .epos:
                guard let url = EPOSEncoder.serviceURL(host: printer.host, port: printer.port) else {
                    return .failed(.hostNotAllowed)
                }
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.timeoutInterval = printer.timeoutSeconds
                request.setValue("text/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
                request.setValue("\"\"", forHTTPHeaderField: "SOAPAction")
                request.httpBody = payload
                let (data, _) = try await URLSession.shared.data(for: request)
                return EPOSEncoder.parseResponse(data)
            }
        } catch let failure as PrinterFailure {
            return .failed(failure)
        } catch {
            return .failed(PrinterJobSender.mapTransportError(error))
        }
    }

    public static func sendRaw(host: String, bytes: Data, timeout: TimeInterval) throws {
        let guardResult = NVCommandGuard.inspect(bytes)
        guard guardResult.allowed else {
            throw PrinterFailure.message(guardResult.reason)
        }
        let fd = try TCPSupport.open(host: host, port: 9100, timeout: timeout)
        defer { closeFD(fd) }
        try TCPSupport.sendAll(fd, bytes)
    }

    public static func devicePageURL(host: String, port: Int) -> URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = port
        components.path = "/"
        return components.url
    }

    private static func exchange(host: String, port: Int, payload: Data, timeout: TimeInterval, maxBytes: Int) throws -> Data {
        let fd = try TCPSupport.open(host: host, port: port, timeout: timeout)
        defer { closeFD(fd) }
        try TCPSupport.sendAll(fd, payload)
        return TCPSupport.receive(fd, maxBytes: maxBytes, timeout: timeout)
    }

    private static func closeFD(_ fd: Int32) {
        #if canImport(Darwin)
        close(fd)
        #else
        close(fd)
        #endif
    }
}

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
