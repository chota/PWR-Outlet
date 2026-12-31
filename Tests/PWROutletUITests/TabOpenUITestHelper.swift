import XCTest

enum TabOpenUITestHelper {
    static func open(_ app: XCUIApplication, label: String, identifier: String) {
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

    private static func tapIfPresent(_ element: XCUIElement) -> Bool {
        guard element.waitForExistence(timeout: 2) else { return false }
        element.tap()
        return true
    }
}
