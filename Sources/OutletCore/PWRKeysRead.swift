import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum KeysReadOutcome: Equatable, Sendable {
    case summary(KeysSummaryRow)
    case loadAndGo(LoadAndGoFooters)
    case mismatch(shown: String, expected: String)
    case unreadable(String)
    case signedOut
    case storeNotVisible(String)
    case storeListUnavailable
    case failed(String)
}

public protocol PWRReportSession: Sendable {
    func reportSignedIn() async -> Bool
    func reportAccessibleStores() async -> [String]
    func readKeysSummary(expectedStore: String, scope: KeysDateScope, day: Date) async -> KeysReadOutcome
    func readLoadAndGo(expectedStore: String, scope: KeysDateScope, day: Date) async -> KeysReadOutcome
}

extension PWRNativeSession: PWRReportSession {
    public func reportSignedIn() async -> Bool { signedIn && !latched && !userSignedOut }

    public func reportAccessibleStores() async -> [String] { accessibleStores }

    public func readKeysSummary(expectedStore: String, scope: KeysDateScope, day: Date) async -> KeysReadOutcome {
        await readKeys(expectedStore: expectedStore, scope: scope, report: 4, day: day) { html, store in
            if let row = KeysReportParse.summaryRow(from: html, expectedStore: store) {
                if KeysReportParse.metricCellsAreEmpty(row) {
                    return .failed("no data for this day")
                }
                return .summary(row)
            }
            if let shown = KeysReportParse.shownStore(from: html) {
                return .mismatch(shown: shown, expected: store)
            }
            return .unreadable("Keys Summary had no store row")
        }
    }

    public func readLoadAndGo(expectedStore: String, scope: KeysDateScope, day: Date) async -> KeysReadOutcome {
        await readKeys(expectedStore: expectedStore, scope: scope, report: 710, day: day) { html, store in
            if let shown = KeysReportParse.shownStore(from: html), shown != store {
                return .mismatch(shown: shown, expected: store)
            }
            if let footers = KeysReportParse.loadAndGoFooters(from: html, expectedStore: store) {
                return .loadAndGo(footers)
            }
            return .unreadable("Load and Go missing")
        }
    }

    private func readKeys(
        expectedStore: String,
        scope: KeysDateScope,
        report: Int,
        day: Date,
        parse: (String, String) -> KeysReadOutcome
    ) async -> KeysReadOutcome {
        let started = generation
        if userSignedOut || generation != started { return .signedOut }
        if latched { return .failed(latchStatus?.plainMessage ?? PWRSessionStatus.latched.plainMessage) }
        guard signedIn else { return .signedOut }
        guard !accessibleStores.isEmpty else { return .storeListUnavailable }
        guard PWRStoreAccess.allows(expectedStore, in: accessibleStores) else { return .storeNotVisible(expectedStore) }

        let first = await readKeysOnce(expectedStore: expectedStore, scope: scope, report: report, day: day, generation: started, parse: parse)
        if userSignedOut || generation != started { return .signedOut }
        if case .mismatch = first {
            let retry = await readKeysOnce(expectedStore: expectedStore, scope: scope, report: report, day: day, generation: started, parse: parse)
            if userSignedOut || generation != started { return .signedOut }
            if case .mismatch(let shown, let expected) = retry {
                return .mismatch(shown: shown, expected: expected)
            }
            if case .summary = retry { return retry }
            if case .loadAndGo = retry { return retry }
            if case .mismatch(let shown, let expected) = first {
                return .mismatch(shown: shown, expected: expected)
            }
        }
        return first
    }

    private func readKeysOnce(
        expectedStore: String,
        scope: KeysDateScope,
        report: Int,
        day: Date,
        generation started: Int,
        parse: (String, String) -> KeysReadOutcome
    ) async -> KeysReadOutcome {
        do {
            if userSignedOut || started != generation { return .signedOut }
            let reportName = report == 710 ? "Load and Go" : "Keys Summary"
            let dayLabel = scope.dayLabel
            let query = keysQuery(store: expectedStore, scope: scope, report: report)
            let pagePath = "/PWR/MobileJS/MobileKeys.aspx?RPT=\(report)&RGID=2&\(query)"
            let page = try await keysGet(path: pagePath)
            rememberPage(page)
            noteKeys("\(reportName) \(dayLabel) page status \(page.status)")
            if userSignedOut || started != generation { return .signedOut }
            if page.status != 200 {
                return .failed("PWR error \(page.status) on page")
            }
            let pageKind = PWRPageClassifier.classify(page.body)
            if pageKind != .ok {
                return mapKind(pageKind)
            }
            let fields = PWRFormParser.hiddenFields(in: page.body)
            var bodyFields = fields
            bodyFields.append(("scopeCode", "sr_\(expectedStore)"))
            bodyFields.append(("date-selection", scope.selectionLabel))
            bodyFields.append(("dateOptionName", scope.optionName))
            if let custom = scope.customDay {
                let stamp = ReportCalendar.pwrDate(custom)
                bodyFields.append(("custom_date_begin_selector", stamp))
                bodyFields.append(("custom_date_end_selector", stamp))
                bodyFields.append(("customDateBegin", stamp))
                bodyFields.append(("customDateEnd", stamp))
            }
            bodyFields.append(("__CALLBACKPARAM", "c0:"))
            let body = PWRFormParser.formBody(bodyFields)
            if userSignedOut || started != generation { return .signedOut }
            let grid = try await keysPost(
                path: "/PWR/MobileJS/MobileKeys.aspx?RPT=\(report)&RGID=2",
                body: body
            )
            if userSignedOut || started != generation { return .signedOut }
            let inspect = KeysReportParse.gridInspect(grid.body, expectedStore: expectedStore)
            let pageDate = KeysReportParse.selectedDateOption(in: page.body)
            let selected = pageDate == "none" ? inspect.selectedDate : pageDate
            let shown = KeysReportParse.shownDateLabel(in: grid.body) ?? KeysReportParse.shownDateLabel(in: page.body) ?? "none"
            let fieldNames = bodyFields.map(\.0).joined(separator: ",")
            noteKeys(
                "\(reportName) requested \(ReportCalendar.pwrDate(day)) selected \(selected) range \(shown) fields \(fieldNames) rows \(inspect.dataRows) headers \(inspect.headers) store \(inspect.storeMatched ? "yes" : "no") grid status \(grid.status)"
            )
            if grid.status != 200 {
                return .failed("PWR error \(grid.status) on grid")
            }
            let gridKind = PWRPageClassifier.classify(grid.body)
            if gridKind != .ok {
                return mapKind(gridKind)
            }
            if shown != "none", !KeysReportParse.shownDatesMatch(label: shown, scope: scope, day: day) {
                return .failed("PWR returned a different day")
            }
            lastPageHTML = grid.body
            lastPagePath = "/PWR/MobileJS/MobileKeys.aspx"
            let parsed = parse(grid.body, expectedStore)
            if case .unreadable = parsed {
                return .failed("PWR returned no store row")
            }
            return parsed
        } catch let status as PWRSessionStatus {
            if userSignedOut || started != generation { return .signedOut }
            if status == .loggedOut { return .signedOut }
            return .failed(status.plainMessage)
        } catch {
            if userSignedOut || started != generation { return .signedOut }
            return .unreadable("PWR couldn't be read.")
        }
    }

    private func noteKeys(_ message: String) {
        diagnostics?.write(category: "pwr", message)
    }

    private func keysQuery(store: String, scope: KeysDateScope, report: Int) -> String {
        var parts = [
            "rptID=\(report)",
            "scopeCode=sr_\(store)",
            "dateOptionName=\(scope.optionName)",
            "date-selection=\(scope.selectionLabel.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? scope.selectionLabel)",
        ]
        if let day = scope.customDay {
            let stamp = ReportCalendar.pwrDate(day)
            parts.append("customDateBegin=\(stamp)")
            parts.append("customDateEnd=\(stamp)")
            parts.append("custom_date_begin_selector=\(stamp)")
            parts.append("custom_date_end_selector=\(stamp)")
        }
        return parts.joined(separator: "&")
    }

    private func mapKind(_ kind: PWRPageKind) -> KeysReadOutcome {
        switch kind {
        case .signIn, .loggedOut:
            return .signedOut
        default:
            return .failed(PWRPageClassifier.status(for: kind).plainMessage)
        }
    }

    private func keysGet(path: String) async throws -> HTTPText {
        try await get(path: path, xhr: true)
    }

    private func keysPost(path: String, body: Data) async throws -> HTTPText {
        try await post(path: path, body: body, contentType: "application/x-www-form-urlencoded", xhr: true)
    }
}
