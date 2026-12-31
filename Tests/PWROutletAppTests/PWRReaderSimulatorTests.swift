import XCTest
import WebKit
@testable import OutletCore
@testable import PWROutlet

final class PWRReaderSimulatorTests: XCTestCase {
    @MainActor
    func testReaderSelectsStoreAndShowsP1SalesValues() async throws {
        let web = PWRWebController()
        try await loadFixture("pwr-sales-9001.html", into: web)
        let outcome = await web.readSales(expectedStore: "9001")
        guard case .values(let values) = outcome else {
            return XCTFail("expected Sales values, got \(outcome)")
        }
        XCTAssertEqual(values.store, "9001")
        XCTAssertEqual(values.royalty, "$1,204.50")
        XCTAssertEqual(values.orders, "52")
        XCTAssertEqual(values.futureCount, "4")
        XCTAssertEqual(values.otdLast30, "6.2")
        XCTAssertEqual(values.loadLast30, "3.1")
        XCTAssertEqual(values.eadt, "21.4")
        XCTAssertEqual(values.extremeDeliveries, "2")
        XCTAssertEqual(values.avgLoad, "4.3")
        XCTAssertEqual(values.asOfEastern, "3:49PM")
        XCTAssertEqual(web.lastSales?.store, "9001")
    }

    @MainActor
    func testStoreMismatchRetriesOnceThenReports() async throws {
        let web = PWRWebController()
        try await loadFixture("pwr-sales-9002.html", into: web)
        let outcome = await web.readSales(expectedStore: "9001")
        XCTAssertEqual(outcome, .mismatch(shown: "9002", expected: "9001"))
        XCTAssertEqual(
            PWRStoreMatch.mismatchMessage(shown: "9002", expected: "9001"),
            "PWR shows store 9002, expected 9001"
        )
    }

    @MainActor
    private func loadFixture(_ name: String, into web: PWRWebController) async throws {
        let bundle = Bundle(for: PWRReaderSimulatorTests.self)
        let url = bundle.url(forResource: name, withExtension: nil)
            ?? bundle.url(forResource: (name as NSString).deletingPathExtension, withExtension: "html")
        let fixture = try XCTUnwrap(url, "missing \(name)")
        web.loadSynthetic(fixture)
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            let ready = try await web.evaluate("document.readyState")
            if ready == "complete" { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("synthetic page did not finish loading")
    }
}
