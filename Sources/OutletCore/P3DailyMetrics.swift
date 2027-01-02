import Foundation

public struct P3SectionValues: Equatable, Sendable {
    public var labelDate: Date?
    public var rangeText: String?
    public var orderCount: Int?
    public var ext: Double?
    public var load: Double?
    public var wait: Double?
    public var club: Double?
    public var singles: Double?
    public var failureReason: String?

    public init(
        labelDate: Date? = nil,
        rangeText: String? = nil,
        orderCount: Int? = nil,
        ext: Double? = nil,
        load: Double? = nil,
        wait: Double? = nil,
        club: Double? = nil,
        singles: Double? = nil,
        failureReason: String? = nil
    ) {
        self.labelDate = labelDate
        self.rangeText = rangeText
        self.orderCount = orderCount
        self.ext = ext
        self.load = load
        self.wait = wait
        self.club = club
        self.singles = singles
        self.failureReason = failureReason
    }

    public static func from(row: KeysSummaryRow, date: Date?) -> P3SectionValues {
        P3SectionValues(
            labelDate: date,
            rangeText: row.rangeShown,
            orderCount: ReportNumber.parse(row.orderCount).map { Int($0.rounded()) },
            ext: ReportNumber.parse(row.extPct),
            load: ReportNumber.parse(row.avgLoad),
            wait: ReportNumber.parse(row.avgWait),
            club: ReportNumber.parse(row.clubTime),
            singles: ReportNumber.parse(row.singlesPct)
        )
    }
}

public struct P3DailyMetrics: Equatable, Sendable {
    public var store: String
    public var now: Date
    public var yesterday: P3SectionValues
    public var wtd: P3SectionValues
    public var ptd: P3SectionValues

    public init(store: String, now: Date, yesterday: P3SectionValues, wtd: P3SectionValues, ptd: P3SectionValues) {
        self.store = store
        self.now = now
        self.yesterday = yesterday
        self.wtd = wtd
        self.ptd = ptd
    }

    public func lines() -> [String] {
        let today = ReportCalendar.startOfDay(now)
        let weekday = ReportCalendar.calendar.component(.weekday, from: today)
        let headerDay = ReportCalendar.shortDay(today)
        var lines = [
            "📊 \(store) MCO Morning Metrics (\(headerDay), PWR Keys → Summary)",
            "Targets: Ext <25% | Load <8m | Wait <6m | Club <14m | Singles >60%",
            "",
        ]

        let yesterdayDate = yesterday.labelDate ?? ReportCalendar.yesterday(from: now)
        if weekday == 3 {
            lines.append(sectionHeader(prefix: "📅 Yesterday", date: yesterdayDate, orders: yesterday.orderCount, suffix: " & WTD:"))
            lines.append(contentsOf: metricLines(yesterday))
        } else {
            lines.append(sectionHeader(prefix: "📅 Yesterday", date: yesterdayDate, orders: yesterday.orderCount, suffix: ":"))
            lines.append(contentsOf: metricLines(yesterday))
            lines.append("")
            let wtdLabel = wtdRangeLabel()
            lines.append(sectionHeader(prefix: "📅 WTD", range: wtdLabel, orders: wtd.orderCount))
            lines.append(contentsOf: metricLines(wtd))
        }

        lines.append("")
        if let range = ptd.rangeText, !range.isEmpty {
            lines.append("🗓️ PTD (\(Self.displayRange(range))):")
        } else {
            lines.append("🗓️ PTD:")
        }
        lines.append(contentsOf: metricLines(ptd))
        lines.append("")
        lines.append(focusLine())
        return lines
    }

    public func render(widthDots: Int) throws -> RenderedReceipt {
        try ReceiptRenderer.render(lines: lines(), widthDots: widthDots)
    }

    private func sectionHeader(prefix: String, date: Date, orders: Int?, suffix: String) -> String {
        if let orders {
            return "\(prefix) (\(ReportCalendar.shortDay(date)), \(orders) orders)\(suffix)"
        }
        return "\(prefix) (\(ReportCalendar.shortDay(date)))\(suffix)"
    }

    private func sectionHeader(prefix: String, range: String, orders: Int?) -> String {
        if let orders {
            return "\(prefix) (\(range), \(orders) orders):"
        }
        return "\(prefix) (\(range)):"
    }

    private func wtdRangeLabel() -> String {
        let yesterdayDate = yesterday.labelDate ?? ReportCalendar.yesterday(from: now)
        let monday = ReportCalendar.mondayOfWeek(containing: yesterdayDate)
        return "\(ReportCalendar.weekdayShort(monday))–\(ReportCalendar.weekdayShort(yesterdayDate))"
    }

    private func metricLines(_ section: P3SectionValues) -> [String] {
        if let reason = section.failureReason {
            return ["❗ \(reason)"]
        }
        return [
            metricLine("Ext", section.ext, unit: "%", miss: { $0 >= 25 }),
            metricLine("Load", section.load, unit: "m", miss: { $0 >= 8 }),
            metricLine("Wait", section.wait, unit: "m", miss: { $0 >= 6 }),
            metricLine("Club", section.club, unit: "m", miss: { $0 >= 14 }),
            singlesLine(section, showOrders: section.rangeText == nil && section.labelDate != nil),
        ]
    }

    private func metricLine(_ name: String, _ value: Double?, unit: String, miss: (Double) -> Bool) -> String {
        guard let value else {
            return "❗ \(name): couldn't read"
        }
        let shown = Formats.round1(value)
        let mark = miss(shown) ? "❗" : "✅"
        return "\(mark) \(name) \(Formats.oneDecimal(shown))\(unit)"
    }

    private func singlesLine(_ section: P3SectionValues, showOrders: Bool) -> String {
        guard let value = section.singles else {
            return "❗ Singles: couldn't read"
        }
        let shown = Formats.round1(value)
        let mark = shown <= 60 ? "❗" : "✅"
        if showOrders, let orders = section.orderCount {
            return "\(mark) Singles \(Formats.oneDecimal(shown))% (\(orders) ord)"
        }
        return "\(mark) Singles \(Formats.oneDecimal(shown))%"
    }

    private func focusLine() -> String {
        struct Metric {
            var name: String
            var unit: String
            var target: Double
            var higherBetter: Bool
            var values: [(String, Double?)]
        }
        let sections: [(String, P3SectionValues)] = {
            let weekday = ReportCalendar.calendar.component(.weekday, from: now)
            if weekday == 3 {
                return [("Yesterday", yesterday), ("PTD", ptd)]
            }
            return [("Yesterday", yesterday), ("WTD", wtd), ("PTD", ptd)]
        }()
        let metrics = [
            Metric(name: "Ext", unit: "%", target: 25, higherBetter: false, values: sections.map { ($0.0, $0.1.ext) }),
            Metric(name: "Load", unit: "m", target: 8, higherBetter: false, values: sections.map { ($0.0, $0.1.load) }),
            Metric(name: "Wait", unit: "m", target: 6, higherBetter: false, values: sections.map { ($0.0, $0.1.wait) }),
            Metric(name: "Club", unit: "m", target: 14, higherBetter: false, values: sections.map { ($0.0, $0.1.club) }),
            Metric(name: "Singles", unit: "%", target: 60, higherBetter: true, values: sections.map { ($0.0, $0.1.singles) }),
        ]

        struct Miss {
            var metric: Metric
            var count: Int
            var worstRelative: Double
            var details: [(String, Double)]
        }
        var misses: [Miss] = []
        for metric in metrics {
            var details: [(String, Double)] = []
            var worst = 0.0
            for (section, raw) in metric.values {
                guard let raw else { continue }
                let shown = Formats.round1(raw)
                let missed = metric.higherBetter ? shown <= metric.target : shown >= metric.target
                if missed {
                    details.append((section, shown))
                    let relative = abs(shown - metric.target) / metric.target
                    worst = max(worst, relative)
                }
            }
            if !details.isEmpty {
                misses.append(Miss(metric: metric, count: details.count, worstRelative: worst, details: details))
            }
        }
        if misses.isEmpty {
            return "🎯 Focus today: every metric meets target."
        }
        misses.sort { left, right in
            if left.count != right.count { return left.count > right.count }
            if left.worstRelative != right.worstRelative { return left.worstRelative > right.worstRelative }
            return false
        }
        let chosen = misses[0]
        let sectionCount = sections.count
        let parts = chosen.details.map { "\($0.0) \(Formats.oneDecimal($0.1))\(chosen.metric.unit)" }
        let targetText: String
        if chosen.metric.higherBetter {
            targetText = ">\(Int(chosen.metric.target))\(chosen.metric.unit)"
        } else if chosen.metric.unit == "%" {
            targetText = "<\(Int(chosen.metric.target))%"
        } else {
            targetText = "<\(Int(chosen.metric.target))\(chosen.metric.unit)"
        }
        return "🎯 Focus today: \(chosen.metric.name) missed in \(chosen.count) of \(sectionCount) sections (\(parts.joined(separator: ", ")); target \(targetText))."
    }

    static func displayRange(_ raw: String) -> String {
        let cleaned = raw.replacingOccurrences(of: " ", with: "")
        let parts = cleaned.split { $0 == "-" || $0 == "–" }.map(String.init)
        guard parts.count == 2 else { return raw }
        return "\(shortMD(parts[0]))–\(shortMD(parts[1]))"
    }

    private static func shortMD(_ text: String) -> String {
        let bits = text.split(separator: "/")
        guard bits.count >= 2, let month = Int(bits[0]), let day = Int(bits[1]) else { return text }
        return "\(month)/\(day)"
    }
}
