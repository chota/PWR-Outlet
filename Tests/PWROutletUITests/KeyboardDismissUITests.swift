import XCTest

final class KeyboardDismissUITests: XCTestCase {
    func testNumberPadDoneDismissesKeyboardAndTabBarSwitches() {
        let app = XCUIApplication()
        app.launch()

        addUIInterruptionMonitor(withDescription: "Location") { alert in
            let allow = alert.buttons["Allow While Using App"]
            if allow.exists {
                allow.tap()
                return true
            }
            return false
        }
        app.tap()

        let field = app.textFields["store-number"].exists
            ? app.textFields["store-number"]
            : app.textFields["Store number"]
        XCTAssertTrue(field.waitForExistence(timeout: 8), "Store number field should be on screen")
        field.tap()

        XCTAssertGreaterThan(app.keyboards.count, 0, "software keyboard should be visible")

        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Done should be on the keyboard toolbar")
        done.tap()

        let keyboardGone = NSPredicate(format: "count == 0")
        expectation(for: keyboardGone, evaluatedWith: app.keyboards)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(app.keyboards.count, 0, "keyboard should be gone after Done")

        let printers = app.tabBars.buttons["Printers"]
        XCTAssertTrue(printers.waitForExistence(timeout: 5))
        printers.tap()
        XCTAssertTrue(
            app.navigationBars["Printers"].waitForExistence(timeout: 5),
            "Printers tab should open after the keyboard is dismissed"
        )
    }
}
