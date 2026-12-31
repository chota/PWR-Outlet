import Foundation
import XCTest
@testable import OutletCore

final class StoreLookupRESTTests: XCTestCase {
    func testFindAddressJSONParsesCityStateAndZip() throws {
        let data = Data(#"{"city":"Champaign","state":"IL","zip":"61820"}"#.utf8)
        let parsed = try XCTUnwrap(StoreProfileParser.parseFindAddress(data))
        XCTAssertEqual(parsed, FindAddressResult(city: "Champaign", state: "IL", zip: "61820"))

        let postal = Data(#"{"city":"Champaign","state":"IL","postalCode":"61820"}"#.utf8)
        XCTAssertEqual(StoreProfileParser.parseFindAddress(postal)?.zip, "61820")
        XCTAssertNil(StoreProfileParser.parseFindAddress(Data(#"{"city":"Champaign"}"#.utf8)))
    }

    func testLocatorParsesStringCoordinatesAndUnsortedNearest() throws {
        let parsed = try XCTUnwrap(StoreProfileParser.parseLocator(Self.unsortedLocatorJSON))
        XCTAssertEqual(parsed.status, 0)
        XCTAssertEqual(parsed.stores.map(\.storeNumber), ["9002", "9001"])
        XCTAssertEqual(parsed.stores[1].latitude, 40.1101, accuracy: 0.0001)
        XCTAssertEqual(parsed.stores[1].longitude, -88.2201, accuracy: 0.0001)
        XCTAssertEqual(parsed.stores[1].address, "100 Synthetic Ave, Testville, IL 00000")

        let here = GeoPoint(latitude: 40.1101, longitude: -88.2201)
        let nearest = StoreGeometry.nearest(to: here, stores: parsed.stores)
        XCTAssertEqual(nearest?.storeNumber, "9001")
    }

    func testLocatorStatusMinusOneIsHandled() throws {
        let data = Data(#"{"Status":-1,"Stores":[]}"#.utf8)
        let parsed = try XCTUnwrap(StoreProfileParser.parseLocator(data))
        XCTAssertEqual(parsed.status, -1)
        XCTAssertTrue(parsed.stores.isEmpty)
        XCTAssertEqual(
            StoreLookupStatusText.locatorStatus(-1),
            "The store locator returned status -1. You can type a store number."
        )
    }

    func testLookupSendsCoordinatesOnlyToFindAddressAndWaitsOneSecond() async throws {
        let fetch = RecordingFetch(
            findAddress: Data(#"{"city":"Champaign","state":"IL","zip":"61820"}"#.utf8),
            locator: Self.unsortedLocatorJSON
        )
        let slept = SleepLog()
        let client = StoreLookupClient(
            fetch: fetch,
            sleep: { milliseconds in await slept.record(milliseconds) }
        )
        let point = GeoPoint(latitude: 40.1101, longitude: -88.2201)
        let stores = try await client.nearbyStores(at: point)
        XCTAssertEqual(stores.count, 2)
        XCTAssertEqual(StoreGeometry.nearest(to: point, stores: stores)?.storeNumber, "9001")

        let urls = fetch.urls
        XCTAssertEqual(urls.count, 2)
        XCTAssertTrue(urls[0].absoluteString.contains("latitude=40.1101"))
        XCTAssertTrue(urls[0].absoluteString.contains("longitude=-88.2201"))
        XCTAssertFalse(urls[1].absoluteString.contains("40.1101"))
        XCTAssertFalse(urls[1].absoluteString.contains("-88.2201"))
        XCTAssertTrue(urls[1].absoluteString.contains("type=Carryout"))
        XCTAssertTrue(urls[1].absoluteString.contains("Champaign"))
        XCTAssertEqual(fetch.headers.last?["Accept"], "application/json")
        XCTAssertEqual(fetch.headers.last?["User-Agent"], StoreLookupRequest.userAgent)
        let sleptValues = await slept.values
        XCTAssertEqual(sleptValues, [1000])
    }

    func testLookupFailuresHaveClearStatusText() async {
        XCTAssertEqual(
            StoreLookupStatusText.locationDenied,
            "Location was denied. You can type a store number."
        )
        XCTAssertEqual(
            StoreLookupStatusText.reverseLookupFailed,
            "The address lookup failed. You can type a store number."
        )
        XCTAssertEqual(
            StoreLookupStatusText.zeroStores,
            "No nearby store was found. You can type a store number."
        )

        let reverse = StoreLookupClient(
            fetch: RecordingFetch(findAddress: Data(#"{}"#.utf8), locator: Self.unsortedLocatorJSON),
            sleep: { _ in }
        )
        do {
            _ = try await reverse.nearbyStores(at: GeoPoint(latitude: 1, longitude: 2))
            XCTFail("reverse lookup should fail")
        } catch let failure as StoreLookupFailure {
            XCTAssertEqual(failure, .reverseLookupFailed)
        } catch {
            XCTFail("unexpected \(error)")
        }

        let status = StoreLookupClient(
            fetch: RecordingFetch(
                findAddress: Data(#"{"city":"Champaign","state":"IL","zip":"61820"}"#.utf8),
                locator: Data(#"{"Status":-1,"Stores":[]}"#.utf8)
            ),
            sleep: { _ in }
        )
        do {
            _ = try await status.nearbyStores(at: GeoPoint(latitude: 1, longitude: 2))
            XCTFail("status -1 should fail")
        } catch let failure as StoreLookupFailure {
            XCTAssertEqual(failure, .locatorStatus(-1))
        } catch {
            XCTFail("unexpected \(error)")
        }

        let empty = StoreLookupClient(
            fetch: RecordingFetch(
                findAddress: Data(#"{"city":"Champaign","state":"IL","zip":"61820"}"#.utf8),
                locator: Data(#"{"Status":0,"Stores":[]}"#.utf8)
            ),
            sleep: { _ in }
        )
        do {
            _ = try await empty.nearbyStores(at: GeoPoint(latitude: 1, longitude: 2))
            XCTFail("zero stores should fail")
        } catch let failure as StoreLookupFailure {
            XCTAssertEqual(failure, .zeroStores)
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testManualStoreNumberStillNormalizes() {
        XCTAssertEqual(StoreOverride.normalized(" 9001 "), "9001")
        XCTAssertNil(StoreOverride.normalized("store"))
    }

    private static let unsortedLocatorJSON = Data(
        #"""
        {
          "Status": 0,
          "Stores": [
            {
              "StoreID": "9002",
              "AddressDescription": "200 Farther Rd\nTestville, IL 00000",
              "StoreCoordinates": { "StoreLatitude": "40.2000", "StoreLongitude": "-88.3000" }
            },
            {
              "StoreID": "9001",
              "AddressDescription": "100 Synthetic Ave\nTestville, IL 00000",
              "StoreCoordinates": { "StoreLatitude": "40.1101", "StoreLongitude": "-88.2201" }
            }
          ]
        }
        """#.utf8
    )
}

private final class RecordingFetch: StoreLookupFetching, @unchecked Sendable {
    let findAddress: Data
    let locator: Data
    private let lock = NSLock()
    private(set) var urls: [URL] = []
    private(set) var headers: [[String: String]] = []

    init(findAddress: Data, locator: Data) {
        self.findAddress = findAddress
        self.locator = locator
    }

    func data(from url: URL, headers: [String: String]) async throws -> Data {
        lock.lock()
        urls.append(url)
        self.headers.append(headers)
        lock.unlock()
        if url.absoluteString.contains("findAddress") {
            return findAddress
        }
        return locator
    }
}

private actor SleepLog {
    var values: [Int] = []
    func record(_ milliseconds: Int) {
        values.append(milliseconds)
    }
}
