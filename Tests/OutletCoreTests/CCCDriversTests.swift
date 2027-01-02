import Foundation
import XCTest
@testable import OutletCore

final class CCCDriversTests: XCTestCase {
    func testEmptyCCCGridPrintsNoneOpen() throws {
        let reply = try String(contentsOf: FixtureSupport.fixtureURL("ccc-case-list-detail-empty.fixture.txt"), encoding: .utf8)
        XCTAssertEqual(PWRCCCParse.parse(reply, store: "2801"), .noneOpen)
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "1", futureCount: "0")
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), storeNumber: "2801", ccc: .noneOpen).joined(separator: "\n")
        XCTAssertTrue(text.contains("CCCs: none open"))
    }

    func testTwoCCCRowsPrintTwoOpenWithoutRowContents() {
        let reply = twoRowCCC()
        XCTAssertEqual(PWRCCCParse.parse(reply, store: "2801"), .open(2))
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "1", futureCount: "0")
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), storeNumber: "2801", ccc: .open(2)).joined(separator: "\n")
        XCTAssertTrue(text.contains("CCCs: 2 open"))
        XCTAssertFalse(text.contains("Case"))
    }

    func testWrongCCCParamsOrMissingEnvelopeCannotBeChecked() throws {
        let reply = try String(contentsOf: FixtureSupport.fixtureURL("ccc-case-list-detail-empty.fixture.txt"), encoding: .utf8)
        let wrong = reply.replacingOccurrences(of: "PwrJS-122", with: "PwrJS-999")
        XCTAssertEqual(PWRCCCParse.parse(wrong, store: "2801"), .unchecked)
        XCTAssertEqual(PWRCCCParse.parse("<html>No Data to Display</html>", store: "2801"), .unchecked)
        let sales = PWRSalesValues(store: "2801")
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), ccc: .unchecked).joined(separator: "\n")
        XCTAssertTrue(text.contains("CCCs: couldn't check"))
    }

    func testRackTotalFourPrintsDriversNeeded() throws {
        let data = try Data(contentsOf: FixtureSupport.fixtureURL("current-orders-active.fixture.json"))
        XCTAssertEqual(PWRRackParse.rackTotal(from: data), 4)
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "1", futureCount: "0")
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), rackTotal: 4, rackReadable: true).joined(separator: "\n")
        XCTAssertTrue(text.contains("Drivers needed: 2+ deliveries on the rack"))
    }

    func testRackTotalOnePrintsNothing() {
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "1", futureCount: "0")
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), rackTotal: 1, rackReadable: true).joined(separator: "\n")
        XCTAssertFalse(text.contains("Drivers needed"))
    }

    func testRackFailureListsDriversNeeded() async throws {
        let server = try FakePWRServer()
        server.rackStatus500 = true
        defer { server.stop() }
        let session = await signedIn(server)
        let failed = await session.readDriversNeeded(expectedStore: "2801")
        XCTAssertNotEqual(failed.0, .ok)
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "1", futureCount: "0")
        let text = FieldReceipts.statsLines(sales: sales, now: Date(), rackReadable: false).joined(separator: "\n")
        XCTAssertTrue(text.contains("drivers needed"))

        let missing = try FakePWRServer()
        missing.rackMissingKey = true
        defer { missing.stop() }
        let missingSession = await signedIn(missing)
        let missingRead = await missingSession.readDriversNeeded(expectedStore: "2801")
        XCTAssertNil(missingRead.1)
    }

    func testUserVisibleStringsDoNotSayRushDE() throws {
        let sales = PWRSalesValues(store: "2801", royalty: "$10", orders: "1", futureCount: "0")
        let texts = [
            FieldReceipts.statsLines(sales: sales, now: Date(), rackTotal: 4, rackReadable: true).joined(separator: "\n"),
            FieldReceipts.statsLines(sales: sales, now: Date(), rackReadable: false).joined(separator: "\n"),
            P1Callout.render(try FixtureSupport.calloutInput()).text,
        ]
        for text in texts {
            XCTAssertFalse(text.localizedCaseInsensitiveContains("rush DE"), text)
        }
    }

    private func twoRowCCC() -> String {
        """
        s/*DX*/({'result':{'html':'<table id="ASPxGridViewMainReport_DXHeaderTable"><tr id="ASPxGridViewMainReport_DXHeadersRow0"><td class="dxgvHeader">Store</td><td class="dxgvHeader">Current Status</td></tr></table><table><tr class="dxgvDataRow"><td class="dxgv">2801</td><td class="dxgv">O</td></tr><tr class="dxgvDataRow"><td class="dxgv">2801</td><td class="dxgv">O</td></tr></table>'},'id':0,'cp':{'cpDPZ_PWR_GRID_LASTPARAMS':'PwrJS-122|0|sr_2801|2801|ShowMostRecent|1/1/2027:1/1/2027||All:CustCareTree||'}})
        """
    }

    private func signedIn(_ server: FakePWRServer) async -> PWRNativeSession {
        let queue = PWRActionQueue(clock: CCCClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let status = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(status, .ok)
        return session
    }
}

private struct CCCClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {}
}
