import Foundation

public struct MBRDayGoals: Equatable, Codable, Sendable {
    public var sales: Double?
    public var loadMinutes: Double?
    public var eadtMinutes: Double?
    public var extremesPct: Double?

    public init(sales: Double? = nil, loadMinutes: Double? = nil, eadtMinutes: Double? = nil, extremesPct: Double? = nil) {
        self.sales = sales
        self.loadMinutes = loadMinutes
        self.eadtMinutes = eadtMinutes
        self.extremesPct = extremesPct
    }
}

public struct MBRGoalsTable: Equatable, Codable, Sendable {
    public var days: [MBRDayGoals]
    public var foodVariancePct: Double?
    public var splh: Double?
    public var weekSales: Double?
    public var lastEditedISO: String

    public static let weekdayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    public static let confirmedEditedISO = "2026-12-30"
    public static let storageKey = "mbr-goals-table"

    public static let confirmedDefaults = MBRGoalsTable(
        days: [
            MBRDayGoals(sales: 1800, loadMinutes: 3, eadtMinutes: 20, extremesPct: 0),
            MBRDayGoals(sales: 2300, loadMinutes: 3, eadtMinutes: 25, extremesPct: 0),
            MBRDayGoals(sales: 2600, loadMinutes: 3, eadtMinutes: 25, extremesPct: 0),
            MBRDayGoals(sales: 2700, loadMinutes: 3, eadtMinutes: 25, extremesPct: 0),
            MBRDayGoals(sales: 4900, loadMinutes: 7, eadtMinutes: 25, extremesPct: 0),
            MBRDayGoals(sales: 4800, loadMinutes: 7, eadtMinutes: 25, extremesPct: 10),
            MBRDayGoals(sales: 3700, loadMinutes: 3, eadtMinutes: 25, extremesPct: 10),
        ],
        foodVariancePct: 0.4,
        splh: 60.39,
        weekSales: 23000,
        lastEditedISO: confirmedEditedISO
    )

    public init(
        days: [MBRDayGoals],
        foodVariancePct: Double?,
        splh: Double?,
        weekSales: Double?,
        lastEditedISO: String
    ) {
        self.days = days
        self.foodVariancePct = foodVariancePct
        self.splh = splh
        self.weekSales = weekSales
        self.lastEditedISO = lastEditedISO
    }

    public func goals(for date: Date) -> (day: MBRDayGoals, food: Double?, splh: Double?) {
        let index = ReportCalendar.weekdayIndexMonday0(date)
        let day = index < days.count ? days[index] : MBRDayGoals()
        return (day, foodVariancePct, splh)
    }

    public var footerLine: String {
        let date = ReportCalendar.parseISODate(lastEditedISO) ?? ReportCalendar.parseISODate(Self.confirmedEditedISO)!
        return "Goals as of \(ReportCalendar.slashDate(date))"
    }

    public static func load(from defaults: UserDefaults = .standard) -> MBRGoalsTable {
        guard let data = defaults.data(forKey: storageKey),
              let table = try? JSONDecoder().decode(MBRGoalsTable.self, from: data),
              table.days.count == 7
        else {
            return .confirmedDefaults
        }
        return table
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    public mutating func markEdited(on date: Date = Date()) {
        lastEditedISO = ReportCalendar.isoDate(date)
    }
}
