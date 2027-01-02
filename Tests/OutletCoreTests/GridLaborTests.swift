import Foundation
import XCTest
@testable import OutletCore

final class GridLaborTests: XCTestCase {
    func testLoadAndGoFooterWithLeadingOneMapsInsidersAndDrivers() {
        let html = """
        <table id="ASPxGridViewMainReport">
        <tr>
          <td class="dxgvHeader">Hour</td>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">Actual Insiders</td>
          <td class="dxgvHeader">Actual Del Expert</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">1</td>
          <td class="dxgv">6A-7A</td>
          <td class="dxgv">2801</td>
          <td class="dxgv">1.0</td>
          <td class="dxgv">1.0</td>
        </tr>
        <tr class="dxgvFooter">
          <td class="dxgv">1</td>
          <td class="dxgv">Total</td>
          <td class="dxgv">2801</td>
          <td class="dxgv">26.5</td>
          <td class="dxgv">22.0</td>
        </tr>
        </table>
        """
        let footers = KeysReportParse.loadAndGoFooters(from: html, expectedStore: "2801")
        XCTAssertEqual(footers?.actualInsiders, "26.5")
        XCTAssertEqual(footers?.actualDrivers, "22.0")
    }

    func testEmptyFutureOrdersCellDoesNotTakeTheNextColumn() {
        let html = """
        <table>
        <tr>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">Today's Royalty Sales</td>
          <td class="dxgvHeader">Today's Ord Cnt</td>
          <td class="dxgvHeader">Today's Future Timed Order Ct</td>
          <td class="dxgvHeader">OTD Last 30</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">2801</td>
          <td class="dxgv">$10.00</td>
          <td class="dxgv">2</td>
          <td class="dxgv"></td>
          <td class="dxgv">6.2</td>
        </tr>
        </table>
        """
        let values = PWRSalesGrid.values(from: html, expectedStore: "2801", allowedStores: ["2801"])
        XCTAssertNil(values?.futureCount)
        XCTAssertEqual(values?.otdLast30, "6.2")
        let lines = FieldReceipts.statsLines(sales: values ?? PWRSalesValues(store: "2801"), now: Date(), storeNumber: "2801")
        let text = lines.joined(separator: "\n")
        XCTAssertTrue(text.contains("future orders"))
        XCTAssertFalse(text.contains("6 future orders"))
    }

    func testSalesLeadingOneKeepsRoyaltyAndFutureOrders() {
        let html = """
        <table>
        <tr>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">Today's Royalty Sales</td>
          <td class="dxgvHeader">Today's Ord Cnt</td>
          <td class="dxgvHeader">Today's Future Timed Order Ct</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">1</td>
          <td class="dxgv">2801</td>
          <td class="dxgv">$1,204.50</td>
          <td class="dxgv">52</td>
          <td class="dxgv">4</td>
        </tr>
        </table>
        """
        let values = PWRSalesGrid.values(from: html, expectedStore: "2801", allowedStores: ["2801"])
        XCTAssertEqual(values?.store, "2801")
        XCTAssertEqual(values?.royalty, "$1,204.50")
        XCTAssertEqual(values?.orders, "52")
        XCTAssertEqual(values?.futureCount, "4")
    }

    func testLaborFixtureReadsHeaderNamesAndNegativePercents() throws {
        let reply = try String(contentsOf: FixtureSupport.fixtureURL("real-time-labor-926-callback.fixture.txt"), encoding: .utf8)
        let values = try XCTUnwrap(PWRLaborParse.values(from: reply, expectedStore: "2801"))
        XCTAssertEqual(values.de, "2")
        XCTAssertEqual(values.inside, "3")
        XCTAssertEqual(values.laborPct, "24.6%")
        XCTAssertEqual(values.varianceCost, "($42.10)")
        XCTAssertEqual(values.varianceCostPct, "(3.4%)")
        XCTAssertEqual(values.currentHours, "5.2")
        XCTAssertEqual(values.idealHours, "4.5")
        if case .number(let pct) = P1Parse.parseNumber(values.varianceCostPct) {
            XCTAssertEqual(pct, -3.4, accuracy: 0.01)
        } else {
            XCTFail("parenthetical percent should parse as negative")
        }
        var receiptLabor = values
        receiptLabor.asOfStore = nil
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "2", futureCount: "1")
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), storeNumber: "2801", labor: receiptLabor).joined(separator: "\n")
        XCTAssertTrue(text.contains("5 clocked in (2 DE, 3 inside)"))
        XCTAssertTrue(text.contains("labor 24.6%"))
        XCTAssertTrue(text.contains("variance cost (3.4%)"))
        XCTAssertTrue(text.contains("hours 5.2 current / 4.5 ideal"))
    }

    func testLaborMissingHeaderLeavesThatFigureUnread() throws {
        var reply = try String(contentsOf: FixtureSupport.fixtureURL("real-time-labor-926-callback.fixture.txt"), encoding: .utf8)
        reply = reply.replacingOccurrences(of: "Total Labor %", with: "Labor Share")
        let values = try XCTUnwrap(PWRLaborParse.values(from: reply, expectedStore: "2801"))
        XCTAssertNil(values.laborPct)
        XCTAssertEqual(values.de, "2")
    }

    func testLaborReadUsesCapturedCallbackAndFixture() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let queue = PWRActionQueue(clock: GridLaborClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let signed = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signed, .ok)
        let read = await session.readLabor(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        XCTAssertEqual(read.1?.de, "2")
        let posts = server.requests.filter { $0.method == "POST" && $0.url.contains("RPT=4") && $0.body.contains("926") }
        XCTAssertEqual(posts.count, 1)
        XCTAssertTrue(posts[0].body.contains("KV%7C8") || posts[0].body.contains("KV|8"))
        XCTAssertFalse(server.requests.contains(where: { $0.path.hasSuffix("/GetReportJSON") }))
    }
}

private struct GridLaborClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {}
}
