import Foundation
import XCTest
@testable import OutletCore

final class ReportJSONRequestTests: XCTestCase {
    func testGetReportJSON268QueryMatchesCapture() {
        let day = ReportCalendar.parseISODate("2027-01-01")!
        let path = PWRReportJSONRequest.currentOrdersPath(store: "2801", day: day)
        let expected = "/PWR/MobileJS/MobileJSWebService.asmx/GetReportJSON?rptID=268&dashID=41&scopeCode=%22sr_2801%22&scopeDesc=%22Store-2801%22&scopeCode2=%22%22&dateOptionName=%22RealTime%22&beginDate=%272027-01-01%27&endDate=%272027-01-01%27&rowTypeSelections=%22Rank-Fran%3ARankTypeService%7CAll%3ARTOrderAge%22&isNewReport=false"
        XCTAssertEqual(path, expected)
        let base = URL(string: "https://pwr.example")!
        let url = PWRNativeSession.makeURL(path: path, baseURL: base)
        XCTAssertEqual(url?.absoluteString, "https://pwr.example" + expected)
    }

    func testGetReportJSON268SendsCapturedHeadersAndKeysPageToken() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let log = DiagnosticsLog(directory: FileManager.default.temporaryDirectory.appendingPathComponent("json-268-\(UUID().uuidString)"))
        let queue = PWRActionQueue(clock: ReportJSONClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue, diagnostics: log)
        let signed = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signed, .ok)
        let read = await session.readDriversNeeded(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        XCTAssertEqual(read.1, 4)

        let page = server.requests.last { $0.method == "GET" && $0.url.contains("RPT=4&RGID=2") && !$0.url.contains("GetReportJSON") }
        XCTAssertNotNil(page)
        let json = try XCTUnwrap(server.requests.last { $0.path.hasSuffix("/GetReportJSON") })
        let day = ReportCalendar.isoDate(Date())
        let expected = PWRReportJSONRequest.currentOrdersPath(store: "2801", day: ReportCalendar.parseISODate(day)!)
        XCTAssertEqual(json.url, expected)
        XCTAssertEqual(json.headers["accept"], "application/json, text/javascript, */*; q=0.01")
        XCTAssertEqual(json.headers["content-type"], "application/json; charset=utf-8")
        XCTAssertEqual(json.headers["x-requested-with"], "XMLHttpRequest")
        XCTAssertEqual(json.headers["requestverificationtoken"], "csrf-fixture-token")
        XCTAssertTrue(json.headers["referer"]?.contains("/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2") == true)
        let diagnostics = log.contents()
        XCTAssertTrue(diagnostics.contains("shape matches capture, unproven live"))
        XCTAssertFalse(diagnostics.contains("csrf-fixture-token"))
        let logs = await session.logLines.joined(separator: "\n")
        XCTAssertFalse(logs.contains("csrf-fixture-token"))
    }

    func testGetReportJSON268MissingTokenShowsPlainReason() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let queue = PWRActionQueue(clock: ReportJSONClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let signed = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signed, .ok)
        server.shellHTML = FakePWRPages.shellWithoutToken
        let read = await session.readDriversNeeded(expectedStore: "2801")
        XCTAssertEqual(read.0, .unreadable("PWR page token was missing"))
        XCTAssertNil(read.1)
        XCTAssertFalse(server.requests.contains(where: { $0.path.hasSuffix("/GetReportJSON") }))
    }
}

private struct ReportJSONClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {}
}
