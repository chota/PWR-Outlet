import Foundation

public enum TapeStatus: String, Codable, Equatable, Sendable {
    case proposed = "Proposed"
    case sent = "Sent"
    case failed = "Failed"
    case tapeOnly = "Tape only"
}

public struct TapeEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var date: Date
    public var printerLabel: String
    public var widthDots: Int
    public var height: Int
    public var bytesPerRow: Int
    public var status: TapeStatus
    public var failureReason: String?
    public var title: String
    /// Exact 1-bit packed rows the driver would rasterize.
    public var packedRows: Data

    public init(
        id: String = UUID().uuidString,
        date: Date = Date(),
        printerLabel: String,
        widthDots: Int,
        height: Int,
        bytesPerRow: Int,
        status: TapeStatus,
        failureReason: String? = nil,
        title: String = "",
        packedRows: Data
    ) {
        self.id = id
        self.date = date
        self.printerLabel = printerLabel
        self.widthDots = widthDots
        self.height = height
        self.bytesPerRow = bytesPerRow
        self.status = status
        self.failureReason = failureReason
        self.title = title
        self.packedRows = packedRows
    }

    public var statusLabel: String {
        if status == .failed, let failureReason, !failureReason.isEmpty {
            return "Failed (\(failureReason))"
        }
        return status.rawValue
    }

    public var clockLabel: String {
        TapeClock.label(date)
    }

    public func unpackedPixels() -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: widthDots * height)
        packedRows.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            for y in 0..<height {
                for x in 0..<widthDots {
                    let index = y * bytesPerRow + (x / 8)
                    guard index < bytes.count else { continue }
                    let bit = (bytes[index] >> (7 - (x % 8))) & 1
                    pixels[y * widthDots + x] = bit
                }
            }
        }
        return pixels
    }
}

public enum TapeClock {
    public static func label(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/Chicago")
        formatter.dateFormat = "h:mm:ss a"
        return "\(formatter.string(from: date)) CT"
    }
}

public enum TapeOnlyPrinter {
    public static let id = "tape-only"
    public static let label = "Tape only"
    public static let host = "tape-only"

    public static func printer(widthDots: Int = PrinterCatalog.defaultWidthDots) -> SavedPrinter {
        SavedPrinter(
            id: id,
            label: label,
            storeNumber: "",
            location: "Tape",
            driver: .escpos,
            host: host,
            port: 0,
            widthDots: widthDots,
            cut: false
        )
    }

    public static func isTapeOnly(_ printer: SavedPrinter) -> Bool {
        printer.id == id
    }

    public static func isTapeOnly(id: String?) -> Bool {
        id == Self.id
    }
}

public final class TapeStore: @unchecked Sendable {
    public static let maxEntries = 200
    public static let maxAge: TimeInterval = 7 * 24 * 60 * 60

    private let folder: URL
    private let indexURL: URL
    private let lock = NSLock()
    private var entries: [TapeEntry] = []

    public init(folder: URL) {
        self.folder = folder
        self.indexURL = folder.appendingPathComponent("tape.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        entries = Self.read(indexURL)
        entries = Self.pruned(entries, now: Date())
        persistLocked()
    }

    public func snapshot() -> [TapeEntry] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    @discardableResult
    public func append(_ entry: TapeEntry, now: Date = Date()) -> TapeEntry {
        lock.lock()
        defer { lock.unlock() }
        entries.append(entry)
        entries = Self.pruned(entries, now: now)
        persistLocked()
        return entry
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        entries = []
        persistLocked()
    }

    public func prune(now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        entries = Self.pruned(entries, now: now)
        persistLocked()
    }

    /// Keep entries that are both among the last 200 and no older than 7 days.
    public static func pruned(_ items: [TapeEntry], now: Date) -> [TapeEntry] {
        let cutoff = now.addingTimeInterval(-maxAge)
        let recent = items.filter { $0.date >= cutoff }
        if recent.count <= maxEntries {
            return recent
        }
        return Array(recent.suffix(maxEntries))
    }

    private func persistLocked() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private static func read(_ url: URL) -> [TapeEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([TapeEntry].self, from: data)) ?? []
    }
}

public enum TapeBitmap {
    /// Packed 1-bit rows pulled back out of an ESC/POS GS v 0 job.
    public static func packedRowsFromESCPOS(_ data: Data) -> Data {
        let bytes = [UInt8](data)
        var packed = Data()
        var index = 0
        while index + 8 <= bytes.count {
            if bytes[index] == 0x1D, bytes[index + 1] == 0x76, bytes[index + 2] == 0x30 {
                let widthBytes = Int(bytes[index + 4]) | (Int(bytes[index + 5]) << 8)
                let rows = Int(bytes[index + 6]) | (Int(bytes[index + 7]) << 8)
                let start = index + 8
                let count = widthBytes * rows
                guard start + count <= bytes.count else { break }
                packed.append(contentsOf: bytes[start..<(start + count)])
                index = start + count
            } else {
                index += 1
            }
        }
        return packed
    }

    /// Packed 1-bit rows pulled back out of an ePOS image payload.
    public static func packedRowsFromEPOS(_ data: Data) -> Data? {
        let text = String(decoding: data, as: UTF8.self)
        guard let start = text.range(of: "<image "),
              let open = text.range(of: ">", range: start.upperBound..<text.endIndex),
              let close = text.range(of: "</image>", range: open.upperBound..<text.endIndex)
        else {
            return nil
        }
        let payload = String(text[open.upperBound..<close.lowerBound])
        return Data(base64Encoded: payload)
    }
}

public enum TapePrint {
    @discardableResult
    public static func record(
        store: TapeStore,
        receipt: RenderedReceipt,
        printerLabel: String,
        status: TapeStatus,
        failureReason: String? = nil,
        title: String = "",
        now: Date = Date()
    ) -> TapeEntry {
        store.append(
            TapeEntry(
                date: now,
                printerLabel: printerLabel,
                widthDots: receipt.width,
                height: receipt.height,
                bytesPerRow: receipt.bytesPerRow,
                status: status,
                failureReason: failureReason,
                title: title,
                packedRows: receipt.packedRows
            ),
            now: now
        )
    }

    public static func send(
        receipt: RenderedReceipt,
        printer: SavedPrinter,
        store: TapeStore,
        transport: PrinterTransport,
        allowLoopback: Bool,
        title: String = "",
        now: Date = Date()
    ) async -> PrinterSendResult {
        if TapeOnlyPrinter.isTapeOnly(printer) {
            record(
                store: store,
                receipt: receipt,
                printerLabel: TapeOnlyPrinter.label,
                status: .tapeOnly,
                title: title,
                now: now
            )
            return .sentUnconfirmed
        }
        let result = await PrinterJobSender.send(
            receipt: receipt,
            printer: printer,
            transport: transport,
            allowLoopback: allowLoopback
        )
        switch result {
        case .printed, .sentUnconfirmed:
            record(
                store: store,
                receipt: receipt,
                printerLabel: printer.label,
                status: .sent,
                title: title,
                now: now
            )
        case .failed(let failure):
            record(
                store: store,
                receipt: receipt,
                printerLabel: printer.label,
                status: .failed,
                failureReason: failure.plainMessage,
                title: title,
                now: now
            )
        case .unknown:
            record(
                store: store,
                receipt: receipt,
                printerLabel: printer.label,
                status: .failed,
                failureReason: "The printer did not confirm the job.",
                title: title,
                now: now
            )
        }
        return result
    }
}
