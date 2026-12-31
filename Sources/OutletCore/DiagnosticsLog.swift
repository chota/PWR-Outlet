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

/// Append-only diagnostics. Lines are category plus a short event. Never credentials, cookies, or page text.
public final class DiagnosticsLog: @unchecked Sendable {
    public static let shared = DiagnosticsLog(url: DiagnosticsLog.defaultURL())
    public static let maxBytes = 2 * 1024 * 1024

    private let url: URL
    private let lock = NSLock()
    private var entries: [DiagnosticsEntry] = []
    private var storedBytes = 0

    public init(url: URL) {
        self.url = url
        load()
    }

    public init(directory: URL? = nil) {
        let folder = directory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.url = folder.appendingPathComponent("diagnostics.log")
        load()
    }

    public var fileURL: URL { url }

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
        storedBytes += entry.line.utf8.count + 1
        if storedBytes > Self.maxBytes {
            trimLocked()
            persistLocked()
        } else {
            appendLocked(entry.line)
        }
        lock.unlock()
    }

    public func write(category: String, _ message: String) {
        append(category: category, message: message)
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
        storedBytes = 0
        persistLocked()
        lock.unlock()
    }

    public func text(entries: [DiagnosticsEntry]? = nil) -> String {
        (entries ?? snapshot()).map(\.line).joined(separator: "\n")
    }

    public func contents() -> String {
        text()
    }

    public static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = P1Parse.chicago
        formatter.dateFormat = "yyyy-MM-dd h:mm:ss a"
        return formatter.string(from: date) + " CT"
    }

    /// Split glued lines and keep only the innermost stamped entry.
    public static func repairedLines(from text: String) -> [String] {
        var lines: [String] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            if line.isEmpty { continue }
            for piece in splitGlued(line).map(innermost) {
                if piece.contains("[log]"), piece.hasSuffix("[log]") || piece.hasSuffix("[log] ") {
                    continue
                }
                lines.append(piece)
            }
        }
        return lines
    }

    private static func splitGlued(_ line: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"\d{4}-\d{2}-\d{2} \d{1,2}:\d{2}:\d{2} [AP]M CT"#) else {
            return [line]
        }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        let matches = regex.matches(in: line, options: [], range: range)
        guard matches.count > 1 else { return [line] }
        var pieces: [String] = []
        for (index, match) in matches.enumerated() {
            guard let start = Range(match.range, in: line)?.lowerBound else { continue }
            let end: String.Index
            if index + 1 < matches.count, let next = Range(matches[index + 1].range, in: line)?.lowerBound {
                end = next
            } else {
                end = line.endIndex
            }
            let piece = String(line[start..<end]).trimmingCharacters(in: .whitespaces)
            if !piece.isEmpty { pieces.append(piece) }
        }
        return pieces.isEmpty ? [line] : pieces
    }

    private static func innermost(_ line: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\d{4}-\d{2}-\d{2} \d{1,2}:\d{2}:\d{2} [AP]M CT \[[^\]]+\] "#) else {
            return line
        }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        let matches = regex.matches(in: line, options: [], range: range)
        guard let last = matches.last, let start = Range(last.range, in: line)?.lowerBound else { return line }
        return String(line[start...])
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8)
        else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = P1Parse.chicago
        formatter.dateFormat = "yyyy-MM-dd h:mm:ss a"
        var repaired = false
        for line in Self.repairedLines(from: text) {
            if let entry = parse(line, formatter: formatter) {
                entries.append(entry)
                storedBytes += entry.line.utf8.count + 1
            }
            if line != text { repaired = true }
        }
        if repaired || !text.hasSuffix("\n") {
            persistLocked()
        }
    }

    private func parse(_ line: String, formatter: DateFormatter) -> DiagnosticsEntry? {
        guard let bracket = line.range(of: " [") else { return nil }
        let stamp = String(line[..<bracket.lowerBound]).replacingOccurrences(of: " CT", with: "")
        let rest = String(line[bracket.upperBound...])
        guard let close = rest.firstIndex(of: "]") else { return nil }
        let category = String(rest[..<close])
        let message = String(rest[rest.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        let date = formatter.date(from: stamp) ?? Date()
        return DiagnosticsEntry(date: date, category: category, message: message)
    }

    private func trimLocked() {
        while storedBytes > Self.maxBytes, !entries.isEmpty {
            let removed = entries.removeFirst()
            storedBytes -= removed.line.utf8.count + 1
        }
    }

    private func appendLocked(_ line: String) {
        let payload = Data((line + "\n").utf8)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: payload)
        try? handle.synchronize()
    }

    private func persistLocked() {
        let blob = entries.map(\.line).joined(separator: "\n") + (entries.isEmpty ? "" : "\n")
        try? blob.write(to: url, atomically: true, encoding: .utf8)
    }
}

public enum PWRSignInCopy {
    public static let progress = "Signing in to PWR..."
    public static let signedIn = "Signed in"
    public static let noNetwork = "No network."
    public static let timedOut = "PWR did not answer in time."
    public static let wrongLogin = "Wrong username or password."
    public static let passwordExpired = "Password expired or change required."
    public static let anotherSession = "Another session is open on this login."
    public static let errorPage = "PWR showed an error page."
    public static let storeList = "The store list could not be read."

    public static func message(for status: PWRSessionStatus) -> String {
        switch status {
        case .ok:
            return signedIn
        case .signInFailed, .latched:
            return wrongLogin
        case .passwordExpired, .passwordChange:
            return passwordExpired
        case .sessionConflict:
            return anotherSession
        case .pageError:
            return errorPage
        case .storeListUnavailable:
            return storeList
        case .storeListRefused:
            return "PWR refused the store list request (403)."
        case .unreadable(let reason):
            return reason
        case .loggedOut:
            return "PWR logged this session out."
        case .storeNotVisible(let store):
            return PWRStoreAccess.missingStoreMessage(store)
        }
    }

    public static func message(for error: Error) -> String {
        if let status = error as? PWRSessionStatus {
            return message(for: status)
        }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorTimedOut:
                return timedOut
            case NSURLErrorNotConnectedToInternet,
                 NSURLErrorNetworkConnectionLost,
                 NSURLErrorCannotFindHost,
                 NSURLErrorCannotConnectToHost,
                 NSURLErrorDNSLookupFailed,
                 NSURLErrorInternationalRoamingOff,
                 NSURLErrorDataNotAllowed:
                return noNetwork
            default:
                return noNetwork
            }
        }
        return noNetwork
    }

    public static func status(for error: Error) -> PWRSessionStatus {
        .unreadable(message(for: error))
    }
}

public struct PWRSignInGate: Equatable, Sendable {
    public private(set) var running = false

    public init() {}

    public mutating func begin() -> Bool {
        if running { return false }
        running = true
        return true
    }

    public mutating func end() {
        running = false
    }
}
