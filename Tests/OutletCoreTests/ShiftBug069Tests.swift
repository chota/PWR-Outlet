import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug069Tests: XCTestCase {
    func testSlowReadAcrossSignOutSendsNothingFurtherAndEndsSignedOut() async throws {
        let server = try FakePWRServer()
        server.reportDelay = 0.35
        server.reportReturnsLoggedOut = true
        defer { server.stop() }
        let queue = PWRActionQueue(clock: ImmediateClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let signedIn = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signedIn, .ok)

        let readTask = Task { await session.readSales(expectedStore: "2801") }
        let started = Date().addingTimeInterval(2)
        while Date() < started {
            if server.requests.contains(where: { $0.path.hasSuffix("/GetReportJSON") }) { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(server.requests.contains(where: { $0.path.hasSuffix("/GetReportJSON") }))

        var status = PWRSignOutStatus.waiting
        let before = server.requests.count
        await session.signOut()
        status = PWRSignOutStatus.signedOut
        let read = await readTask.value
        XCTAssertEqual(read.0, .loggedOut)

        let after = Array(server.requests.dropFirst(before))
        let signInPosts = after.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }
        let furtherReads = after.filter {
            $0.path.hasSuffix("/GetReportJSON")
                || $0.path == "/PWR/MobileJS/MobileKeys.aspx"
                || ($0.url.contains("sr_") && !$0.url.contains("sr_selectmany"))
        }
        XCTAssertEqual(signInPosts.count, 0)
        XCTAssertEqual(furtherReads.count, 0)
        XCTAssertEqual(status, "Signed out")
        let signedOut = await session.userSignedOut
        XCTAssertTrue(signedOut)
    }

    func testTryAgainIsUnavailableWhileSignedOutAndCannotSignIn() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let queue = PWRActionQueue(clock: ImmediateClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let signedIn = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signedIn, .ok)
        await session.signOut()

        let gate = PWRTryAgainGate(signedOut: true, latched: true)
        XCTAssertFalse(gate.isAvailable)

        let before = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        let retry = await session.signIn(
            PWRLogin(username: "fixture-user", password: "fixture-pass"),
            explicit: false
        )
        XCTAssertEqual(retry, .loggedOut)
        let after = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(after, before)

        let signedInAgain = await session.signIn(
            PWRLogin(username: "fixture-user", password: "fixture-pass"),
            explicit: true
        )
        XCTAssertEqual(signedInAgain, .ok)
    }
}

private struct ImmediateClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {
        await Task.yield()
    }
}
