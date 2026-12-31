import Foundation
import XCTest
@testable import OutletCore

final class LiveDataOnlyTests: XCTestCase {
    func testPrintStatsDisabledUntilLiveRead() {
        XCTAssertFalse(PrintStatsGate.isEnabled(liveSales: nil))
        XCTAssertEqual(PrintStatsGate.buttonTitle(liveSales: nil), "Read PWR first")

        let sales = PWRSalesValues(store: "9001", royalty: "$1.00", orders: "1")
        XCTAssertTrue(PrintStatsGate.isEnabled(liveSales: sales))
        XCTAssertEqual(PrintStatsGate.buttonTitle(liveSales: sales), "Print stats")
    }

    func testAppModuleAndResourcesContainNoFixtureOrSampleData() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appRoot = root.appendingPathComponent("App")
        let markers = [
            "TEST DATA",
            "p1-callout",
            "p1-doubles",
            "stores.fixture",
            "Fixture receipt",
            "pwr_user_fixture",
            "p3-mco",
            "p4-club-time",
            "p5-mbb",
        ]
        let fixtureNames = [
            "p1-callout.input.json",
            "p1-callout.expected.txt",
            "p1-doubles.input.json",
            "stores.fixture.json",
            "p3-mco.input.json",
            "p3-mco.expected.txt",
            "p4-club-time.input.json",
            "p4-club-time.expected.json",
        ]

        let files = try FileManager.default.subpathsOfDirectory(atPath: appRoot.path)
        for relative in files {
            let url = appRoot.appendingPathComponent(relative)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
                continue
            }
            XCTAssertFalse(fixtureNames.contains(url.lastPathComponent), relative)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for marker in markers {
                XCTAssertFalse(text.contains(marker), "\(relative) contains \(marker)")
            }
        }

        let generator = try String(contentsOf: root.appendingPathComponent("scripts/generate_project.py"), encoding: .utf8)
        XCTAssertFalse(generator.contains("p1-callout.input.json"))
        let project = try String(contentsOf: root.appendingPathComponent("PWROutlet.xcodeproj/project.pbxproj"), encoding: .utf8)
        XCTAssertFalse(project.contains("p1-callout.input.json"))
        XCTAssertFalse(project.contains("TEST DATA"))
    }

    func testTestPrintContentHasNoStats() {
        let now = ISO8601DateFormatter().date(from: "2026-12-31T08:00:00Z")!
        let lines = FieldReceipts.testPrintLines(label: "2801 - Cut Table", now: now)
        XCTAssertEqual(lines, [
            "2801 - Cut Table",
            PrintedClock.stamp(now),
            "PWR Outlet test",
        ])
        let text = lines.joined(separator: "\n")
        for marker in ["royalty", "eADT", "avg load", "TEST DATA", "future orders", "clocked in"] {
            XCTAssertFalse(text.localizedCaseInsensitiveContains(marker), marker)
        }
    }
}
