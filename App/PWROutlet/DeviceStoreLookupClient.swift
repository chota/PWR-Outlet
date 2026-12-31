import Foundation
import OutletCore

struct URLSessionStoreLookupFetcher: StoreLookupFetching {
    func data(from url: URL, headers: [String: String]) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 25
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

struct DeviceStoreLookupClient {
    private let client = StoreLookupClient(
        fetch: URLSessionStoreLookupFetcher(),
        sleep: { milliseconds in
            try? await Task.sleep(nanoseconds: UInt64(milliseconds) * 1_000_000)
        }
    )

    func nearbyStores(at point: GeoPoint) async throws -> [StoreRecord] {
        try await client.nearbyStores(at: point)
    }

    func profile(storeNumber: String) async throws -> StoreRecord {
        guard let url = StoreLookupRequest.profileURL(storeNumber: storeNumber) else {
            throw URLError(.badURL)
        }
        let data = try await URLSessionStoreLookupFetcher().data(
            from: url,
            headers: StoreLookupRequest.lookupHeaders
        )
        guard let store = StoreProfileParser.parse(data) else {
            throw URLError(.cannotParseResponse)
        }
        return store
    }
}
