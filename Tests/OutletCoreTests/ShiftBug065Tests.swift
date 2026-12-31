import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug065Tests: XCTestCase {
    func testSHIFTSBUG065SharedQueueSerializesEveryAction() async throws {
        XCTAssertFalse(PWRReaderScript.openRealTime.contains("Sales"))
        XCTAssertFalse(PWRReaderScript.openSalesTab.contains("Real Time"))
        XCTAssertEqual(PWRActionQueue.minimumGapMilliseconds, 1050)

        let clock = RecordingClock()
        let queue = PWRActionQueue(clock: clock)
        let page = CountingPage()
        async let first = PWRSalesReader(queue: queue, page: page).read(expectedStore: "9001")
        async let second = PWRSalesReader(queue: queue, page: page).read(expectedStore: "9001")
        let outcomes = await (first, second)
        guard case .values = outcomes.0, case .values = outcomes.1 else {
            return XCTFail("both shared-queue reads should finish")
        }
        XCTAssertFalse(page.overlapped)
        XCTAssertGreaterThanOrEqual(page.scripts.count, 14)
        XCTAssertTrue(page.scripts.contains(where: { $0.contains("Real Time") && !$0.contains("'Sales'") }))
        XCTAssertTrue(page.scripts.contains(where: { $0.contains("'Sales'") && !$0.contains("Real Time") }))
        XCTAssertGreaterThanOrEqual(clock.slept.reduce(0, +), 1050 * 13)
    }
}

private final class CountingPage: PWRPageEvaluating, @unchecked Sendable {
    private let lock = NSLock()
    private var inFlight = 0
    private(set) var overlapped = false
    private(set) var scripts: [String] = []

    func evaluate(_ script: String) async throws -> String {
        lock.lock()
        inFlight += 1
        if inFlight > 1 { overlapped = true }
        scripts.append(script)
        lock.unlock()
        defer {
            lock.lock()
            inFlight -= 1
            lock.unlock()
        }
        if script.contains("JSON.stringify") {
            return """
            {"store":"9001","royalty":"$1,204.50","orders":"52","futureCount":"4","otdLast30":"6.2","loadLast30":"3.1","eadt":"21.4","extremeDeliveries":"2","avgLoad":"4.3","asOfEastern":"3:49PM"}
            """
        }
        return "ok"
    }
}

private final class RecordingClock: PWRClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 0)
    var slept: [Int] = []

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func sleep(milliseconds: Int) async {
        lock.lock()
        slept.append(milliseconds)
        current = current.addingTimeInterval(Double(milliseconds) / 1000.0)
        lock.unlock()
    }
}
