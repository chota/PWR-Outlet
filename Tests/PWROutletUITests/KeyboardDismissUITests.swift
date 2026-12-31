import XCTest

final class KeyboardDismissUITests: XCTestCase {
    func testNumberPadDoneDismissesKeyboardAndTabBarSwitches() {
        let app = XCUIApplication()
        app.launch()

        let printers = app.tabBars.buttons["Printers"]
        XCTAssertTrue(printers.waitForExistence(timeout: 8))
        printers.tap()

        let field = app.textFields["printer-port"].exists
            ? app.textFields["printer-port"]
            : app.textFields["Port"]
        XCTAssertTrue(field.waitForExistence(timeout: 8), "Printer port field should be on screen")
        field.tap()

        XCTAssertGreaterThan(app.keyboards.count, 0, "software keyboard should be visible")

        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Done should be on the keyboard toolbar")
        done.tap()

        let keyboardGone = NSPredicate(format: "count == 0")
        expectation(for: keyboardGone, evaluatedWith: app.keyboards)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(app.keyboards.count, 0, "keyboard should be gone after Done")

        let store = app.tabBars.buttons["Store"]
        XCTAssertTrue(store.waitForExistence(timeout: 5))
        store.tap()
        XCTAssertTrue(
            app.navigationBars["Store"].waitForExistence(timeout: 5),
            "Store tab should open after the keyboard is dismissed"
        )
    }

    func testLaunchDoesNotAskForLocation() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Store"].waitForExistence(timeout: 8))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2))
    }
}
