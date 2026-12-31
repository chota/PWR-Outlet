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
        trimLocked()
        persistLocked()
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
    public static let readOnly = "The request was blocked by the app's read-only rule."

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
        case .readOnlyRefused:
            return readOnly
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
