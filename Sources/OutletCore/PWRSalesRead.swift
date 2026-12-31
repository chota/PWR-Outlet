import Foundation

public struct PWRSalesValues: Equatable, Sendable {
    public var store: String
    public var royalty: String?
    public var orders: String?
    public var futureCount: String?
    public var otdLast30: String?
    public var loadLast30: String?
    public var eadt: String?
    public var extremeDeliveries: String?
    public var avgLoad: String?
    public var asOfEastern: String?

    public init(
        store: String,
        royalty: String? = nil,
        orders: String? = nil,
        futureCount: String? = nil,
        otdLast30: String? = nil,
        loadLast30: String? = nil,
        eadt: String? = nil,
        extremeDeliveries: String? = nil,
        avgLoad: String? = nil,
        asOfEastern: String? = nil
    ) {
        self.store = store
        self.royalty = royalty
        self.orders = orders
        self.futureCount = futureCount
        self.otdLast30 = otdLast30
        self.loadLast30 = loadLast30
        self.eadt = eadt
        self.extremeDeliveries = extremeDeliveries
        self.avgLoad = avgLoad
        self.asOfEastern = asOfEastern
    }

    public var displayLines: [String] {
        [
            "Store \(store)",
            "Today's Royalty Sales: \(royalty ?? "—")",
            "Today's Ord Ct: \(orders ?? "—")",
            "Today's Future Timed Order Ct: \(futureCount ?? "—")",
            "OTD Last 30: \(otdLast30 ?? "—")",
            "Load Last 30: \(loadLast30 ?? "—")",
            "eADT: \(eadt ?? "—")",
            "# Extreme Deliveries: \(extremeDeliveries ?? "—")",
            "Avg Load: \(avgLoad ?? "—")",
            "As Of (Eastern Time): \(asOfEastern ?? "—")",
        ]
    }
}

public enum PWRReadOutcome: Equatable, Sendable {
    case signedOut
    case values(PWRSalesValues)
    case mismatch(shown: String, expected: String)
    case unreadable(String)
}

/// Discards a read that finishes after sign out began.
public struct PWRSessionGate: Equatable, Sendable {
    public private(set) var generation = 0
    public private(set) var liveSales: PWRSalesValues?

    public init() {}

    public mutating func beginSignOut() {
        generation += 1
        liveSales = nil
    }

    public mutating func apply(_ outcome: PWRReadOutcome, generation: Int) -> Bool {
        guard generation == self.generation else { return false }
        if case .values(let values) = outcome {
            liveSales = values
        } else {
            liveSales = nil
        }
        return true
    }
}

public enum PWRStoreMatch {
    public static func mismatchMessage(shown: String, expected: String) -> String {
        "PWR shows store \(shown), expected \(expected)"
    }

    /// First mismatch asks for one retry. A second mismatch is reported.
    public static func decide(shown: String, expected: String, alreadyRetried: Bool) -> PWRReadOutcome? {
        if shown == expected { return nil }
        if alreadyRetried {
            return .mismatch(shown: shown, expected: expected)
        }
        return nil
    }
}

public protocol PWRClock: Sendable {
    func now() -> Date
    func sleep(milliseconds: Int) async
}

public struct SystemPWRClock: PWRClock {
    public init() {}
    public func now() -> Date { Date() }
    public func sleep(milliseconds: Int) async {
        try? await Task.sleep(nanoseconds: UInt64(milliseconds) * 1_000_000)
    }
}

public protocol PWRPageEvaluating: Sendable {
    func evaluate(_ script: String) async throws -> String
}

public enum PWRQueueError: Error, Equatable {
    case cancelled
    case signedOut
    case timedOut
}

public actor PWRActionQueue {
    /// Default gap matches the 1 s wait setting. Tests may still read this.
    public static var minimumGapMilliseconds: Int { PWRWaitSetting.default.milliseconds }
    public static let signOutStopCapMilliseconds = 2000
    private var lastStarted: Date?
    private var running = false
    private var signedOut = false
    private var epoch = 0
    private var cancelRunning = false
    private var waitSetting: PWRWaitSetting
    private let clock: PWRClock

    public static let shared = PWRActionQueue(clock: SystemPWRClock())

    public init(clock: PWRClock, wait: PWRWaitSetting = .default) {
        self.clock = clock
        self.waitSetting = wait
    }

    public var currentWait: PWRWaitSetting { waitSetting }
    public var gapMilliseconds: Int { waitSetting.milliseconds }

    public func setWait(_ setting: PWRWaitSetting) {
        waitSetting = setting
    }

    public var isSignedOut: Bool { signedOut }
    public var isRunning: Bool { running }

    public func markSignedIn() {
        signedOut = false
        cancelRunning = false
    }

    /// Sign out skips the spacing wait. Pending reads are cancelled. The
    /// running action may finish, up to the 2 s cap. If it is still running
    /// after the cap, it is asked to stop, and this method returns only after
    /// that action has actually stopped.
    public func signOut(stopRunningWork: (@Sendable () async -> Void)? = nil) async {
        signedOut = true
        epoch += 1
        let started = clock.now()
        while running {
            let elapsed = clock.now().timeIntervalSince(started) * 1000
            if elapsed >= Double(Self.signOutStopCapMilliseconds) {
                cancelRunning = true
                break
            }
            let remaining = Double(Self.signOutStopCapMilliseconds) - elapsed
            await clock.sleep(milliseconds: min(20, max(1, Int(remaining.rounded(.up)))))
        }
        if running {
            await stopRunningWork?()
            cancelRunning = true
        }
        while running {
            cancelRunning = true
            await clock.sleep(milliseconds: 20)
        }
    }

    public func perform<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await perform(allowSignedOut: false, work)
    }

    /// Used only to see whether PWR is signed in again after Sign out.
    public func probe<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await perform(allowSignedOut: true, work)
    }

    private func perform<T: Sendable>(allowSignedOut: Bool, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        if signedOut && !allowSignedOut { throw PWRQueueError.signedOut }
        let myEpoch = epoch
        while running {
            if (!allowSignedOut && signedOut) || epoch != myEpoch { throw PWRQueueError.cancelled }
            await clock.sleep(milliseconds: 20)
        }
        if (!allowSignedOut && signedOut) || epoch != myEpoch { throw PWRQueueError.cancelled }
        running = true
        cancelRunning = false
        defer {
            running = false
            cancelRunning = false
        }
        if let lastStarted {
            let elapsed = clock.now().timeIntervalSince(lastStarted) * 1000
            let remaining = Double(waitSetting.milliseconds) - elapsed
            if remaining > 0 {
                await clock.sleep(milliseconds: Int(remaining.rounded(.up)))
            }
        }
        if (!allowSignedOut && signedOut) || epoch != myEpoch || cancelRunning { throw PWRQueueError.cancelled }
        lastStarted = clock.now()
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await work() }
            group.addTask {
                while !Task.isCancelled {
                    if await self.cancelRunning { throw PWRQueueError.timedOut }
                    await self.clock.sleep(milliseconds: 20)
                }
                throw PWRQueueError.cancelled
            }
            let value = try await group.next()!
            group.cancelAll()
            return value
        }
    }
}

public enum PWRSalesParser {
    public static let allowedHeaders = [
        "Store",
        "Today's Royalty Sales",
        "Today's Ord Ct",
        "Today's Ord Cnt",
        "Today's Future Timed Order Ct",
        "OTD Last 30",
        "Load Last 30",
        "eADT",
        "# Extreme Deliveries",
        "Avg Load",
        "As Of (Eastern Time)",
    ]

    public static func values(fromJSON json: String) -> PWRSalesValues? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }
        if object["signedOut"] as? Bool == true {
            return nil
        }
        guard let store = string(object["store"]), !store.isEmpty else { return nil }
        return PWRSalesValues(
            store: store,
            royalty: string(object["royalty"]),
            orders: string(object["orders"]),
            futureCount: string(object["futureCount"]),
            otdLast30: string(object["otdLast30"]),
            loadLast30: string(object["loadLast30"]),
            eadt: string(object["eadt"]),
            extremeDeliveries: string(object["extremeDeliveries"]),
            avgLoad: string(object["avgLoad"]),
            asOfEastern: string(object["asOfEastern"])
        )
    }

    public static func parseHTML(_ html: String) -> PWRReadOutcome {
        if html.localizedCaseInsensitiveContains("txtUsername")
            || html.localizedCaseInsensitiveContains("PWR Logged Out")
            || html.localizedCaseInsensitiveContains("Login.aspx")
        {
            return .signedOut
        }
        let headers = extractHeaders(html)
        let cells = extractFirstDataRow(html)
        guard !headers.isEmpty, cells.count >= headers.count else {
            return .unreadable("Sales grid missing")
        }
        func cell(_ names: [String]) -> String? {
            for name in names {
                if let index = headers.firstIndex(of: name), index < cells.count {
                    return cells[index]
                }
            }
            return nil
        }
        guard let store = cell(["Store"]), !store.isEmpty else {
            return .unreadable("Store missing")
        }
        return .values(
            PWRSalesValues(
                store: store,
                royalty: cell(["Today's Royalty Sales"]),
                orders: cell(["Today's Ord Ct", "Today's Ord Cnt"]),
                futureCount: cell(["Today's Future Timed Order Ct"]),
                otdLast30: cell(["OTD Last 30"]),
                loadLast30: cell(["Load Last 30"]),
                eadt: cell(["eADT"]),
                extremeDeliveries: cell(["# Extreme Deliveries"]),
                avgLoad: cell(["Avg Load"]),
                asOfEastern: cell(["As Of (Eastern Time)"])
            )
        )
    }

    private static func extractHeaders(_ html: String) -> [String] {
        matches(html, pattern: "class=\"dxgvHeader[^\"]*\"[^>]*>(.*?)</t[dh]>")
            .map(stripTags)
            .filter { !$0.isEmpty }
    }

    private static func extractFirstDataRow(_ html: String) -> [String] {
        guard let rowRange = html.range(of: "dxgvDataRow") else { return [] }
        let tail = String(html[rowRange.lowerBound...])
        guard let end = tail.range(of: "</tr>") else { return [] }
        let row = String(tail[..<end.lowerBound])
        return matches(row, pattern: "class=\"dxgv\"[^>]*>(.*?)</td>")
            .map(stripTags)
    }

    private static func matches(_ text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard match.numberOfRanges > 1, let inner = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[inner])
        }
    }

    private static func stripTags(_ raw: String) -> String {
        raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func string(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }
}

public struct PWRSalesReader: Sendable {
    public var queue: PWRActionQueue
    public var page: PWRPageEvaluating
    public var overrides: SelectorOverrideStore

    public init(queue: PWRActionQueue, page: PWRPageEvaluating, overrides: SelectorOverrideStore = SelectorOverrideStore()) {
        self.queue = queue
        self.page = page
        self.overrides = overrides
    }

    public func read(expectedStore: String) async -> PWRReadOutcome {
        do {
            let first = try await readOnce(expectedStore: expectedStore)
            switch first {
            case .values(let values) where values.store != expectedStore:
                let second = try await readOnce(expectedStore: expectedStore)
                if case .values(let retry) = second, retry.store == expectedStore {
                    return .values(retry)
                }
                if case .values(let retry) = second {
                    return .mismatch(shown: retry.store, expected: expectedStore)
                }
                return .mismatch(shown: values.store, expected: expectedStore)
            default:
                return first
            }
        } catch let error as PWRQueueError {
            switch error {
            case .signedOut, .cancelled, .timedOut:
                return .signedOut
            }
        } catch {
            return .unreadable("PWR couldn't be read.")
        }
    }

    private func readOnce(expectedStore: String) async throws -> PWRReadOutcome {
        let signed = try await queue.perform {
            try await page.evaluate(PWRReaderScript.signedOutCheck)
        }
        if signed == "signedOut" {
            return .signedOut
        }
        _ = try await queue.perform {
            try await page.evaluate(PWRReaderScript.openRealTime(overrides: overrides))
        }
        _ = try await queue.perform {
            try await page.evaluate(PWRReaderScript.openSalesTab(overrides: overrides))
        }
        _ = try await queue.perform {
            try await page.evaluate(PWRReaderScript.openScope)
        }
        _ = try await queue.perform {
            try await page.evaluate(PWRReaderScript.selectStore(expectedStore, overrides: overrides))
        }
        _ = try await queue.perform {
            try await page.evaluate(PWRReaderScript.selectToday(overrides: overrides))
        }
        let json = try await queue.perform {
            try await page.evaluate(PWRReaderScript.readSales(overrides: overrides))
        }
        if json.contains("\"signedOut\":true") {
            return .signedOut
        }
        guard let values = PWRSalesParser.values(fromJSON: json) else {
            return .unreadable("Sales values missing")
        }
        return .values(values)
    }
}
