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
    public var storeCellShape: String
    public var headerHits: String
    public var matchedRowKind: String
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
        guard let match = matchedDataRow(grid, expectedStore: expectedStore) else { return nil }
        let row = match.cells
        func cell(_ name: String) -> String? {
            guard let index = headerIndex(grid.headers, name), index < row.count else { return nil }
            let value = normalizeCell(row[index])
            return value.isEmpty ? nil : value
        }
        return KeysSummaryRow(
            store: expectedStore,
            royaltySales: cell("Royalty Sales (Tot)") ?? cell("Royalty Sales"),
            orderCount: cell("Order Count"),
            foodVariance: cell("Food Variance"),
            eadt: cell("eADT"),
            singlesPct: cell("% of Orders in Singles"),
            extPct: cell("% of Est Extreme Deliveries"),
            avgLoad: cell("Avg Order Load Time"),
            avgWait: cell("Avg Wait Time"),
            clubTime: cell("Club Time"),
            rangeShown: rangeShown(in: html)
        )
    }

    public static func shownStore(from html: String) -> String? {
        let grid = DXGrid.parse(html)
        guard let storeIndex = headerIndex(grid.headers, "Store") else { return nil }
        for (index, row) in grid.rows.enumerated() {
            let htmlRow = index < grid.rowHTML.count ? grid.rowHTML[index] : ""
            if isFooterLabel(row) { continue }
            guard storeIndex < row.count else { continue }
            if let number = storeNumber(in: row[storeIndex]) {
                return number
            }
            if htmlRow.contains("sr_") {
                return storeNumber(in: htmlRow)
            }
        }
        return nil
    }

    static func normalizeCell(_ text: String) -> String {
        text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func storeCellMatches(_ cell: String, store: String) -> Bool {
        let text = normalizeCell(cell)
        let pattern = "^#?\(NSRegularExpression.escapedPattern(for: store))\\b"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    static func rowMatchesStore(cells: [String], html: String, headers: [String], store: String) -> Bool {
        if isFooterLabel(cells) { return false }
        if let storeIndex = headerIndex(headers, "Store"), storeIndex < cells.count, storeCellMatches(cells[storeIndex], store: store) {
            return true
        }
        return html.contains("sr_\(store)")
    }

    private static func matchedDataRow(_ grid: DXGrid, expectedStore: String) -> (cells: [String], html: String)? {
        for (index, row) in grid.rows.enumerated() {
            let html = index < grid.rowHTML.count ? grid.rowHTML[index] : ""
            if rowMatchesStore(cells: row, html: html, headers: grid.headers, store: expectedStore) {
                return (row, html)
            }
        }
        return nil
    }

    private static func headerIndex(_ headers: [String], _ name: String) -> Int? {
        headers.firstIndex { normalizeCell($0) == name }
    }

    private static func isFooterLabel(_ cells: [String]) -> Bool {
        let text = cells.map(normalizeCell).joined(separator: " ")
        return text.localizedCaseInsensitiveContains("Current stores") || text.localizedCaseInsensitiveContains("Same stores")
    }

    private static func storeNumber(in text: String) -> String? {
        let normalized = normalizeCell(text)
        guard let match = normalized.range(of: #"#?(\d+)\b"#, options: .regularExpression) else { return nil }
        return String(normalized[match]).replacingOccurrences(of: "#", with: "")
    }

    static func storeCellShape(_ text: String) -> String {
        String(normalizeCell(text).map { character in
            if character.isNumber { return "9" }
            if character.isLetter { return character.isUppercase ? "A" : "a" }
            return character
        })
    }

    static func metricHeaderHits(_ headers: [String]) -> String {
        let names = [
            ("Ext", "% of Est Extreme Deliveries"),
            ("Load", "Avg Order Load Time"),
            ("Wait", "Avg Wait Time"),
            ("Club", "Club Time"),
            ("Sing", "% of Orders in Singles"),
        ]
        return names.map { label, header in
            if let index = headerIndex(headers, header) {
                return "\(label) \(index)"
            }
            return "\(label) missing"
        }.joined(separator: " ")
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

    /// The report's own range. Only LASTPARAMS and #report-date-range count.
    public static func reportDateRange(in reply: String) -> String? {
        reportDateMatch(in: reply).range
    }

    public static func reportDateMatch(in reply: String) -> (range: String?, source: String) {
        if let params = lastParams(in: reply), let range = dateRange(in: params) ?? singleDate(in: params) {
            return (range, "LASTPARAMS")
        }
        if let owned = elementText(reply, id: "report-date-range"), let range = dateRange(in: owned) ?? singleDate(in: owned) {
            return (range, "report-date-range")
        }
        return (nil, "none")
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
        let match = matchedDataRow(grid, expectedStore: expectedStore)
        let storeIndex = headerIndex(grid.headers, "Store")
        let shapeSource: String
        if let match, let storeIndex, storeIndex < match.cells.count {
            shapeSource = match.cells[storeIndex]
        } else if let storeIndex, let first = grid.rows.first, storeIndex < first.count {
            shapeSource = first[storeIndex]
        } else {
            shapeSource = ""
        }
        let footerHit = grid.footers.contains { row in
            isFooterLabel(row) || row.contains(where: { normalizeCell($0).contains(expectedStore) })
        } || grid.rows.contains { isFooterLabel($0) }
        let kind: String
        if match != nil {
            kind = "data"
        } else if footerHit {
            kind = "footer"
        } else {
            kind = "none"
        }
        let callback = html.contains("dxgv") || html.contains("/*DX*/") || html.contains("dxCallback")
        return KeysGridInspect(
            bytes: html.utf8.count,
            looksLikeCallback: callback,
            dataRows: grid.rows.count,
            headers: grid.headers.count,
            storeMatched: match != nil,
            selectedDate: selectedDateOption(in: html),
            storeCellShape: storeCellShape(shapeSource),
            headerHits: metricHeaderHits(grid.headers),
            matchedRowKind: kind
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
    var rowHTML: [String]
    var footers: [[String]]

    static func parse(_ html: String) -> DXGrid {
        let parsedRows = rowBlocks(html, rowClass: "dxgvDataRow")
        return DXGrid(
            headers: cells(html, pattern: #"class="[^"]*dxgvHeader[^"]*"[^>]*>(.*?)</t[dh]>"#),
            rows: parsedRows.map(\.cells),
            rowHTML: parsedRows.map(\.html),
            footers: rows(html, rowClass: "dxgvFooter") + footerRow(html)
        )
    }

    private static func rowBlocks(_ html: String, rowClass: String) -> [(cells: [String], html: String)] {
        guard let regex = try? NSRegularExpression(
            pattern: "\(NSRegularExpression.escapedPattern(for: rowClass))[\\s\\S]*?</tr>",
            options: [.caseInsensitive]
        ) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return regex.matches(in: html, options: [], range: range).compactMap { match in
            guard let rowRange = Range(match.range, in: html) else { return nil }
            let block = String(html[rowRange])
            let values = cells(block, pattern: #"class="[^"]*dxgv[^"]*"[^>]*>(.*?)</td>"#)
            return values.isEmpty ? nil : (values, block)
        }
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
            return KeysReportParse.normalizeCell(String(html[inner]))
        }
        while values.last?.isEmpty == true {
            values.removeLast()
        }
        return values
    }
}
