import Foundation

/// One DevExpress grid parser for Sales, Keys, Load and Go, and Real Time Labor.
public struct DXParsedGrid: Equatable, Sendable {
    public var headers: [String]
    public var rows: [[String]]
    public var rowHTML: [String]
    public var footers: [[String]]
    public var rawRows: [[String]]
}

public enum DXGridParser {
    public static func parse(
        _ reply: String,
        headerClass: String = "dxgvHeader",
        rowClass: String = "dxgvDataRow",
        cellClass: String = "dxgv"
    ) -> DXParsedGrid {
        let html = KeysReportParse.decodedReply(reply).html
        let headers = headerCells(html, headerClass: headerClass)
        let data = rowBlocks(html, rowClass: rowClass)
        let footerBlocks = rowBlocks(html, rowClass: "dxgvFooter")
        let storeIndex = headers.firstIndex { KeysReportParse.normalizeCell($0).range(of: "Store", options: .caseInsensitive) != nil } ?? 0
        return DXParsedGrid(
            headers: headers,
            rows: data.map { align($0.cells, headerCount: headers.count, storeIndex: storeIndex) },
            rowHTML: data.map(\.html),
            footers: footerBlocks.map { align($0.cells, headerCount: headers.count, storeIndex: storeIndex) },
            rawRows: data.map(\.cells)
        )
    }

    public static func cell(in row: [String], headers: [String], names: [String]) -> String? {
        for name in names {
            if let index = headers.firstIndex(where: { KeysReportParse.normalizeCell($0).caseInsensitiveCompare(name) == .orderedSame }),
               index < row.count
            {
                return row[index]
            }
        }
        for name in names {
            if let index = headers.firstIndex(where: { KeysReportParse.normalizeCell($0).localizedCaseInsensitiveContains(name) }),
               index < row.count
            {
                return row[index]
            }
        }
        return nil
    }

    public static func align(_ cells: [String], headerCount: Int, storeIndex: Int) -> [String] {
        KeysReportParse.alignedCells(cells, headerCount: headerCount, storeIndex: storeIndex)
    }

    private static func headerCells(_ html: String, headerClass: String) -> [String] {
        if let headerRow = rowBlocks(html, rowClass: "DXHeadersRow").first {
            let texts = headerRow.cells.map(headerText)
            if texts.contains(where: { !$0.isEmpty }) {
                return texts
            }
        }
        guard let regex = try? NSRegularExpression(
            pattern: #"<(?:td|th)\b[^>]*class=["'][^"']*\#(headerClass)[^"']*["'][^>]*>"#,
            options: [.caseInsensitive]
        ) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var headers: [String] = []
        var consumed = html.startIndex
        for match in regex.matches(in: html, options: [], range: range) {
            guard let tag = Range(match.range, in: html), tag.lowerBound >= consumed else { continue }
            let tail = String(html[tag.lowerBound...])
            guard let cell = topLevelCells(tail).first else { continue }
            headers.append(cell)
            if let close = html.range(of: "</td>", options: .caseInsensitive, range: tag.upperBound..<html.endIndex) {
                consumed = close.upperBound
            }
        }
        return headers
    }

    private static func headerText(_ raw: String) -> String {
        KeysReportParse.normalizeCell(raw)
    }

    private static func rowBlocks(_ html: String, rowClass: String) -> [(cells: [String], html: String)] {
        guard let regex = try? NSRegularExpression(
            pattern: "<tr\\b[^>]*\(NSRegularExpression.escapedPattern(for: rowClass))[\\s\\S]*?</tr>",
            options: [.caseInsensitive]
        ) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return regex.matches(in: html, options: [], range: range).compactMap { match in
            guard let rowRange = Range(match.range, in: html) else { return nil }
            let block = String(html[rowRange])
            return (topLevelCells(block), block)
        }
    }

    /// Keep every top-level cell, including an empty one, so later columns do not shift.
    static func topLevelCells(_ html: String) -> [String] {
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
}
