import Foundation

public enum MBRMetricKind: String, Equatable, Sendable, CaseIterable {
    case sales = "Sales"
    case foodVar = "Food Var"
    case eadt = "eADT"
    case ext = "Ext"
    case load = "Load"
    case splh = "SPLH"
}

public struct MBRMetricRow: Equatable, Sendable {
    public var kind: MBRMetricKind
    public var actualText: String
    public var goalText: String
    public var missed: Bool?
    public var missingGoal: Bool
}

public struct MBRGoalsDayReport: Equatable, Sendable {
    public var store: String
    public var date: Date
    public var rows: [MBRMetricRow]
    public var goalsFooter: String
    public var hasMissingGoal: Bool

    public var title: String { "MBR Goals" }
    public var subtitle: String { "Store \(store) · \(ReportCalendar.longDay(date))" }

    public var footerLines: [String] {
        var lines = [
            "Black cells missed the goal.",
            "White cells met it.",
            "SPLH = Royalty Sales / (Insider + Driver hrs).",
            goalsFooter,
        ]
        if hasMissingGoal {
            lines.append("No goal set")
        }
        return lines
    }

    public static func build(
        store: String,
        date: Date,
        summary: KeysSummaryRow?,
        loadAndGo: LoadAndGoFooters?,
        goals: MBRGoalsTable
    ) -> MBRGoalsDayReport {
        let dayGoals = goals.goals(for: date)
        let sales = ReportNumber.parse(summary?.royaltySales)
        let food = ReportNumber.parse(summary?.foodVariance)
        let eadt = ReportNumber.parse(summary?.eadt)
        let ext = ReportNumber.parse(summary?.extPct)
        let load = ReportNumber.parse(summary?.avgLoad)
        let hours = loadAndGo?.hoursSum
        let splh: Double?
        if let sales, let hours, hours != 0 {
            splh = sales / hours
        } else {
            splh = nil
        }

        let rows = [
            row(.sales, actual: sales, goal: dayGoals.day.sales, higherBetter: true, formatActual: ReportNumber.sales, formatGoal: ReportNumber.sales),
            row(.foodVar, actual: food, goal: dayGoals.food, higherBetter: false, formatActual: ReportNumber.percent, formatGoal: { "≤ \(ReportNumber.percent($0))" }),
            row(.eadt, actual: eadt, goal: dayGoals.day.eadtMinutes, higherBetter: false, formatActual: ReportNumber.oneDecimal, formatGoal: { "\(ReportNumber.oneDecimal($0)) min" }),
            row(.ext, actual: ext, goal: dayGoals.day.extremesPct, higherBetter: false, formatActual: ReportNumber.percent, formatGoal: ReportNumber.percent),
            row(.load, actual: load, goal: dayGoals.day.loadMinutes, higherBetter: false, formatActual: ReportNumber.oneDecimal, formatGoal: { "\(ReportNumber.oneDecimal($0)) min" }),
            row(.splh, actual: splh, goal: dayGoals.splh, higherBetter: true, formatActual: ReportNumber.splh, formatGoal: ReportNumber.splh),
        ]
        return MBRGoalsDayReport(
            store: store,
            date: date,
            rows: rows,
            goalsFooter: goals.footerLine,
            hasMissingGoal: rows.contains(where: \.missingGoal)
        )
    }

    private static func row(
        _ kind: MBRMetricKind,
        actual: Double?,
        goal: Double?,
        higherBetter: Bool,
        formatActual: (Double) -> String,
        formatGoal: (Double) -> String
    ) -> MBRMetricRow {
        let actualText = actual.map(formatActual) ?? "?"
        guard let goal else {
            return MBRMetricRow(kind: kind, actualText: actualText, goalText: "–", missed: nil, missingGoal: true)
        }
        guard let actual else {
            return MBRMetricRow(kind: kind, actualText: "?", goalText: formatGoal(goal), missed: nil, missingGoal: false)
        }
        let missed: Bool
        if higherBetter {
            missed = actual < goal
        } else {
            missed = actual > goal
        }
        return MBRMetricRow(
            kind: kind,
            actualText: actualText,
            goalText: formatGoal(goal),
            missed: missed,
            missingGoal: false
        )
    }
}
