import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug071PartEKitTests: XCTestCase {
    func testKitRequestsUseTokenHeadersAndTokenNeverLeaks() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let log = DiagnosticsLog(directory: folder)
        let queue = PWRActionQueue(clock: KitPartEClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue, diagnostics: log)

        let signedIn = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signedIn, .ok)

        let fetch = await session.fetchPageForKit(expectedStore: "2801")
        XCTAssertEqual(fetch, .ok)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        let outline = await session.redactedOutline()
        await session.signOut()

        let keysPost = try XCTUnwrap(server.requests.first(where: { $0.method == "POST" && $0.path == "/PWR/MobileJS/MobileKeys.aspx" }))
        XCTAssertEqual(keysPost.headers["accept"], PWRAntiForgery.accept)
        XCTAssertEqual(keysPost.headers["x-requested-with"], "XMLHttpRequest")
        XCTAssertEqual(keysPost.headers["requestverificationtoken"], "csrf-fixture-token")
        XCTAssertTrue(keysPost.body.contains("__CALLBACKPARAM"))

        let logout = try XCTUnwrap(server.requests.first(where: { $0.path.hasSuffix("/LogoutUser") }))
        XCTAssertEqual(logout.headers["accept"], PWRAntiForgery.accept)
        XCTAssertEqual(logout.headers["x-requested-with"], "XMLHttpRequest")
        XCTAssertEqual(logout.headers["requestverificationtoken"], "csrf-fixture-token")

        let requestLog = await session.logLines.joined(separator: "\n")
        let diagnostics = log.contents()
        let report = ProblemReport(title: "Kit token check", note: diagnostics, commit: "unknown")
        let zip = ReportBundle.zip(report: report, logText: diagnostics, screenshot: nil, extras: [("outline.txt", Data(outline.utf8))])
        let bundleText = ZipStore.list(zip).map { String(decoding: $0.data, as: UTF8.self) }.joined(separator: "\n")

        for text in [requestLog, diagnostics, outline, bundleText] {
            XCTAssertFalse(text.contains("csrf-fixture-token"))
            XCTAssertFalse(text.contains("RequestVerificationToken"))
        }
    }
}

private struct KitPartEClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {
        await Task.yield()
    }
}
