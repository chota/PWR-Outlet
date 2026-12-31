import Foundation

/// Append-only diagnostics. Lines are category plus a short event. Never credentials, cookies, or page text.
public final class DiagnosticsLog: @unchecked Sendable {
    public static let shared = DiagnosticsLog()

    private let lock = NSLock()
    private let fileURL: URL

    public init(directory: URL? = nil) {
        let folder = directory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appendingPathComponent("diagnostics.log")
    }

    public var url: URL { fileURL }

    public func write(category: String, _ message: String) {
        let line = "[\(category)] \(message)\n"
        lock.lock()
        defer { lock.unlock() }
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: fileURL) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        if let data = line.data(using: .utf8) {
            try? handle.write(contentsOf: data)
        }
    }

    public func contents() -> String {
        lock.lock()
        defer { lock.unlock() }
        return (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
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
