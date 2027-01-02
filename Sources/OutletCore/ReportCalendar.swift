import Foundation

public enum ReportCalendar {
    public static var calendar: Calendar { P1Parse.calendar }

    public static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    public static func addDays(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: startOfDay(date)) ?? date
    }

    public static func yesterday(from now: Date) -> Date {
        addDays(now, -1)
    }

    public static func isTodayOrFuture(_ date: Date, now: Date) -> Bool {
        startOfDay(date) >= startOfDay(now)
    }

    /// Monday of the week that contains `date`.
    public static func mondayOfWeek(containing date: Date) -> Date {
        let day = startOfDay(date)
        let weekday = calendar.component(.weekday, from: day)
        // Gregorian: Sunday = 1 ... Saturday = 7. Monday = 2.
        let delta = weekday == 1 ? -6 : 2 - weekday
        return addDays(day, delta)
    }

    public static func isoDate(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public static func parseISODate(_ text: String) -> Date? {
        let bits = text.split(separator: "-")
        guard bits.count == 3,
              let year = Int(bits[0]),
              let month = Int(bits[1]),
              let day = Int(bits[2])
        else {
            return nil
        }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    public static func weekdayShort(_ date: Date) -> String {
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let weekday = calendar.component(.weekday, from: date)
        return names[max(0, min(6, weekday - 1))]
    }

    public static func weekdayIndexMonday0(_ date: Date) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 ? 6 : weekday - 2
    }

    /// `Wed 1/6`
    public static func shortDay(_ date: Date) -> String {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(weekdayShort(date)) \(month)/\(day)"
    }

    /// `Mon 12/28`
    public static func clubDayLabel(_ date: Date) -> String {
        shortDay(date)
    }

    /// `Wed 1/6/2027`
    public static func longDay(_ date: Date) -> String {
        let year = calendar.component(.year, from: date)
        return "\(shortDay(date))/\(year)"
    }

    /// `1/6`
    public static func monthDay(_ date: Date) -> String {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(month)/\(day)"
    }

    /// `12/30/2026`
    public static func slashDate(_ date: Date) -> String {
        let year = calendar.component(.year, from: date)
        return "\(monthDay(date))/\(year)"
    }

    public static func pwrDate(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%02d/%02d/%04d", parts.month ?? 0, parts.day ?? 0, parts.year ?? 0)
    }
}

public enum ReportNumber {
    public static func parse(_ raw: String?) -> Double? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        if text == "-" || text == "–" || text == "?" {
            return nil
        }
        let negative = text.hasPrefix("(") && text.hasSuffix(")")
        text = text.replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(text) else { return nil }
        return negative ? -abs(value) : value
    }

    public static func oneDecimal(_ value: Double) -> String {
        Formats.oneDecimal(value)
    }

    public static func percent(_ value: Double) -> String {
        Formats.pct(value)
    }

    public static func sales(_ value: Double) -> String {
        let rounded = value.rounded()
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.usesGroupingSeparator = true
        let digits = formatter.string(from: NSNumber(value: abs(rounded))) ?? String(Int(abs(rounded)))
        if rounded < 0 {
            return "($\(digits))"
        }
        return "$\(digits)"
    }

    public static func splh(_ value: Double) -> String {
        String(format: "$%.2f", (value * 100).rounded() / 100)
    }
}
