import Foundation

public enum P4ClubTimeRenderer {
    public static func render(_ report: P4ClubTimeReport, widthDots: Int) throws -> RenderedReceipt {
        let width = try ReceiptWidth.validate(widthDots)
        let extraFooter = max(0, report.footerLines.count - 5)
        let height = ReportScale.px(extraFooter == 0 ? 1358 : 1358 + extraFooter * 26 + 12, width: width)
        let canvas = try ReportCanvas(width: width, height: max(height, 400), fontPx: ReportScale.font(22, width: width))
        var layout: [LaidOutLine] = []

        func s(_ value: Int) -> Int { ReportScale.px(value, width: width) }
        func f(_ value: Float) -> Float { ReportScale.font(value, width: width) }

        canvas.drawCentered("Club Time Report", centerX: width / 2, centerY: s(42), fontPx: f(40))
        canvas.drawCentered("Store \(report.store) · PWR Keys Summary", centerX: width / 2, centerY: s(84), fontPx: f(23))
        layout.append(LaidOutLine(source: "Club Time Report", wrapped: ["Club Time Report"], inkMinX: 0, inkMaxX: width, inkMinY: 0, inkMaxY: s(50)))
        layout.append(LaidOutLine(source: "Store \(report.store) · PWR Keys Summary", wrapped: ["Store \(report.store) · PWR Keys Summary"], inkMinX: 0, inkMaxX: width, inkMinY: s(70), inkMaxY: s(96)))

        canvas.drawCentered("LAST WEEK", centerX: width / 2, centerY: s(127), fontPx: f(26))
        drawTable(canvas, rows: report.lastWeek, top: s(148), width: width, layout: &layout)
        canvas.drawCentered("THIS WEEK", centerX: width / 2, centerY: s(695), fontPx: f(26))
        drawTable(canvas, rows: report.thisWeek, top: s(716), width: width, layout: &layout)

        let footer = report.footerLines
        for (index, line) in footer.enumerated() {
            let y = s(1250 + index * 26)
            canvas.drawCentered(line, centerX: width / 2, centerY: y, fontPx: f(18))
            layout.append(LaidOutLine(source: line, wrapped: [line], inkMinX: 0, inkMaxX: width, inkMinY: y - 8, inkMaxY: y + 8))
        }
        return canvas.finish(layout: layout)
    }

    private static func drawTable(
        _ canvas: ReportCanvas,
        rows: [P4DayRow],
        top: Int,
        width: Int,
        layout: inout [LaidOutLine]
    ) {
        func s(_ value: Int) -> Int { ReportScale.px(value, width: width) }
        func f(_ value: Float) -> Float { ReportScale.font(value, width: width) }

        let xs = [10, 118, 207, 297, 386, 476, 564].map(s)
        let thicknesses = [3, 2, 2, 2, 2, 2, 3].map { max(1, s($0)) }
        let rowHeights = [68, 63, 62, 62, 62, 62, 62, 61].map(s)
        var ys = [top]
        for height in rowHeights {
            ys.append(ys.last! + height)
        }
        let tableBottom = ys.last!

        for (index, x) in xs.enumerated() {
            canvas.fillRect(x: x, y: top, width: thicknesses[index], height: tableBottom - top, black: true)
        }
        for (index, y) in ys.enumerated() {
            let thickness = index == 1 ? max(1, s(4)) : max(1, s(3))
            canvas.fillRect(x: xs[0], y: y, width: xs.last! + thicknesses.last! - xs[0], height: thickness, black: true)
        }

        let headers = [("Day", ""), ("Ext", "<25%"), ("Load", "<8m"), ("Wait", "<6m"), ("Club", "<14m"), ("Sing", ">60%")]
        for (index, header) in headers.enumerated() {
            let left = xs[index] + thicknesses[index]
            let right = xs[index + 1]
            let mid = (left + right) / 2
            canvas.drawCentered(header.0, centerX: mid, centerY: top + s(24), fontPx: f(20))
            if !header.1.isEmpty {
                canvas.drawCentered(header.1, centerX: mid, centerY: top + s(48), fontPx: f(16))
            }
        }

        for (rowIndex, row) in rows.enumerated() {
            let rowTop = ys[rowIndex + 1]
            let rowBottom = ys[rowIndex + 2]
            let midY = (rowTop + rowBottom) / 2
            let dayLeft = xs[0] + thicknesses[0]
            let dayRight = xs[1]
            canvas.drawCentered(ReportCalendar.weekdayShort(row.date), centerX: (dayLeft + dayRight) / 2, centerY: midY - s(10), fontPx: f(22))
            canvas.drawCentered(ReportCalendar.monthDay(row.date), centerX: (dayLeft + dayRight) / 2, centerY: midY + s(12), fontPx: f(16))

            var cellTexts: [String] = [row.label]
            for (metric, cell) in row.cells.enumerated() {
                let leftLine = xs[metric + 1]
                let rightLine = xs[metric + 2]
                let fillLeft = leftLine + thicknesses[metric + 1]
                let fillRight = metric == 4 ? rightLine + thicknesses[metric + 2] : rightLine
                let text: String
                let missed: Bool
                switch cell {
                case .met(let value):
                    text = value
                    missed = false
                case .missed(let value):
                    text = value
                    missed = true
                case .notInYet:
                    text = "–"
                    missed = false
                case .unreadable:
                    text = "?"
                    missed = false
                }
                if missed {
                    canvas.fillRect(
                        x: fillLeft,
                        y: rowTop + max(1, s(3)),
                        width: max(1, fillRight - fillLeft - 1),
                        height: max(1, rowBottom - rowTop - max(1, s(3))),
                        black: true
                    )
                }
                let maxWidth = max(8, fillRight - fillLeft - s(6))
                let size = canvas.fittedFont(text, maxWidth: maxWidth, start: f(26), minimum: f(16))
                canvas.drawCentered(text, centerX: (fillLeft + fillRight) / 2, centerY: midY, fontPx: size, white: missed)
                cellTexts.append(cellLabel(cell))
            }
            layout.append(LaidOutLine(source: cellTexts.joined(separator: " | "), wrapped: cellTexts, inkMinX: xs[0], inkMaxX: xs.last!, inkMinY: rowTop, inkMaxY: rowBottom))
        }
    }

    public static func cellLabel(_ cell: P4CellKind) -> String {
        switch cell {
        case .met(let value): return "W \(value)"
        case .missed(let value): return "B \(value)"
        case .notInYet: return "–"
        case .unreadable: return "? ?"
        }
    }
}
