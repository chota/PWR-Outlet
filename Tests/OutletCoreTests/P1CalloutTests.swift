import Foundation
import XCTest
@testable import OutletCore

final class P1CalloutTests: XCTestCase {
    func testFixtureLinesFromStoreHeader() throws {
        let input = try FixtureSupport.calloutInput()
        let result = P1Callout.render(input)
        let expected = try FixtureSupport.expectedCalloutLines()
        XCTAssertEqual(result.kind, .receipt)
        XCTAssertEqual(result.lines, expected)
        XCTAssertEqual(result.lines.first, "🌶️ 2801 @ 2:49 PM CT")
        XCTAssertEqual(result.lines[1], "(on-clock check: posted window)")
        XCTAssertEqual(result.lines.last, "🏅 Fastest eADT in the district at 21.4. Nice work!")
        XCTAssertFalse(result.text.contains("•"))
        XCTAssertFalse(result.text.contains("Timed orders"))
    }

    func testHeaderTimeIsEasternMinusOneHour() throws {
        let input = try FixtureSupport.calloutInput()
        let result = P1Callout.render(input)
        XCTAssertEqual(result.lines.first, "🌶️ 2801 @ 2:49 PM CT")
    }

    func testLast30ReadsOTDLast30() throws {
        let input = try FixtureSupport.calloutInput()
        let result = P1Callout.render(input)
        XCTAssertTrue(result.lines.contains("📊 last 30 6.2"))
        XCTAssertFalse(result.lines.contains("📊 last 30 3.1"))
    }

    func testDashAndBlankEADT() throws {
        let dashed = try FixtureSupport.mutatedInput { root in
            var sales = root["sales"] as! [String: Any]
            sales["eadt"] = "-"
            root["sales"] = sales
        }
        let dashResult = P1Callout.render(dashed)
        XCTAssertTrue(dashResult.lines.contains("⏱️ eADT: — (none yet)"))

        let blank = try FixtureSupport.mutatedInput { root in
            var sales = root["sales"] as! [String: Any]
            sales["eadt"] = ""
            root["sales"] = sales
        }
        let blankResult = P1Callout.render(blank)
        XCTAssertFalse(blankResult.lines.contains(where: { $0.contains("eADT") && !$0.contains("couldn't be read") && !$0.contains("Fastest") }))
        XCTAssertTrue(blankResult.lines.contains("Some figures couldn't be read: eADT."))
    }

    func testStaleSalesRemovesSalesLines() throws {
        let stale = try FixtureSupport.mutatedInput { root in
            var sales = root["sales"] as! [String: Any]
            sales["as_of_eastern"] = "3:20PM"
            root["sales"] = sales
        }
        let result = P1Callout.render(stale)
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("⏱️ ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("💵 ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("🧾 ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("📊 ") }))
        XCTAssertTrue(result.lines.contains("Sales figures are stale (PWR as of 2:20 PM CT)."))
        XCTAssertTrue(result.lines.contains(where: { $0.hasPrefix("🧮 ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("🏅 ") }))
    }

    func testDistrictWinSuppressedWhenSalesOrLaborUnavailable() throws {
        let fresh = P1Callout.render(try FixtureSupport.calloutInput())
        XCTAssertEqual(fresh.lines.last, "🏅 Fastest eADT in the district at 21.4. Nice work!")

        let salesStale = try FixtureSupport.mutatedInput { root in
            var sales = root["sales"] as! [String: Any]
            sales["as_of_eastern"] = "3:20PM"
            root["sales"] = sales
        }
        XCTAssertFalse(P1Callout.render(salesStale).lines.contains(where: { $0.hasPrefix("🏅 ") }))

        let salesUnreadable = try FixtureSupport.mutatedInput { root in
            var sales = root["sales"] as! [String: Any]
            sales["readable"] = false
            root["sales"] = sales
        }
        XCTAssertFalse(P1Callout.render(salesUnreadable).lines.contains(where: { $0.hasPrefix("🏅 ") }))

        let laborStale = try FixtureSupport.mutatedInput { root in
            var labor = root["labor"] as! [String: Any]
            labor["as_of_store"] = "02:20PM"
            root["labor"] = labor
        }
        let laborStaleResult = P1Callout.render(laborStale)
        XCTAssertTrue(laborStaleResult.lines.contains(where: { $0.hasPrefix("Labor figures are stale") }))
        XCTAssertFalse(laborStaleResult.lines.contains(where: { $0.hasPrefix("🏅 ") }))

        let laborUnreadable = try FixtureSupport.mutatedInput { root in
            var labor = root["labor"] as! [String: Any]
            labor["readable"] = false
            root["labor"] = labor
        }
        XCTAssertFalse(P1Callout.render(laborUnreadable).lines.contains(where: { $0.hasPrefix("🏅 ") }))
    }

    func testAvgLoadDeltaOnlyWhenChangeAtLeastOneTenth() throws {
        let same = try FixtureSupport.mutatedInput { root in
            var state = root["state"] as! [String: Any]
            var previous = state["previous"] as! [String: Any]
            previous["avg_load"] = 4.3
            state["previous"] = previous
            root["state"] = state
        }
        let sameResult = P1Callout.render(same)
        XCTAssertTrue(sameResult.lines.contains("📦 avg load 4.3"))

        let moved = try FixtureSupport.calloutInput()
        let movedResult = P1Callout.render(moved)
        XCTAssertTrue(movedResult.lines.contains("📦 avg load 4.3 (up 0.3)"))
    }

    func testMinimalStaffingOmitsLaborLinesAndQuestion() throws {
        let minimal = try FixtureSupport.mutatedInput { root in
            var labor = root["labor"] as! [String: Any]
            labor["inside"] = "1"
            labor["de"] = "1"
            labor["labor_pct"] = "31.2%"
            root["labor"] = labor
        }
        let result = P1Callout.render(minimal)
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("👥 ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("🧮 ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("⚖️ ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("🕒 ") }))
        XCTAssertFalse(result.lines.contains(where: { $0.hasPrefix("Labor is ") }))
    }

    func testGuardrailWeekdayAndStoreScope() throws {
        let thursday = try FixtureSupport.calloutInput()
        let thursdayResult = P1Callout.render(thursday)
        XCTAssertTrue(thursdayResult.lines.contains("Variance cost 0.6% is past today's 0.4% guardrail."))

        let friday = try FixtureSupport.mutatedInput { root in
            root["now_iso"] = "2027-01-08T14:50:00-06:00"
            var labor = root["labor"] as! [String: Any]
            labor["variance_cost_pct"] = "0.6%"
            root["labor"] = labor
            var state = root["state"] as! [String: Any]
            var previous = state["previous"] as! [String: Any]
            previous["variance_cost_pct"] = 0.6
            state["previous"] = previous
            root["state"] = state
        }
        let fridayResult = P1Callout.render(friday)
        XCTAssertFalse(fridayResult.lines.contains(where: { $0.contains("0.4% guardrail") }))
        XCTAssertFalse(fridayResult.lines.contains(where: { $0.contains("past today's") }))

        let fridayPast = try FixtureSupport.mutatedInput { root in
            root["now_iso"] = "2027-01-08T14:50:00-06:00"
            var labor = root["labor"] as! [String: Any]
            labor["variance_cost_pct"] = "1.0%"
            root["labor"] = labor
        }
        XCTAssertTrue(P1Callout.render(fridayPast).lines.contains("Variance cost 1.0% is past today's 0.9% guardrail."))

        let otherStore = try FixtureSupport.mutatedInput { root in
            var settings = root["settings"] as! [String: Any]
            settings["store"] = "9002"
            root["settings"] = settings
            var sales = root["sales"] as! [String: Any]
            sales["scope"] = "9002"
            root["sales"] = sales
        }
        let otherResult = P1Callout.render(otherStore)
        XCTAssertFalse(otherResult.lines.contains(where: { $0.contains("guardrail") }))
        XCTAssertFalse(otherResult.lines.contains(where: { $0.hasPrefix("Labor is ") }))
    }

    func testStuckStatusSingularAndPlural() throws {
        let one = try FixtureSupport.calloutInput()
        let oneResult = P1Callout.render(one)
        XCTAssertTrue(oneResult.lines.contains("A delivery has shown Oven since 1:40 PM - worth someone checking."))

        let several = try FixtureSupport.mutatedInput { root in
            var all = root["all_orders"] as! [String: Any]
            all["rows"] = [
                ["row_index": 1, "time": "01/07/2027 1:40:12 PM -06:00", "status": "Oven", "service": "Delivery"],
                ["row_index": 2, "time": "01/07/2027 1:50:00 PM -06:00", "status": "Oven", "service": "Delivery"],
                ["row_index": 3, "time": "01/07/2027 2:00:00 PM -06:00", "status": "Makeline", "service": "Delivery"],
            ]
            root["all_orders"] = all
        }
        let severalResult = P1Callout.render(several)
        XCTAssertTrue(severalResult.lines.contains("Deliveries have shown Oven since 1:40 PM and 1:50 PM - worth someone checking."))
        XCTAssertTrue(severalResult.lines.contains("A delivery has shown Makeline since 2:00 PM - worth someone checking."))
        let ovenIndex = severalResult.lines.firstIndex(where: { $0.contains("shown Oven") })!
        let makeIndex = severalResult.lines.firstIndex(where: { $0.contains("shown Makeline") })!
        XCTAssertLessThan(ovenIndex, makeIndex)
    }

    func testDistrictWinPriorityTieAndNiceWork() throws {
        let fixture = P1Callout.render(try FixtureSupport.calloutInput())
        XCTAssertEqual(fixture.lines.last, "🏅 Fastest eADT in the district at 21.4. Nice work!")

        let royaltyBest = try FixtureSupport.mutatedInput { root in
            var sales = root["sales"] as! [String: Any]
            sales["royalty"] = "$2,000.00"
            root["sales"] = sales
        }
        let royaltyResult = P1Callout.render(royaltyBest)
        XCTAssertEqual(royaltyResult.lines.last, "🏅 Most royalty sales in the district at $2,000.00. Nice work!")

        let tie = try FixtureSupport.mutatedInput { root in
            var district = root["district"] as! [String: Any]
            var rows = district["rows"] as! [[String: Any]]
            rows[1]["eadt"] = "21.4"
            district["rows"] = rows
            root["district"] = district
            var sales = root["sales"] as! [String: Any]
            sales["eadt"] = "21.4"
            sales["royalty"] = "$1,000.00"
            root["sales"] = sales
            var labor = root["labor"] as! [String: Any]
            labor["labor_pct"] = "40.0%"
            root["labor"] = labor
        }
        let tieResult = P1Callout.render(tie)
        XCTAssertFalse(tieResult.lines.contains(where: { $0.contains("Fastest eADT") }))
        XCTAssertTrue(tieResult.lines.last?.contains("Nice work!") == true || tieResult.lines.allSatisfy { !$0.hasPrefix("🏅") })
    }

    func testNoHoldOrPhotoLinesAndRushDEWording() throws {
        let base = P1Callout.render(try FixtureSupport.calloutInput())
        XCTAssertFalse(base.text.lowercased().contains("hold"))
        XCTAssertFalse(base.text.lowercased().contains("photo"))
        XCTAssertFalse(base.lines.contains(where: { $0.hasPrefix("🚗 ") }))

        let rush = try FixtureSupport.mutatedInput { root in
            root["rush_de"] = ["readable": true, "rack_waiting": 2]
        }
        let rushResult = P1Callout.render(rush)
        XCTAssertTrue(rushResult.lines.contains("🚗 2 delivery orders are on the rack waiting for a driver. Consider adding a DE or having someone else make deliveries."))

        let one = try FixtureSupport.mutatedInput { root in
            root["rush_de"] = ["readable": true, "rack_waiting": 1]
            var settings = root["settings"] as! [String: Any]
            settings["rush_de_rack_threshold"] = 1
            root["settings"] = settings
        }
        let oneResult = P1Callout.render(one)
        XCTAssertTrue(oneResult.lines.contains("🚗 1 delivery order is on the rack waiting for a driver. Consider adding a DE or having someone else make deliveries."))

        let below = try FixtureSupport.mutatedInput { root in
            root["rush_de"] = ["readable": true, "rack_waiting": 1]
        }
        XCTAssertFalse(P1Callout.render(below).lines.contains(where: { $0.hasPrefix("🚗 ") }))
    }

    func testReceiptAddsPrintedTimeAndFooter() throws {
        let lines = P1Callout.receiptLines(try FixtureSupport.calloutInput())
        XCTAssertEqual(lines.suffix(2).first, "Printed 2:50 PM CT")
        XCTAssertEqual(lines.last, "Store 2801 local practice, not company standard.")
    }

    func testSyntheticPersonalDataNeverAppears() throws {
        let input = try FixtureSupport.mutatedInput { root in
            root["customer_name"] = "Synthetic Guest Cedar"
            root["coworker_name"] = "Synthetic Coworker Maple"
            root["phone"] = "555-0100"
            root["address"] = "100 Example Street"
            root["order_number"] = "ORD-999001"
            var future = root["future_orders"] as! [String: Any]
            var rows = future["rows"] as! [[String: Any]]
            rows[0]["customer_name"] = "Synthetic Guest Cedar"
            rows[0]["phone"] = "555-0100"
            rows[0]["street"] = "100 Example Street"
            rows[0]["order_number"] = "ORD-999001"
            future["rows"] = rows
            root["future_orders"] = future
        }
        let text = P1Callout.receiptLines(input).joined(separator: "\n")
        for secret in ["Synthetic Guest Cedar", "Synthetic Coworker Maple", "555-0100", "100 Example Street", "ORD-999001"] {
            XCTAssertFalse(text.contains(secret), "leaked \(secret)")
        }
        let rendered = try ReceiptRenderer.render(lines: P1Callout.receiptLines(input), widthDots: 512)
        XCTAssertFalse(rendered.text.contains("Synthetic Guest Cedar"))
        XCTAssertFalse(rendered.text.contains("555-0100"))
        XCTAssertFalse(rendered.text.contains("ORD-999001"))
    }

    func testUserVisibleTextAvoidsBannedWords() throws {
        let text = P1Callout.receiptLines(try FixtureSupport.calloutInput()).joined(separator: "\n")
        XCTAssertFalse(text.lowercased().contains("manager"))
        XCTAssertFalse(text.lowercased().contains("delivery expert"))
        let rush = try FixtureSupport.mutatedInput { root in
            root["rush_de"] = ["readable": true, "rack_waiting": 3]
        }
        let rushText = P1Callout.render(rush).text
        XCTAssertFalse(rushText.lowercased().contains("manager"))
        XCTAssertTrue(rushText.contains("driver"))
    }
}
