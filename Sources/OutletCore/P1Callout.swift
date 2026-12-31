import Foundation

public struct P1Result: Equatable {
    public enum Kind: Equatable {
        case receipt
        case notice
    }

    public var kind: Kind
    public var lines: [String]

    public var text: String {
        lines.joined(separator: "\n")
    }
}

public enum P1Callout {
    public static func render(_ input: P1Input) -> P1Result {
        guard let now = P1Parse.parseNow(input.nowIso) else {
            return P1Result(kind: .notice, lines: ["PWR couldn't be read. No figures this slot."])
        }

        if input.readStatus?.pwr == "signed_out" {
            return P1Result(kind: .notice, lines: ["PWR is signed out. Sign in to PWR in this browser to refresh."])
        }
        if input.readStatus?.pwr == "unreadable" {
            let stamp = Formats.clock(now, calendar: P1Parse.calendar)
            return P1Result(kind: .notice, lines: ["PWR couldn't be read at \(stamp) CT. No figures this slot."])
        }

        var lines: [String] = []
        var unreadable: [String] = []

        let salesAsOf = P1Parse.parseEasternAsOf(input.sales?.asOfEastern, on: now)
        let laborAsOf = P1Parse.parseStoreAsOf(input.labor?.asOfStore, on: now)
        let headerTime = salesAsOf ?? now
        let store = input.settings.store

        lines.append("🌶️ \(store) @ \(Formats.clock(headerTime, calendar: P1Parse.calendar)) CT")

        if needsPostedWindowFallback(input) {
            lines.append("(on-clock check: posted window)")
        }

        let salesStale = isStale(asOf: salesAsOf, now: now) || input.sales?.readable == false
        let laborStale = isStale(asOf: laborAsOf, now: now) || input.labor?.readable == false
        let salesMissing = input.sales == nil
        let laborMissing = input.labor == nil

        var salesHead: [String] = []
        var salesTail: [String] = []
        if !salesStale && !salesMissing {
            appendSalesLines(input: input, now: now, head: &salesHead, tail: &salesTail, unreadable: &unreadable)
        } else if salesMissing {
            unreadable.append(contentsOf: ["eADT", "royalty", "orders", "future orders", "extreme deliveries", "avg load", "last 30"])
        }

        var laborHead: [String] = []
        var laborTail: [String] = []
        var laborValues = LaborValues()
        if !laborStale && !laborMissing {
            laborValues = appendLaborLines(input: input, head: &laborHead, tail: &laborTail, unreadable: &unreadable)
        } else if laborMissing {
            unreadable.append(contentsOf: ["clocked in", "labor", "variance cost", "hours"])
        }

        lines.append(contentsOf: salesHead)
        lines.append(contentsOf: laborHead)
        lines.append(contentsOf: salesTail)
        lines.append(contentsOf: laborTail)

        if input.rushDe?.readable == false {
            unreadable.append("rush DE")
        }

        if !unreadable.isEmpty {
            lines.append("Some figures couldn't be read: \(unreadable.joined(separator: ", ")).")
        }
        if salesStale && !salesMissing, let salesAsOf {
            lines.append("Sales figures are stale (PWR as of \(Formats.clock(salesAsOf, calendar: P1Parse.calendar)) CT).")
        }
        if laborStale && !laborMissing, let laborAsOf {
            lines.append("Labor figures are stale (PWR as of \(Formats.clock(laborAsOf, calendar: P1Parse.calendar)) CT).")
        }

        if let sanitizer = sanitizerLine(input: input, now: now) {
            lines.append(sanitizer)
        }
        if let cleaning = cleaningLine(input: input, now: now) {
            lines.append(cleaning)
        }
        if !laborStale, let guardrail = guardrailLine(input: input, now: now, labor: laborValues) {
            lines.append(guardrail)
        }
        if input.state?.firstCalloutDone != true, let ccc = cccLine(input.ccc) {
            lines.append(ccc)
        }
        if !laborStale, guardrailApplies(input), let question = laborQuestion(laborValues) {
            lines.append(question)
        }
        lines.append(contentsOf: stuckLines(input: input, now: now))
        if let rush = rushLine(input) {
            lines.append(rush)
        }
        let salesFresh = !salesStale && !salesMissing && districtSalesReadable(input)
        let laborFresh = !laborStale && !laborMissing && districtLaborReadable(input)
        if let win = districtWin(input, salesFresh: salesFresh, laborFresh: laborFresh) {
            lines.append(win)
        }

        return P1Result(kind: .receipt, lines: lines)
    }

    /// Receipt lines plus the printed time and the local-practice footer.
    public static func receiptLines(_ input: P1Input) -> [String] {
        let result = render(input)
        guard result.kind == .receipt, let now = P1Parse.parseNow(input.nowIso) else {
            return result.lines
        }
        var lines = result.lines
        lines.append("Printed \(Formats.clock(now, calendar: P1Parse.calendar)) CT")
        if input.settings.store == "2801" {
            lines.append("Store 2801 local practice, not company standard.")
        } else {
            lines.append("Local practice recorded for Store 2801; not company standard.")
        }
        return lines
    }
}

private struct LaborValues {
    var inside: Int?
    var de: Int?
    var clocked: Int?
    var laborPct: Double?
    var variancePct: Double?
    var currentHours: Double?
    var idealHours: Double?
    var minimal: Bool = false
    var readable: Bool = false
}

private extension P1Callout {
    static func needsPostedWindowFallback(_ input: P1Input) -> Bool {
        if input.settings.selfLabelConfigured != true {
            return true
        }
        if input.clock?.readable == false || input.clock?.labelMatch == nil {
            return true
        }
        return false
    }

    static func isStale(asOf: Date?, now: Date) -> Bool {
        guard let asOf else { return false }
        return now.timeIntervalSince(asOf) > 15 * 60
    }

    static func appendSalesLines(input: P1Input, now: Date, head: inout [String], tail: inout [String], unreadable: inout [String]) {
        let sales = input.sales

        switch P1Parse.parseNumber(sales?.eadt) {
        case .dash:
            head.append("⏱️ eADT: — (none yet)")
        case .number(let value):
            head.append("⏱️ eADT \(Formats.oneDecimal(value))")
        case .unreadable:
            unreadable.append("eADT")
        }

        switch P1Parse.parseNumber(sales?.royalty) {
        case .number(let value):
            head.append("💵 royalty \(Formats.money(value))")
        case .dash, .unreadable:
            unreadable.append("royalty")
        }

        switch P1Parse.parseCount(sales?.orders) {
        case .number(let value):
            let count = Int(value.rounded())
            if count == 1 {
                head.append("🧾 1 order")
            } else {
                head.append("🧾 \(count) orders")
            }
        case .dash, .unreadable:
            unreadable.append("orders")
        }

        if input.futureOrders?.readable == false {
            unreadable.append("future orders")
        } else if let future = input.futureOrders {
            let worth = future.rows.filter { row in
                (row.status ?? "").caseInsensitiveCompare("Future") == .orderedSame
                    && {
                        if case .number(let amount) = P1Parse.parseNumber(row.finalAmt) {
                            return amount > 25.00
                        }
                        return false
                    }()
            }.count
            var line: String
            if worth == 1 {
                line = "📅 1 future order worth noting"
            } else {
                line = "📅 \(worth) future orders worth noting"
            }
            let later = laterCount(rows: future.rows, now: now)
            if later > 0 {
                line += " (and \(Formats.laterWord(later)) more later)"
            }
            head.append(line)
        } else {
            switch P1Parse.parseCount(sales?.futureCount) {
            case .number:
                head.append("📅 0 future orders worth noting")
            case .dash, .unreadable:
                unreadable.append("future orders")
            }
        }

        let previousExtreme = input.state?.previous?.extremeDeliveries
        switch P1Parse.parseCount(sales?.extremeDeliveries) {
        case .number(let value):
            let count = Int(value.rounded())
            let rose = previousExtreme.map { count > $0 } ?? false
            if count > 0 || rose {
                tail.append("🚨 extreme deliveries \(count)")
            }
        case .dash, .unreadable:
            unreadable.append("extreme deliveries")
        }

        switch P1Parse.parseNumber(sales?.avgLoad) {
        case .number(let value):
            let shown = Formats.round1(value)
            var line = "📦 avg load \(Formats.oneDecimal(shown))"
            if let previous = input.state?.previous?.avgLoad {
                let delta = Formats.round1(shown - Formats.round1(previous))
                if abs(delta) >= 0.1 {
                    let direction = delta > 0 ? "up" : "down"
                    line += " (\(direction) \(Formats.oneDecimal(abs(delta))))"
                }
            }
            tail.append(line)
        case .dash, .unreadable:
            unreadable.append("avg load")
        }

        switch P1Parse.parseNumber(sales?.otdLast30) {
        case .number(let value):
            tail.append("📊 last 30 \(Formats.oneDecimal(value))")
        case .dash, .unreadable:
            unreadable.append("last 30")
        }
    }

    static func laterCount(rows: [P1Input.OrderRow], now: Date) -> Int {
        rows.filter { row in
            guard (row.status ?? "").caseInsensitiveCompare("Future") == .orderedSame,
                  let due = P1Parse.parseOrderTime(row.time) else {
                return false
            }
            let service = P1Parse.normalizeService(row.service)
            let lead: TimeInterval
            if service == "carryout" {
                lead = 15 * 60
            } else if service == "delivery" {
                lead = 30 * 60
            } else {
                return false
            }
            let target = due.addingTimeInterval(-lead)
            return target.timeIntervalSince(now) > 60 * 60
        }.count
    }

    static func appendLaborLines(input: P1Input, head: inout [String], tail: inout [String], unreadable: inout [String]) -> LaborValues {
        var values = LaborValues()
        let labor = input.labor

        let inside = intField(labor?.inside, name: "clocked in", unreadable: &unreadable)
        let de = intField(labor?.de, name: nil, unreadable: &unreadable)
        if inside == nil || de == nil {
            if !unreadable.contains("clocked in") {
                unreadable.append("clocked in")
            }
        }
        values.inside = inside
        values.de = de
        if let inside, let de {
            values.clocked = inside + de
            values.minimal = inside == 1 && de == 1
        }

        switch P1Parse.parseNumber(labor?.laborPct) {
        case .number(let value):
            values.laborPct = Formats.round1(value)
        case .dash, .unreadable:
            unreadable.append("labor")
        }

        switch P1Parse.parseNumber(labor?.varianceCostPct) {
        case .number(let value):
            values.variancePct = Formats.round1(value)
        case .dash, .unreadable:
            unreadable.append("variance cost")
        }

        switch P1Parse.parseNumber(labor?.currentHours) {
        case .number(let value):
            values.currentHours = Formats.round1(value)
        case .dash, .unreadable:
            break
        }
        switch P1Parse.parseNumber(labor?.idealHours) {
        case .number(let value):
            values.idealHours = Formats.round1(value)
        case .dash, .unreadable:
            break
        }

        values.readable = true

        if !values.minimal, let clocked = values.clocked {
            head.append("👥 \(clocked) clocked in")
        }
        if !values.minimal, let laborPct = values.laborPct {
            tail.append("🧮 labor \(Formats.pct(laborPct))")
        }
        if !values.minimal, let variance = values.variancePct {
            tail.append("⚖️ variance cost \(Formats.pct(variance))")
        }
        if !values.minimal,
           let current = values.currentHours,
           let ideal = values.idealHours,
           let laborPct = values.laborPct,
           let variance = values.variancePct,
           laborPct > 29.0 || variance > 0.9 {
            let delta = Formats.round1(current - ideal)
            tail.append("🕒 hours \(Formats.oneDecimal(current)) current / \(Formats.oneDecimal(ideal)) ideal \(Formats.hoursDelta(delta))")
        } else if !values.minimal && (values.currentHours == nil || values.idealHours == nil) {
            if values.laborPct.map({ $0 > 29.0 }) == true || values.variancePct.map({ $0 > 0.9 }) == true {
                unreadable.append("hours")
            }
        }

        return values
    }

    static func intField(_ raw: String?, name: String?, unreadable: inout [String]) -> Int? {
        switch P1Parse.parseCount(raw) {
        case .number(let value):
            return Int(value.rounded())
        case .dash, .unreadable:
            if let name, !unreadable.contains(name) {
                unreadable.append(name)
            }
            return nil
        }
    }

    static func sanitizerLine(input: P1Input, now: Date) -> String? {
        guard let prep = P1Parse.parseISO(input.settings.sanitizerPrepIso) else { return nil }
        let renewAt = prep.addingTimeInterval((3 * 60 + 45) * 60)
        let expiresAt = prep.addingTimeInterval(4 * 60 * 60)
        let prepText = Formats.clock(prep, calendar: P1Parse.calendar)
        if now >= renewAt && now < expiresAt {
            let renewText = Formats.clock(renewAt, calendar: P1Parse.calendar)
            let expireText = Formats.clock(expiresAt, calendar: P1Parse.calendar)
            return "🧽 Sanitizer was prepped at \(prepText) CT: renew it by \(renewText) CT (expires \(expireText) CT)."
        }
        if now >= expiresAt {
            let expireText = Formats.clock(expiresAt, calendar: P1Parse.calendar)
            return "🧽 Sanitizer prepped at \(prepText) CT expired at \(expireText) CT. Make a fresh batch (target 250 ± 50 ppm)."
        }
        return nil
    }

    static func cleaningLine(input: P1Input, now: Date) -> String? {
        if input.state?.cleaningSent == true { return nil }
        guard let shift = currentShift(input, now: now),
              let end = P1Parse.parseShiftClock(shift.end, on: now) else {
            return nil
        }
        var endDate = end
        if let start = P1Parse.parseShiftClock(shift.start, on: now), end <= start {
            endDate = end.addingTimeInterval(24 * 60 * 60)
        }
        let remindAt = endDate.addingTimeInterval(-30 * 60)
        if now >= remindAt {
            return "🧽 Before you leave: your period cleaning jobs for this period are unknown to me, so check the current period cleaning sheet."
        }
        return nil
    }

    static func currentShift(_ input: P1Input, now: Date) -> P1Input.Shift? {
        let day = dayString(now)
        return input.schedule?.shifts.first { shift in
            shift.date == day && (shift.store ?? input.settings.store) == input.settings.store
        } ?? input.schedule?.shifts.first
    }

    static func dayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = P1Parse.chicago
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func guardrailApplies(_ input: P1Input) -> Bool {
        let scope = input.settings.laborRulesScope ?? "2801_only"
        if scope == "2801_only" {
            return input.settings.store == "2801"
        }
        return true
    }

    static func guardrailLimit(now: Date) -> Double {
        let weekday = P1Parse.weekdaySundayZero(now)
        // Friday = 6, Saturday = 7
        if weekday == 6 || weekday == 7 {
            return 0.9
        }
        return 0.4
    }

    static func guardrailLine(input: P1Input, now: Date, labor: LaborValues) -> String? {
        guard guardrailApplies(input), let vc = labor.variancePct else { return nil }
        let limit = guardrailLimit(now: now)
        let limitText = Formats.oneDecimal(limit)
        let vcText = Formats.pct(vc)
        if vc > limit {
            return "Variance cost \(vcText) is past today's \(limitText)% guardrail."
        }
        if let previous = input.state?.previous?.varianceCostPct {
            let prev = Formats.round1(previous)
            let rise = Formats.round1(vc - prev)
            if rise >= 0.2 && Formats.round1(vc + (vc - prev)) > limit {
                return "Variance cost \(vcText) is rising toward today's \(limitText)% guardrail."
            }
        }
        return nil
    }

    static func laborQuestion(_ labor: LaborValues) -> String? {
        guard !labor.minimal,
              let laborPct = labor.laborPct,
              let clocked = labor.clocked,
              let ideal = labor.idealHours,
              let inside = labor.inside,
              let de = labor.de,
              laborPct > 30.0,
              Double(clocked) > ideal,
              inside >= 2,
              de >= 1 else {
            return nil
        }
        return "Labor is \(Formats.pct(laborPct)) with \(clocked) on and \(Formats.oneDecimal(ideal)) ideal. Are we keeping up with orders, or should an insider go home?"
    }

    static func cccLine(_ block: P1Input.CCCBlock?) -> String? {
        guard let block else { return "CCCs: couldn't check" }
        if block.readable == false {
            return "CCCs: couldn't check"
        }
        let open = block.rows.filter { row in
            let status = (row.currentStatus ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return status == "O" || status == "CLOSE PENDING"
        }
        if open.isEmpty {
            return "🛎️ Open CCCs: none"
        }
        var counts: [String: Int] = [:]
        var oldest = 0
        for row in open {
            let category = (row.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !category.isEmpty {
                counts[category, default: 0] += 1
            }
            if case .number(let age) = P1Parse.parseNumber(row.caseAgeDays) {
                oldest = max(oldest, Int(age.rounded()))
            }
        }
        let parts = counts.keys.sorted { lhs, rhs in
            let lc = counts[lhs] ?? 0
            let rc = counts[rhs] ?? 0
            if lc != rc { return lc > rc }
            return lhs < rhs
        }.map { "\($0) \(counts[$0] ?? 0)" }
        let detail = parts.isEmpty ? "" : " (\(parts.joined(separator: ", ")))"
        return "🛎️ Open CCCs: \(open.count) not closed\(detail); oldest \(oldest) days"
    }

    static func stuckLines(input: P1Input, now: Date) -> [String] {
        guard input.allOrders?.readable != false, let rows = input.allOrders?.rows else { return [] }
        struct Flag {
            var status: String
            var time: Date
        }
        var flags: [Flag] = []
        for row in rows {
            guard P1Parse.normalizeService(row.service) == "delivery" else { continue }
            let status = row.status ?? ""
            guard status == "Makeline" || status == "Oven" else { continue }
            guard let taken = P1Parse.parseOrderTime(row.time) else { continue }
            if now.timeIntervalSince(taken) >= 24 * 60 {
                flags.append(Flag(status: status, time: taken))
            }
        }
        flags.sort { $0.time < $1.time }
        let statuses = ["Makeline", "Oven"].filter { status in flags.contains { $0.status == status } }
        // Oldest status group first.
        let orderedStatuses = statuses.sorted { lhs, rhs in
            let lt = flags.first { $0.status == lhs }!.time
            let rt = flags.first { $0.status == rhs }!.time
            return lt < rt
        }
        return orderedStatuses.map { status in
            let times = flags.filter { $0.status == status }.map { Formats.clock($0.time, calendar: P1Parse.calendar) }
            if times.count == 1 {
                return "A delivery has shown \(status) since \(times[0]) - worth someone checking."
            }
            return "Deliveries have shown \(status) since \(joinTimes(times)) - worth someone checking."
        }
    }

    static func joinTimes(_ times: [String]) -> String {
        if times.isEmpty { return "" }
        if times.count == 1 { return times[0] }
        if times.count == 2 { return "\(times[0]) and \(times[1])" }
        return "\(times.dropLast().joined(separator: ", ")) and \(times.last!)"
    }

    static func rushLine(_ input: P1Input) -> String? {
        if (input.settings.rushDeLine ?? "on") == "off" { return nil }
        guard let rush = input.rushDe, rush.readable != false, let count = rush.rackWaiting else { return nil }
        let threshold = input.settings.rushDeRackThreshold ?? 2
        guard count >= threshold else { return nil }
        if count == 1 {
            return "🚗 1 delivery order is on the rack waiting for a driver. Consider adding a DE or having someone else make deliveries."
        }
        return "🚗 \(count) delivery orders are on the rack waiting for a driver. Consider adding a DE or having someone else make deliveries."
    }

    static func districtSalesReadable(_ input: P1Input) -> Bool {
        number(input.sales?.royalty) != nil && number(input.sales?.eadt) != nil
    }

    static func districtLaborReadable(_ input: P1Input) -> Bool {
        number(input.labor?.laborPct) != nil
    }

    static func districtWin(_ input: P1Input, salesFresh: Bool, laborFresh: Bool) -> String? {
        // A win compares royalty, eADT, and labor %. If any of those sources is
        // stale or unreadable, print no win line.
        guard salesFresh, laborFresh else { return nil }
        guard let district = input.district, district.readable != false else { return nil }
        let store = input.settings.store
        let others = district.rows.filter { $0.store != store }

        let ownRoyalty = number(input.sales?.royalty)
        let ownEadt = number(input.sales?.eadt)
        let ownLabor = number(input.labor?.laborPct)
        guard ownRoyalty != nil, ownEadt != nil, ownLabor != nil else { return nil }

        if let ownRoyalty {
            let readable = others.compactMap { row -> (String, Double)? in
                guard let value = number(row.royalty) else { return nil }
                return (row.store, value)
            }
            if readable.count >= 2 && readable.allSatisfy({ ownRoyalty > $0.1 }) {
                return "🏅 Most royalty sales in the district at \(Formats.money(ownRoyalty)). Nice work!"
            }
        }
        if let ownEadt {
            let readable = others.compactMap { row -> (String, Double)? in
                guard let value = number(row.eadt) else { return nil }
                return (row.store, value)
            }
            if readable.count >= 2 && readable.allSatisfy({ ownEadt < $0.1 }) {
                return "🏅 Fastest eADT in the district at \(Formats.oneDecimal(ownEadt)). Nice work!"
            }
        }
        if let ownLabor {
            let readable = others.compactMap { row -> (String, Double)? in
                guard let value = number(row.laborPct) else { return nil }
                return (row.store, value)
            }
            if readable.count >= 2 && readable.allSatisfy({ ownLabor < $0.1 }) {
                return "🏅 Lowest labor % in the district at \(Formats.pct(ownLabor)). Nice work!"
            }
        }

        // Head-to-head needs at least 2 readable other stores on the compared metric.
        if let ownRoyalty, let ownEadt {
            let both = others.compactMap { row -> String? in
                guard let royalty = number(row.royalty), let eadt = number(row.eadt) else { return nil }
                if ownRoyalty > royalty && ownEadt < eadt { return row.store }
                return nil
            }
            let readableBoth = others.filter { number($0.royalty) != nil && number($0.eadt) != nil }
            if readableBoth.count >= 2 && !both.isEmpty {
                return "🏅 Beating \(Formats.storeList(both)) on both sales and eADT. Nice work!"
            }
        }
        if let ownEadt {
            let faster = others.compactMap { row -> String? in
                guard let eadt = number(row.eadt) else { return nil }
                if eadt - ownEadt >= 1.0 { return row.store }
                return nil
            }
            let readable = others.filter { number($0.eadt) != nil }
            if readable.count >= 2 && !faster.isEmpty {
                return "🏅 eADT is more than a minute faster than \(Formats.storeList(faster)). Nice work!"
            }
        }
        if let ownRoyalty {
            let ahead = others.compactMap { row -> String? in
                guard let royalty = number(row.royalty) else { return nil }
                if ownRoyalty > royalty { return row.store }
                return nil
            }
            let readable = others.filter { number($0.royalty) != nil }
            if readable.count >= 2 && !ahead.isEmpty {
                return "🏅 Ahead of \(Formats.storeList(ahead)) on royalty sales. Nice work!"
            }
        }
        return nil
    }

    static func number(_ raw: String?) -> Double? {
        if case .number(let value) = P1Parse.parseNumber(raw) {
            return value
        }
        return nil
    }
}
