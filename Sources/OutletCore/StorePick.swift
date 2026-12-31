import Foundation

public enum StorePick {
    public static func choices(accessible: [String]) -> [String] {
        accessible.sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
    }

    /// Location may only pre-select a store already on the access list.
    /// It never adds a store and never replaces a pick that is still allowed.
    public static func preselect(
        suggested: String?,
        accessible: [String],
        currentPick: String?
    ) -> String? {
        if let currentPick, accessible.contains(currentPick) {
            return currentPick
        }
        if let suggested, accessible.contains(suggested) {
            return suggested
        }
        return nil
    }
}

public protocol PickedStoreStoring: AnyObject {
    func load() -> String?
    func save(_ store: String?)
}

public final class MemoryPickedStore: PickedStoreStoring {
    private var store: String?
    public init() {}
    public func load() -> String? { store }
    public func save(_ store: String?) { self.store = store }
}

public final class DefaultsPickedStore: PickedStoreStoring {
    private let defaults: UserDefaults
    private let key = "picked-store"
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    public func load() -> String? { defaults.string(forKey: key) }
    public func save(_ store: String?) {
        if let store {
            defaults.set(store, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

public enum PWRSignOutStatus {
    public static let waiting = "Waiting for PWR to finish..."
    public static let signedOut = "Signed out"
}

public struct PWRTryAgainGate: Equatable, Sendable {
    public var signedOut: Bool
    public var latched: Bool

    public init(signedOut: Bool, latched: Bool) {
        self.signedOut = signedOut
        self.latched = latched
    }

    public var isAvailable: Bool {
        latched && !signedOut
    }
}

public struct SignedOutGate: Equatable, Sendable {
    public private(set) var signedOut = false

    public init() {}

    public var canRead: Bool { !signedOut }
    public var allowsAutomaticSignIn: Bool { false }

    public mutating func markSignedOut() { signedOut = true }
    public mutating func explicitSignIn() { signedOut = false }

    public func canPrintStats(liveSales: PWRSalesValues?) -> Bool {
        !signedOut && PrintStatsGate.isEnabled(liveSales: liveSales)
    }
}

public enum LocationSuggestSetting {
    public static let key = "suggest-store-from-location"
    public static let defaultEnabled = false

    public static func load(defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: key) == nil { return defaultEnabled }
        return defaults.bool(forKey: key)
    }

    public static func save(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: key)
    }
}
