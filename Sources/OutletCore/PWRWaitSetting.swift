import Foundation

/// Wait between PWR actions. Default is 1 s (Christopher, Dec 30).
public enum PWRWaitSetting: String, Codable, Equatable, Sendable, CaseIterable {
    case off
    case halfSecond
    case oneSecond
    case twoSeconds

    public static let `default` = PWRWaitSetting.oneSecond
    public static let storageKey = "pwr-wait-between-actions"

    public var milliseconds: Int {
        switch self {
        case .off: return 0
        case .halfSecond: return 500
        case .oneSecond: return 1000
        case .twoSeconds: return 2000
        }
    }

    public var title: String {
        switch self {
        case .off: return "Off"
        case .halfSecond: return "0.5 s"
        case .oneSecond: return "1 s"
        case .twoSeconds: return "2 s"
        }
    }

    public static func load(from defaults: UserDefaults = .standard) -> PWRWaitSetting {
        guard let raw = defaults.string(forKey: storageKey),
              let value = PWRWaitSetting(rawValue: raw)
        else {
            return .default
        }
        return value
    }

    public func save(to defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.storageKey)
    }
}
