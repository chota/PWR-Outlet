import Foundation

enum Formats {
    /// Round half away from zero to 1 decimal place.
    static func round1(_ value: Double) -> Double {
        let sign: Double = value < 0 ? -1 : 1
        return sign * (floor(abs(value) * 10.0 + 0.5) / 10.0)
    }

    static func oneDecimal(_ value: Double) -> String {
        String(format: "%.1f", round1(value))
    }

    static func pct(_ value: Double) -> String {
        let rounded = round1(value)
        let body = String(format: "%.1f%%", abs(rounded))
        if rounded < 0 {
            return "(\(body))"
        }
        return String(format: "%.1f%%", rounded)
    }

    static func money(_ value: Double) -> String {
        let negative = value < 0
        let absolute = abs(value)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        let digits = formatter.string(from: NSNumber(value: absolute)) ?? String(format: "%.2f", absolute)
        if negative {
            return "($\(digits))"
        }
        return "$\(digits)"
    }

    static func hoursDelta(_ value: Double) -> String {
        let rounded = round1(value)
        let sign = rounded < 0 ? "-" : "+"
        return "(\(sign)\(String(format: "%.1f", abs(rounded)))h)"
    }

    static func clock(_ date: Date, calendar: Calendar) -> String {
        let hour24 = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let suffix = hour24 < 12 ? "AM" : "PM"
        return "\(hour12):\(String(format: "%02d", minute)) \(suffix)"
    }

    static let laterWords = [
        "one", "two", "three", "four", "five",
        "six", "seven", "eight", "nine", "ten",
    ]

    static func laterWord(_ count: Int) -> String {
        if count >= 1 && count <= 10 {
            return laterWords[count - 1]
        }
        return String(count)
    }

    static func storeList(_ stores: [String]) -> String {
        let sorted = stores.sorted()
        if sorted.isEmpty { return "" }
        if sorted.count == 1 { return sorted[0] }
        if sorted.count == 2 { return "\(sorted[0]) and \(sorted[1])" }
        let head = sorted.dropLast().joined(separator: ", ")
        return "\(head) and \(sorted.last!)"
    }
}
