import Foundation
@testable import OutletCore

enum KeysFixturePages {
    static func keysSummary(
        store: String,
        royalty: String = "$1,000",
        orders: String = "100",
        food: String = "0.2",
        eadt: String = "20.0",
        singles: String = "62.0",
        ext: String = "20.0",
        load: String = "7.5",
        wait: String = "3.0",
        club: String = "10.5",
        range: String? = nil
    ) -> String {
        let rangeLine = range.map { "<div id=\"report-date-range\">\($0)</div>" } ?? ""
        return """
        \(rangeLine)
        <table id="ASPxGridViewMainReport">
        <tr>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">Royalty Sales (Tot)</td>
          <td class="dxgvHeader">Order Count</td>
          <td class="dxgvHeader">Food Variance</td>
          <td class="dxgvHeader">eADT</td>
          <td class="dxgvHeader">% of Orders in Singles</td>
          <td class="dxgvHeader">% of Est Extreme Deliveries</td>
          <td class="dxgvHeader">Avg Order Load Time</td>
          <td class="dxgvHeader">Avg Wait Time</td>
          <td class="dxgvHeader">Club Time</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">\(store)</td>
          <td class="dxgv">\(royalty)</td>
          <td class="dxgv">\(orders)</td>
          <td class="dxgv">\(food)</td>
          <td class="dxgv">\(eadt)</td>
          <td class="dxgv">\(singles)</td>
          <td class="dxgv">\(ext)</td>
          <td class="dxgv">\(load)</td>
          <td class="dxgv">\(wait)</td>
          <td class="dxgv">\(club)</td>
        </tr>
        </table>
        """
    }

    static func loadAndGo(store: String, insiders: String, drivers: String) -> String {
        """
        <table id="ASPxGridViewMainReport">
        <tr>
          <td class="dxgvHeader">Hour</td>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">Actual Insiders</td>
          <td class="dxgvHeader">Actual Del Expert</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">6A-7A</td>
          <td class="dxgv">\(store)</td>
          <td class="dxgv">1.0</td>
          <td class="dxgv">1.0</td>
        </tr>
        <tr class="dxgvFooter" id="ASPxGridViewMainReport_DXFooterRow">
          <td class="dxgv">Total</td>
          <td class="dxgv">\(store)</td>
          <td class="dxgv">\(insiders)</td>
          <td class="dxgv">\(drivers)</td>
        </tr>
        </table>
        """
    }

    static func p3Pages() throws -> (String) -> String {
        let data = try Data(contentsOf: FixtureSupport.fixtureURL("p3-mco.input.json"))
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let store = object["store"] as! String
        let keys = object["keys_summary"] as! [String: Any]
        let yesterday = keys["yesterday"] as! [String: Any]
        let wtd = keys["wtd"] as! [String: Any]
        let ptd = keys["ptd"] as! [String: Any]
        return { request in
            if request.contains("BusPTD") {
                return keysSummary(
                    store: store,
                    orders: "",
                    singles: ptd["singles_pct"] as! String,
                    ext: ptd["ext_pct"] as! String,
                    load: ptd["avg_order_load"] as! String,
                    wait: ptd["avg_wait"] as! String,
                    club: ptd["club_time"] as! String,
                    range: ptd["range_shown"] as! String
                )
            }
            if request.contains("BusWTD") {
                return keysSummary(
                    store: store,
                    orders: wtd["order_count"] as! String,
                    singles: wtd["singles_pct"] as! String,
                    ext: wtd["ext_pct"] as! String,
                    load: wtd["avg_order_load"] as! String,
                    wait: wtd["avg_wait"] as! String,
                    club: wtd["club_time"] as! String,
                    range: wtd["range"] as! String
                )
            }
            return keysSummary(
                store: store,
                orders: yesterday["order_count"] as! String,
                singles: yesterday["singles_pct"] as! String,
                ext: yesterday["ext_pct"] as! String,
                load: yesterday["avg_order_load"] as! String,
                wait: yesterday["avg_wait"] as! String,
                club: yesterday["club_time"] as! String
            )
        }
    }

    static func p4Pages() throws -> (String) -> String {
        let data = try Data(contentsOf: FixtureSupport.fixtureURL("p4-club-time.input.json"))
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let store = object["store"] as! String
        let days = object["days"] as! [String: [String: Any]]
        return { request in
            let day = dayKey(from: request) ?? "2027-01-08"
            guard let values = days[day] else {
                return keysSummary(store: store, wait: "")
            }
            let unreadable = values["unreadable"] as? [String] ?? []
            func text(_ key: String) -> String {
                if unreadable.contains(key) { return "" }
                if let number = values[key] as? Double { return String(number) }
                if let number = values[key] as? Int { return String(number) }
                return ""
            }
            return keysSummary(
                store: store,
                singles: text("singles"),
                ext: text("ext"),
                load: text("load"),
                wait: text("wait"),
                club: text("club")
            )
        }
    }

    static func dayKey(from request: String) -> String? {
        let decoded = request.removingPercentEncoding ?? request
        guard let match = decoded.range(of: #"Bus(?:Latest|Custom)\|(\d{1,2})/(\d{1,2})/(\d{4}):"#, options: .regularExpression) else {
            return nil
        }
        let stamp = String(decoded[match])
        let bits = stamp.split(separator: "|").last?.split(separator: ":").first?.split(separator: "/") ?? []
        guard bits.count == 3,
              let month = Int(bits[0]),
              let day = Int(bits[1])
        else { return nil }
        return String(format: "%@-%02d-%02d", String(bits[2]), month, day)
    }

    static func callbackRange(from request: String) -> String? {
        let decoded = request.removingPercentEncoding ?? request
        guard let match = decoded.range(of: #"\d{1,2}/\d{1,2}/\d{4}:\d{1,2}/\d{1,2}/\d{4}"#, options: .regularExpression) else {
            return nil
        }
        let span = String(decoded[match])
        let ends = span.split(separator: ":")
        guard ends.count == 2 else { return nil }
        if ends[0] == ends[1] { return String(ends[0]) }
        return span.replacingOccurrences(of: ":", with: "-")
    }
}

extension FakePWRPages {
    static func keysSummary(store: String) -> String {
        KeysFixturePages.keysSummary(store: store)
    }

    static func loadAndGo(store: String) -> String {
        KeysFixturePages.loadAndGo(store: store, insiders: "26.5", drivers: "22.0")
    }
}
