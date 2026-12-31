import Foundation
import XCTest
@testable import OutletCore

final class FieldTestStoreTests: XCTestCase {
    func testLabelFormat() {
        XCTAssertEqual(
            PrinterLocation.automaticLabel(storeNumber: "2801", location: "Cut Table"),
            "2801 - Cut Table"
        )
    }

    func testNearestStoreAndGeofenceFromFixtureCoordinates() throws {
        let fixture = try loadStores()
        let nearestInside = StoreGeometry.nearest(to: fixture.inside, stores: fixture.stores)
        XCTAssertEqual(nearestInside?.storeNumber, "9001")
        let inside = StoreGeometry.evaluate(point: fixture.inside, store: nearestInside!, usedOverride: false)
        XCTAssertTrue(inside.insideGeofence)
        XCTAssertEqual(inside.headline, "At store 9001")

        let nearestOutside = StoreGeometry.nearest(to: fixture.outside, stores: fixture.stores)
        XCTAssertEqual(nearestOutside?.storeNumber, "9001")
        let outside = StoreGeometry.evaluate(point: fixture.outside, store: nearestOutside!, usedOverride: false)
        XCTAssertFalse(outside.insideGeofence)
        XCTAssertEqual(outside.headline, "Nearest store 9001")
        XCTAssertGreaterThan(outside.distanceMeters, 100)
    }

    func testOverrideWinsUntilCleared() throws {
        let fixture = try loadStores()
        let detected = fixture.stores[0]
        let override = fixture.stores[1]
        XCTAssertEqual(StoreOverride.resolve(detected: detected, override: override)?.storeNumber, "9002")
        XCTAssertEqual(StoreOverride.resolve(detected: detected, override: nil)?.storeNumber, "9001")

        var state = StoreSessionState(overrideStoreNumber: "9002", cachedStore: detected)
        XCTAssertEqual(state.effectiveStoreNumber, "9002")
        state.overrideStoreNumber = nil
        XCTAssertEqual(state.effectiveStoreNumber, "9001")
    }

    func testMissingGeofenceDefaultsTo100Meters() {
        XCTAssertEqual(StoreGeometry.radiusMeters(nil), 100)
        XCTAssertEqual(StoreGeometry.radiusMeters(0), 100)
    }

    private struct Fixture {
        var stores: [StoreRecord]
        var inside: GeoPoint
        var outside: GeoPoint
    }

    private func loadStores() throws -> Fixture {
        let data = try Data(contentsOf: FixtureSupport.fixtureURL("stores.fixture.json"))
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let rows = object["stores"] as! [[String: Any]]
        let stores = rows.map { row in
            StoreRecord(
                storeNumber: row["storeNumber"] as! String,
                address: row["address"] as! String,
                latitude: row["latitude"] as! Double,
                longitude: row["longitude"] as! Double,
                geofenceRadiusMeters: row["geofenceRadiusMeters"] as! Double
            )
        }
        func point(_ key: String) -> GeoPoint {
            let raw = object[key] as! [String: Double]
            return GeoPoint(latitude: raw["latitude"]!, longitude: raw["longitude"]!)
        }
        return Fixture(stores: stores, inside: point("inside"), outside: point("outside"))
    }
}
