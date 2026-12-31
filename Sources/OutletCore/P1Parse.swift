import Foundation

enum FieldValue: Equatable {
    case number(Double)
    case dash
    case unreadable
}

enum P1Parse {
    static let chicago = TimeZone(identifier: "America/Chicago")!

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = chicago
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    static func parseNow(_ iso: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: iso) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: iso)
    }

    static func isDash(_ raw: String?) -> Bool {
        guard let raw else { return false }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == "-" || trimmed == "—" || trimmed == "–"
    }

    static func isBlank(_ raw: String?) -> Bool {
        guard let raw else { return true }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func parseNumber(_ raw: String?) -> FieldValue {
        guard let raw else { return .unreadable }
        if isDash(raw) { return .dash }
        if isBlank(raw) { return .unreadable }
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: "$", with: "")
        text = text.replacingOccurrences(of: ",", with: "")
        text = text.replacingOccurrences(of: "%", with: "")
        var negative = false
        if text.hasPrefix("(") && text.hasSuffix(")") {
            negative = true
            text = String(text.dropFirst().dropLast())
        }
        guard let value = Double(text) else { return .unreadable }
        return .number(negative ? -value : value)
    }

    static func parseCount(_ raw: String?) -> FieldValue {
        switch parseNumber(raw) {
        case .dash:
            return .number(0)
        case .number(let value):
            return .number(value)
        case .unreadable:
            return .unreadable
        }
    }

    /// Sales As Of is Eastern. Central is one hour earlier.
    static func parseEasternAsOf(_ raw: String?, on day: Date) -> Date? {
        guard let clock = parseClock(raw) else { return nil }
        guard let eastern = date(on: day, hour: clock.hour, minute: clock.minute, timeZone: TimeZone(identifier: "America/New_York")!) else {
            return nil
        }
        return eastern
    }

    static func parseStoreAsOf(_ raw: String?, on day: Date) -> Date? {
        guard let clock = parseClock(raw) else { return nil }
        return date(on: day, hour: clock.hour, minute: clock.minute, timeZone: chicago)
    }

    static func parseClock(_ raw: String?) -> (hour: Int, minute: Int)? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        text = text.replacingOccurrences(of: " ", with: "")
        let upper = text.uppercased()
        let isPM = upper.hasSuffix("PM")
        let isAM = upper.hasSuffix("AM")
        guard isPM || isAM else { return nil }
        let body = String(upper.dropLast(2))
        let parts = body.split(separator: ":")
        guard parts.count == 2, let hourRaw = Int(parts[0]), let minute = Int(parts[1]), minute >= 0, minute <= 59 else {
            return nil
        }
        var hour = hourRaw
        if hour == 12 {
            hour = isPM ? 12 : 0
        } else if isPM {
            hour += 12
        }
        guard hour >= 0 && hour <= 23 else { return nil }
        return (hour, minute)
    }

    static func date(on day: Date, hour: Int, minute: Int, timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        // Use the Central calendar day of `day` so the business date stays stable.
        let central = Self.calendar.dateComponents([.year, .month, .day], from: day)
        parts.year = central.year
        parts.month = central.month
        parts.day = central.day
        parts.hour = hour
        parts.minute = minute
        parts.second = 0
        return calendar.date(from: parts)
    }

    static func parseOrderTime(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM/dd/yyyy h:mm:ss a XXXXX"
        if let date = formatter.date(from: raw) {
            return date
        }
        formatter.dateFormat = "MM/dd/yyyy h:mm:ss a XX"
        return formatter.date(from: raw)
    }

    static func parseISO(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        return parseNow(raw)
    }

    static func normalizeService(_ raw: String?) -> String {
        guard let raw else { return "" }
        let lowered = raw.lowercased()
        let collapsed = lowered
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        if collapsed == "carryout" { return "carryout" }
        if collapsed == "delivery" { return "delivery" }
        return collapsed
    }

    static func parseShiftClock(_ hhmm: String, on day: Date) -> Date? {
        let parts = hhmm.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        return date(on: day, hour: hour, minute: minute, timeZone: chicago)
    }

    static func weekdaySundayZero(_ date: Date) -> Int {
        // Calendar weekday: 1 = Sunday ... 7 = Saturday
        calendar.component(.weekday, from: date)
    }
}
