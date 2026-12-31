import XCTest

final class StoreSignInTapUITests: XCTestCase {
    func testStoreSignInFiresAfterShakeHookIsInstalled() {
        let app = XCUIApplication()
        app.launch()

        let store = app.tabBars.buttons["Store"]
        XCTAssertTrue(store.waitForExistence(timeout: 8))
        store.tap()

        if !app.buttons["pwr-sign-in"].waitForExistence(timeout: 3) {
            openSettings(app)
            let forget = app.buttons["Forget PWR login"]
            if forget.waitForExistence(timeout: 3) {
                forget.tap()
            }
            store.tap()
        }

        let signIn = app.buttons["pwr-sign-in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 8), "Store Sign in should be on screen after the shake hook is installed")
        signIn.tap()

        let message = app.staticTexts["Enter the PWR username and password."]
        XCTAssertTrue(
            message.waitForExistence(timeout: 5),
            "One Sign in tap with empty fields should show the empty-login message"
        )
    }

    private func openSettings(_ app: XCUIApplication) {
        if app.tabBars.buttons["Settings"].waitForExistence(timeout: 2) {
            app.tabBars.buttons["Settings"].tap()
            return
        }
        if app.tabBars.buttons["tab-settings"].waitForExistence(timeout: 1) {
            app.tabBars.buttons["tab-settings"].tap()
            return
        }
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 5), "More should appear when Settings is not on the tab bar")
        more.tap()
        if app.tables.cells["Settings"].waitForExistence(timeout: 3) {
            app.tables.cells["Settings"].tap()
            return
        }
        if app.tables.staticTexts["Settings"].waitForExistence(timeout: 2) {
            app.tables.staticTexts["Settings"].tap()
            return
        }
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 3), "Settings should be in the More list")
        app.buttons["Settings"].tap()
    }
}
