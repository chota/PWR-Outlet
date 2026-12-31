import Foundation
import XCTest
@testable import OutletCore

final class SignOutQueueTests: XCTestCase {
    func testPendingReadsCancelledOnSignOut() async throws {
        let queue = PWRActionQueue(clock: SystemPWRClock())
        let started = expectation(description: "running")
        let release = AsyncFlag()

        async let running: String = queue.perform {
            started.fulfill()
            await release.wait()
            return "running"
        }
        await fulfillment(of: [started], timeout: 2)

        async let pending: String = queue.perform { "pending" }
        try await Task.sleep(nanoseconds: 50_000_000)
        async let signingOut: Void = queue.signOut()
        await release.open()

        let runningResult = try await running
        XCTAssertEqual(runningResult, "running")
        await signingOut
        do {
            _ = try await pending
            XCTFail("pending read should be cancelled")
        } catch let error as PWRQueueError {
            XCTAssertEqual(error, .cancelled)
        }
    }

    func testSignOutDoesNotOverlapRunningAction() async throws {
        let queue = PWRActionQueue(clock: SystemPWRClock())
        let page = OverlapPage()
        let started = expectation(description: "running")
        let release = AsyncFlag()

        async let running: String = queue.perform {
            started.fulfill()
            await page.enter()
            await release.wait()
            await page.leave()
            return "done"
        }
        await fulfillment(of: [started], timeout: 2)
        async let signingOut: Void = queue.signOut()
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(page.inFlight, 1)
        await release.open()
        _ = try await running
        await signingOut
        XCTAssertEqual(page.inFlight, 0)
        XCTAssertFalse(page.overlapped)
    }

    func testSignOutStopsRunningActionWithinTwoSeconds() async throws {
        let queue = PWRActionQueue(clock: SystemPWRClock())
        let started = expectation(description: "running")

        async let running: String = queue.perform {
            started.fulfill()
            while true {
                try Task.checkCancellation()
                try await Task.sleep(nanoseconds: 20_000_000)
            }
        }
        await fulfillment(of: [started], timeout: 2)
        let before = Date()
        await queue.signOut()
        let elapsed = Date().timeIntervalSince(before)
        XCTAssertLessThanOrEqual(elapsed, 2.3)
        let stillRunning = await queue.isRunning
        XCTAssertFalse(stillRunning)
        do {
            _ = try await running
            XCTFail("running action should stop at the 2 s cap")
        } catch {
            XCTAssertTrue(error is PWRQueueError || error is CancellationError)
        }
    }

    func testReadsRefusedWhileSignedOut() async throws {
        let queue = PWRActionQueue(clock: RecordingClock())
        await queue.signOut()
        do {
            _ = try await queue.perform { "nope" }
            XCTFail("reads must be refused while signed out")
        } catch let error as PWRQueueError {
            XCTAssertEqual(error, .signedOut)
        }
        let reader = PWRSalesReader(queue: queue, page: OkPage())
        let outcome = await reader.read(expectedStore: "9001")
        XCTAssertEqual(outcome, .signedOut)
    }

    func testReadsAllowedAgainAfterSignIn() async throws {
        let queue = PWRActionQueue(clock: RecordingClock())
        await queue.signOut()
        await queue.markSignedIn()
        let value = try await queue.perform { "ok" }
        XCTAssertEqual(value, "ok")
        let reader = PWRSalesReader(queue: queue, page: OkPage())
        let outcome = await reader.read(expectedStore: "9001")
        guard case .values(let sales) = outcome else {
            return XCTFail("read should work after sign-in")
        }
        XCTAssertEqual(sales.store, "9001")
    }
}

private final class RecordingClock: PWRClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 0)

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func sleep(milliseconds: Int) async {
        lock.lock()
        current = current.addingTimeInterval(Double(milliseconds) / 1000.0)
        lock.unlock()
    }
}

private actor AsyncFlag {
    private var opened = false
    func open() { opened = true }
    func wait() async {
        while !opened {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}

private final class OverlapPage: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var inFlight = 0
    private(set) var overlapped = false

    func enter() async {
        lock.lock()
        inFlight += 1
        if inFlight > 1 { overlapped = true }
        lock.unlock()
    }

    func leave() async {
        lock.lock()
        inFlight -= 1
        lock.unlock()
    }
}

private struct OkPage: PWRPageEvaluating {
    func evaluate(_ script: String) async throws -> String {
        if script.contains("JSON.stringify") {
            return """
            {"store":"9001","royalty":"$1,204.50","orders":"52","futureCount":"4","otdLast30":"6.2","loadLast30":"3.1","eadt":"21.4","extremeDeliveries":"2","avgLoad":"4.3","asOfEastern":"3:49PM"}
            """
        }
        return "ok"
    }
}
