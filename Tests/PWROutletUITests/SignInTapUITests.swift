import XCTest

final class SignInTapUITests: XCTestCase {
    func testStoreEmptySignInTapShowsMissingLoginWhileKeyboardIsUp() {
        let app = launchApp()
        openStore(app)
        focusUsername(app, identifier: "store-pwr-username")
        app.buttons["pwr-sign-in"].tap()
        XCTAssertTrue(
            app.staticTexts["Enter the PWR username and password."].waitForExistence(timeout: 5),
            "One Sign in tap on Store should show the missing-login status"
        )
    }

    func testSettingsEmptySignInTapShowsMissingLoginWhileKeyboardIsUp() {
        let app = launchApp()
        openSettings(app)
        focusUsername(app, identifier: "pwr-username")
        app.buttons["settings-pwr-sign-in"].tap()
        XCTAssertTrue(
            app.staticTexts["Enter the PWR username and password."].waitForExistence(timeout: 5),
            "One Sign in tap on Settings should show the missing-login status"
        )
    }

    func testStoreDummySignInTapShowsProgressOrFailure() {
        let app = launchApp()
        openStore(app)
        typeLogin(app, usernameID: "store-pwr-username", passwordID: "store-pwr-password")
        app.buttons["pwr-sign-in"].tap()
        XCTAssertTrue(waitForSignInOutcome(app), "Store Sign in should show progress or a failure reason")
    }

    func testSettingsDummySignInTapShowsProgressOrFailure() {
        let app = launchApp()
        openSettings(app)
        typeLogin(app, usernameID: "pwr-username", passwordID: "pwr-password")
        app.buttons["settings-pwr-sign-in"].tap()
        XCTAssertTrue(waitForSignInOutcome(app), "Settings Sign in should show progress or a failure reason")
    }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing", "-pwr-base-url", "http://127.0.0.1:1"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Store"].waitForExistence(timeout: 8))
        return app
    }

    private func openStore(_ app: XCUIApplication) {
        openTab(app, label: "Store", identifier: "tab-store")
        XCTAssertTrue(app.buttons["pwr-sign-in"].waitForExistence(timeout: 5))
    }

    private func openSettings(_ app: XCUIApplication) {
        openTab(app, label: "Settings", identifier: "tab-settings")
        XCTAssertTrue(app.buttons["settings-pwr-sign-in"].waitForExistence(timeout: 5))
    }

    private func openTab(_ app: XCUIApplication, label: String, identifier: String) {
        if tapIfPresent(app.tabBars.buttons[label]) { return }
        if tapIfPresent(app.tabBars.buttons[identifier]) { return }

        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 5), "More should appear when \(label) is not on the tab bar")
        more.tap()

        if tapIfPresent(app.tables.cells[label]) { return }
        if tapIfPresent(app.tables.cells[identifier]) { return }
        if tapIfPresent(app.tables.staticTexts[label]) { return }
        if tapIfPresent(app.buttons[label]) { return }
        if tapIfPresent(app.buttons[identifier]) { return }
        XCTFail("\(label) should be on the tab bar or in the More list")
    }

    private func tapIfPresent(_ element: XCUIElement) -> Bool {
        guard element.waitForExistence(timeout: 2) else { return false }
        element.tap()
        return true
    }

    private func focusUsername(_ app: XCUIApplication, identifier: String) {
        let field = app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        XCTAssertGreaterThan(app.keyboards.count, 0, "software keyboard should be visible")
    }

    private func typeLogin(_ app: XCUIApplication, usernameID: String, passwordID: String) {
        focusUsername(app, identifier: usernameID)
        app.textFields[usernameID].typeText("ui-user")
        let password = app.secureTextFields[passwordID]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("ui-pass")
        XCTAssertGreaterThan(app.keyboards.count, 0, "software keyboard should stay up before Sign in")
    }

    private func waitForSignInOutcome(_ app: XCUIApplication) -> Bool {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            let labels = app.staticTexts.allElementsBoundByIndex.map(\.label)
            if labels.contains(where: { label in
                label.contains("Signing in to PWR")
                    || label.contains("No network")
                    || label.contains("did not answer in time")
                    || label.contains("Wrong username or password")
                    || label.contains("could not be read")
                    || label.contains("read-only")
            }) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return false
    }
}
