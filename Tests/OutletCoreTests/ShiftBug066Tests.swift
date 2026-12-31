import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug066Tests: XCTestCase {
    func testSignOutDoesNotReturnWhileActionIsStillRunning() async throws {
        let queue = PWRActionQueue(clock: SystemPWRClock())
        let started = expectation(description: "running")
        let release = AsyncFlag()
        let returned = AsyncFlag()

        async let running: String = queue.perform {
            started.fulfill()
            await release.wait()
            return "running"
        }
        await fulfillment(of: [started], timeout: 2)

        let signOutTask = Task {
            await queue.signOut()
            await returned.open()
        }
        try await Task.sleep(nanoseconds: 80_000_000)
        let alreadyReturned = await returned.isOpen
        XCTAssertFalse(alreadyReturned, "sign out must wait while the action is still running")
        let stillRunning = await queue.isRunning
        XCTAssertTrue(stillRunning)

        await release.open()
        _ = try await running
        await signOutTask.value
        let stopped = await queue.isRunning
        XCTAssertFalse(stopped)
    }

    func testSignOutStopsWebWorkBeforeReturningWhenCapIsHit() async throws {
        let queue = PWRActionQueue(clock: SystemPWRClock())
        let started = expectation(description: "running")
        let stopped = AsyncFlag()

        async let running: String = queue.perform {
            started.fulfill()
            while true {
                try Task.checkCancellation()
                try await Task.sleep(nanoseconds: 20_000_000)
            }
        }
        await fulfillment(of: [started], timeout: 2)
        await queue.signOut {
            await stopped.open()
        }
        let didStop = await stopped.isOpen
        XCTAssertTrue(didStop, "web work must be stopped before sign out returns")
        let stillRunning = await queue.isRunning
        XCTAssertFalse(stillRunning)
        do {
            _ = try await running
            XCTFail("running action should stop at the 2 s cap")
        } catch {
            XCTAssertTrue(error is PWRQueueError || error is CancellationError)
        }
    }

    func testReadThatFinishesAfterSignOutIsDiscarded() {
        var gate = PWRSessionGate()
        let started = gate.generation
        let sales = PWRSalesValues(store: "9001", royalty: "$1.00", orders: "1")
        gate.beginSignOut()
        XCTAssertNil(gate.liveSales)
        XCTAssertFalse(gate.apply(.values(sales), generation: started))
        XCTAssertNil(gate.liveSales)
        XCTAssertFalse(PrintStatsGate.isEnabled(liveSales: gate.liveSales))
        XCTAssertEqual(PrintStatsGate.buttonTitle(liveSales: gate.liveSales), "Read PWR first")

        let next = gate.generation
        XCTAssertTrue(gate.apply(.values(sales), generation: next))
        XCTAssertEqual(gate.liveSales?.store, "9001")
        XCTAssertTrue(PrintStatsGate.isEnabled(liveSales: gate.liveSales))
    }

    func testStatsFooterUsesTheReadOrSelectedStore() {
        let sales = PWRSalesValues(store: "9001", royalty: "$1.00", orders: "1")
        let now = ISO8601DateFormatter().date(from: "2026-12-31T08:00:00Z")!
        let readLines = FieldReceipts.statsLines(sales: sales, now: now)
        XCTAssertEqual(readLines.last, "Store 9001 local practice, not company standard.")
        XCTAssertFalse(readLines.last?.contains("2801") ?? true)

        let selected = FieldReceipts.statsLines(sales: sales, now: now, storeNumber: "9002")
        XCTAssertEqual(selected.last, "Store 9002 local practice, not company standard.")
        XCTAssertTrue(selected.first?.contains("9002") ?? false)
    }

    func testAutoLabelDoesNotFlipToEditedWhenTheSavedListChanges() {
        let printer = SavedPrinter(
            id: "p1",
            label: "9001 - Cut Table",
            storeNumber: "9001",
            location: "Cut Table",
            host: "192.168.10.20",
            port: 9100
        )
        XCTAssertFalse(printer.labelEdited)
        XCTAssertFalse(
            PrinterLabelEdit.marksEdited(
                previous: printer.label,
                next: printer.label,
                syncingFromList: true
            )
        )
        let synced = PrinterLabelEdit.syncingFromList(printer, list: [printer])
        XCTAssertFalse(synced.labelEdited)
        XCTAssertEqual(synced.label, "9001 - Cut Table")

        let renamed = PrinterLabelEdit.applyingUserLabel(printer, label: "Front desk")
        XCTAssertTrue(renamed.labelEdited)
        XCTAssertEqual(renamed.label, "Front desk")
    }
}

private actor AsyncFlag {
    private var opened = false
    var isOpen: Bool { opened }
    func open() { opened = true }
    func wait() async {
        while !opened {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}
