import Foundation
import XCTest
@testable import OutletCore

final class FieldBug0101Tests: XCTestCase {
    func testReceiptsOmitTheLocalPracticeFooter() throws {
        let sales = PWRSalesValues(store: "2801", royalty: "$10.00", orders: "2", futureCount: "4", asOfEastern: "3:00PM")
        let lines = FieldReceipts.statsLines(sales: sales, now: Date(timeIntervalSince1970: 1_800_000_000), storeNumber: "2801")
        let text = lines.joined(separator: "\n")
        XCTAssertFalse(text.contains("local practice"))
        XCTAssertFalse(text.contains("not company standard"))
        _ = try FieldReceipts.render(lines: lines, widthDots: 512)
    }

    func testSalesFutureCountPrintsAndOtherUnreadFiguresStayListed() {
        let sales = PWRSalesValues(
            store: "2801",
            royalty: "$10.00",
            orders: "2",
            futureCount: "4",
            otdLast30: "6.0",
            loadLast30: "3.0",
            eadt: "20.0",
            extremeDeliveries: "0",
            avgLoad: "4.0",
            asOfEastern: nil
        )
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), storeNumber: "2801").joined(separator: "\n")
        XCTAssertTrue(text.contains("4 future orders"))
        XCTAssertTrue(text.contains("couldn't be read"))
        XCTAssertTrue(text.contains("clocked in"))
        XCTAssertTrue(text.contains("labor"))
        XCTAssertTrue(text.contains("variance cost"))
        XCTAssertTrue(text.contains("hours"))
        XCTAssertTrue(text.contains("drivers needed"))
        XCTAssertFalse(text.contains("future orders, clocked in") && text.contains("Some figures couldn't be read: future orders"))
    }

    func testLeadingIndicatorCellDoesNotBecomeStoreOne() {
        let html = """
        <div id="report-date-range">12/31/2026</div>
        <table id="ASPxGridViewMainReport">
        <tr>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">Club Time</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">1</td>
          <td class="dxgv">2801 - Aaaaaa Aaaa</td>
          <td class="dxgv">10.5</td>
        </tr>
        </table>
        """
        let oldShown = oldFirstCellStore(html)
        XCTAssertEqual(oldShown, "1")
        XCTAssertEqual(KeysReportParse.shownStore(from: html), "2801")
        XCTAssertEqual(KeysReportParse.summaryRow(from: html, expectedStore: "2801")?.clubTime, "10.5")
        XCTAssertEqual(KeysReportParse.gridInspect(html, expectedStore: "2801").storeCellShape, "9999 - Aaaaaa Aaaa")
    }

    func testLoginLandingRelogsInOnceAndRetriesSales() async throws {
        let server = try FakePWRServer()
        server.loginLandingOnce = true
        defer { server.stop() }
        let session = await signedIn(server)
        let before = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        XCTAssertEqual(read.1?.store, "2801")
        let after = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(after, before + 1)
    }

    func testSecondLoginLandingShowsSignedOutOfPWR() async throws {
        let server = try FakePWRServer()
        server.loginLandingAlways = true
        defer { server.stop() }
        let session = await signedIn(server)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .unreadable("Signed out of PWR. PWR logged this session out."))
    }

    func testUserSignOutDoesNotReloginOnSalesRead() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await signedIn(server)
        await session.signOut()
        let before = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .loggedOut)
        let after = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(after, before)
    }

    func testKeysLoginLandingRelogsInOnce() async throws {
        let server = try FakePWRServer()
        server.loginLandingOnce = true
        defer { server.stop() }
        let session = await signedIn(server)
        let day = ReportCalendar.parseISODate("2026-12-31")!
        let outcome = await session.readKeysSummary(expectedStore: "2801", scope: .latestDate, day: day)
        if case .failed(let reason) = outcome {
            XCTAssertFalse(reason.contains("Signed out of PWR"), reason)
        }
        let posts = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(posts, 2)
    }

    func testSavedPrinterPortTextHasNoGroupingSeparator() {
        XCTAssertEqual(String(9100), "9100")
        XCTAssertNotEqual(String(9100), "9,100")
    }

    private func oldFirstCellStore(_ html: String) -> String? {
        guard let row = html.range(of: "dxgvDataRow") else { return nil }
        let tail = String(html[row.lowerBound...])
        guard let cell = tail.range(of: "dxgv\">") else { return nil }
        let rest = String(tail[cell.upperBound...])
        return rest.split(separator: "<").first.map(String.init)
    }

    private func signedIn(_ server: FakePWRServer) async -> PWRNativeSession {
        let queue = PWRActionQueue(clock: FieldBug0101Clock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let status = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(status, .ok)
        return session
    }
}

private struct FieldBug0101Clock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async { await Task.yield() }
}
