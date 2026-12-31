import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug064Tests: XCTestCase {
    func testSHIFTSBUG064LiveStatsDoNotMixFixtureData() throws {
        let fixture = try FixtureSupport.calloutInput()
        let sales = PWRSalesValues(
            store: "9001",
            royalty: "$1,204.50",
            orders: "52",
            futureCount: "4",
            otdLast30: "6.2",
            loadLast30: "3.1",
            eadt: "21.4",
            extremeDeliveries: "2",
            avgLoad: "4.3",
            asOfEastern: "3:49PM"
        )
        let now = ISO8601DateFormatter().date(from: "2026-12-31T08:00:00Z")!
        let lines = FieldReceipts.statsLines(sales: sales, fixture: fixture, now: now)
        let text = lines.joined(separator: "\n")

        XCTAssertFalse(text.contains("TEST DATA"))
        XCTAssertTrue(text.contains("🌶️ 9001 @"))
        XCTAssertTrue(text.contains("💵 royalty $1,204.50"))
        XCTAssertTrue(text.contains("📦 avg load 4.3"))
        XCTAssertFalse(text.contains("(up 0.3)"))
        XCTAssertFalse(text.contains("(down "))
        XCTAssertFalse(text.contains("0 future orders worth noting"))
        XCTAssertFalse(text.contains("Sanitizer"))
        XCTAssertFalse(text.contains("11:05 AM"))
        XCTAssertTrue(text.contains("future orders"))
        XCTAssertTrue(text.contains("Some figures couldn't be read:"))
        XCTAssertTrue(lines.contains(PrintedClock.stamp(now)))
        XCTAssertFalse(text.contains("Printed 2:50 PM CT"))
    }

    func testSHIFTSBUG064TestDataReceiptUsesCurrentPrintTime() throws {
        let fixture = try FixtureSupport.calloutInput()
        let now = ISO8601DateFormatter().date(from: "2026-12-31T08:00:00Z")!
        let lines = FieldReceipts.statsLines(sales: nil, fixture: fixture, now: now)
        XCTAssertEqual(lines.first, "TEST DATA")
        XCTAssertTrue(lines.contains(PrintedClock.stamp(now)))
        XCTAssertFalse(lines.contains("Printed 2:50 PM CT"))
    }
}
