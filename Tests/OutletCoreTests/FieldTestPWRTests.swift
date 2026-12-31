import Foundation
import XCTest
@testable import OutletCore

final class FieldTestPWRTests: XCTestCase {
    func testSyntheticSalesHTMLYieldsP1Values() throws {
        let html = try String(contentsOf: FixtureSupport.fixtureURL("pwr-sales-9001.html"), encoding: .utf8)
        let outcome = PWRSalesParser.parseHTML(html)
        guard case .values(let values) = outcome else {
            return XCTFail("expected sales values")
        }
        XCTAssertEqual(values.store, "9001")
        XCTAssertEqual(values.royalty, "$1,204.50")
        XCTAssertEqual(values.orders, "52")
        XCTAssertEqual(values.futureCount, "4")
        XCTAssertEqual(values.otdLast30, "6.2")
        XCTAssertEqual(values.eadt, "21.4")
        XCTAssertEqual(values.avgLoad, "4.3")
        XCTAssertEqual(values.asOfEastern, "3:49PM")
    }

    func testLoginHTMLIsSignedOut() throws {
        let html = try String(contentsOf: FixtureSupport.fixtureURL("pwr-login.html"), encoding: .utf8)
        XCTAssertEqual(PWRSalesParser.parseHTML(html), .signedOut)
    }

    func testMismatchRetriesOnceThenReports() async {
        let page = ScriptedPage(stores: ["9002", "9002"])
        let reader = PWRSalesReader(queue: PWRActionQueue(clock: ImmediateClock()), page: page)
        let outcome = await reader.read(expectedStore: "9001")
        XCTAssertEqual(outcome, .mismatch(shown: "9002", expected: "9001"))
        XCTAssertEqual(PWRStoreMatch.mismatchMessage(shown: "9002", expected: "9001"), "PWR shows store 9002, expected 9001")
        XCTAssertEqual(page.selectCount, 2)
    }

    func testMismatchRetrySucceedsOnSecondRead() async {
        let page = ScriptedPage(stores: ["9002", "9001"])
        let reader = PWRSalesReader(queue: PWRActionQueue(clock: ImmediateClock()), page: page)
        let outcome = await reader.read(expectedStore: "9001")
        guard case .values(let values) = outcome else {
            return XCTFail("expected retry to succeed")
        }
        XCTAssertEqual(values.store, "9001")
    }

    func testActionsStayAtLeastDefaultWaitApart() async throws {
        let clock = RecordingClock()
        let queue = PWRActionQueue(clock: clock)
        _ = try await queue.perform { 1 }
        _ = try await queue.perform { 2 }
        XCTAssertGreaterThanOrEqual(clock.slept.reduce(0, +), PWRWaitSetting.default.milliseconds)
    }
}

private final class ScriptedPage: PWRPageEvaluating, @unchecked Sendable {
    private var stores: [String]
    private(set) var selectCount = 0

    init(stores: [String]) {
        self.stores = stores
    }

    func evaluate(_ script: String) async throws -> String {
        if script.contains("txtUsername") && script.contains("signedOut") && !script.contains("Today's Royalty Sales") {
            return "ok"
        }
        if script.contains("wanted") {
            selectCount += 1
            return "ok"
        }
        if script.contains("JSON.stringify") {
            let store = stores.isEmpty ? "9001" : stores.removeFirst()
            return """
            {"store":"\(store)","royalty":"$1,204.50","orders":"52","futureCount":"4","otdLast30":"6.2","loadLast30":"3.1","eadt":"21.4","extremeDeliveries":"2","avgLoad":"4.3","asOfEastern":"3:49PM"}
            """
        }
        return "ok"
    }
}

private struct ImmediateClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {}
}

private final class RecordingClock: PWRClock, @unchecked Sendable {
    private var current = Date(timeIntervalSince1970: 0)
    var slept: [Int] = []

    func now() -> Date { current }

    func sleep(milliseconds: Int) async {
        slept.append(milliseconds)
        current = current.addingTimeInterval(Double(milliseconds) / 1000.0)
    }
}

// FieldTestPWRTests keeps its own ImmediateClock for mismatch cases.
