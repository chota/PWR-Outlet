import Foundation
import OutletCore

struct DeviceStoreLookupClient {
    func nearbyStores(at point: GeoPoint) async throws -> [StoreRecord] {
        var request = URLRequest(url: URL(string: NetworkHosts.storeLocatorURL)!)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("NearbyStores", forHTTPHeaderField: "X-APOLLO-OPERATION-NAME")
        request.httpBody = try StoreLookupRequest.locatorBody(
            latitude: point.latitude,
            longitude: point.longitude,
            city: "",
            state: "",
            postalCode: ""
        )
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return StoreProfileParser.parseLocator(data)
    }

    func profile(storeNumber: String) async throws -> StoreRecord {
        guard let url = StoreLookupRequest.profileURL(storeNumber: storeNumber) else {
            throw URLError(.badURL)
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let store = StoreProfileParser.parse(data)
        else {
            throw URLError(.cannotParseResponse)
        }
        return store
    }
}
