import Foundation

public enum PrintedClock {
    public static func stamp(_ date: Date) -> String {
        "Printed \(Formats.clock(date, calendar: P1Parse.calendar)) CT"
    }

    public static func now() -> Date {
        Date()
    }
}
