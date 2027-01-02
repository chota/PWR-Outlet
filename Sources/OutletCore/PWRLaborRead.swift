import Foundation

public struct PWRLaborValues: Equatable, Sendable {
    public var store: String
    public var de: String?
    public var inside: String?
    public var currentHours: String?
    public var idealHours: String?
    public var varianceCost: String?
    public var varianceCostPct: String?
    public var laborPct: String?
    public var asOfStore: String?

    public init(
        store: String,
        de: String? = nil,
        inside: String? = nil,
        currentHours: String? = nil,
        idealHours: String? = nil,
        varianceCost: String? = nil,
        varianceCostPct: String? = nil,
        laborPct: String? = nil,
        asOfStore: String? = nil
    ) {
        self.store = store
        self.de = de
        self.inside = inside
        self.currentHours = currentHours
        self.idealHours = idealHours
        self.varianceCost = varianceCost
        self.varianceCostPct = varianceCostPct
        self.laborPct = laborPct
        self.asOfStore = asOfStore
    }
}

public enum PWRLaborParse {
    public static func values(from reply: String, expectedStore: String) -> PWRLaborValues? {
        guard lastParamsConfirm(reply, store: expectedStore) else { return nil }
        let grid = DXGridParser.parse(reply)
        guard let index = grid.rows.indices.first(where: { rowIndex in
            let html = rowIndex < grid.rowHTML.count ? grid.rowHTML[rowIndex] : ""
            return KeysReportParse.rowMatchesStore(
                cells: grid.rows[rowIndex],
                html: html,
                headers: grid.headers,
                store: expectedStore
            )
        }) else { return nil }
        let row = grid.rows[index]
        func cell(_ name: String) -> String? {
            guard let value = DXGridParser.cell(in: row, headers: grid.headers, names: [name]) else { return nil }
            return value.isEmpty ? nil : value
        }
        return PWRLaborValues(
            store: expectedStore,
            de: cell("# DE"),
            inside: cell("# Inside"),
            currentHours: cell("Current Labor Hours"),
            idealHours: cell("Current Ideal Hours"),
            varianceCost: cell("Variance Cost"),
            varianceCostPct: cell("Variance Cost %"),
            laborPct: cell("Total Labor %"),
            asOfStore: cell("As Of (Store Time)")
        )
    }

    public static func lastParamsConfirm(_ reply: String, store: String) -> Bool {
        let pattern = #"cpDPZ_PWR_GRID_LASTPARAMS['\"]?\s*[:=]\s*['\"]([^'\"]+)['\"]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
        let range = NSRange(reply.startIndex..<reply.endIndex, in: reply)
        guard let match = regex.firstMatch(in: reply, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: reply)
        else { return false }
        let params = String(reply[valueRange])
        let scope = "(?:^|[^A-Za-z0-9])sr_\(NSRegularExpression.escapedPattern(for: store))(?:\\D|$)"
        return params.contains("PwrJS-926") && params.range(of: scope, options: .regularExpression) != nil
    }
}
