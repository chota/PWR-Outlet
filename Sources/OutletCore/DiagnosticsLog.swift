import Foundation

public struct DiagnosticsEntry: Equatable, Sendable, Identifiable {
    public var id: String
    public var date: Date
    public var category: String
    public var message: String

    public init(id: String = UUID().uuidString, date: Date, category: String, message: String) {
        self.id = id
        self.date = date
        self.category = category
        self.message = message
    }

    public var line: String {
        "\(DiagnosticsLog.stamp(date)) [\(category)] \(message)"
    }
}

public final class DiagnosticsLog: @unchecked Sendable {
    public static let shared = DiagnosticsLog(url: DiagnosticsLog.defaultURL())
    public static let maxBytes = 2 * 1024 * 1024

    private let url: URL
    private let lock = NSLock()
    private var entries: [DiagnosticsEntry] = []

    public init(url: URL) {
        self.url = url
        load()
    }

    public static func defaultURL() -> URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("diagnostics.log")
    }

    public func append(category: String, message: String, date: Date = Date()) {
        let redacted = DiagnosticsRedaction.redact(message)
        let entry = DiagnosticsEntry(date: date, category: category, message: redacted)
        lock.lock()
        entries.append(entry)
        trimLocked()
        persistLocked()
        lock.unlock()
    }

    public func snapshot() -> [DiagnosticsEntry] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    public func filtered(category: String?) -> [DiagnosticsEntry] {
        let all = snapshot()
        guard let category, !category.isEmpty, category != "All" else { return all }
        return all.filter { $0.category == category }
    }

    public func lastMinutes(_ minutes: Int, now: Date = Date()) -> [DiagnosticsEntry] {
        let cutoff = now.addingTimeInterval(TimeInterval(-minutes * 60))
        return snapshot().filter { $0.date >= cutoff }
    }

    public func clear() {
        lock.lock()
        entries = []
        persistLocked()
        lock.unlock()
    }

    public func text(entries: [DiagnosticsEntry]? = nil) -> String {
        (entries ?? snapshot()).map(\.line).joined(separator: "\n")
    }

    public static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = P1Parse.chicago
        formatter.dateFormat = "yyyy-MM-dd h:mm:ss a"
        return formatter.string(from: date) + " CT"
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8)
        else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = P1Parse.chicago
        formatter.dateFormat = "yyyy-MM-dd h:mm:ss a"
        for line in text.split(separator: "\n") {
            let raw = String(line)
            entries.append(DiagnosticsEntry(date: Date(), category: "log", message: raw))
        }
    }

    private func trimLocked() {
        var blob = entries.map(\.line).joined(separator: "\n")
        while blob.utf8.count > Self.maxBytes, !entries.isEmpty {
            entries.removeFirst()
            blob = entries.map(\.line).joined(separator: "\n")
        }
    }

    private func persistLocked() {
        let blob = entries.map(\.line).joined(separator: "\n")
        try? blob.write(to: url, atomically: true, encoding: .utf8)
    }
}
