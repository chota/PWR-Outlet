import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug071Tests: XCTestCase {
    func testRealisticLoginFollowsRedirectChainAndSignsIn() async throws {
        let server = try FakePWRServer()
        server.loginHTML = Self.realisticLogin
        defer { server.stop() }
        let log = DiagnosticsLog(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let session = await makeSession(server, diagnostics: log)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .ok)
        XCTAssertEqual(PWRSignInCopy.message(for: status), "Signed in")

        let post = try XCTUnwrap(server.requests.first(where: { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }))
        XCTAssertTrue(post.body.contains("__VIEWSTATE=view-real"))
        XCTAssertTrue(post.body.contains("__VIEWSTATEGENERATOR=gen-real"))
        XCTAssertTrue(post.body.contains("__EVENTVALIDATION=event-real"))
        XCTAssertTrue(post.body.contains("__EVENTTARGET="))
        XCTAssertTrue(post.body.contains("__EVENTARGUMENT="))
        XCTAssertTrue(post.body.contains("txtUsername=fixture-user"))
        XCTAssertTrue(post.body.contains("txtPassword=fixture-pass"))
        XCTAssertTrue(post.body.contains("btnLogin=Sign"))
        XCTAssertTrue(server.requests.contains(where: { $0.path == "/PWR/default.aspx" }))
        XCTAssertTrue(server.requests.contains(where: { $0.path == "/PWR/MobileJS/MobileKeys.aspx" }))

        let shellWithLoginWord = FakePWRPages.shell + "<!-- txtUsername -->"
        XCTAssertEqual(PWRPageClassifier.classify(shellWithLoginWord), .ok)
        let loginURL = URL(string: "http://127.0.0.1/PWR/Login.aspx")!
        XCTAssertEqual(PWRPageClassifier.classify("<html><body>Welcome</body></html>", url: loginURL), .signIn)
    }

    func testWrongPasswordShowsPlainReasonAndDoesNotRetry() async throws {
        let server = try FakePWRServer()
        server.signInSucceeds = false
        defer { server.stop() }
        let session = await makeSession(server)
        let first = await session.signIn(Self.login)
        XCTAssertEqual(first, .signInFailed)
        XCTAssertEqual(PWRSignInCopy.message(for: first), "Wrong username or password.")
        let posts = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        let second = await session.signIn(Self.login)
        XCTAssertEqual(second, .latched)
        let postsAfter = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(posts, 1)
        XCTAssertEqual(postsAfter, 1)
    }

    func testTimeoutShowsPlainReason() async throws {
        let server = try FakePWRServer()
        server.loginDelay = 3
        defer { server.stop() }
        let queue = PWRActionQueue(clock: ImmediateClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue, requestTimeout: 1)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(PWRSignInCopy.message(for: status), "PWR did not answer in time.")
        let latched = await session.latched
        XCTAssertFalse(latched)
    }

    func testOfflineShowsPlainReason() async throws {
        let queue = PWRActionQueue(clock: ImmediateClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(
            baseURL: URL(string: "http://127.0.0.1:1")!,
            queue: queue,
            requestTimeout: 1
        )
        let status = await session.signIn(Self.login)
        XCTAssertEqual(PWRSignInCopy.message(for: status), "No network.")
    }

    func testFirewallRefusalShowsPlainReason() async throws {
        let server = try FakePWRServer()
        server.loginHTML = Self.realisticLogin.replacingOccurrences(
            of: "action=\"/PWR/Login.aspx\"",
            with: "action=\"/PWR/MobileJS/FormsJSExportWebService.asmx/ExportGridView\""
        )
        defer { server.stop() }
        let session = await makeSession(server)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .readOnlyRefused)
        XCTAssertEqual(PWRSignInCopy.message(for: status), "The request was blocked by the app's read-only rule.")
        XCTAssertFalse(server.requests.contains(where: { $0.method == "POST" }))
    }

    func testSettingsScreenShowsSignInStatus() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let settings = try String(contentsOf: root.appendingPathComponent("App/PWROutlet/SettingsScreen.swift"), encoding: .utf8)
        let store = try String(contentsOf: root.appendingPathComponent("App/PWROutlet/StoreScreen.swift"), encoding: .utf8)
        XCTAssertTrue(settings.contains("model.pwrStatus"))
        XCTAssertTrue(settings.contains("settings-pwr-sign-in-status"))
        XCTAssertTrue(settings.contains("ProgressView"))
        XCTAssertTrue(settings.contains("disabled(model.signingIn)"))
        XCTAssertTrue(store.contains("pwr-sign-in-status"))
        XCTAssertTrue(store.contains("ProgressView"))
        let model = try String(contentsOf: root.appendingPathComponent("App/PWROutlet/FieldTestModel.swift"), encoding: .utf8)
        XCTAssertTrue(model.contains("guard signInGate.begin() else { return }"))
    }

    func testDoubleTapSendsOneSignIn() async throws {
        let server = try FakePWRServer()
        server.loginDelay = 0.2
        defer { server.stop() }
        let session = await makeSession(server)
        var gate = PWRSignInGate()
        XCTAssertTrue(gate.begin())
        XCTAssertFalse(gate.begin())
        let status = await session.signIn(Self.login)
        gate.end()
        XCTAssertEqual(status, .ok)
        let posts = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(posts, 1)
    }

    func testDiagnosticsOmitCredentialsCookiesAndPageText() async throws {
        let server = try FakePWRServer()
        server.loginHTML = Self.realisticLogin
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let log = DiagnosticsLog(directory: folder)
        let session = await makeSession(server, diagnostics: log)
        _ = await session.signIn(Self.login)
        let text = log.contents()
        XCTAssertTrue(text.contains("[pwr] sign-in start"))
        XCTAssertTrue(text.contains("GET /PWR/Login.aspx status"))
        XCTAssertTrue(text.contains("POST /PWR/Login.aspx status"))
        XCTAssertTrue(text.contains("[pwr] page ok"))
        XCTAssertTrue(text.contains("[pwr] outcome Signed in"))
        XCTAssertFalse(text.contains("fixture-user"))
        XCTAssertFalse(text.contains("fixture-pass"))
        XCTAssertFalse(text.contains("view-real"))
        XCTAssertFalse(text.contains("report-content"))
        XCTAssertFalse(text.contains("ASP.NET_SessionId"))
        XCTAssertFalse(text.contains("scopeCode="))
    }

    private func makeSession(_ server: FakePWRServer, diagnostics: DiagnosticsLog? = nil) async -> PWRNativeSession {
        let queue = PWRActionQueue(clock: ImmediateClock())
        await queue.setWait(.off)
        return PWRNativeSession(baseURL: server.baseURL, queue: queue, diagnostics: diagnostics)
    }

    private static let login = PWRLogin(username: "fixture-user", password: "fixture-pass")

    private static let realisticLogin = """
    <html><body>
    <form method="post" action="/PWR/Login.aspx" id="form1">
    <input type="hidden" name="__EVENTTARGET" id="__EVENTTARGET" value="" />
    <input type="hidden" name="__EVENTARGUMENT" id="__EVENTARGUMENT" value="" />
    <input type="hidden" name="__VIEWSTATE" id="__VIEWSTATE" value="view-real" />
    <input type="hidden" name="__VIEWSTATEGENERATOR" id="__VIEWSTATEGENERATOR" value="gen-real" />
    <input type="hidden" name="__EVENTVALIDATION" id="__EVENTVALIDATION" value="event-real" />
    <input name="txtUsername" type="text" id="txtUsername" />
    <input name="txtPassword" type="password" id="txtPassword" />
    <input type="button" name="btnLogin" value="Sign" id="btnLogin" />
    <span id="errorLabel"></span>
    </form>
    </body></html>
    """
}

private struct ImmediateClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {
        await Task.yield()
    }
}
