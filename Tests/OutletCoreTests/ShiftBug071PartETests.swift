import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug071PartETests: XCTestCase {
    func testStoreListUsesElementTokenAndExactQuery() async throws {
        try await assertStoreListSucceeds(shell: FakePWRPages.shell)
    }

    func testStoreListUsesHiddenInputToken() async throws {
        try await assertStoreListSucceeds(shell: FakePWRPages.shellHiddenToken)
    }

    func testMissingTokenFetchesLandedPageOnceThenStoreListOnce() async throws {
        let server = try FakePWRServer()
        server.shellTokenAfterFirstLoad = true
        defer { server.stop() }
        let session = await makeSession(server)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .ok)
        let shellGets = server.requests.filter { $0.method == "GET" && $0.path == "/PWR/MobileJS/MobileKeys.aspx" }.count
        let listGets = server.requests.filter { $0.path.hasSuffix("/GetPwrSpaPopupSelectionDataJSON") }.count
        XCTAssertEqual(shellGets, 2)
        XCTAssertEqual(listGets, 1)
    }

    func testStoreList403ShowsPlainStatus() async throws {
        let server = try FakePWRServer()
        server.storeListAlways403 = true
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let log = DiagnosticsLog(directory: folder)
        let session = await makeSession(server, diagnostics: log)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .storeListRefused)
        XCTAssertEqual(PWRSignInCopy.message(for: status), "PWR refused the store list request (403).")
        XCTAssertTrue(log.contents().contains("store list status 403"))
        let listGets = server.requests.filter { $0.path.hasSuffix("/GetPwrSpaPopupSelectionDataJSON") }.count
        XCTAssertEqual(listGets, 1)
    }

    func testAntiForgeryTokenNeverAppearsInLogsOrReports() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let log = DiagnosticsLog(directory: folder)
        let session = await makeSession(server, diagnostics: log)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .ok)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        await session.signOut()

        let logs = await session.logLines.joined(separator: "\n")
        let diagnostics = log.contents()
        let report = FieldReceipts.statsLines(sales: read.1 ?? PWRSalesValues(store: "2801"), now: Date()).joined(separator: "\n")
        for text in [logs, diagnostics, report] {
            XCTAssertFalse(text.contains("csrf-fixture-token"))
            XCTAssertFalse(text.contains("RequestVerificationToken"))
        }
        let list = try XCTUnwrap(server.requests.first(where: { $0.path.hasSuffix("/GetPwrSpaPopupSelectionDataJSON") }))
        XCTAssertEqual(list.url, "/PWR/MobileJS/MobileJSWebService.asmx/GetPwrSpaPopupSelectionDataJSON?scopeCode=%22sr_selectmany%22")
        XCTAssertEqual(list.headers["requestverificationtoken"], "csrf-fixture-token")
        let logout = try XCTUnwrap(server.requests.first(where: { $0.path.hasSuffix("/LogoutUser") }))
        XCTAssertEqual(logout.headers["requestverificationtoken"], "csrf-fixture-token")
        let grid = try XCTUnwrap(server.requests.first(where: { $0.method == "POST" && $0.path == "/PWR/MobileJS/MobileKeys.aspx" }))
        XCTAssertEqual(grid.headers["requestverificationtoken"], "csrf-fixture-token")
    }

    private func assertStoreListSucceeds(shell: String) async throws {
        let server = try FakePWRServer()
        server.shellHTML = shell
        defer { server.stop() }
        let session = await makeSession(server)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .ok)
        let list = try XCTUnwrap(server.requests.first(where: { $0.path.hasSuffix("/GetPwrSpaPopupSelectionDataJSON") }))
        XCTAssertEqual(list.url, "/PWR/MobileJS/MobileJSWebService.asmx/GetPwrSpaPopupSelectionDataJSON?scopeCode=%22sr_selectmany%22")
        XCTAssertEqual(list.headers["accept"], PWRAntiForgery.accept)
        XCTAssertEqual(list.headers["content-type"], PWRAntiForgery.jsonContentType)
        XCTAssertEqual(list.headers["x-requested-with"], "XMLHttpRequest")
        XCTAssertEqual(list.headers["requestverificationtoken"], "csrf-fixture-token")
        XCTAssertTrue(list.headers["referer"]?.contains("/PWR/MobileJS/MobileKeys.aspx") == true)
    }

    private func makeSession(_ server: FakePWRServer, diagnostics: DiagnosticsLog? = nil) async -> PWRNativeSession {
        let queue = PWRActionQueue(clock: ImmediateClock())
        await queue.setWait(.off)
        return PWRNativeSession(baseURL: server.baseURL, queue: queue, diagnostics: diagnostics)
    }

    private static let login = PWRLogin(username: "fixture-user", password: "fixture-pass")
}

private struct ImmediateClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async { await Task.yield() }
}
