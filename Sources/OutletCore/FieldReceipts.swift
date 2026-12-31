import Foundation

public enum FieldReceipts {
    public static func testPrintLines(label: String, now: Date) -> [String] {
        [
            label,
            PrintedClock.stamp(now),
            "PWR Outlet test",
        ]
    }

    public static func statsLines(
        sales: PWRSalesValues?,
        fixture: P1Input,
        now: Date
    ) -> [String] {
        if let sales {
            return P1Callout.receiptLines(liveInput(sales: sales, now: now))
        }
        var sample = fixture
        sample.nowIso = isoString(now)
        var lines = ["TEST DATA"]
        lines.append(contentsOf: P1Callout.receiptLines(sample))
        return lines
    }

    public static func render(lines: [String], widthDots: Int) throws -> RenderedReceipt {
        try ReceiptRenderer.render(lines: lines, widthDots: widthDots)
    }

    /// Sales-only live input. Unread P1 fields stay missing or unreadable.
    /// Fixture state, sanitizer time, and previous-slot values are never copied.
    static func liveInput(sales: PWRSalesValues, now: Date) -> P1Input {
        P1Input(
            schema: nil,
            presentation: nil,
            synthetic: nil,
            nowIso: isoString(now),
            settings: P1Input.Settings(
                store: sales.store,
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
                scope: sales.store,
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
