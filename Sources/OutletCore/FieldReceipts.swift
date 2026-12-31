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
            var input = fixture
            input.nowIso = isoString(now)
            input.settings.store = sales.store
            input.sales = P1Input.Sales(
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
            )
            input.labor = nil
            input.district = nil
            input.futureOrders = nil
            input.allOrders = nil
            input.ccc = nil
            input.rushDe = nil
            return P1Callout.receiptLines(input)
        }
        var lines = ["TEST DATA"]
        lines.append(contentsOf: P1Callout.receiptLines(fixture))
        return lines
    }

    public static func render(lines: [String], widthDots: Int) throws -> RenderedReceipt {
        try ReceiptRenderer.render(lines: lines, widthDots: widthDots)
    }

    private static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = P1Parse.chicago
        return formatter.string(from: date)
    }
}
