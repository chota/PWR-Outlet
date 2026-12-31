import XCTest

final class StoreSignInTapUITests: XCTestCase {
    func testStoreSignInFiresAfterShakeHookIsInstalled() {
        let app = XCUIApplication()
        app.launch()

        let store = app.tabBars.buttons["Store"]
        XCTAssertTrue(store.waitForExistence(timeout: 8))
        store.tap()

        if !app.buttons["pwr-sign-in"].waitForExistence(timeout: 3) {
            let settings = app.tabBars.buttons["Settings"]
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            settings.tap()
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
}
