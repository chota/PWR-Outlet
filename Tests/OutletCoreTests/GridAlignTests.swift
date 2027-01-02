import Foundation
import XCTest
@testable import OutletCore

final class GridAlignTests: XCTestCase {
    func testVarianceCostLookupIsExactAndBlankDollarIsUnread() throws {
        var reply = try String(contentsOf: FixtureSupport.fixtureURL("real-time-labor-926-callback.fixture.txt"), encoding: .utf8)
        let missing = reply.replacingOccurrences(of: ">Variance Cost</td>", with: ">Cost Amount</td>")
        let missingValues = try XCTUnwrap(PWRLaborParse.values(from: missing, expectedStore: "2801"))
        XCTAssertNil(missingValues.varianceCost)
        XCTAssertEqual(missingValues.varianceCostPct, "(3.4%)")
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "1", futureCount: "0")
        var labor = missingValues
        labor.asOfStore = nil
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), storeNumber: "2801", labor: labor).joined(separator: "\n")
        XCTAssertTrue(text.contains("variance cost dollars"))
        XCTAssertFalse(text.contains("($3.40)"))

        reply = reply.replacingOccurrences(of: ">($42.10)</td>", with: ">&nbsp;</td>")
        let blank = try XCTUnwrap(PWRLaborParse.values(from: reply, expectedStore: "2801"))
        XCTAssertNil(blank.varianceCost)
    }

    func testMissingHeaderWithLeadingOneDoesNotInventAStore() {
        let keys = grid(
            headers: ["E", "Club Time"],
            row: ["1", "2801", "10.5"]
        )
        XCTAssertNil(KeysReportParse.summaryRow(from: keys, expectedStore: "2801"))
        XCTAssertNil(KeysReportParse.shownStore(from: keys))
        XCTAssertTrue(DXGridParser.parse(keys).rawRows.count > 0)
        XCTAssertTrue(DXGridParser.parse(keys).rows.isEmpty)

        let load = grid(
            headers: ["Hour", "Actual Insiders", "Actual Del Expert"],
            row: ["1", "6A-7A", "2801", "26.5", "22.0"]
        )
        XCTAssertNil(KeysReportParse.loadAndGoFooters(from: load, expectedStore: "2801"))
        XCTAssertNotEqual(KeysReportParse.shownStore(from: load), "1")

        let sales = grid(
            headers: ["Today's Royalty Sales", "Today's Ord Cnt"],
            row: ["1", "2801", "$9.00", "52"]
        )
        XCTAssertNil(PWRSalesGrid.values(from: sales, expectedStore: "2801", allowedStores: ["2801"]))
        XCTAssertNotEqual(KeysReportParse.shownStore(from: sales), "1")

        let labor = grid(
            headers: ["# DE", "# Inside", "Total Labor %"],
            row: ["1", "2801", "2", "3", "24.6%"]
        )
        XCTAssertNil(PWRLaborParse.values(from: labor, expectedStore: "2801"))
        XCTAssertNotEqual(KeysReportParse.shownStore(from: labor), "1")

        let valid = grid(
            headers: ["Store", "Club Time"],
            row: ["1", "2801", "10.5"]
        )
        XCTAssertEqual(KeysReportParse.summaryRow(from: valid, expectedStore: "2801")?.clubTime, "10.5")
        XCTAssertEqual(KeysReportParse.shownStore(from: valid), "2801")
    }

    func testLaborAndSalesCallbackDatesArePadded() {
        let date = ReportCalendar.parseISODate("2027-01-05")!
        let labor = KeysGridCallback.args(report: 926, store: "2801", option: "RealTime", begin: date, end: date)
        XCTAssertTrue(labor.contains("01/05/2027:01/05/2027"))
        let sales = KeysGridCallback.args(report: 747, store: "2801", option: "RealTime", begin: date, end: date)
        XCTAssertTrue(sales.contains("01/05/2027:01/05/2027"))
        let keys = KeysGridCallback.args(report: 4, store: "2801", option: "BusCustom", begin: date, end: date)
        XCTAssertTrue(keys.contains("1/5/2027:1/5/2027"))
        let recipeDate = ReportCalendar.parseISODate("2026-12-30")!
        let recipe = KeysGridCallback.args(report: 926, store: "2801", option: "RealTime", begin: recipeDate, end: recipeDate)
        XCTAssertEqual(recipe, "926|1|sr_2801|2801|RealTime|12/30/2026:12/30/2026||||")
        XCTAssertEqual(recipe.utf16.count, 53)
        let command = "14|CUSTOMCALLBACK53|\(recipe)"
        XCTAssertEqual(command.utf16.count, 73)
        let salesRecipe = KeysGridCallback.args(report: 747, store: "2801", option: "RealTime", begin: recipeDate, end: recipeDate)
        XCTAssertEqual(salesRecipe, "747|1|sr_2801|2801|RealTime|12/30/2026:12/30/2026||||")
    }

    private func grid(headers: [String], row: [String]) -> String {
        let head = headers.map { "<td class=\"dxgvHeader\">\($0)</td>" }.joined()
        let cells = row.map { "<td class=\"dxgv\">\($0)</td>" }.joined()
        return """
        <div id="report-date-range">12/31/2026</div>
        <table id="ASPxGridViewMainReport">
        <tr>\(head)</tr>
        <tr class="dxgvDataRow">\(cells)</tr>
        </table>
        """
    }
}
