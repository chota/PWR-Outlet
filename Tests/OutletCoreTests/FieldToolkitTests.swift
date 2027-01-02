import Foundation
import XCTest
@testable import OutletCore
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

final class FieldToolkitTests: XCTestCase {
    func testDLEEOTDecodingFromRecordedFixtures() throws {
        let recorded = try recordedStatus()
        let online = ESCPOSStatus.decodeDLEEOT(n: 1, bytes: recorded["dle1-online"]!)
        XCTAssertEqual(online.summary, "Printer is online")
        XCTAssertEqual(online.rawHex, "12")

        let offline = ESCPOSStatus.decodeDLEEOT(n: 1, bytes: recorded["dle1-offline"]!)
        XCTAssertEqual(offline.summary, "Printer is offline")

        let cover = ESCPOSStatus.decodeDLEEOT(n: 2, bytes: recorded["dle2-cover"]!)
        XCTAssertTrue(cover.summary.contains("cover open"))

        let cutter = ESCPOSStatus.decodeDLEEOT(n: 3, bytes: recorded["dle3-cutter"]!)
        XCTAssertTrue(cutter.summary.contains("auto-cutter error"))

        let present = ESCPOSStatus.decodeDLEEOT(n: 4, bytes: recorded["dle4-present"]!)
        XCTAssertEqual(present.summary, "Paper present")
        let near = ESCPOSStatus.decodeDLEEOT(n: 4, bytes: recorded["dle4-near"]!)
        XCTAssertEqual(near.summary, "Paper near-end")
        let end = ESCPOSStatus.decodeDLEEOT(n: 4, bytes: recorded["dle4-end"]!)
        XCTAssertEqual(end.summary, "Paper end")
    }

    func testGSIParsingFromRecordedFixtures() throws {
        let recorded = try recordedStatus()
        XCTAssertEqual(ESCPOSStatus.parseGSI(n: 1, bytes: recorded["gsi1"]!).text, "Model ID 32")
        XCTAssertTrue(ESCPOSStatus.parseGSI(n: 2, bytes: recorded["gsi2"]!).text.contains("Type ID 3"))
        XCTAssertEqual(ESCPOSStatus.parseGSI(n: 3, bytes: recorded["gsi3"]!).text, "Firmware ID 48")
        XCTAssertEqual(ESCPOSStatus.parseGSI(n: 65, bytes: recorded["gsi65"]!).text, "Firmware: 1.00")
        XCTAssertEqual(ESCPOSStatus.parseGSI(n: 66, bytes: recorded["gsi66"]!).text, "Maker: MAKER")
        XCTAssertEqual(ESCPOSStatus.parseGSI(n: 67, bytes: recorded["gsi67"]!).text, "Model name: MODEL")
    }

    func testEPOSStatusXMLParsing() throws {
        let online = EPOSStatus.parse(try fixture("epos-status-online.xml"))
        XCTAssertEqual(online.success, true)
        XCTAssertTrue(online.online)
        XCTAssertFalse(online.coverOpen)
        XCTAssertFalse(online.paperEnd)
        XCTAssertTrue(online.errors.isEmpty)

        let cover = EPOSStatus.parse(try fixture("epos-status-cover.xml"))
        XCTAssertTrue(cover.coverOpen)
        XCTAssertFalse(cover.online)

        let paper = EPOSStatus.parse(try fixture("epos-status-paper.xml"))
        XCTAssertTrue(paper.paperEnd)
        XCTAssertTrue(paper.errors.contains("paper end") || paper.errors.contains("EPTR_REC_EMPTY") || paper.paperEnd)
    }

    func testNVCommandGuardRefusesMemoryWrites() {
        XCTAssertFalse(NVCommandGuard.inspect(Data([0x1D, 0x28, 0x45, 0x02, 0x00, 0x01])).allowed)
        XCTAssertFalse(NVCommandGuard.inspect(Data([0x1C, 0x67, 0x31, 0x00])).allowed)
        XCTAssertFalse(NVCommandGuard.inspect(Data([0x1D, 0x28, 0x43, 0x02, 0x00, 0x01, 0x00])).allowed)
        XCTAssertFalse(NVCommandGuard.inspect(Data([0x1B, 0x3D, 0x01])).allowed)
        XCTAssertTrue(NVCommandGuard.inspect(Data([0x1B, 0x40])).allowed == false)
        XCTAssertTrue(NVCommandGuard.inspect(Data([0x10, 0x04, 0x01])).allowed)
        XCTAssertTrue(NVCommandGuard.inspect(Data([0x1D, 0x49, 0x01])).allowed)
        XCTAssertEqual(NVCommandGuard.parseHex("1B 40"), Data([0x1B, 0x40]))
    }

    func testPortCheckAgainstLocalFakeServers() throws {
        let started = Date()
        defer {
            XCTAssertLessThan(Date().timeIntervalSince(started), 5, "port check exceeded 5 s")
        }

        let server = FakeTCPPrinter()
        let port = try server.start()
        defer { server.stop() }

        let open = PortCheck.probe(host: "127.0.0.1", port: Int(port), timeout: 1)
        XCTAssertEqual(open.state, .open)

        let closed = PortCheck.probe(host: "127.0.0.1", port: 1, timeout: 0.4)
        XCTAssertEqual(closed.state, .closed)

        let timeout = PortCheck.probe(host: "192.0.2.1", port: 9100, timeout: 0.3)
        XCTAssertTrue(timeout.state == .timeout || timeout.state == .closed)

        // The hung listener never accepts. Fill the listen queue with a deadline,
        // then the probe must time out. This does not depend on the TEST-NET result.
        let hung = try HungListener()
        defer { hung.stop() }
        hung.fill(deadline: 1)
        let hungResult = PortCheck.probe(host: "127.0.0.1", port: Int(hung.port), timeout: 0.3)
        XCTAssertEqual(hungResult.state, .timeout)
        XCTAssertLessThan(Date().timeIntervalSince(started), 5, "port check exceeded 5 s")
    }

    func testRulerPatternExactlyAtWidth() throws {
        for width in [256, 512, 513, 576] {
            let ruler = try PrinterLabPatterns.ruler(widthDots: width)
            XCTAssertEqual(ruler.width, width)
            XCTAssertEqual(ruler.pixels.count, width * ruler.height)
            XCTAssertEqual(ruler.packedRows.count, ruler.bytesPerRow * ruler.height)
        }
    }

    func testLogRedaction() {
        let raw = """
        password=secret-value
        cookie ASPSESSION=abc123xyz
        point 40.123456, -88.987654
        call 555-010-0199
        ship 100 Example Street
        """
        let redacted = DiagnosticsRedaction.redact(raw)
        XCTAssertFalse(redacted.contains("secret-value"))
        XCTAssertFalse(redacted.contains("abc123xyz"))
        XCTAssertFalse(redacted.contains("40.123456"))
        XCTAssertTrue(redacted.contains("40.123") || redacted.contains("40.123"))
        XCTAssertFalse(redacted.contains("555-010-0199"))
        XCTAssertFalse(redacted.contains("100 Example Street"))
        XCTAssertTrue(redacted.contains("[phone]") || !redacted.contains("555-010-0199"))
        XCTAssertTrue(redacted.contains("[address]") || !redacted.contains("Example Street"))
        let cookie = DiagnosticsRedaction.cookieSummary(name: "SESSION", expires: Date(timeIntervalSince1970: 0))
        XCTAssertTrue(cookie.contains("SESSION"))
        XCTAssertFalse(cookie.contains("abc123"))
    }

    func testReportZipContents() {
        let report = ProblemReport(title: "Lab jam", note: "Cover stayed open", commit: "abc123")
        let zip = ReportBundle.zip(
            report: report,
            logText: "password=nope\nprint ok",
            screenshot: Data([0x89, 0x50, 0x4E, 0x47]),
            extras: [("extra.txt", Data("note".utf8))]
        )
        let entries = ZipStore.list(zip)
        let names = Set(entries.map(\.path))
        XCTAssertTrue(names.contains("report.md"))
        XCTAssertTrue(names.contains("log.txt"))
        XCTAssertTrue(names.contains("screenshots/current.png"))
        XCTAssertTrue(names.contains("screenshots/extra.txt"))
        let log = String(decoding: entries.first(where: { $0.path == "log.txt" })!.data, as: UTF8.self)
        XCTAssertFalse(log.contains("nope"))
        let markdown = String(decoding: entries.first(where: { $0.path == "report.md" })!.data, as: UTF8.self)
        XCTAssertTrue(markdown.contains("Lab jam"))
        XCTAssertTrue(markdown.contains("abc123"))
    }

    func testReportBundleRedactsCredentialsCookiesAndPageText() throws {
        let report = ProblemReport(
            title: "Share check",
            note: "password=secret-pass cookie=SESSION=cookie-secret-value <html>Sales grid page text</html>",
            commit: "abc123"
        )
        let zip = ReportBundle.zip(
            report: report,
            logText: "password=secret-pass\ncookie=SESSION=cookie-secret-value\n<html>Sales grid page text</html>",
            screenshot: nil,
            extras: []
        )
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("report-share-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try XCTUnwrap(ReportShare.writeBundle(reportID: report.id, zip: zip, folder: folder))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let entries = ZipStore.list(try Data(contentsOf: url))
        let markdown = String(decoding: entries.first(where: { $0.path == "report.md" })!.data, as: UTF8.self)
        let log = String(decoding: entries.first(where: { $0.path == "log.txt" })!.data, as: UTF8.self)
        for text in [markdown, log] {
            XCTAssertFalse(text.contains("secret-pass"))
            XCTAssertFalse(text.contains("cookie-secret-value"))
            XCTAssertFalse(text.contains("Sales grid page text"))
            XCTAssertFalse(text.contains("<html>"))
        }
    }

    func testBuildStampSourceHasNoHardcodedCommit() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("App/PWROutlet/BuildStamp.swift"), encoding: .utf8)
        XCTAssertFalse(source.contains("c6febb47"))
        XCTAssertNil(source.range(of: #"[0-9a-f]{7,40}"#, options: .regularExpression))
        XCTAssertTrue(source.contains("OutletCommit"))
        XCTAssertTrue(source.contains("unknown"))
    }

    func testShakeHookDoesNotChangeTheWindowClass() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("App/PWROutlet/FieldTestRootView.swift"), encoding: .utf8)
        XCTAssertFalse(source.contains("object_setClass"))
        XCTAssertFalse(source.contains("becomeFirstResponder"))
        XCTAssertFalse(source.contains("method_exchangeImplementations"))
        XCTAssertFalse(source.contains("class_addMethod"))
        XCTAssertFalse(source.contains("outletMotionEnded"))
        XCTAssertTrue(source.contains("deviceDidShake"))
        let app = try String(contentsOf: root.appendingPathComponent("App/PWROutlet/PWROutletApp.swift"), encoding: .utf8)
        XCTAssertTrue(app.contains("ShakeDetectingWindow"))
        XCTAssertTrue(app.contains("super.motionEnded"))
        XCTAssertFalse(app.contains("method_exchangeImplementations"))
        XCTAssertFalse(app.contains("class_addMethod"))
        XCTAssertFalse(app.contains("object_setClass"))
        XCTAssertFalse(app.contains("outletMotionEnded"))
    }

    func testReportBundleIncludesBuildStampValue() throws {
        let stamp = "156d565"
        let report = ProblemReport(title: "Stamp check", note: "Build stamp", commit: stamp)
        let zip = ReportBundle.zip(report: report, logText: "ready", screenshot: nil, extras: [])
        let markdown = String(decoding: ZipStore.list(zip).first(where: { $0.path == "report.md" })!.data, as: UTF8.self)
        XCTAssertTrue(markdown.contains("- Commit: \(stamp)"))
        XCTAssertFalse(markdown.contains("c6febb47"))
    }

    func testSavedReportsSortNewestFirst() {
        let older = ProblemReport(title: "Older", note: "", createdAt: Date(timeIntervalSince1970: 10))
        let newer = ProblemReport(title: "Newer", note: "", createdAt: Date(timeIntervalSince1970: 20))
        XCTAssertEqual(ReportShare.newestFirst([older, newer]).map(\.title), ["Newer", "Older"])
    }

    func testSelectorOverrideTestAndReset() throws {
        let html = try String(contentsOf: FixtureSupport.fixtureURL("pwr-sales-9001.html"), encoding: .utf8)
        var store = SelectorOverrideStore()
        let scope = AppendixNCatalog.readerControls.first(where: { $0.id == "scope" })!
        XCTAssertGreaterThan(store.matchCount(control: scope, html: html), 0)
        store.set("scope", selector: "#missing-scope")
        XCTAssertEqual(store.matchCount(control: scope, html: html), 0)
        store.reset("scope")
        XCTAssertGreaterThan(store.matchCount(control: scope, html: html), 0)
        XCTAssertNil(store.overrides["scope"])
    }

    func testWaitSettingAtEachValue() async throws {
        for setting in PWRWaitSetting.allCases {
            let clock = WaitClock()
            let queue = PWRActionQueue(clock: clock, wait: setting)
            _ = try await queue.perform { 1 }
            _ = try await queue.perform { 2 }
            let gapSleeps = clock.slept.filter { $0 >= 100 }
            let slept = gapSleeps.reduce(0, +)
            if setting == .off {
                XCTAssertEqual(slept, 0)
            } else {
                XCTAssertGreaterThanOrEqual(slept, setting.milliseconds)
            }
            let current = await queue.currentWait
            XCTAssertEqual(current, setting)
        }
        XCTAssertEqual(PWRWaitSetting.default, .oneSecond)
        XCTAssertEqual(PWRWaitSetting.default.milliseconds, 1000)
    }

    func testSubnetCompare() {
        XCTAssertEqual(SubnetCompare.sameNetwork(phoneIP: "192.168.10.20", mask: "255.255.255.0", printerIP: "192.168.10.40"), true)
        XCTAssertEqual(SubnetCompare.sameNetwork(phoneIP: "192.168.10.20", mask: "255.255.255.0", printerIP: "192.168.11.40"), false)
        XCTAssertNil(SubnetCompare.sameNetwork(phoneIP: "bad", mask: "255.255.255.0", printerIP: "192.168.10.40"))
    }

    func testBonjourTypedTypeMustBeDeclared() {
        XCTAssertEqual(BonjourCatalog.browseType(fromTyped: "_ipp._tcp"), "_ipp._tcp")
        XCTAssertNil(BonjourCatalog.browseType(fromTyped: "_not-declared._tcp"))
        XCTAssertTrue(BonjourCatalog.declaredTypes.allSatisfy(BonjourCatalog.isValidType))
    }

    func testReaderSeesSyntheticPage() throws {
        let html = try String(contentsOf: FixtureSupport.fixtureURL("pwr-sales-9001.html"), encoding: .utf8)
        let report = ReaderSees.inspect(html: html, overrides: SelectorOverrideStore())
        XCTAssertEqual(report.storeNumber, "9001")
        XCTAssertTrue(report.controls.contains(where: { $0.id == "scope" && $0.found }))
        XCTAssertTrue(report.controls.contains(where: { $0.id == "grid" && $0.found }))
    }

    func testNativeParserUsesSelectorOverride() {
        let html = """
        <table>
        <tr>
          <td class="sales-head">Store</td>
          <td class="sales-head">Today's Royalty Sales</td>
          <td class="sales-head">Today's Ord Ct</td>
        </tr>
        <tr class="sales-row">
          <td class="sales-cell">9001</td>
          <td class="sales-cell">$1.00</td>
          <td class="sales-cell">2</td>
        </tr>
        </table>
        """
        XCTAssertNil(PWRSalesGrid.values(from: html, expectedStore: "9001", allowedStores: ["9001"]))
        var overrides = SelectorOverrideStore()
        overrides.set("headers", selector: ".sales-head")
        overrides.set("rows", selector: "tr.sales-row")
        overrides.set("grid", selector: ".sales-cell")
        let values = PWRSalesGrid.values(from: html, expectedStore: "9001", allowedStores: ["9001"], overrides: overrides)
        XCTAssertEqual(values?.store, "9001")
        XCTAssertEqual(values?.royalty, "$1.00")
        XCTAssertEqual(values?.orders, "2")
    }

    func testNativeSessionKitInspectUsesFetchedPage() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = PWRNativeSession(
            baseURL: server.baseURL,
            queue: PWRActionQueue(clock: KitClock(), wait: .off)
        )
        let status = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(status, .ok)
        let fetch = await session.fetchPageForKit(expectedStore: "2801")
        XCTAssertEqual(fetch, .ok)
        let report = await session.inspectFetchedPage()
        XCTAssertTrue(report.controls.contains(where: { $0.id == "grid" && $0.found }))
        let cookies = await session.cookieSummaries()
        XCTAssertFalse(cookies.contains(where: { $0.contains("fixture-pass") }))
        let outline = await session.redactedOutline()
        XCTAssertFalse(outline.contains("$1,204.50"))
    }

    func testKitFetchAfterSignOutSendsNothingAndDoesNotSignIn() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = PWRNativeSession(
            baseURL: server.baseURL,
            queue: PWRActionQueue(clock: KitClock(), wait: .off)
        )
        let signedIn = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signedIn, .ok)
        await session.signOut()
        let before = server.requests.count
        let fetch = await session.fetchPageForKit(expectedStore: "2801")
        XCTAssertEqual(fetch, .loggedOut)
        let after = Array(server.requests.dropFirst(before))
        XCTAssertFalse(after.contains(where: { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }))
        XCTAssertFalse(after.contains(where: { $0.url.contains("sr_2801") }))
        let silent = await session.signIn(
            PWRLogin(username: "fixture-user", password: "fixture-pass"),
            explicit: false
        )
        XCTAssertEqual(silent, .loggedOut)
    }

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: FixtureSupport.fixtureURL(name))
    }

    private func recordedStatus() throws -> [String: Data] {
        let text = try String(contentsOf: FixtureSupport.fixtureURL("escpos-status.txt"), encoding: .utf8)
        var map: [String: Data] = [:]
        for line in text.split(separator: "\n") {
            if line.hasPrefix("#") || line.isEmpty { continue }
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let data = NVCommandGuard.parseHex(String(parts[1])) else { continue }
            map[String(parts[0])] = data
        }
        return map
    }
}

private struct KitClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {}
}

private final class WaitClock: PWRClock, @unchecked Sendable {
    private var current = Date(timeIntervalSince1970: 0)
    var slept: [Int] = []

    func now() -> Date { current }

    func sleep(milliseconds: Int) async {
        if milliseconds >= 100 {
            slept.append(milliseconds)
            current = current.addingTimeInterval(Double(milliseconds) / 1000.0)
        }
    }
}

private final class HungListener {
    private var serverFD: Int32 = -1
    private(set) var port: UInt16 = 0
    private var held: [Int32] = []
    private var stopped = false

    init() throws {
        serverFD = socket(AF_INET, sockStream(), 0)
        var yes: Int32 = 1
        setsockopt(serverFD, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        _ = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        _ = listen(serverFD, 1)
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(serverFD, $0, &len)
            }
        }
        port = UInt16(bigEndian: bound.sin_port)
    }

    /// Non-blocking connects with a hard deadline. The listener never calls accept.
    func fill(deadline: TimeInterval) {
        let end = Date().addingTimeInterval(deadline)
        for _ in 0..<32 {
            if stopped || Date() >= end { break }
            let fd = socket(AF_INET, sockStream(), 0)
            guard fd >= 0 else { break }
            let flags = fcntl(fd, F_GETFL, 0)
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
            var addr = sockaddr_in()
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = in_port_t(port.bigEndian)
            addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
            let connected = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            held.append(fd)
            if connected == 0 { continue }
            if errno != EINPROGRESS && errno != EALREADY && errno != EWOULDBLOCK { break }
            let remainingMs = Int32(max(1, end.timeIntervalSinceNow * 1000))
            var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let ready = poll(&pfd, 1, min(remainingMs, 50))
            if ready == 0 { break }
        }
    }

    func stop() {
        stopped = true
        held.forEach { close($0) }
        held.removeAll()
        if serverFD >= 0 {
            close(serverFD)
            serverFD = -1
        }
    }
}

private func sockStream() -> Int32 {
    #if canImport(Glibc)
    return Int32(SOCK_STREAM.rawValue)
    #else
    return SOCK_STREAM
    #endif
}
