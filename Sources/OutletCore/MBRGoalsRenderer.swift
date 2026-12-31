import Foundation

public enum MBRGoalsRenderer {
    public static func render(_ report: MBRGoalsDayReport, widthDots: Int) throws -> RenderedReceipt {
        let width = try ReceiptWidth.validate(widthDots)
        let rowH = ReportScale.px(48, width: width)
        let headerH = ReportScale.px(40, width: width)
        let top = ReportScale.px(120, width: width)
        let footerStart = top + headerH + rowH * report.rows.count + ReportScale.px(24, width: width)
        let height = footerStart + ReportScale.px(28, width: width) * (report.footerLines.count + 1) + ReportScale.px(24, width: width)
        let canvas = try ReportCanvas(width: width, height: height, fontPx: ReportScale.font(26, width: width))
        var layout: [LaidOutLine] = []

        func f(_ value: Float) -> Float { ReportScale.font(value, width: width) }

        canvas.drawCentered(report.title, centerX: width / 2, centerY: ReportScale.px(36, width: width), fontPx: f(40))
        canvas.drawCentered(report.subtitle, centerX: width / 2, centerY: ReportScale.px(78, width: width), fontPx: f(22))
        layout.append(LaidOutLine(source: report.title, wrapped: [report.title], inkMinX: 0, inkMaxX: width, inkMinY: 0, inkMaxY: 50))
        layout.append(LaidOutLine(source: report.subtitle, wrapped: [report.subtitle], inkMinX: 0, inkMaxX: width, inkMinY: 60, inkMaxY: 96))

        let xs = [
            ReportScale.px(12, width: width),
            ReportScale.px(160, width: width),
            ReportScale.px(320, width: width),
            ReportScale.px(470, width: width),
            ReportScale.px(564, width: width),
        ]
        let tableBottom = top + headerH + rowH * report.rows.count
        for x in xs {
            canvas.fillRect(x: x, y: top, width: max(2, ReportScale.px(3, width: width)), height: tableBottom - top, black: true)
        }
        canvas.fillRect(x: xs[0], y: top, width: xs.last! - xs[0], height: max(2, ReportScale.px(3, width: width)), black: true)
        canvas.fillRect(x: xs[0], y: top + headerH, width: xs.last! - xs[0], height: max(2, ReportScale.px(3, width: width)), black: true)
        canvas.fillRect(x: xs[0], y: tableBottom, width: xs.last! - xs[0], height: max(2, ReportScale.px(3, width: width)), black: true)

        let headers = ["Metric", "Actual", "Goal", "Met"]
        for (index, header) in headers.enumerated() {
            let mid = (xs[index] + xs[index + 1]) / 2
            canvas.drawCentered(header, centerX: mid, centerY: top + headerH / 2, fontPx: f(20))
        }

        for (index, row) in report.rows.enumerated() {
            let rowTop = top + headerH + rowH * index
            let midY = rowTop + rowH / 2
            canvas.fillRect(x: xs[0], y: rowTop + rowH, width: xs.last! - xs[0], height: max(1, ReportScale.px(2, width: width)), black: true)
            canvas.drawCentered(row.kind.rawValue, centerX: (xs[0] + xs[1]) / 2, centerY: midY, fontPx: f(22))

            let actualMissed = row.missed == true
            if actualMissed {
                canvas.fillRect(
                    x: xs[1] + 3,
                    y: rowTop + 3,
                    width: xs[2] - xs[1] - 4,
                    height: rowH - 5,
                    black: true
                )
            }
            canvas.drawCentered(row.actualText, centerX: (xs[1] + xs[2]) / 2, centerY: midY, fontPx: f(22), white: actualMissed)
            canvas.drawCentered(row.goalText, centerX: (xs[2] + xs[3]) / 2, centerY: midY, fontPx: f(20))
            let metText: String
            if row.missingGoal {
                metText = "–"
            } else if row.actualText == "?" {
                metText = "?"
            } else if row.missed == true {
                metText = "Miss"
            } else {
                metText = "Met"
            }
            if row.missed == true {
                canvas.fillRect(
                    x: xs[3] + 3,
                    y: rowTop + 3,
                    width: xs[4] - xs[3] - 4,
                    height: rowH - 5,
                    black: true
                )
            }
            canvas.drawCentered(metText, centerX: (xs[3] + xs[4]) / 2, centerY: midY, fontPx: f(20), white: row.missed == true)
            let line = "\(row.kind.rawValue) \(row.actualText) \(row.goalText) \(metText)"
            layout.append(LaidOutLine(source: line, wrapped: [line], inkMinX: xs[0], inkMaxX: xs[4], inkMinY: rowTop, inkMaxY: rowTop + rowH))
        }

        for (index, line) in report.footerLines.enumerated() {
            let y = footerStart + ReportScale.px(26, width: width) * index
            canvas.drawCentered(line, centerX: width / 2, centerY: y, fontPx: f(18))
            layout.append(LaidOutLine(source: line, wrapped: [line], inkMinX: 0, inkMaxX: width, inkMinY: y - 8, inkMaxY: y + 8))
        }
        return canvas.finish(layout: layout)
    }
}
