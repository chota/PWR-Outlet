import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug071PartFTests: XCTestCase {
    func testRelativeLoginActionWithReturnUrlPostsToLogin() async throws {
        try await assertSignInPosts(action: "./Login.aspx?ReturnUrl=%2fPWR%2fdefault.aspx", query: "ReturnUrl=%2fPWR%2fdefault.aspx")
    }

    func testBareLoginActionDecodesAmpersandAndKeepsQuery() async throws {
        try await assertSignInPosts(action: "Login.aspx?a=1&amp;b=2", query: "a=1&b=2")
    }

    func testAbsoluteLoginActionPostsToLogin() async throws {
        try await assertSignInPosts(action: "/PWR/Login.aspx", query: nil)
    }

    func testMissingActionPostsToLogin() async throws {
        try await assertSignInPosts(action: nil, query: nil)
    }

    func testForeignHostActionFallsBackToLogin() async throws {
        let page = URL(string: "http://127.0.0.1/PWR/Login.aspx")!
        let base = URL(string: "http://127.0.0.1")!
        let html = loginHTML(action: "https://example.invalid/PWR/Login.aspx")
        let resolved = PWRFormParser.formAction(in: html, pageURL: page, baseURL: base, fallback: "/PWR/Login.aspx")
        XCTAssertEqual(resolved, "/PWR/Login.aspx")
        try await assertSignInPosts(action: "https://example.invalid/steal", query: nil)
    }

    private func assertSignInPosts(action: String?, query: String?) async throws {
        let server = try FakePWRServer()
        server.loginHTML = loginHTML(action: action)
        defer { server.stop() }
        let session = await makeSession(server)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .ok)
        let post = try XCTUnwrap(server.requests.first(where: { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }))
        if let query {
            XCTAssertTrue(post.url.contains(query), post.url)
        } else {
            XCTAssertEqual(post.path, "/PWR/Login.aspx")
        }
    }

    private func loginHTML(action: String?) -> String {
        let actionAttribute = action.map { " action=\"\($0)\"" } ?? ""
        return """
        <html><body>
        <form method="post"\(actionAttribute) id="form1">
        <input type="hidden" name="__VIEWSTATE" value="view-real" />
        <input type="hidden" name="__EVENTVALIDATION" value="event-real" />
        <input name="txtUsername" type="text" id="txtUsername" />
        <input name="txtPassword" type="password" id="txtPassword" />
        <input type="button" name="btnLogin" value="Sign" id="btnLogin" />
        </form>
        </body></html>
        """
    }

    private func makeSession(_ server: FakePWRServer) async -> PWRNativeSession {
        let queue = PWRActionQueue(clock: ImmediateClock())
        await queue.setWait(.off)
        return PWRNativeSession(baseURL: server.baseURL, queue: queue)
    }

    private static let login = PWRLogin(username: "fixture-user", password: "fixture-pass")
}

private struct ImmediateClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async { await Task.yield() }
}
