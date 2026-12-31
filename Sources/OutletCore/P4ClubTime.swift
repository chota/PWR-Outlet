import Foundation

public enum P4CellKind: Equatable, Sendable {
    case met(String)
    case missed(String)
    case notInYet
    case unreadable
}

public struct P4DayRow: Equatable, Sendable {
    public var date: Date
    public var label: String
    public var cells: [P4CellKind]
}

public struct P4ClubTimeReport: Equatable, Sendable {
    public var store: String
    public var latest: Date
    public var lastWeek: [P4DayRow]
    public var thisWeek: [P4DayRow]
    public var hasUnreadable: Bool
    public var failedDays: [String] = []

    public var footerLines: [String] {
        var lines = [
            "Black cells missed the target.",
            "White cells met it.",
            "Dash = day not in yet.",
        ]
        if hasUnreadable {
            lines.append("? = day in, value unreadable.")
        }
        lines.append(contentsOf: failedDays)
        lines.append("Latest PWR day: \(ReportCalendar.shortDay(latest)).")
        return lines
    }

    public static func build(
        store: String,
        latest: Date,
        days: [String: KeysSummaryRow?],
        notInYetDays: Set<String> = []
    ) -> P4ClubTimeReport {
        let thisMonday = ReportCalendar.mondayOfWeek(containing: latest)
        let lastMonday = ReportCalendar.addDays(thisMonday, -7)
        var unreadable = false
        func rows(start: Date) -> [P4DayRow] {
            (0..<7).map { offset in
                let date = ReportCalendar.addDays(start, offset)
                let key = ReportCalendar.isoDate(date)
                if ReportCalendar.startOfDay(date) > ReportCalendar.startOfDay(latest) {
                    return P4DayRow(date: date, label: ReportCalendar.clubDayLabel(date), cells: Array(repeating: .notInYet, count: 5))
                }
                if notInYetDays.contains(key) {
                    return P4DayRow(date: date, label: ReportCalendar.clubDayLabel(date), cells: Array(repeating: .notInYet, count: 5))
                }
                let row = days[key] ?? nil
                let cells = metricCells(row)
                if cells.contains(.unreadable) { unreadable = true }
                return P4DayRow(date: date, label: ReportCalendar.clubDayLabel(date), cells: cells)
            }
        }
        let last = rows(start: lastMonday)
        let current = rows(start: thisMonday)
        return P4ClubTimeReport(
            store: store,
            latest: latest,
            lastWeek: last,
            thisWeek: current,
            hasUnreadable: unreadable
        )
    }

    public static func plannedDays(latest: Date) -> [Date] {
        let thisMonday = ReportCalendar.mondayOfWeek(containing: latest)
        let lastMonday = ReportCalendar.addDays(thisMonday, -7)
        return (0..<14).compactMap { offset in
            let date = ReportCalendar.addDays(lastMonday, offset)
            return ReportCalendar.startOfDay(date) <= ReportCalendar.startOfDay(latest) ? date : nil
        }
    }

    private static func metricCells(_ row: KeysSummaryRow?) -> [P4CellKind] {
        guard let row else {
            return Array(repeating: .unreadable, count: 5)
        }
        return [
            shade(ReportNumber.parse(row.extPct), miss: { $0 >= 25 }, format: { ReportNumber.percent($0) }),
            shade(ReportNumber.parse(row.avgLoad), miss: { $0 >= 8 }, format: { ReportNumber.oneDecimal($0) }),
            shade(ReportNumber.parse(row.avgWait), miss: { $0 >= 6 }, format: { ReportNumber.oneDecimal($0) }),
            shade(ReportNumber.parse(row.clubTime), miss: { $0 >= 14 }, format: { ReportNumber.oneDecimal($0) }),
            shade(ReportNumber.parse(row.singlesPct), miss: { $0 <= 60 }, format: { ReportNumber.percent($0) }),
        ]
    }

    private static func shade(_ value: Double?, miss: (Double) -> Bool, format: (Double) -> String) -> P4CellKind {
        guard let value else { return .unreadable }
        let shown = Formats.round1(value)
        let text = format(shown)
        return miss(shown) ? .missed(text) : .met(text)
    }
}
