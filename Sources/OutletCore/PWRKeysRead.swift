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
    case notInYet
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
            if KeysReportParse.replyHasNoStoreData(html) {
                return .notInYet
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
        if case .signedOut = first {
            let relogin = await silentReloginOnce(generation: started)
            if userSignedOut || generation != started { return .signedOut }
            if relogin != .ok {
                return .failed("Signed out of PWR. \(relogin.plainMessage)")
            }
            let again = await readKeysOnce(expectedStore: expectedStore, scope: scope, report: report, day: day, generation: started, parse: parse)
            if case .signedOut = again {
                return .failed("Signed out of PWR. PWR logged this session out.")
            }
            if case .summary = again { noteSuccessfulReportRead() }
            if case .loadAndGo = again { noteSuccessfulReportRead() }
            if case .notInYet = again { noteSuccessfulReportRead() }
            return again
        }
        if case .summary = first { noteSuccessfulReportRead() }
        if case .loadAndGo = first { noteSuccessfulReportRead() }
        if case .notInYet = first { noteSuccessfulReportRead() }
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
            let pagePath = "/PWR/MobileJS/MobileKeys.aspx?RPT=\(report)&RGID=2"
            let page = try await keysGet(path: pagePath)
            rememberPage(page)
            if page.url.path.lowercased().hasSuffix("/login.aspx")
                || PWRPageClassifier.classify(page.body, url: page.url) == .signIn
                || PWRPageClassifier.classify(page.body, url: page.url) == .loggedOut
            {
                noteKeys("\(reportName) page landed on the login page")
                return .signedOut
            }
            noteKeys("\(reportName) page status \(page.status)")
            if userSignedOut || started != generation { return .signedOut }
            if page.status != 200 {
                return .failed("PWR error \(page.status) on page")
            }
            let pageKind = PWRPageClassifier.classify(page.body, url: page.url)
            if pageKind != .ok {
                return mapKind(pageKind)
            }
            let state = KeysGridCallback.pageState(from: page.body)
            let dates = requestDates(scope: scope, day: day, state: state)
            let args = KeysGridCallback.args(
                report: report,
                store: expectedStore,
                option: scope.optionName,
                begin: dates.begin,
                end: dates.end
            )
            let callback = KeysGridCallback.callbackParam(args: args)
            let bodyFields = KeysGridCallback.formFields(state: state, callbackParam: callback)
            let body = PWRFormParser.formBody(bodyFields)
            if userSignedOut || started != generation { return .signedOut }
            let grid = try await keysPost(
                path: pagePath,
                body: body
            )
            if userSignedOut || started != generation { return .signedOut }
            let inspect = KeysReportParse.gridInspect(grid.body, expectedStore: expectedStore)
            let dateMatch = KeysReportParse.reportDateMatch(in: grid.body)
            let shown = dateMatch.range ?? "none"
            let fieldNames = bodyFields.map(\.0).joined(separator: ",")
            noteKeys(
                "\(reportName) requested \(ReportCalendar.slashDate(day)) option \(scope.optionName) args \(KeysGridCallback.argsShape(args)) fields \(fieldNames) reply bytes \(inspect.bytes) rows \(inspect.dataRows) headers \(inspect.headers) store \(inspect.storeMatched ? "yes" : "no") store-shape \(inspect.storeCellShape) data-cells \(inspect.dataCells) headers-found \(inspect.headerHits) row-kind \(inspect.matchedRowKind) range \(shown) date-source \(dateMatch.source) GET proven POST-order proven CALLBACK proven-from-JS Bus callback proven-live-12/31-12:46AM isNewReport=1 proven-live isNewReport-later-same-page not-used BusLatest proven-earlier BusCustom proven-earlier BusPTD proven-earlier BusWTD unproven PTD-begin unproven row-type unproven JS-state unproven POST-headers different"
            )
            if inspect.headers == 0 || inspect.storeCellShape.isEmpty {
                noteKeys(KeysReportParse.structureDiagnostics(grid.body))
            }
            if grid.status != 200 {
                return .failed("PWR error \(grid.status) on grid")
            }
            if grid.url.path.lowercased().hasSuffix("/login.aspx")
                || PWRPageClassifier.classify(grid.body, url: grid.url) == .signIn
                || PWRPageClassifier.classify(grid.body, url: grid.url) == .loggedOut
            {
                return .signedOut
            }
            let gridKind = PWRPageClassifier.classify(grid.body, url: grid.url)
            if gridKind != .ok {
                return mapKind(gridKind)
            }
            if report == 4 {
                if shown == "none" {
                    return .failed("PWR didn't say which day this is.")
                }
                if !KeysReportParse.shownDatesMatch(label: shown, scope: scope, day: dates.end) {
                    return .failed("PWR returned a different day")
                }
            }
            lastPageHTML = grid.body
            lastPagePath = "/PWR/MobileJS/MobileKeys.aspx"
            let parsedGrid = DXGridParser.parse(grid.body)
            let sawStoreCell = parsedGrid.rawRows.contains { row in
                row.contains { KeysReportParse.looksLikeStoreCell($0) }
            }
            if sawStoreCell, parsedGrid.rows.isEmpty, !KeysReportParse.replyHasNoStoreData(grid.body) {
                return .failed("PWR grid headers could not be aligned")
            }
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

    private func requestDates(scope: KeysDateScope, day: Date, state: KeysGridCallback.PageState) -> (begin: Date, end: Date) {
        switch scope {
        case .latestDate:
            return KeysGridCallback.latestDates(state: state, yesterday: day)
        case .custom(let custom):
            return (custom, custom)
        case .weekToDate:
            return (ReportCalendar.mondayOfWeek(containing: day), day)
        case .periodWeeksToDate:
            let end = lastSunday(onOrBefore: day)
            return (end, end)
        }
    }

    private func lastSunday(onOrBefore date: Date) -> Date {
        let weekday = ReportCalendar.calendar.component(.weekday, from: date)
        let back = weekday == 1 ? 0 : weekday - 1
        return ReportCalendar.addDays(date, -back)
    }

    private func mapKind(_ kind: PWRPageKind) -> KeysReadOutcome {
        switch kind {
        case .signIn, .loggedOut:
            return .signedOut
        // Session expiry is handled before this mapping.
        default:
            return .failed(PWRPageClassifier.status(for: kind).plainMessage)
        }
    }

    private func keysGet(path: String) async throws -> HTTPText {
        try await get(path: path, xhr: true)
    }

    private func keysPost(path: String, body: Data) async throws -> HTTPText {
        try await post(path: path, body: body, contentType: "application/x-www-form-urlencoded; charset=UTF-8", xhr: true)
    }
}
