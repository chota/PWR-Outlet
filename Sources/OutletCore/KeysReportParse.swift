import Foundation

public struct KeysSummaryRow: Equatable, Sendable {
    public var store: String
    public var royaltySales: String?
    public var orderCount: String?
    public var foodVariance: String?
    public var eadt: String?
    public var singlesPct: String?
    public var extPct: String?
    public var avgLoad: String?
    public var avgWait: String?
    public var clubTime: String?
    public var rangeShown: String?

    public init(
        store: String,
        royaltySales: String? = nil,
        orderCount: String? = nil,
        foodVariance: String? = nil,
        eadt: String? = nil,
        singlesPct: String? = nil,
        extPct: String? = nil,
        avgLoad: String? = nil,
        avgWait: String? = nil,
        clubTime: String? = nil,
        rangeShown: String? = nil
    ) {
        self.store = store
        self.royaltySales = royaltySales
        self.orderCount = orderCount
        self.foodVariance = foodVariance
        self.eadt = eadt
        self.singlesPct = singlesPct
        self.extPct = extPct
        self.avgLoad = avgLoad
        self.avgWait = avgWait
        self.clubTime = clubTime
        self.rangeShown = rangeShown
    }
}

public struct LoadAndGoFooters: Equatable, Sendable {
    public var store: String
    public var actualInsiders: String?
    public var actualDrivers: String?

    public init(store: String, actualInsiders: String? = nil, actualDrivers: String? = nil) {
        self.store = store
        self.actualInsiders = actualInsiders
        self.actualDrivers = actualDrivers
    }

    public var hoursSum: Double? {
        guard let insiders = ReportNumber.parse(actualInsiders),
              let drivers = ReportNumber.parse(actualDrivers)
        else {
            return nil
        }
        return insiders + drivers
    }
}

public enum KeysDateScope: Equatable, Sendable {
    case latestDate
    case weekToDate
    case periodWeeksToDate
    case custom(Date)

    public var optionName: String {
        switch self {
        case .latestDate: return "BusLatest"
        case .weekToDate: return "BusWTD"
        case .periodWeeksToDate: return "BusPTD"
        case .custom: return "BusCustom"
        }
    }

    /// Visible `#date-selection` labels from the Keys capture.
    public var selectionLabel: String {
        switch self {
        case .latestDate: return "Latest Date"
        case .weekToDate: return "Week to Date"
        case .periodWeeksToDate: return "Period Weeks to Date"
        case .custom: return "Custom"
        }
    }

    public var dayLabel: String {
        switch self {
        case .latestDate: return "Latest Date"
        case .weekToDate: return "Week to Date"
        case .periodWeeksToDate: return "Period Weeks to Date"
        case .custom(let day): return ReportCalendar.shortDay(day)
        }
    }

    public var customDay: Date? {
        if case .custom(let day) = self { return day }
        return nil
    }
}

public struct KeysGridInspect: Equatable, Sendable {
    public var bytes: Int
    public var looksLikeCallback: Bool
    public var dataRows: Int
    public var headers: Int
    public var storeMatched: Bool
    public var selectedDate: String
}

public enum KeysReportParse {
    private static func firstSelect(_ html: String, idOrName: String) -> String? {
        let pattern = #"<select\b([^>]*)>([\s\S]*?)</select>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in regex.matches(in: html, options: [], range: range) {
            guard let attrRange = Range(match.range(at: 1), in: html),
                  let bodyRange = Range(match.range(at: 2), in: html)
            else { continue }
            let attrs = String(html[attrRange])
            if attrs.contains("id=\"\(idOrName)\"") || attrs.contains("name=\"\(idOrName)\"") || attrs.contains("id='\(idOrName)'") || attrs.contains("name='\(idOrName)'") {
                return String(html[bodyRange])
            }
        }
        return nil
    }

    private static func selectedOptionText(_ selectBody: String) -> String? {
        let pattern = #"<option\b([^>]*)>([\s\S]*?)</option>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(selectBody.startIndex..<selectBody.endIndex, in: selectBody)
        for match in regex.matches(in: selectBody, options: [], range: range) {
            guard let attrRange = Range(match.range(at: 1), in: selectBody),
                  let textRange = Range(match.range(at: 2), in: selectBody)
            else { continue }
            let attrs = String(selectBody[attrRange]).lowercased()
            guard attrs.contains("selected") else { continue }
            return String(selectBody[textRange])
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }
    public static func summaryRow(from html: String, expectedStore: String) -> KeysSummaryRow? {
        let grid = DXGrid.parse(html)
        guard let storeIndex = grid.headers.firstIndex(of: "Store") else { return nil }
        guard let row = grid.rows.first(where: { storeIndex < $0.count && $0[storeIndex] == expectedStore }) else {
            return nil
        }
        func cell(_ names: [String]) -> String? {
            for name in names {
                if let index = grid.headers.firstIndex(of: name), index < row.count {
                    let value = row[index]
                    return value.isEmpty ? nil : value
                }
            }
            return nil
        }
        return KeysSummaryRow(
            store: row[storeIndex],
            royaltySales: cell(["Royalty Sales (Tot)", "Royalty Sales"]),
            orderCount: cell(["Order Count"]),
            foodVariance: cell(["Food Variance"]),
            eadt: cell(["eADT"]),
            singlesPct: cell(["% of Orders in Singles"]),
            extPct: cell(["% of Est Extreme Deliveries"]),
            avgLoad: cell(["Avg Order Load Time"]),
            avgWait: cell(["Avg Wait Time"]),
            clubTime: cell(["Club Time"]),
            rangeShown: rangeShown(in: html)
        )
    }

    public static func shownStore(from html: String) -> String? {
        let grid = DXGrid.parse(html)
        guard let storeIndex = grid.headers.firstIndex(of: "Store") else { return nil }
        return grid.rows.first.flatMap { storeIndex < $0.count ? $0[storeIndex] : nil }
    }

    public static func loadAndGoFooters(from html: String, expectedStore: String) -> LoadAndGoFooters? {
        let grid = DXGrid.parse(html)
        let insiders = footerValue(grid, header: "Actual Insiders")
        let drivers = footerValue(grid, header: "Actual Del Expert")
        if insiders == nil && drivers == nil && shownStore(from: html) != expectedStore {
            return nil
        }
        return LoadAndGoFooters(
            store: shownStore(from: html) ?? expectedStore,
            actualInsiders: insiders,
            actualDrivers: drivers
        )
    }

    public static func selectedDateOption(in html: String) -> String {
        let known = [
            "Latest Date",
            "Week to Date",
            "Last Week",
            "Period Weeks to Date",
            "Last Period",
            "Quarter Weeks to Date",
            "Last Quarter",
            "Year Weeks to Date",
            "Custom",
        ]
        guard let select = firstSelect(html, idOrName: "date-selection") else { return "none" }
        if let selected = selectedOptionText(select) {
            return known.contains(selected) ? selected : "other"
        }
        return "none"
    }

    public static func metricCellsAreEmpty(_ row: KeysSummaryRow) -> Bool {
        let values = [row.extPct, row.avgLoad, row.avgWait, row.clubTime, row.singlesPct]
        return values.allSatisfy { value in
            guard let value else { return true }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty || trimmed == "-" || trimmed == "–" || trimmed == "—"
        }
    }

    /// The report's own range from the grid or callback reply. Nil means the reply did not say which day it is.
    /// Dates elsewhere on the page, including a Printed line, are ignored.
    public static func reportDateRange(in reply: String) -> String? {
        if let params = lastParams(in: reply), let range = dateRange(in: params) {
            return range
        }
        if let owned = elementText(reply, id: "report-date-range"), let range = dateRange(in: owned) ?? singleDate(in: owned) {
            return range
        }
        if let gridRange = rangeBesideGrid(in: reply) {
            return gridRange
        }
        return nil
    }

    public static func shownDateLabel(in html: String) -> String? {
        reportDateRange(in: html)
    }

    private static func lastParams(in reply: String) -> String? {
        let pattern = #"cpDPZ_PWR_GRID_LASTPARAMS['\"]?\s*[:=]\s*['\"]([^'\"]+)['\"]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(reply.startIndex..<reply.endIndex, in: reply)
        guard let match = regex.firstMatch(in: reply, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: reply)
        else { return nil }
        return String(reply[valueRange])
    }

    private static func elementText(_ html: String, id: String) -> String? {
        let pattern = #"id=[\"']\#(id)[\"'][^>]*>([\s\S]*?)</"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: html)
        else { return nil }
        return String(html[valueRange])
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func rangeBesideGrid(in reply: String) -> String? {
        guard let table = reply.range(of: "id=\"ASPxGridViewMainReport\"", options: .caseInsensitive)
                ?? reply.range(of: "id='ASPxGridViewMainReport'", options: .caseInsensitive)
        else { return nil }
        let before = String(reply[..<table.lowerBound])
        let lines = before
            .replacingOccurrences(of: "<[^>]+>", with: "\n", options: .regularExpression)
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.lowercased().hasPrefix("printed") }
        for line in lines.reversed() {
            if let range = dateRange(in: line) ?? singleDate(in: line) {
                return range
            }
        }
        return nil
    }

    private static func dateRange(in text: String) -> String? {
        let patterns = [
            #"\d{1,2}/\d{1,2}/\d{4}\s*[:–-]\s*\d{1,2}/\d{1,2}/\d{4}"#,
            #"\d{1,2}/\d{1,2}\s*[–-]\s*\d{1,2}/\d{1,2}"#,
            #"[A-Za-z]{3}\s+\d{1,2}/\d{1,2}\s*[–-]\s*[A-Za-z]{3}\s+\d{1,2}/\d{1,2}"#,
        ]
        for pattern in patterns {
            if let match = text.range(of: pattern, options: .regularExpression) {
                return String(text[match]).replacingOccurrences(of: " ", with: "")
            }
        }
        return nil
    }

    private static func singleDate(in text: String) -> String? {
        guard let match = text.range(of: #"\d{1,2}/\d{1,2}/\d{4}"#, options: .regularExpression) else { return nil }
        return String(text[match])
    }

    public static func shownDatesMatch(label: String, scope: KeysDateScope, day: Date) -> Bool {
        let shown = dates(in: label, year: ReportCalendar.calendar.component(.year, from: day))
        guard !shown.isEmpty else { return true }
        switch scope {
        case .latestDate, .custom:
            return shown.allSatisfy { sameDay($0, day) } || (shown.count == 1 && sameDay(shown[0], day))
        case .weekToDate:
            let monday = ReportCalendar.mondayOfWeek(containing: day)
            guard let first = shown.first, let last = shown.last else { return false }
            return sameDay(first, monday) && sameDay(last, day)
        case .periodWeeksToDate:
            guard let last = shown.last else { return false }
            return ReportCalendar.startOfDay(last) <= ReportCalendar.startOfDay(day)
        }
    }

    private static func dates(in label: String, year: Int) -> [Date] {
        let pattern = #"(\d{1,2})/(\d{1,2})(?:/(\d{4}))?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(label.startIndex..<label.endIndex, in: label)
        return regex.matches(in: label, options: [], range: range).compactMap { match in
            guard let monthRange = Range(match.range(at: 1), in: label),
                  let dayRange = Range(match.range(at: 2), in: label),
                  let month = Int(label[monthRange]),
                  let day = Int(label[dayRange])
            else { return nil }
            var parts = DateComponents()
            parts.month = month
            parts.day = day
            if match.range(at: 3).location != NSNotFound, let yearRange = Range(match.range(at: 3), in: label) {
                parts.year = Int(label[yearRange])
            } else {
                parts.year = year
            }
            return ReportCalendar.calendar.date(from: parts)
        }
    }

    private static func sameDay(_ left: Date, _ right: Date) -> Bool {
        ReportCalendar.isoDate(left) == ReportCalendar.isoDate(right)
    }

    public static func gridInspect(_ html: String, expectedStore: String) -> KeysGridInspect {
        let grid = DXGrid.parse(html)
        let storeIndex = grid.headers.firstIndex(of: "Store")
        let matched = grid.rows.contains { row in
            if let storeIndex, storeIndex < row.count, row[storeIndex] == expectedStore { return true }
            return row.contains(expectedStore) || row.contains("sr_\(expectedStore)")
        }
        let callback = html.contains("dxgv") || html.contains("/*DX*/") || html.contains("dxCallback")
        return KeysGridInspect(
            bytes: html.utf8.count,
            looksLikeCallback: callback,
            dataRows: grid.rows.count,
            headers: grid.headers.count,
            storeMatched: matched,
            selectedDate: selectedDateOption(in: html)
        )
    }

    public static func rangeShown(in html: String) -> String? {
        guard let range = reportDateRange(in: html) else { return nil }
        if range.contains("-") || range.contains("–") || range.contains(":") {
            return range
        }
        return nil
    }

    private static func footerValue(_ grid: DXGrid, header: String) -> String? {
        guard let index = grid.headers.firstIndex(of: header) else { return nil }
        for row in grid.footers {
            if index < row.count {
                let value = row[index]
                if !value.isEmpty { return value }
            }
        }
        return nil
    }
}

struct DXGrid {
    var headers: [String]
    var rows: [[String]]
    var footers: [[String]]

    static func parse(_ html: String) -> DXGrid {
        DXGrid(
            headers: cells(html, pattern: #"class="[^"]*dxgvHeader[^"]*"[^>]*>(.*?)</t[dh]>"#),
            rows: rows(html, rowClass: "dxgvDataRow"),
            footers: rows(html, rowClass: "dxgvFooter") + footerRow(html)
        )
    }

    private static func footerRow(_ html: String) -> [[String]] {
        guard let range = html.range(of: "DXFooterRow") ?? html.range(of: "dxgvFooter") else { return [] }
        let tail = String(html[range.lowerBound...])
        let end = tail.range(of: "</table>")?.lowerBound ?? tail.endIndex
        let block = String(tail[..<end])
        let values = cells(block, pattern: #"class="[^"]*dxgv[^"]*"[^>]*>(.*?)</t[dh]>"#)
        return values.isEmpty ? [] : [values]
    }

    private static func rows(_ html: String, rowClass: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(
            pattern: "\(NSRegularExpression.escapedPattern(for: rowClass))[\\s\\S]*?</tr>",
            options: [.caseInsensitive]
        ) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return regex.matches(in: html, options: [], range: range).compactMap { match in
            guard let rowRange = Range(match.range, in: html) else { return nil }
            let values = cells(String(html[rowRange]), pattern: #"class="[^"]*dxgv[^"]*"[^>]*>(.*?)</td>"#)
            return values.isEmpty ? nil : values
        }
    }

    private static func cells(_ html: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var values = regex.matches(in: html, options: [], range: range).compactMap { match -> String? in
            guard match.numberOfRanges > 1, let inner = Range(match.range(at: 1), in: html) else { return nil }
            return String(html[inner])
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&nbsp;", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        while values.last?.isEmpty == true {
            values.removeLast()
        }
        return values
    }
}
