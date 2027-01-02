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
    public var dataCells: Int = 0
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
        let row = alignedCells(match.cells, headerCount: grid.headers.count, storeIndex: headerIndex(grid.headers, "Store") ?? 0)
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
        for (index, row) in grid.rows.enumerated() {
            let htmlRow = index < grid.rowHTML.count ? grid.rowHTML[index] : ""
            if isFooterLabel(row) { continue }
            let storeCell = storeCellText(row, headers: grid.headers)
            if storeCellMatches(storeCell, store: storeNumber(in: storeCell) ?? "") {
                return storeNumber(in: storeCell)
            }
            if let number = storeNumber(in: storeCell), storeCellMatches(storeCell, store: number) {
                return number
            }
            if let token = scopeToken(in: htmlRow) {
                return token
            }
        }
        return nil
    }

    static func storeCellText(_ cells: [String], headers: [String]) -> String {
        let storeIndex = headerIndex(headers, "Store") ?? 0
        let aligned = alignedCells(cells, headerCount: headers.count, storeIndex: storeIndex)
        if storeIndex < aligned.count {
            return aligned[storeIndex]
        }
        return aligned.first ?? ""
    }

    /// If a data row has more cells than headers, drop leading indicator or hidden cells until the counts match.
    /// The Store cell is then the first remaining data cell. Header index N maps to that aligned cell N.
    static func alignedCells(_ cells: [String], headerCount: Int, storeIndex: Int = 0) -> [String] {
        alignedRow(cells, headerCount: headerCount, storeIndex: storeIndex) ?? []
    }

    /// Align on the Store header and the data cell that passes the 078 store matcher.
    /// A short header row is not padded or trimmed into a guessed alignment.
    static func alignedRow(_ cells: [String], headerCount: Int, storeIndex: Int) -> [String]? {
        guard headerCount > 0, storeIndex >= 0, storeIndex < headerCount else { return nil }
        if let anchor = cells.firstIndex(where: { looksLikeStoreCell($0) }) {
            let leading = anchor - storeIndex
            guard leading >= 0, cells.count - leading == headerCount else { return nil }
            return Array(cells[leading..<(leading + headerCount)])
        }
        guard cells.count == headerCount else { return nil }
        return cells
    }

    static func looksLikeStoreCell(_ text: String) -> Bool {
        let normalized = normalizeCell(text)
        guard let number = storeNumber(in: normalized), number.count >= 4 else { return false }
        return storeCellMatches(normalized, store: number)
    }

    static func normalizeCell(_ text: String) -> String {
        text.replacingOccurrences(of: #"<br\s*/?>"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\\r", with: " ")
            .replacingOccurrences(of: "\\n", with: " ")
            .replacingOccurrences(of: "\\t", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Unwrap a callback envelope and decode JS string escapes. Plain HTML is returned unchanged.
    public static func decodedReply(_ reply: String) -> (html: String, unwrapped: Bool, decoded: Bool) {
        var text = reply
        var unwrapped = false
        if let marker = text.range(of: "/*DX*/") {
            text = String(text[marker.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasPrefix("("), text.hasSuffix(")") {
                text = String(text.dropFirst().dropLast())
            }
            unwrapped = true
            if let extracted = extractResultString(text) {
                text = extracted
            }
        }
        let decoded = decodeJSString(text)
        return (decoded, unwrapped, decoded != text)
    }

    private static func extractResultString(_ text: String) -> String? {
        for key in ["result", "html"] {
            let pattern = "['\\\"]\(key)['\\\"]\\s*:\\s*(['\\\"])"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            guard let match = regex.firstMatch(in: text, options: [], range: range),
                  let quoteRange = Range(match.range(at: 1), in: text)
            else { continue }
            let quote = Character(String(text[quoteRange]))
            var index = text.index(after: quoteRange.lowerBound)
            var value = ""
            var escaped = false
            while index < text.endIndex {
                let character = text[index]
                if escaped {
                    value.append("\\")
                    value.append(character)
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == quote {
                    return value
                } else {
                    value.append(character)
                }
                index = text.index(after: index)
            }
        }
        return nil
    }

    static func decodeJSString(_ text: String) -> String {
        var output = ""
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            guard character == "\\" else {
                output.append(character)
                index = text.index(after: index)
                continue
            }
            let next = text.index(after: index)
            guard next < text.endIndex else {
                output.append(character)
                break
            }
            let escaped = text[next]
            switch escaped {
            case "\"", "'", "\\", "/":
                output.append(escaped)
                index = text.index(after: next)
            case "n":
                output.append("\n")
                index = text.index(after: next)
            case "r":
                output.append("\r")
                index = text.index(after: next)
            case "t":
                output.append("\t")
                index = text.index(after: next)
            case "u":
                let hexStart = text.index(after: next)
                if let hexEnd = text.index(hexStart, offsetBy: 4, limitedBy: text.endIndex),
                   let value = UInt32(text[hexStart..<hexEnd], radix: 16),
                   let scalar = UnicodeScalar(value) {
                    output.append(Character(scalar))
                    index = hexEnd
                } else {
                    output.append(escaped)
                    index = next
                }
            default:
                output.append(escaped)
                index = text.index(after: next)
            }
        }
        return output
    }

    public static func replyHasNoStoreData(_ reply: String) -> Bool {
        let grid = DXGrid.parse(reply)
        if grid.rows.isEmpty { return true }
        return grid.rows.allSatisfy { row in
            let text = row.map(normalizeCell).joined(separator: " ").lowercased()
            return text.isEmpty || text.contains("no data")
        }
    }

    public static func structureDiagnostics(_ reply: String) -> String {
        let prefix = String(reply.prefix(24))
        let shape = String(prefix.map { character -> Character in
            if character.isNumber { return "9" }
            if character.isLetter { return character.isUppercase ? "A" : "a" }
            return character
        })
        let decoded = decodedReply(reply)
        let grid = DXGrid.parse(reply)
        let headers = grid.headers.map { header -> String in
            if c4Columns.contains(where: { $0.caseInsensitiveCompare(header) == .orderedSame }) {
                return header
            }
            return storeCellShape(header)
        }.joined(separator: "|")
        let raw = DXGridParser.parse(reply).rawRows.first ?? []
        let aligned = alignedCells(raw, headerCount: grid.headers.count)
        let leading = max(0, raw.count - aligned.count)
        let store = storeCellText(raw, headers: grid.headers)
        return "envelope \(shape) unwrap \(decoded.unwrapped ? "yes" : "no") decode \(decoded.decoded ? "yes" : "no") header-cells \(grid.headers.count) headers \(headers) data-cells \(raw.count) leading-cells \(leading) store-shape \(storeCellShape(store))"
    }

    static let c4Columns = [
        "Store",
        "E",
        "Royalty Sales (Tot)",
        "Royalty Sales (Avg)",
        "PCYA",
        "Order Count",
        "Order Cnt PCYA",
        "Actual Food %",
        "Food Variance",
        "Actual Labor %",
        "Labor Variance",
        "eADT",
        "% of Orders in Singles",
        "% of Est Extreme Deliveries",
        "Avg Order Load Time",
        "Avg Wait Time",
        "Club Time",
        "Avg OTD Time",
        "cDOT %",
        "Carside OTD",
        "Cash Over / Short",
        "Last OA (US) OER (Intl)",
        "Last Self OA (US) Self OER (Intl)",
    ]

    static func storeCellMatches(_ cell: String, store: String) -> Bool {
        let text = normalizeCell(cell)
        let pattern = "^#?\(NSRegularExpression.escapedPattern(for: store))(?:\\D|$)"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    /// `sr_<store>` only as a whole token: start or non-alphanumeric before it, and a non-digit or end after it.
    static func scopeTokenMatches(_ text: String, store: String) -> Bool {
        let pattern = "(?:^|[^A-Za-z0-9])sr_\(NSRegularExpression.escapedPattern(for: store))(?:\\D|$)"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func scopeToken(in text: String) -> String? {
        guard let match = text.range(of: #"(?:^|[^A-Za-z0-9])sr_(\d+)(?:\D|$)"#, options: .regularExpression) else {
            return nil
        }
        let token = String(text[match])
        guard let digits = token.range(of: #"\d+"#, options: .regularExpression) else { return nil }
        return String(token[digits])
    }

    static func rowMatchesStore(cells: [String], html: String, headers: [String], store: String) -> Bool {
        if isFooterLabel(cells) { return false }
        let storeCell = storeCellText(cells, headers: headers)
        if storeCellMatches(storeCell, store: store) {
            return true
        }
        return scopeTokenMatches(html, store: store)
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
        headers.firstIndex { normalizeCell($0).range(of: name, options: .caseInsensitive) != nil }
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
        let html = decodedReply(reply).html
        for candidate in [reply, html] {
            if let params = lastParams(in: candidate), let range = dateRange(in: params) ?? singleDate(in: params) {
                return (range, "LASTPARAMS")
            }
            if let owned = elementText(candidate, id: "report-date-range"), let range = dateRange(in: owned) ?? singleDate(in: owned) {
                return (range, "report-date-range")
            }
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
        let shapeSource: String
        if let match {
            shapeSource = storeCellText(match.cells, headers: grid.headers)
        } else if let first = grid.rows.first {
            shapeSource = storeCellText(first, headers: grid.headers)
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
            matchedRowKind: kind,
            dataCells: (match?.cells ?? grid.rows.first ?? []).count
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
        for row in grid.footers {
            if let value = DXGridParser.cell(in: row, headers: grid.headers, names: [header]), !value.isEmpty {
                return value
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
    var rawRowCount: Int

    static func parse(_ html: String) -> DXGrid {
        let parsed = DXGridParser.parse(html)
        return DXGrid(
            headers: parsed.headers,
            rows: parsed.rows,
            rowHTML: parsed.rowHTML,
            footers: parsed.footers,
            rawRowCount: parsed.rawRows.count
        )
    }

    private static func headerCells(_ html: String) -> [String] {
        let marked = cells(html, pattern: #"<(?:td|th)\b[^>]*class=["'][^"']*dxgvHeader[^"']*["'][^>]*>([\s\S]*?)</(?:td|th)>"#)
        if !marked.isEmpty { return marked }
        guard let table = html.range(of: "id=\"ASPxGridViewMainReport\"", options: .caseInsensitive) else { return [] }
        let tail = String(html[table.lowerBound...])
        guard let rowEnd = tail.range(of: "</tr>", options: .caseInsensitive) else { return [] }
        return topLevelCells(String(tail[..<rowEnd.lowerBound]))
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
            let values = topLevelCells(block)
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

    private static func topLevelCells(_ html: String) -> [String] {
        var cells: [String] = []
        var index = html.startIndex
        while index < html.endIndex {
            guard let open = html.range(of: "<td", options: .caseInsensitive, range: index..<html.endIndex)
                    ?? html.range(of: "<th", options: .caseInsensitive, range: index..<html.endIndex)
            else { break }
            guard let tagEnd = html.range(of: ">", range: open.upperBound..<html.endIndex) else { break }
            var depth = 1
            var cursor = tagEnd.upperBound
            var close: Range<String.Index>?
            while cursor < html.endIndex, depth > 0 {
                let nextOpen = html.range(of: "<td", options: .caseInsensitive, range: cursor..<html.endIndex)
                    ?? html.range(of: "<th", options: .caseInsensitive, range: cursor..<html.endIndex)
                let nextClose = html.range(of: "</td>", options: .caseInsensitive, range: cursor..<html.endIndex)
                    ?? html.range(of: "</th>", options: .caseInsensitive, range: cursor..<html.endIndex)
                guard let nextClose else { break }
                if let nextOpen, nextOpen.lowerBound < nextClose.lowerBound {
                    depth += 1
                    cursor = nextOpen.upperBound
                } else {
                    depth -= 1
                    if depth == 0 { close = nextClose }
                    cursor = nextClose.upperBound
                }
            }
            guard let close else { break }
            cells.append(KeysReportParse.normalizeCell(String(html[tagEnd.upperBound..<close.lowerBound])))
            index = close.upperBound
        }
        return cells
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
