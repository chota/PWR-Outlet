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

    public static func parseLocator(_ data: Data) -> [StoreRecord] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["errors"] == nil,
              let payload = root["data"] as? [String: Any],
              let rows = payload["stores"] as? [[String: Any]]
        else {
            return []
        }
        return rows.compactMap { row in
            guard let id = string(row["id"]),
                  let lat = double(row["latitude"]),
                  let lon = double(row["longitude"])
            else {
                return nil
            }
            let street = string(row["street"]) ?? string(row["address"]) ?? ""
            let city = string(row["city"]) ?? ""
            let region = string(row["region"]) ?? ""
            let postal = string(row["postalCode"]) ?? ""
            let address = [street, city, region, postal].filter { !$0.isEmpty }.joined(separator: ", ")
            return StoreRecord(
                storeNumber: id,
                address: address,
                latitude: lat,
                longitude: lon,
                geofenceRadiusMeters: StoreGeometry.defaultGeofenceMeters
            )
        }
    }

    private static func string(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private static func double(_ value: Any?) -> Double? {
        if let number = value as? Double { return number }
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }
}

public enum StoreLookupRequest {
    public static func profileURL(storeNumber: String) -> URL? {
        URL(string: NetworkHosts.storeProfilePrefix + storeNumber + NetworkHosts.storeProfileSuffix)
    }

    public static func locatorBody(
        latitude: Double,
        longitude: Double,
        city: String,
        state: String,
        postalCode: String
    ) throws -> Data {
        let query = "query NearbyStores($filter: StoresFilterInput!) { stores(filter: $filter) { id storeName address street city region postalCode latitude longitude } }"
        let variables: [String: Any] = [
            "filter": [
                "byProximity": [
                    "serviceMethod": "CARRYOUT",
                    "city": city,
                    "state": state,
                    "postalCode": postalCode,
                    "latitude": latitude,
                    "longitude": longitude,
                ],
            ],
        ]
        let body: [String: Any] = [
            "operationName": "NearbyStores",
            "query": query,
            "variables": variables,
        ]
        return try JSONSerialization.data(withJSONObject: body)
    }
}
