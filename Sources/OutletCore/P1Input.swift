import Foundation

public struct P1Input: Codable, Equatable {
    public var schema: String?
    public var presentation: String?
    public var synthetic: Bool?
    public var nowIso: String
    public var settings: Settings
    public var schedule: Schedule?
    public var state: SlotState?
    public var sales: Sales?
    public var labor: Labor?
    public var district: District?
    public var futureOrders: OrderBlock?
    public var allOrders: OrderBlock?
    public var ccc: CCCBlock?
    public var rushDe: RushDE?
    public var clock: ClockCheck?
    public var readStatus: ReadStatus?

    enum CodingKeys: String, CodingKey {
        case schema, presentation, synthetic, settings, schedule, state, sales, labor, district, ccc, clock
        case nowIso = "now_iso"
        case futureOrders = "future_orders"
        case allOrders = "all_orders"
        case rushDe = "rush_de"
        case readStatus = "read_status"
    }

    public struct Settings: Codable, Equatable {
        public var store: String
        public var bulletPrefix: String?
        public var statEmojis: String?
        public var laborRulesScope: String?
        public var selfLabelConfigured: Bool?
        public var sanitizerPrepIso: String?
        public var rushDeLine: String?
        public var rushDeRackThreshold: Int?

        enum CodingKeys: String, CodingKey {
            case store
            case bulletPrefix = "bullet_prefix"
            case statEmojis = "stat_emojis"
            case laborRulesScope = "labor_rules_scope"
            case selfLabelConfigured = "self_label_configured"
            case sanitizerPrepIso = "sanitizer_prep_iso"
            case rushDeLine = "rush_de_line"
            case rushDeRackThreshold = "rush_de_rack_threshold"
        }
    }

    public struct Schedule: Codable, Equatable {
        public var weekOf: String?
        public var shifts: [Shift]

        enum CodingKeys: String, CodingKey {
            case weekOf = "week_of"
            case shifts
        }
    }

    public struct Shift: Codable, Equatable {
        public var date: String
        public var store: String?
        public var start: String
        public var end: String
        public var kind: String?
    }

    public struct SlotState: Codable, Equatable {
        public var shiftKey: String?
        public var firstCalloutDone: Bool?
        public var cleaningSent: Bool?
        public var previous: Previous?

        enum CodingKeys: String, CodingKey {
            case shiftKey = "shift_key"
            case firstCalloutDone = "first_callout_done"
            case cleaningSent = "cleaning_sent"
            case previous
        }
    }

    public struct Previous: Codable, Equatable {
        public var avgLoad: Double?
        public var extremeDeliveries: Int?
        public var varianceCostPct: Double?
        public var slotIso: String?

        enum CodingKeys: String, CodingKey {
            case avgLoad = "avg_load"
            case extremeDeliveries = "extreme_deliveries"
            case varianceCostPct = "variance_cost_pct"
            case slotIso = "slot_iso"
        }
    }

    public struct Sales: Codable, Equatable {
        public var scope: String?
        public var todaySelected: Bool?
        public var asOfEastern: String?
        public var royalty: String?
        public var orders: String?
        public var futureCount: String?
        public var otdLast30: String?
        public var loadLast30: String?
        public var extremeDeliveries: String?
        public var eadt: String?
        public var avgLoad: String?
        public var readable: Bool?
        public var reloadedStillStale: Bool?

        enum CodingKeys: String, CodingKey {
            case scope, royalty, orders, eadt, readable
            case todaySelected = "today_selected"
            case asOfEastern = "as_of_eastern"
            case futureCount = "future_count"
            case otdLast30 = "otd_last_30"
            case loadLast30 = "load_last_30"
            case extremeDeliveries = "extreme_deliveries"
            case avgLoad = "avg_load"
            case reloadedStillStale = "reloaded_still_stale"
        }
    }

    public struct Labor: Codable, Equatable {
        public var scope: String?
        public var asOfStore: String?
        public var inside: String?
        public var de: String?
        public var laborPct: String?
        public var varianceCostPct: String?
        public var varianceCost: String?
        public var currentHours: String?
        public var idealHours: String?
        public var readable: Bool?

        enum CodingKeys: String, CodingKey {
            case scope, inside, de, readable
            case asOfStore = "as_of_store"
            case laborPct = "labor_pct"
            case varianceCostPct = "variance_cost_pct"
            case varianceCost = "variance_cost"
            case currentHours = "current_hours"
            case idealHours = "ideal_hours"
        }
    }

    public struct District: Codable, Equatable {
        public var scopeIsDistrict: Bool?
        public var rows: [DistrictRow]
        public var readable: Bool?

        enum CodingKeys: String, CodingKey {
            case rows, readable
            case scopeIsDistrict = "scope_is_district"
        }
    }

    public struct DistrictRow: Codable, Equatable {
        public var store: String
        public var royalty: String?
        public var eadt: String?
        public var laborPct: String?
        public var inside: String?
        public var de: String?

        enum CodingKeys: String, CodingKey {
            case store, royalty, eadt, inside, de
            case laborPct = "labor_pct"
        }
    }

    public struct OrderBlock: Codable, Equatable {
        public var readable: Bool?
        public var rows: [OrderRow]
    }

    public struct OrderRow: Codable, Equatable {
        public var rowIndex: Int?
        public var time: String?
        public var status: String?
        public var service: String?
        public var finalAmt: String?
        public var description: String?

        enum CodingKeys: String, CodingKey {
            case time, status, service, description
            case rowIndex = "row_index"
            case finalAmt = "final_amt"
        }
    }

    public struct CCCBlock: Codable, Equatable {
        public var readable: Bool?
        public var filter: String?
        public var rows: [CCCRow]
    }

    public struct CCCRow: Codable, Equatable {
        public var currentStatus: String?
        public var category: String?
        public var caseAgeDays: String?

        enum CodingKeys: String, CodingKey {
            case category
            case currentStatus = "current_status"
            case caseAgeDays = "case_age_days"
        }
    }

    public struct RushDE: Codable, Equatable {
        public var readable: Bool?
        public var rackWaiting: Int?

        enum CodingKeys: String, CodingKey {
            case readable
            case rackWaiting = "rack_waiting"
        }
    }

    public struct ClockCheck: Codable, Equatable {
        public var readable: Bool?
        public var labelMatch: Bool?

        enum CodingKeys: String, CodingKey {
            case readable
            case labelMatch = "label_match"
        }
    }

    public struct ReadStatus: Codable, Equatable {
        public var pwr: String?
    }
}

public enum P1InputLoader {
    public static func load(from url: URL) throws -> P1Input {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(P1Input.self, from: data)
    }

    public static func load(from data: Data) throws -> P1Input {
        try JSONDecoder().decode(P1Input.self, from: data)
    }
}
