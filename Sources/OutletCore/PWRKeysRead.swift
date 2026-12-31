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
    func readKeysSummary(expectedStore: String, scope: KeysDateScope) async -> KeysReadOutcome
    func readLoadAndGo(expectedStore: String, scope: KeysDateScope) async -> KeysReadOutcome
}

extension PWRNativeSession: PWRReportSession {
    public func reportSignedIn() async -> Bool { signedIn && !latched && !userSignedOut }

    public func reportAccessibleStores() async -> [String] { accessibleStores }

    public func readKeysSummary(expectedStore: String, scope: KeysDateScope) async -> KeysReadOutcome {
        await readKeys(expectedStore: expectedStore, scope: scope, report: 4) { html, store in
            if let row = KeysReportParse.summaryRow(from: html, expectedStore: store) {
                return .summary(row)
            }
            if let shown = KeysReportParse.shownStore(from: html) {
                return .mismatch(shown: shown, expected: store)
            }
            return .unreadable("Keys Summary missing")
        }
    }

    public func readLoadAndGo(expectedStore: String, scope: KeysDateScope) async -> KeysReadOutcome {
        await readKeys(expectedStore: expectedStore, scope: scope, report: 710) { html, store in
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
        parse: (String, String) -> KeysReadOutcome
    ) async -> KeysReadOutcome {
        let started = generation
        if userSignedOut || generation != started { return .signedOut }
        if latched { return .failed(latchStatus?.plainMessage ?? PWRSessionStatus.latched.plainMessage) }
        guard signedIn else { return .signedOut }
        guard !accessibleStores.isEmpty else { return .storeListUnavailable }
        guard PWRStoreAccess.allows(expectedStore, in: accessibleStores) else { return .storeNotVisible(expectedStore) }

        let first = await readKeysOnce(expectedStore: expectedStore, scope: scope, report: report, generation: started, parse: parse)
        if userSignedOut || generation != started { return .signedOut }
        if case .mismatch = first {
            let retry = await readKeysOnce(expectedStore: expectedStore, scope: scope, report: report, generation: started, parse: parse)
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
        generation started: Int,
        parse: (String, String) -> KeysReadOutcome
    ) async -> KeysReadOutcome {
        do {
            if userSignedOut || started != generation { return .signedOut }
            let query = keysQuery(store: expectedStore, scope: scope, report: report)
            let reportJSON = try await keysGet(path: "/PWR/MobileJS/MobileJSWebService.asmx/GetReportJSON?\(query)")
            if userSignedOut || started != generation { return .signedOut }
            let kind = classifyKeys((reportJSON.data, reportJSON.body))
            if kind != .ok {
                return mapKind(kind)
            }
            _ = PWRReportJSON.logoutMinutes(reportJSON.data)

            if userSignedOut || started != generation { return .signedOut }
            let pagePath = "/PWR/MobileJS/MobileKeys.aspx?RPT=\(report)&RGID=2&\(query)"
            let page = try await keysGet(path: pagePath)
            rememberPage(page)
            if userSignedOut || started != generation { return .signedOut }
            let pageKind = PWRPageClassifier.classify(page.body)
            if pageKind != .ok {
                return mapKind(pageKind)
            }
            let fields = PWRFormParser.hiddenFields(in: page.body)
            var bodyFields = fields
            bodyFields.append(("scopeCode", "sr_\(expectedStore)"))
            bodyFields.append(("dateOptionName", scope.optionName))
            if let day = scope.customDay {
                let stamp = ReportCalendar.pwrDate(day)
                bodyFields.append(("customDateBegin", stamp))
                bodyFields.append(("customDateEnd", stamp))
            }
            bodyFields.append(("__CALLBACKPARAM", "c0:"))
            let body = Data(bodyFields.map { "\($0.0)=\($0.1)" }.joined(separator: "&").utf8)
            if userSignedOut || started != generation { return .signedOut }
            let grid = try await keysPost(
                path: "/PWR/MobileJS/MobileKeys.aspx?RPT=\(report)&RGID=2",
                body: body
            )
            if userSignedOut || started != generation { return .signedOut }
            let gridKind = PWRPageClassifier.classify(grid.body)
            if gridKind != .ok {
                return mapKind(gridKind)
            }
            lastPageHTML = grid.body
            lastPagePath = "/PWR/MobileJS/MobileKeys.aspx"
            return parse(grid.body, expectedStore)
        } catch let status as PWRSessionStatus {
            if userSignedOut || started != generation { return .signedOut }
            if status == .loggedOut { return .signedOut }
            return .failed(status.plainMessage)
        } catch {
            if userSignedOut || started != generation { return .signedOut }
            return .unreadable("PWR couldn't be read.")
        }
    }

    private func keysQuery(store: String, scope: KeysDateScope, report: Int) -> String {
        var parts = [
            "rptID=\(report)",
            "scopeCode=sr_\(store)",
            "dateOptionName=\(scope.optionName)",
        ]
        if let day = scope.customDay {
            let stamp = ReportCalendar.pwrDate(day)
            parts.append("customDateBegin=\(stamp)")
            parts.append("customDateEnd=\(stamp)")
        }
        return parts.joined(separator: "&")
    }

    private func classifyKeys(_ response: (data: Data, body: String)) -> PWRPageKind {
        if let text = String(data: response.data, encoding: .utf8), text.contains("\"d\"") {
            return .ok
        }
        return PWRPageClassifier.classify(response.body)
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
