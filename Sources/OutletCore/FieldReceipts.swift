import Foundation

public enum PrintStatsGate {
    public static let readFirstTitle = "Read PWR first"
    public static let printTitle = "Print stats"

    public static func isEnabled(liveSales: PWRSalesValues?) -> Bool {
        liveSales != nil
    }

    public static func buttonTitle(liveSales: PWRSalesValues?) -> String {
        liveSales == nil ? readFirstTitle : printTitle
    }
}

public enum FieldReceipts {
    public static func testPrintLines(label: String, now: Date) -> [String] {
        [
            label,
            PrintedClock.stamp(now),
            "PWR Outlet test",
        ]
    }

    public static func statsLines(
        sales: PWRSalesValues,
        now: Date,
        storeNumber: String? = nil,
        labor: PWRLaborValues? = nil,
        ccc: PWRCCCParse.Outcome? = nil,
        rackTotal: Int? = nil,
        rackReadable: Bool = false
    ) -> [String] {
        var lines = P1Callout.receiptLines(liveInput(
            sales: sales,
            now: now,
            storeNumber: storeNumber,
            labor: labor,
            ccc: ccc,
            rackTotal: rackTotal,
            rackReadable: rackReadable
        ))
        if let labor, labor.varianceCostPct != nil {
            let dollarsReadable: Bool = {
                guard let raw = labor.varianceCost else { return false }
                if case .number = P1Parse.parseNumber(raw) { return true }
                return false
            }()
            if !dollarsReadable, !lines.contains(where: { $0.contains("variance cost dollars") }) {
                if let index = lines.firstIndex(where: { $0.hasPrefix("Some figures couldn't be read:") }) {
                    let existing = lines[index]
                        .replacingOccurrences(of: "Some figures couldn't be read: ", with: "")
                        .replacingOccurrences(of: ".", with: "")
                    lines[index] = "Some figures couldn't be read: \(existing), variance cost dollars."
                } else {
                    let insertAt = lines.firstIndex(where: { $0.hasPrefix("🧽") }) ?? lines.count
                    lines.insert("Some figures couldn't be read: variance cost dollars.", at: insertAt)
                }
            }
        }
        return lines
    }

    public static func render(lines: [String], widthDots: Int) throws -> RenderedReceipt {
        try ReceiptRenderer.render(lines: lines, widthDots: widthDots)
    }

    /// Sales-only live input. Unread P1 fields stay missing or unreadable.
    static func liveInput(
        sales: PWRSalesValues,
        now: Date,
        storeNumber: String? = nil,
        labor: PWRLaborValues? = nil,
        ccc: PWRCCCParse.Outcome? = nil,
        rackTotal: Int? = nil,
        rackReadable: Bool = false
    ) -> P1Input {
        let store = {
            if let storeNumber, !storeNumber.isEmpty { return storeNumber }
            return sales.store
        }()
        return P1Input(
            schema: nil,
            presentation: nil,
            synthetic: nil,
            nowIso: isoString(now),
            settings: P1Input.Settings(
                store: store,
                bulletPrefix: nil,
                statEmojis: nil,
                laborRulesScope: nil,
                selfLabelConfigured: nil,
                sanitizerPrepIso: nil,
                rushDeLine: nil,
                rushDeRackThreshold: nil
            ),
            schedule: nil,
            state: nil,
            sales: P1Input.Sales(
                scope: store,
                todaySelected: true,
                asOfEastern: sales.asOfEastern,
                royalty: sales.royalty,
                orders: sales.orders,
                futureCount: sales.futureCount,
                otdLast30: sales.otdLast30,
                loadLast30: sales.loadLast30,
                extremeDeliveries: sales.extremeDeliveries,
                eadt: sales.eadt,
                avgLoad: sales.avgLoad,
                readable: true,
                reloadedStillStale: nil
            ),
            labor: labor.map {
                P1Input.Labor(
                    scope: store,
                    asOfStore: $0.asOfStore,
                    inside: $0.inside,
                    de: $0.de,
                    laborPct: $0.laborPct,
                    varianceCostPct: $0.varianceCostPct,
                    varianceCost: $0.varianceCost,
                    currentHours: $0.currentHours,
                    idealHours: $0.idealHours,
                    readable: true
                )
            },
            district: nil,
            futureOrders: nil,
            allOrders: nil,
            ccc: cccBlock(ccc),
            rushDe: P1Input.RushDE(readable: rackReadable, rackWaiting: rackTotal),
            clock: nil,
            readStatus: nil
        )
    }

    private static func cccBlock(_ outcome: PWRCCCParse.Outcome?) -> P1Input.CCCBlock? {
        switch outcome {
        case .noneOpen:
            return P1Input.CCCBlock(readable: true, filter: "ShowMostRecent", rows: [])
        case .open(let count):
            let rows = (0..<count).map { _ in P1Input.CCCRow(currentStatus: nil, category: nil, caseAgeDays: nil) }
            return P1Input.CCCBlock(readable: true, filter: "ShowMostRecent", rows: rows)
        case .unchecked, .none:
            return P1Input.CCCBlock(readable: false, filter: nil, rows: [])
        }
    }

    private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = P1Parse.chicago
        return formatter.string(from: date)
    }
}
