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

    public static func statsLines(sales: PWRSalesValues, now: Date, storeNumber: String? = nil) -> [String] {
        P1Callout.receiptLines(liveInput(sales: sales, now: now, storeNumber: storeNumber))
    }

    public static func render(lines: [String], widthDots: Int) throws -> RenderedReceipt {
        try ReceiptRenderer.render(lines: lines, widthDots: widthDots)
    }

    /// Sales-only live input. Unread P1 fields stay missing or unreadable.
    static func liveInput(sales: PWRSalesValues, now: Date, storeNumber: String? = nil) -> P1Input {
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
            labor: nil,
            district: nil,
            futureOrders: P1Input.OrderBlock(readable: false, rows: []),
            allOrders: nil,
            ccc: nil,
            rushDe: P1Input.RushDE(readable: false, rackWaiting: nil),
            clock: nil,
            readStatus: nil
        )
    }

    private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = P1Parse.chicago
        return formatter.string(from: date)
    }
}
