import Foundation

public enum OnDemandReportKind: String, Equatable, Sendable, CaseIterable {
    case clubTime
    case dailyMetrics
    case mbrGoals

    public var title: String {
        switch self {
        case .clubTime: return "Club Time Report"
        case .dailyMetrics: return "Daily metrics"
        case .mbrGoals: return "MBR Goals"
        }
    }
}

public struct ReportProgress: Equatable, Sendable {
    public var percent: Int
    public var step: String
    public var completed: Int
    public var planned: Int

    public init(percent: Int, step: String, completed: Int, planned: Int) {
        self.percent = percent
        self.step = step
        self.completed = completed
        self.planned = planned
    }
}

public enum ReportGatherOutcome: Equatable, Sendable {
    case clubTime(P4ClubTimeReport)
    case dailyMetrics(P3DailyMetrics)
    case mbrGoals(MBRGoalsDayReport)
    case cancelled
    case failed(String)
}

public final class ReportCancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    public init() {}

    public func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

public struct ReportGatherer: Sendable {
    public var session: PWRReportSession
    public var goals: MBRGoalsTable
    public var now: Date

    public init(session: PWRReportSession, goals: MBRGoalsTable = .load(), now: Date = Date()) {
        self.session = session
        self.goals = goals
        self.now = now
    }

    public func gather(
        kind: OnDemandReportKind,
        store: String,
        mbrDate: Date? = nil,
        cancel: ReportCancelFlag,
        progress: @escaping @Sendable (ReportProgress) -> Void
    ) async -> ReportGatherOutcome {
        guard await session.reportSignedIn() else {
            return .failed("Sign in to PWR first.")
        }
        if cancel.isCancelled { return .cancelled }
        let stores = await session.reportAccessibleStores()
        guard !stores.isEmpty else {
            return .failed("The PWR store list could not be read.")
        }
        guard stores.contains(store) else {
            return .failed("This PWR login can't see store \(store)")
        }

        switch kind {
        case .clubTime:
            return await gatherClubTime(store: store, cancel: cancel, progress: progress)
        case .dailyMetrics:
            return await gatherDailyMetrics(store: store, cancel: cancel, progress: progress)
        case .mbrGoals:
            let date = mbrDate ?? ReportCalendar.yesterday(from: now)
            if ReportCalendar.isTodayOrFuture(date, now: now) {
                return .failed("Pick a past day. Today and future dates are not available.")
            }
            return await gatherMBR(store: store, date: date, cancel: cancel, progress: progress)
        }
    }

    private func gatherClubTime(
        store: String,
        cancel: ReportCancelFlag,
        progress: @escaping @Sendable (ReportProgress) -> Void
    ) async -> ReportGatherOutcome {
        let latest = ReportCalendar.yesterday(from: now)
        let days = P4ClubTimeReport.plannedDays(latest: latest)
        let planned = 1 + days.count
        emit(progress, completed: 0, planned: planned, step: "Checking store \(store)")
        if cancel.isCancelled { return .cancelled }
        emit(progress, completed: 1, planned: planned, step: "Store \(store) is ready")

        var rows: [String: KeysSummaryRow?] = [:]
        var failedDays: [String] = []
        var pendingEmpty: [(Date, String)] = []
        var firstFailure: String?
        var parsedDays = 0
        var lastDataDay: Date?
        for (index, day) in days.enumerated() {
            if cancel.isCancelled { return .cancelled }
            if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
            let label = ReportCalendar.shortDay(day)
            emit(
                progress,
                completed: 1 + index,
                planned: planned,
                step: "Reading \(label) (\(index + 1) of \(days.count))"
            )
            let scope: KeysDateScope = ReportCalendar.isoDate(day) == ReportCalendar.isoDate(latest) ? .latestDate : .custom(day)
            let outcome = await session.readKeysSummary(expectedStore: store, scope: scope, day: day)
            if cancel.isCancelled { return .cancelled }
            if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
            switch outcome {
            case .summary(let row):
                rows[ReportCalendar.isoDate(day)] = row
                parsedDays += 1
                lastDataDay = day
            case .notInYet:
                rows[ReportCalendar.isoDate(day)] = nil
                pendingEmpty.append((day, label))
            case .mismatch(let shown, let expected):
                return .failed(PWRStoreMatch.mismatchMessage(shown: shown, expected: expected))
            case .storeNotVisible(let missing):
                return .failed("This PWR login can't see store \(missing)")
            case .storeListUnavailable:
                return .failed("The PWR store list could not be read.")
            case .signedOut:
                return .failed("PWR is signed out.")
            case .failed(let reason), .unreadable(let reason):
                rows[ReportCalendar.isoDate(day)] = nil
                failedDays.append("\(label): \(reason)")
                if firstFailure == nil { firstFailure = "\(label): \(reason)" }
            case .loadAndGo:
                rows[ReportCalendar.isoDate(day)] = nil
                failedDays.append("\(label): PWR returned no store row")
                if firstFailure == nil { firstFailure = "\(label): PWR returned no store row" }
            }
            emit(
                progress,
                completed: 2 + index,
                planned: planned,
                step: "Read \(label) (\(index + 1) of \(days.count))"
            )
        }
        for (day, label) in pendingEmpty {
            if let lastDataDay, ReportCalendar.startOfDay(day) > ReportCalendar.startOfDay(lastDataDay) {
                continue
            }
            failedDays.append("\(label): PWR returned no store row")
            if firstFailure == nil { firstFailure = "\(label): PWR returned no store row" }
        }
        if parsedDays == 0 {
            return .failed(firstFailure ?? "PWR returned no store row for Keys Summary")
        }
        let notInYetDays = Set(pendingEmpty.compactMap { day, _ -> String? in
            guard let lastDataDay, ReportCalendar.startOfDay(day) > ReportCalendar.startOfDay(lastDataDay) else { return nil }
            return ReportCalendar.isoDate(day)
        })
        var report = P4ClubTimeReport.build(store: store, latest: latest, days: rows, notInYetDays: notInYetDays)
        report.failedDays = failedDays
        emit(progress, completed: planned, planned: planned, step: "Club Time Report is ready")
        return .clubTime(report)
    }

    private func gatherDailyMetrics(
        store: String,
        cancel: ReportCancelFlag,
        progress: @escaping @Sendable (ReportProgress) -> Void
    ) async -> ReportGatherOutcome {
        let planned = 4
        emit(progress, completed: 0, planned: planned, step: "Checking store \(store)")
        if cancel.isCancelled { return .cancelled }
        emit(progress, completed: 1, planned: planned, step: "Store \(store) is ready")

        let yesterday = ReportCalendar.yesterday(from: now)
        let reads: [(String, KeysDateScope)] = [
            ("yesterday", .latestDate),
            ("week to date", .weekToDate),
            ("period to date", .periodWeeksToDate),
        ]
        var sections: [KeysSummaryRow?] = []
        var sectionReasons: [String?] = []
        var parsedSections = 0
        var firstFailure: String?
        for (index, item) in reads.enumerated() {
            if cancel.isCancelled { return .cancelled }
            if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
            emit(progress, completed: 1 + index, planned: planned, step: "Reading \(item.0) (\(index + 1) of 3)")
            let outcome = await session.readKeysSummary(expectedStore: store, scope: item.1, day: yesterday)
            if cancel.isCancelled { return .cancelled }
            if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
            switch outcome {
            case .summary(let row):
                sections.append(row)
                sectionReasons.append(nil)
                parsedSections += 1
            case .mismatch(let shown, let expected):
                return .failed(PWRStoreMatch.mismatchMessage(shown: shown, expected: expected))
            case .storeNotVisible(let missing):
                return .failed("This PWR login can't see store \(missing)")
            case .storeListUnavailable:
                return .failed("The PWR store list could not be read.")
            case .signedOut:
                return .failed("PWR is signed out.")
            case .failed(let reason), .unreadable(let reason):
                sections.append(nil)
                sectionReasons.append(reason)
                if firstFailure == nil { firstFailure = reason }
            case .notInYet:
                sections.append(nil)
                sectionReasons.append("PWR returned no store row")
                if firstFailure == nil { firstFailure = "PWR returned no store row" }
            case .loadAndGo:
                sections.append(nil)
                sectionReasons.append("PWR returned no store row")
                if firstFailure == nil { firstFailure = "PWR returned no store row" }
            }
            emit(progress, completed: 2 + index, planned: planned, step: "Read \(item.0) (\(index + 1) of 3)")
        }
        if parsedSections == 0 {
            return .failed(firstFailure ?? "PWR returned no store row for Keys Summary")
        }

        var yesterdayValues = sections[0].map { P3SectionValues.from(row: $0, date: yesterday) } ?? P3SectionValues(labelDate: yesterday)
        yesterdayValues.failureReason = sectionReasons[0]
        var wtd = sections[1].map { P3SectionValues.from(row: $0, date: yesterday) } ?? P3SectionValues()
        wtd.failureReason = sectionReasons[1]
        if wtd.rangeText == nil {
            let monday = ReportCalendar.mondayOfWeek(containing: yesterday)
            wtd.rangeText = "\(ReportCalendar.weekdayShort(monday))–\(ReportCalendar.weekdayShort(yesterday))"
        }
        var ptd = sections[2].map { P3SectionValues.from(row: $0, date: nil) } ?? P3SectionValues()
        ptd.failureReason = sectionReasons[2]
        let report = P3DailyMetrics(store: store, now: now, yesterday: yesterdayValues, wtd: wtd, ptd: ptd)
        emit(progress, completed: planned, planned: planned, step: "Daily metrics are ready")
        return .dailyMetrics(report)
    }

    private func gatherMBR(
        store: String,
        date: Date,
        cancel: ReportCancelFlag,
        progress: @escaping @Sendable (ReportProgress) -> Void
    ) async -> ReportGatherOutcome {
        let planned = 3
        emit(progress, completed: 0, planned: planned, step: "Checking store \(store)")
        if cancel.isCancelled { return .cancelled }
        emit(progress, completed: 1, planned: planned, step: "Store \(store) is ready")

        let yesterday = ReportCalendar.yesterday(from: now)
        let scope: KeysDateScope = ReportCalendar.isoDate(date) == ReportCalendar.isoDate(yesterday) ? .latestDate : .custom(date)
        let dayLabel = ReportCalendar.shortDay(date)

        if cancel.isCancelled { return .cancelled }
        if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
        emit(progress, completed: 1, planned: planned, step: "Reading Keys Summary for \(dayLabel) (1 of 2)")
        let summaryOutcome = await session.readKeysSummary(expectedStore: store, scope: scope, day: date)
        if cancel.isCancelled { return .cancelled }
        if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
        let summary: KeysSummaryRow?
        switch summaryOutcome {
        case .summary(let row):
            summary = row
        case .mismatch(let shown, let expected):
            return .failed(PWRStoreMatch.mismatchMessage(shown: shown, expected: expected))
        case .storeNotVisible(let missing):
            return .failed("This PWR login can't see store \(missing)")
        case .storeListUnavailable:
            return .failed("The PWR store list could not be read.")
        case .signedOut:
            return .failed("PWR is signed out.")
        case .failed(let reason), .unreadable(let reason):
            return .failed(reason)
        case .notInYet:
            return .failed("PWR returned no store row")
        case .loadAndGo:
            return .failed("PWR returned no store row for Keys Summary, day \(dayLabel)")
        }
        emit(progress, completed: 2, planned: planned, step: "Read Keys Summary for \(dayLabel) (1 of 2)")

        if cancel.isCancelled { return .cancelled }
        if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
        emit(progress, completed: 2, planned: planned, step: "Reading Load and Go for \(dayLabel) (2 of 2)")
        let loadOutcome = await session.readLoadAndGo(expectedStore: store, scope: scope, day: date)
        if cancel.isCancelled { return .cancelled }
        if !(await session.reportSignedIn()) { return .failed("PWR is signed out.") }
        let load: LoadAndGoFooters?
        switch loadOutcome {
        case .loadAndGo(let footers):
            load = footers
        case .mismatch(let shown, let expected):
            return .failed(PWRStoreMatch.mismatchMessage(shown: shown, expected: expected))
        case .storeNotVisible(let missing):
            return .failed("This PWR login can't see store \(missing)")
        case .storeListUnavailable:
            return .failed("The PWR store list could not be read.")
        case .signedOut:
            return .failed("PWR is signed out.")
        case .failed(let reason):
            return .failed(reason)
        case .unreadable, .summary, .notInYet:
            load = nil
        }
        emit(progress, completed: 3, planned: planned, step: "MBR Goals is ready")
        let report = MBRGoalsDayReport.build(store: store, date: date, summary: summary, loadAndGo: load, goals: goals)
        return .mbrGoals(report)
    }

    private func emit(
        _ progress: @escaping @Sendable (ReportProgress) -> Void,
        completed: Int,
        planned: Int,
        step: String
    ) {
        let percent = planned == 0 ? 0 : Int((Double(completed) / Double(planned) * 100).rounded())
        progress(ReportProgress(percent: min(100, percent), step: step, completed: completed, planned: planned))
    }
}

public enum OnDemandReportRender {
    public static func render(_ outcome: ReportGatherOutcome, widthDots: Int) throws -> RenderedReceipt? {
        switch outcome {
        case .clubTime(let report):
            return try P4ClubTimeRenderer.render(report, widthDots: widthDots)
        case .dailyMetrics(let report):
            return try report.render(widthDots: widthDots)
        case .mbrGoals(let report):
            return try MBRGoalsRenderer.render(report, widthDots: widthDots)
        case .cancelled, .failed:
            return nil
        }
    }
}
