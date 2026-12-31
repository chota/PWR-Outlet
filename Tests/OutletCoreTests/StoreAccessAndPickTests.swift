import Foundation
import XCTest
@testable import OutletCore

final class StoreAccessAndPickTests: XCTestCase {
    func testSyntheticSelectorFixtureDecodesDoubleEncodedUniqueIDs() throws {
        let data = try Data(contentsOf: FixtureSupport.fixtureURL("store-selector.synthetic.json"))
        XCTAssertEqual(PWRStoreAccess.parse(data), ["9001", "9002", "9003"])
        XCTAssertTrue(PWRStoreAccess.allows("9001", in: PWRStoreAccess.parse(data)))
        XCTAssertFalse(PWRStoreAccess.allows("9999", in: PWRStoreAccess.parse(data)))
    }

    func testEmptyOrUnreadableSelectorListIsNeverAllowed() {
        XCTAssertNil(PWRStoreAccess.parse(Data("nope".utf8)))
        XCTAssertEqual(PWRStoreAccess.parse(Data(#"{"d":"{\"Data\":[]}"}"#.utf8)), [])
        XCTAssertFalse(PWRStoreAccess.allows("9001", in: []))
        XCTAssertFalse(PWRStoreAccess.allows("9001", in: nil))
        XCTAssertNil(PWRStoreAccess.parse(Data(#"{"d":"{\"Data\":[{\"UNIQUEID\":\"area_1\"}]}"}"#.utf8)))
    }

    func testPickerListsOnlyAccessibleStoresSorted() {
        XCTAssertEqual(StorePick.choices(accessible: ["9003", "9001", "9002"]), ["9001", "9002", "9003"])
        XCTAssertFalse(StorePick.choices(accessible: ["9001", "9002"]).contains("9999"))
    }

    func testPickedStorePersists() {
        let store = MemoryPickedStore()
        store.save("9002")
        XCTAssertEqual(store.load(), "9002")
        let again = MemoryPickedStore()
        again.save(store.load())
        XCTAssertEqual(again.load(), "9002")
    }

    func testLocationToggleOffDoesNotRequestLocation() {
        XCTAssertFalse(LocationSuggestSetting.defaultEnabled)
        XCTAssertFalse(LocationSuggestSetting.load(defaults: UserDefaults(suiteName: "pwroutlet-location-\(UUID().uuidString)")!))
    }

    func testLocationSuggestionPreselectsOnlyAnAccessibleStore() {
        XCTAssertEqual(
            StorePick.preselect(suggested: "9002", accessible: ["9001", "9002"], currentPick: nil),
            "9002"
        )
        XCTAssertNil(StorePick.preselect(suggested: "9999", accessible: ["9001", "9002"], currentPick: nil))
        XCTAssertEqual(
            StorePick.preselect(suggested: "9001", accessible: ["9001", "9002"], currentPick: "9002"),
            "9002"
        )
        XCTAssertFalse(StorePick.choices(accessible: ["9001", "9002"]).contains("9999"))
    }
}
