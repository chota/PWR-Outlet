import Foundation
import XCTest
@testable import OutletCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class NativePWRSessionTests: XCTestCase {
    func testHiddenFieldFormSignInCarriesEveryHiddenField() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await makeSession(server)
        let status = await session.signIn(Self.login)
        XCTAssertEqual(status, .ok)
        let post = try XCTUnwrap(server.requests.first(where: { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }))
        XCTAssertTrue(post.body.contains("__VIEWSTATE=view-fixture"))
        XCTAssertTrue(post.body.contains("__EVENTVALIDATION=event-fixture"))
        XCTAssertTrue(post.body.contains("__VIEWSTATEGENERATOR=gen-fixture"))
        XCTAssertTrue(post.body.contains("txtUsername=fixture-user"))
        XCTAssertTrue(post.body.contains("txtPassword=fixture-pass"))
        XCTAssertTrue(post.body.contains("btnLogin="))
    }

    func testPageClassesMapToStatus() {
        XCTAssertEqual(PWRPageClassifier.status(for: PWRPageClassifier.classify(FakePWRPages.signIn)), .signInFailed)
        XCTAssertEqual(PWRPageClassifier.status(for: PWRPageClassifier.classify(FakePWRPages.expired)), .passwordExpired)
        XCTAssertEqual(PWRPageClassifier.status(for: PWRPageClassifier.classify(FakePWRPages.changePassword)), .passwordChange)
        XCTAssertEqual(PWRPageClassifier.status(for: PWRPageClassifier.classify(FakePWRPages.loggedOut)), .loggedOut)
        XCTAssertEqual(PWRPageClassifier.status(for: PWRPageClassifier.classify(FakePWRPages.conflict)), .sessionConflict)
        XCTAssertEqual(PWRPageClassifier.status(for: PWRPageClassifier.classify(FakePWRPages.error)), .pageError)
        XCTAssertEqual(PWRPageClassifier.status(for: PWRPageClassifier.classify(FakePWRPages.shell)), .ok)
    }

    func testLatchStopsAfterFailedSignInWithNoSecondAttempt() async throws {
        let server = try FakePWRServer()
        server.signInSucceeds = false
        defer { server.stop() }
        let session = await makeSession(server)
        let first = await session.signIn(Self.login)
        XCTAssertEqual(first, .signInFailed)
        let postsAfterFirst = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        let second = await session.signIn(Self.login)
        XCTAssertEqual(second, .latched)
        let postsAfterSecond = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(postsAfterFirst, 1)
        XCTAssertEqual(postsAfterSecond, 1)
    }

    func testSessionConflictStops() async throws {
        let server = try FakePWRServer()
        server.conflictOnRead = true
        defer { server.stop() }
        let session = await makeSession(server)
        let signed = await session.signIn(Self.login)
        XCTAssertEqual(signed, .ok)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .sessionConflict)
        XCTAssertEqual(read.0.plainMessage, "PWR reports another session on this login")
    }

    func testIdleReloginHappensExactlyOnce() async throws {
        let server = try FakePWRServer()
        server.loggedOutOnce = true
        defer { server.stop() }
        let session = await makeSession(server)
        let signed = await session.signIn(Self.login)
        XCTAssertEqual(signed, .ok)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        XCTAssertEqual(read.1?.store, "2801")
        let posts = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(posts, 2)
        let relogins = await session.idleReloginCount
        XCTAssertEqual(relogins, 0, "a successful read resets the idle re-login counter")
    }

    func testScopedReadsCarryStoreScopeAndPickStoreRowNotFirst() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await makeSession(server)
        let signed = await session.signIn(Self.login)
        XCTAssertEqual(signed, .ok)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        XCTAssertEqual(read.1?.store, "2801")
        XCTAssertEqual(read.1?.royalty, "$1,204.50")
        XCTAssertEqual(read.1?.orders, "52")
        XCTAssertEqual(read.1?.futureCount, "4")
        XCTAssertEqual(read.1?.otdLast30, "6.2")
        XCTAssertEqual(read.1?.loadLast30, "3.1")
        XCTAssertEqual(read.1?.eadt, "21.4")
        XCTAssertEqual(read.1?.extremeDeliveries, "2")
        XCTAssertEqual(read.1?.avgLoad, "4.3")
        XCTAssertEqual(read.1?.asOfEastern, "3:49PM")
        let scoped = server.requests.filter {
            ($0.url.contains("sr_") || $0.url.contains("scopeCode=") || $0.body.contains("sr_2801"))
                && !$0.url.contains("sr_selectmany")
        }
        XCTAssertFalse(scoped.isEmpty)
        XCTAssertTrue(scoped.allSatisfy { $0.url.contains("sr_2801") || $0.body.contains("sr_2801") })
        XCTAssertFalse(server.requests.contains(where: { $0.url.contains("sr_2727") || $0.body.contains("sr_2727") }))
    }

    func testStoreMismatchRetriesOnceThenReports() async throws {
        let server = try FakePWRServer()
        server.gridStoreOnly = "2727"
        defer { server.stop() }
        let session = await makeSession(server)
        let signed = await session.signIn(Self.login)
        XCTAssertEqual(signed, .ok)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .unreadable("PWR shows store 2727, expected 2801"))
        let gridPosts = server.requests.filter {
            $0.method == "POST" && $0.path == "/PWR/MobileJS/MobileKeys.aspx"
        }.count
        XCTAssertEqual(gridPosts, 2, "a store mismatch should be retried once")
    }

    func testStoreInAccessListProceeds() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await makeSession(server)
        let signed = await session.signIn(Self.login)
        XCTAssertEqual(signed, .ok)
        let stores = await session.accessibleStores
        XCTAssertEqual(stores, ["2727", "2801"])
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        let scoped = await session.scopedRequestCount()
        XCTAssertGreaterThan(scoped, 0)
    }

    func testMissingStoreSendsNoScopedRequest() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await makeSession(server)
        let signed = await session.signIn(Self.login)
        XCTAssertEqual(signed, .ok)
        let before = server.requests.count
        let read = await session.readSales(expectedStore: "9999")
        XCTAssertEqual(read.0, .storeNotVisible("9999"))
        XCTAssertEqual(read.0.plainMessage, "This PWR login can't see store 9999")
        XCTAssertEqual(server.requests.count, before)
        let scoped = await session.scopedRequestCount()
        XCTAssertEqual(scoped, 0)
    }

    func testEmptyOrUnreadableStoreListStops() async throws {
        let empty = try FakePWRServer()
        empty.storeListJSON = #"{"d":"{\"Data\":[]}"}"#
        defer { empty.stop() }
        let emptySession = await makeSession(empty)
        let emptyStatus = await emptySession.signIn(Self.login)
        XCTAssertEqual(emptyStatus, .storeListUnavailable)
        XCTAssertEqual(emptyStatus.plainMessage, "The PWR store list could not be read.")

        let bad = try FakePWRServer()
        bad.storeListJSON = "not-json"
        defer { bad.stop() }
        let badSession = await makeSession(bad)
        let badStatus = await badSession.signIn(Self.login)
        XCTAssertEqual(badStatus, .storeListUnavailable)
    }

    func testNonApprovedMethodsAreRefused() {
        let export = URL(string: "https://example.invalid/PWR/MobileJS/FormsJSExportWebService.asmx/ExportGridView")!
        XCTAssertFalse(PWRFirewall.allows(method: "POST", url: export))
        let write = URL(string: "https://example.invalid/PWR/MobileJS/FormsJSWebService.asmx/SubmitForm")!
        XCTAssertFalse(PWRFirewall.allows(method: "POST", url: write))
        let login = URL(string: "https://example.invalid/PWR/Login.aspx")!
        XCTAssertTrue(PWRFirewall.allows(method: "POST", url: login))
        let keys = URL(string: "https://example.invalid/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1")!
        XCTAssertTrue(PWRFirewall.allows(method: "POST", url: keys))
        XCTAssertFalse(PWRFirewall.allows(method: "PUT", url: login))
    }

    func testLogsContainNoCredentialBytes() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await makeSession(server)
        _ = await session.signIn(Self.login)
        let logs = await session.logLines.joined(separator: "\n")
        XCTAssertFalse(logs.contains("fixture-user"))
        XCTAssertFalse(logs.contains("fixture-pass"))
        XCTAssertEqual(PWRRedaction.redact("user fixture-user pass fixture-pass", secrets: ["fixture-user", "fixture-pass"]), "user *** pass ***")
        XCTAssertEqual(MemoryCredentialStore().accessibility, "kSecAttrAccessibleWhenUnlockedThisDeviceOnly")
    }

    func testStoreAccessParserReadsSelectorUniqueIDs() {
        let data = Data(#"{"d":"{\"Data\":[{\"UNIQUEID\":\"sr_2801\"},{\"UNIQUEID\":\"sr_2727\"}]}"}"#.utf8)
        XCTAssertEqual(PWRStoreAccess.parse(data), ["2727", "2801"])
        XCTAssertNil(PWRStoreAccess.parse(Data("nope".utf8)))
        XCTAssertEqual(PWRStoreAccess.parse(Data(#"{"d":"{\"Data\":[]}"}"#.utf8)), [])
    }

    func testIdleReloginCounterResetsAfterSuccessfulRead() async throws {
        let server = try FakePWRServer()
        server.loggedOutOnce = true
        defer { server.stop() }
        let session = await makeSession(server)
        let signedIn = await session.signIn(Self.login)
        XCTAssertEqual(signedIn, .ok)
        let first = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(first.0, .ok)
        let afterFirst = await session.idleReloginCount
        XCTAssertEqual(afterFirst, 0)
        server.loggedOutOnce = true
        server.resetLoggedOutFlag()
        let second = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(second.0, .ok)
        let posts = server.requests.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }.count
        XCTAssertEqual(posts, 3)
    }

    func testPickedStoreIsUsedInScope() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await makeSession(server)
        let signedIn = await session.signIn(Self.login)
        XCTAssertEqual(signedIn, .ok)
        let pick = MemoryPickedStore()
        pick.save("2801")
        let read = await session.readSales(expectedStore: pick.load()!)
        XCTAssertEqual(read.0, .ok)
        XCTAssertTrue(server.requests.contains(where: { $0.url.contains("sr_2801") || $0.body.contains("sr_2801") }))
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
    func sleep(milliseconds: Int) async {}
}

enum FakePWRPages {
    static let signIn = """
    <html><body>
    <form>
    <input type="hidden" name="__VIEWSTATE" value="view-fixture" />
    <input type="hidden" name="__EVENTVALIDATION" value="event-fixture" />
    <input type="hidden" name="__VIEWSTATEGENERATOR" value="gen-fixture" />
    <input type="text" name="txtUsername" id="txtUsername" />
    <input type="password" name="txtPassword" id="txtPassword" />
    <input type="button" name="btnLogin" id="btnLogin" value="Login" />
    <span id="errorLabel"></span>
    </form>
    </body></html>
    """

    static let expired = "<html><body>Your password has expired.</body></html>"
    static let changePassword = """
    <html><body>Please change your password.
    <input type="password" name="old" />
    <input type="password" name="new" />
    </body></html>
    """
    static let loggedOut = "<html><body>PWR Logged Out</body></html>"
    static let conflict = "<html><body>You are already logged in from another session.</body></html>"
    static let error = "<html><body>Server error. An error has occurred.</body></html>"
    static let shell = """
    <html><body>
    <input type="hidden" name="__VIEWSTATE" value="shell-view" />
    <span id="PwrCSRFToken">csrf-fixture-token</span>
    <div id="report-content"></div>
    </body></html>
    """

    static let shellHiddenToken = """
    <html><body>
    <input type="hidden" name="__VIEWSTATE" value="shell-view" />
    <input type="hidden" name="__RequestVerificationToken" value="csrf-fixture-token" />
    <div id="report-content"></div>
    </body></html>
    """

    static let shellWithoutToken = """
    <html><body>
    <input type="hidden" name="__VIEWSTATE" value="shell-view" />
    <div id="report-content"></div>
    </body></html>
    """

    static func salesGrid(onlyStore: String) -> String {
        """
        <table>
        <tr>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">Today's Royalty Sales</td>
          <td class="dxgvHeader">Today's Ord Cnt</td>
          <td class="dxgvHeader">Today's Future Timed Order Ct</td>
          <td class="dxgvHeader">OTD Last 30</td>
          <td class="dxgvHeader">Load Last 30</td>
          <td class="dxgvHeader">eADT</td>
          <td class="dxgvHeader"># Extreme Deliveries</td>
          <td class="dxgvHeader">Avg Load</td>
          <td class="dxgvHeader">As Of (Eastern Time)</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">\(onlyStore)</td><td class="dxgv">$9.00</td><td class="dxgv">1</td><td class="dxgv">0</td>
          <td class="dxgv">1.0</td><td class="dxgv">1.0</td><td class="dxgv">10.0</td><td class="dxgv">0</td>
          <td class="dxgv">1.0</td><td class="dxgv">3:00PM</td>
        </tr>
        </table>
        """
    }

    static let salesGrid = """
    <input type="hidden" name="__VIEWSTATE" value="shell-view" />
    <span id="PwrCSRFToken">csrf-fixture-token</span>
    <table id="ASPxGridViewMainReport">
    <tr>
      <td class="dxgvHeader">Store</td>
      <td class="dxgvHeader">Today's Royalty Sales</td>
      <td class="dxgvHeader">Today's Ord Cnt</td>
      <td class="dxgvHeader">Today's Future Timed Order Ct</td>
      <td class="dxgvHeader">OTD Last 30</td>
      <td class="dxgvHeader">Load Last 30</td>
      <td class="dxgvHeader">eADT</td>
      <td class="dxgvHeader"># Extreme Deliveries</td>
      <td class="dxgvHeader">Avg Load</td>
      <td class="dxgvHeader">As Of (Eastern Time)</td>
    </tr>
    <tr class="dxgvDataRow">
      <td class="dxgv">2727</td><td class="dxgv">$9.00</td><td class="dxgv">1</td><td class="dxgv">0</td>
      <td class="dxgv">1.0</td><td class="dxgv">1.0</td><td class="dxgv">10.0</td><td class="dxgv">0</td>
      <td class="dxgv">1.0</td><td class="dxgv">3:00PM</td>
    </tr>
    <tr class="dxgvDataRow">
      <td class="dxgv">2801</td><td class="dxgv">$1,204.50</td><td class="dxgv">52</td><td class="dxgv">4</td>
      <td class="dxgv">6.2</td><td class="dxgv">3.1</td><td class="dxgv">21.4</td><td class="dxgv">2</td>
      <td class="dxgv">4.3</td><td class="dxgv">3:49PM</td>
    </tr>
    </table>
    """
}
