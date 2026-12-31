import XCTest

final class PrinterTestPrintUITests: XCTestCase {
    func testTestPrintDoesNotOpenTheLocationPicker() {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Store"].waitForExistence(timeout: 8))
        TabOpenUITestHelper.open(app, label: "Printers", identifier: "tab-printers")

        let testPrint = app.buttons["printer-test-print"].exists
            ? app.buttons["printer-test-print"]
            : app.buttons["Test print"]
        XCTAssertTrue(testPrint.waitForExistence(timeout: 8))
        testPrint.tap()

        XCTAssertFalse(app.pickerWheels.firstMatch.waitForExistence(timeout: 1))
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }
}
