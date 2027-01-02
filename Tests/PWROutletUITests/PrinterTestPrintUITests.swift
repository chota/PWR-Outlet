import XCTest

final class PrinterTestPrintUITests: XCTestCase {
    func testTestPrintDoesNotOpenTheLocationPicker() {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing", "-uitest-seed-printer"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Store"].waitForExistence(timeout: 8))
        TabOpenUITestHelper.open(app, label: "Printers", identifier: "tab-printers")

        let testPrint = app.buttons["printer-test-print"]
        XCTAssertTrue(testPrint.waitForExistence(timeout: 8), "Test print should be on the saved printer row")
        testPrint.tap()

        XCTAssertFalse(app.pickerWheels.firstMatch.waitForExistence(timeout: 1))
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }
}
