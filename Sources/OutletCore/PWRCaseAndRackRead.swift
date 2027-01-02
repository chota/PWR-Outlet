import Foundation

public enum PWRCCCParse {
    public enum Outcome: Equatable, Sendable {
        case noneOpen
        case open(Int)
        case unchecked
    }

    public static func parse(_ reply: String, store: String) -> Outcome {
        guard reply.contains("s/*DX*/") || reply.contains("/*DX*/") else { return .unchecked }
        guard lastParamsMatch(reply, store: store) else { return .unchecked }
        let html = KeysReportParse.decodedReply(reply).html
        let grid = DXGridParser.parse(reply)
        if grid.rows.isEmpty,
           html.contains("dxgvEmptyDataRow") || html.contains("No Data to Display")
        {
            return .noneOpen
        }
        if !grid.rows.isEmpty {
            return .open(grid.rows.count)
        }
        return .unchecked
    }

    public static func lastParamsMatch(_ reply: String, store: String) -> Bool {
        let pattern = #"cpDPZ_PWR_GRID_LASTPARAMS['\"]?\s*[:=]\s*['\"]([^'\"]+)['\"]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
        let range = NSRange(reply.startIndex..<reply.endIndex, in: reply)
        guard let match = regex.firstMatch(in: reply, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: reply)
        else { return false }
        let params = String(reply[valueRange])
        let scope = "(?:^|[^A-Za-z0-9])sr_\(NSRegularExpression.escapedPattern(for: store))(?:\\D|$)"
        return params.contains("PwrJS-122")
            && params.range(of: scope, options: .regularExpression) != nil
            && params.contains("ShowMostRecent")
            && params.contains("All:CustCareTree")
    }
}

public enum PWRRackParse {
    public static func rackTotal(from data: Data) -> Int? {
        guard let outer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let encoded = outer["d"] as? String,
              let innerData = encoded.data(using: .utf8),
              let inner = try? JSONSerialization.jsonObject(with: innerData) as? [String: Any],
              let rows = inner["Data"] as? [[String: Any]],
              !rows.isEmpty
        else { return nil }
        var total = 0
        for row in rows {
            guard let rack = row["ORDER_RACK"] as? Int else { return nil }
            total += rack
        }
        return total
    }
}
