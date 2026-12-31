import Foundation

public struct GeoPoint: Equatable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct StoreRecord: Equatable, Codable, Sendable {
    public var storeNumber: String
    public var address: String
    public var latitude: Double
    public var longitude: Double
    public var geofenceRadiusMeters: Double

    public init(
        storeNumber: String,
        address: String,
        latitude: Double,
        longitude: Double,
        geofenceRadiusMeters: Double = 100
    ) {
        self.storeNumber = storeNumber
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.geofenceRadiusMeters = geofenceRadiusMeters > 0 ? geofenceRadiusMeters : 100
    }
}

public struct StoreFixResult: Equatable, Sendable {
    public var store: StoreRecord
    public var distanceMeters: Double
    public var insideGeofence: Bool
    public var usedOverride: Bool

    public var headline: String {
        if insideGeofence {
            return "At store \(store.storeNumber)"
        }
        return "Nearest store \(store.storeNumber)"
    }

    public var detail: String {
        if insideGeofence {
            return store.address
        }
        let meters = Int(distanceMeters.rounded())
        return "\(meters) m away. Not at the store."
    }
}

public enum StoreGeometry {
    public static let defaultGeofenceMeters = 100.0

    public static func distanceMeters(from: GeoPoint, to: GeoPoint) -> Double {
        let earth = 6_371_000.0
        let lat1 = from.latitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let dLat = (to.latitude - from.latitude) * .pi / 180
        let dLon = (to.longitude - from.longitude) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earth * atan2(sqrt(a), sqrt(1 - a))
    }

    public static func nearest(to point: GeoPoint, stores: [StoreRecord]) -> StoreRecord? {
        stores.min { lhs, rhs in
            distanceMeters(from: point, to: GeoPoint(latitude: lhs.latitude, longitude: lhs.longitude))
                < distanceMeters(from: point, to: GeoPoint(latitude: rhs.latitude, longitude: rhs.longitude))
        }
    }

    public static func radiusMeters(_ raw: Double?) -> Double {
        guard let raw, raw.isFinite, raw > 0 else { return defaultGeofenceMeters }
        return raw
    }

    public static func evaluate(point: GeoPoint, store: StoreRecord, usedOverride: Bool) -> StoreFixResult {
        let distance = distanceMeters(
            from: point,
            to: GeoPoint(latitude: store.latitude, longitude: store.longitude)
        )
        return StoreFixResult(
            store: store,
            distanceMeters: distance,
            insideGeofence: distance <= store.geofenceRadiusMeters,
            usedOverride: usedOverride
        )
    }
}

public struct StoreSessionState: Equatable, Codable, Sendable {
    public var overrideStoreNumber: String?
    public var cachedStore: StoreRecord?

    public init(overrideStoreNumber: String? = nil, cachedStore: StoreRecord? = nil) {
        self.overrideStoreNumber = overrideStoreNumber
        self.cachedStore = cachedStore
    }

    public var effectiveStoreNumber: String? {
        if let overrideStoreNumber, !overrideStoreNumber.isEmpty {
            return overrideStoreNumber
        }
        return cachedStore?.storeNumber
    }
}

public enum StoreOverride {
    public static func normalized(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.allSatisfy(\.isNumber) else { return nil }
        return trimmed
    }

    /// Override wins until it is cleared.
    public static func resolve(detected: StoreRecord?, override: StoreRecord?) -> StoreRecord? {
        override ?? detected
    }
}

public protocol StoreSessionStoring: AnyObject {
    func load() -> StoreSessionState
    func save(_ state: StoreSessionState)
}

public final class MemoryStoreSessionStore: StoreSessionStoring {
    private var state = StoreSessionState()
    public init() {}
    public func load() -> StoreSessionState { state }
    public func save(_ state: StoreSessionState) { self.state = state }
}

public final class FileStoreSessionStore: StoreSessionStoring {
    private let url: URL
    public init(url: URL) { self.url = url }
    public func load() -> StoreSessionState {
        guard let data = try? Data(contentsOf: url) else { return StoreSessionState() }
        return (try? JSONDecoder().decode(StoreSessionState.self, from: data)) ?? StoreSessionState()
    }
    public func save(_ state: StoreSessionState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

public enum StoreProfileParser {
    public static func parse(_ data: Data) -> StoreRecord? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let storeNumber = string(object["StoreID"])
        guard let storeNumber, !storeNumber.isEmpty else { return nil }

        let coords = object["StoreCoordinates"] as? [String: Any]
        let location = object["StoreLocation"] as? [String: Any]
        let lat = double(coords?["StoreLatitude"]) ?? double(location?["Latitude"])
        let lon = double(coords?["StoreLongitude"]) ?? double(location?["Longitude"])
        guard let lat, let lon else { return nil }

        let street = string(object["StreetName"]) ?? ""
        let city = string(object["City"]) ?? ""
        let region = string(object["Region"]) ?? ""
        let postal = string(object["PostalCode"]) ?? ""
        let address = [street, city, region, postal].filter { !$0.isEmpty }.joined(separator: ", ")
        let radius = StoreGeometry.radiusMeters(double(object["GeofenceRadiusMeters"]))
        return StoreRecord(
            storeNumber: storeNumber,
            address: address,
            latitude: lat,
            longitude: lon,
            geofenceRadiusMeters: radius
        )
    }

    public static func parseFindAddress(_ data: Data) -> FindAddressResult? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let city = string(object["city"])?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let state = string(object["state"])?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let zip = (string(object["zip"]) ?? string(object["postalCode"]) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !city.isEmpty, !state.isEmpty, !zip.isEmpty else { return nil }
        return FindAddressResult(city: city, state: state, zip: zip)
    }

    public static func parseLocator(_ data: Data) -> StoreLocatorParse? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        guard let status = int(root["Status"]) else { return nil }
        let rows = root["Stores"] as? [[String: Any]] ?? []
        let stores = rows.compactMap(parseLocatorStore)
        return StoreLocatorParse(status: status, stores: stores)
    }

    public static func parseLocatorStore(_ row: [String: Any]) -> StoreRecord? {
        guard let id = string(row["StoreID"]), !id.isEmpty else { return nil }
        let coords = row["StoreCoordinates"] as? [String: Any]
        guard let lat = double(coords?["StoreLatitude"]),
              let lon = double(coords?["StoreLongitude"])
        else {
            return nil
        }
        let address = formattedAddress(string(row["AddressDescription"]) ?? "")
        return StoreRecord(
            storeNumber: id,
            address: address,
            latitude: lat,
            longitude: lon,
            geofenceRadiusMeters: StoreGeometry.defaultGeofenceMeters
        )
    }

    public static func formattedAddress(_ raw: String) -> String {
        raw.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    static func string(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    static func double(_ value: Any?) -> Double? {
        if let number = value as? Double { return number }
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    static func int(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }
}

public struct FindAddressResult: Equatable, Sendable {
    public var city: String
    public var state: String
    public var zip: String

    public init(city: String, state: String, zip: String) {
        self.city = city
        self.state = state
        self.zip = zip
    }
}

public struct StoreLocatorParse: Equatable, Sendable {
    public var status: Int
    public var stores: [StoreRecord]

    public init(status: Int, stores: [StoreRecord]) {
        self.status = status
        self.stores = stores
    }
}

public enum StoreLookupFailure: Error, Equatable, Sendable {
    case reverseLookupFailed
    case locatorStatus(Int)
    case zeroStores
    case transport
}

public enum StoreLookupStatusText {
    public static let locationDenied = "Location was denied. You can type a store number."
    public static let locationUnread = "Location could not be read. You can type a store number."
    public static let reverseLookupFailed = "The address lookup failed. You can type a store number."
    public static let zeroStores = "No nearby store was found. You can type a store number."
    public static let lookupFailed = "The store lookup failed. You can type a store number."

    public static func locatorStatus(_ status: Int) -> String {
        "The store locator returned status \(status). You can type a store number."
    }

    public static func message(for failure: StoreLookupFailure) -> String {
        switch failure {
        case .reverseLookupFailed:
            return reverseLookupFailed
        case .locatorStatus(let status):
            return locatorStatus(status)
        case .zeroStores:
            return zeroStores
        case .transport:
            return lookupFailed
        }
    }
}

public enum StoreLookupRequest {
    public static let locatorDelayMilliseconds = 1000
    public static let acceptJSON = "application/json"
    public static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    public static var lookupHeaders: [String: String] {
        [
            "Accept": acceptJSON,
            "User-Agent": userAgent,
        ]
    }

    public static func profileURL(storeNumber: String) -> URL? {
        URL(string: NetworkHosts.storeProfilePrefix + storeNumber + NetworkHosts.storeProfileSuffix)
    }

    /// Coordinates go only on this reverse-lookup URL.
    public static func findAddressURL(latitude: Double, longitude: Double) -> URL? {
        var components = URLComponents(string: NetworkHosts.findAddressURL)
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
        ]
        return components?.url
    }

    public static func locatorURL(city: String, state: String, zip: String) -> URL? {
        var components = URLComponents(string: NetworkHosts.storeLocatorURL)
        components?.queryItems = [
            URLQueryItem(name: "s", value: ""),
            URLQueryItem(name: "c", value: "\(city), \(state) \(zip)"),
            URLQueryItem(name: "type", value: "Carryout"),
        ]
        return components?.url
    }
}

public protocol StoreLookupFetching: Sendable {
    func data(from url: URL, headers: [String: String]) async throws -> Data
}

public struct StoreLookupClient: Sendable {
    public var fetch: any StoreLookupFetching
    public var sleep: @Sendable (Int) async -> Void

    public init(
        fetch: any StoreLookupFetching,
        sleep: @escaping @Sendable (Int) async -> Void
    ) {
        self.fetch = fetch
        self.sleep = sleep
    }

    public func nearbyStores(at point: GeoPoint) async throws -> [StoreRecord] {
        guard let addressURL = StoreLookupRequest.findAddressURL(
            latitude: point.latitude,
            longitude: point.longitude
        ) else {
            throw StoreLookupFailure.reverseLookupFailed
        }
        let addressData: Data
        do {
            addressData = try await fetch.data(from: addressURL, headers: StoreLookupRequest.lookupHeaders)
        } catch {
            throw StoreLookupFailure.reverseLookupFailed
        }
        guard let address = StoreProfileParser.parseFindAddress(addressData) else {
            throw StoreLookupFailure.reverseLookupFailed
        }

        await sleep(StoreLookupRequest.locatorDelayMilliseconds)

        guard let locatorURL = StoreLookupRequest.locatorURL(
            city: address.city,
            state: address.state,
            zip: address.zip
        ) else {
            throw StoreLookupFailure.transport
        }
        let locatorData: Data
        do {
            locatorData = try await fetch.data(from: locatorURL, headers: StoreLookupRequest.lookupHeaders)
        } catch {
            throw StoreLookupFailure.transport
        }
        guard let parsed = StoreProfileParser.parseLocator(locatorData) else {
            throw StoreLookupFailure.transport
        }
        if parsed.status != 0 {
            throw StoreLookupFailure.locatorStatus(parsed.status)
        }
        if parsed.stores.isEmpty {
            throw StoreLookupFailure.zeroStores
        }
        return parsed.stores
    }
}
