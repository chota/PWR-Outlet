import XCTest

final class StoreSignInTapUITests: XCTestCase {
    func testStoreSignInFiresAfterShakeHookIsInstalled() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Store"].waitForExistence(timeout: 8))
        TabOpenUITestHelper.open(app, label: "Store", identifier: "tab-store")

        if !app.buttons["pwr-sign-in"].waitForExistence(timeout: 3) {
            TabOpenUITestHelper.open(app, label: "Settings", identifier: "tab-settings")
            let forget = app.buttons["Forget PWR login"]
            if forget.waitForExistence(timeout: 3) {
                forget.tap()
            }
            TabOpenUITestHelper.open(app, label: "Store", identifier: "tab-store")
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
