import Security
import XCTest
import OutletCore
@testable import PWROutlet

final class KeychainSimulatorTests: XCTestCase {
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 60
    }

    func testKeychainUsesWhenUnlockedThisDeviceOnlyAndForgetDeletes() throws {
        let store = KeychainCredentialStore()
        try store.forget()
        try store.save(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(store.load()?.username, "fixture-user")
        XCTAssertEqual(store.storedAccessibility(), kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        try store.forget()
        XCTAssertNil(store.load())
        XCTAssertNil(store.storedAccessibility())
    }
}
