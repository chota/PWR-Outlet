import XCTest

final class ShakeReporterUITests: XCTestCase {
    func testShakeOnStoreOpensReporter() {
        let app = launchApp()
        openTab(app, label: "Store", identifier: "tab-store")
        simulateShake(app)
        assertReporterOpen(app)
    }

    func testShakeOnSettingsOpenedThroughMoreOpensReporter() {
        let app = launchApp()
        openTab(app, label: "Settings", identifier: "tab-settings")
        XCTAssertTrue(app.buttons["settings-pwr-sign-in"].waitForExistence(timeout: 5))
        simulateShake(app)
        assertReporterOpen(app)
    }

    func testShakeInsideReporterSheetDoesNotCrash() {
        let app = launchApp()
        openTab(app, label: "Tools", identifier: "Tools")
        let report = app.buttons["Report a problem"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        report.tap()
        assertReporterOpen(app)
        simulateShake(app)
        assertReporterOpen(app)
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testShakeOnReportsOpensReporter() {
        let app = launchApp()
        openTab(app, label: "Reports", identifier: "tab-reports")
        XCTAssertTrue(app.buttons["report-club-time"].waitForExistence(timeout: 5))
        simulateShake(app)
        assertReporterOpen(app)
    }

    func testShakeInsideTapeSheetOpensReporter() {
        let app = launchApp(resetTape: true)
        openTab(app, label: "Tape", identifier: "tab-tape")
        let entry = tapeEntryButton(app)
        XCTAssertTrue(entry.waitForExistence(timeout: 8), "UI test launch should seed one tape entry")
        entry.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5), "Tape detail sheet should open")
        simulateShake(app)
        assertReporterOpen(app)
    }

    func testShakeInsideTapeShareSheetOpensReporter() {
        let app = launchApp(resetTape: true)
        openTab(app, label: "Tape", identifier: "tab-tape")
        let entry = tapeEntryButton(app)
        XCTAssertTrue(entry.waitForExistence(timeout: 8), "UI test launch should seed one tape entry")
        entry.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5), "Tape detail sheet should open")
        let share = app.buttons["tape-share-png"]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Tape detail should offer Share PNG")
        share.tap()
        XCTAssertTrue(
            app.otherElements["ActivityListView"].waitForExistence(timeout: 5)
                || app.sheets.firstMatch.waitForExistence(timeout: 2)
                || app.buttons["Copy"].waitForExistence(timeout: 2),
            "Tape PNG share sheet should open"
        )
        simulateShake(app)
        assertReporterOpen(app)
    }

    func testShakeWithKeyboardUpOpensReporter() {
        let app = launchApp()
        openTab(app, label: "Store", identifier: "tab-store")
        let field = app.textFields["store-pwr-username"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        XCTAssertGreaterThan(app.keyboards.count, 0, "software keyboard should be visible")
        simulateShake(app)
        assertReporterOpen(app)
        XCTAssertEqual(app.state, .runningForeground)
    }

    private func launchApp(resetTape: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing", "-simulate-shake"]
        if resetTape {
            app.launchArguments.append("-uitest-reset-tape")
        }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Store"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["simulate-shake"].waitForExistence(timeout: 5))
        return app
    }

    private func tapeEntryButton(_ app: XCUIApplication) -> XCUIElement {
        let seeded = app.buttons["tape-entry-uitest-tape-entry"]
        if seeded.waitForExistence(timeout: 2) {
            return seeded
        }
        return app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tape-entry-")).firstMatch
    }

    private func simulateShake(_ app: XCUIApplication) {
        let button = app.buttons["simulate-shake"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    private func assertReporterOpen(_ app: XCUIApplication) {
        XCTAssertTrue(
            app.navigationBars["Report a problem"].waitForExistence(timeout: 5),
            "Shake should open the problem reporter"
        )
        XCTAssertEqual(app.state, .runningForeground)
    }

    private func openTab(_ app: XCUIApplication, label: String, identifier: String) {
        if tapIfPresent(app.tabBars.buttons[label]) { return }
        if tapIfPresent(app.tabBars.buttons[identifier]) { return }
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 5), "More should appear when \(label) is not on the tab bar")
        more.tap()
        if tapIfPresent(app.tables.cells[label]) { return }
        if tapIfPresent(app.tables.staticTexts[label]) { return }
        if tapIfPresent(app.buttons[label]) { return }
        XCTFail("\(label) should be on the tab bar or in the More list")
    }

    private func tapIfPresent(_ element: XCUIElement) -> Bool {
        guard element.waitForExistence(timeout: 2) else { return false }
        element.tap()
        return true
    }
}
