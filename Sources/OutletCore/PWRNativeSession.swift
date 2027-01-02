import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum PWRPageKind: String, Equatable, Sendable {
    case signIn
    case expiredPassword
    case changePassword
    case loggedOut
    case sessionConflict
    case error
    case ok
}

public enum PWRSessionStatus: Equatable, Sendable {
    case ok
    case signInFailed
    case passwordExpired
    case passwordChange
    case loggedOut
    case sessionConflict
    case pageError
    case storeNotVisible(String)
    case storeListUnavailable
    case storeListRefused
    case latched
    case unreadable(String)

    public var plainMessage: String {
        switch self {
        case .ok:
            return "PWR is signed in."
        case .signInFailed:
            return "PWR sign-in failed. Edit the login or tap Try again."
        case .passwordExpired:
            return "PWR says the password is expired. Nothing was changed."
        case .passwordChange:
            return "PWR asks for a password change. Nothing was changed."
        case .loggedOut:
            return "PWR logged this session out."
        case .sessionConflict:
            return "PWR reports another session on this login"
        case .pageError:
            return "PWR showed an error page."
        case .storeNotVisible(let store):
            return "This PWR login can't see store \(store)"
        case .storeListUnavailable:
            return "The PWR store list could not be read."
        case .storeListRefused:
            return "PWR refused the store list request (403)."
        case .latched:
            return "PWR sign-in is stopped. Edit the login or tap Try again."
        case .unreadable(let reason):
            return reason
        }
    }
}

public enum PWRPageClassifier {
    /// Success is a page past Login.aspx. A final URL still on Login.aspx is a failed sign-in,
    /// even when the body has no password field. Matches the reference classifier.
    public static func classify(_ html: String, url: URL?) -> PWRPageKind {
        let kind = classify(html)
        if kind == .ok, let path = url?.path.lowercased(), path.hasSuffix("/login.aspx") {
            return .signIn
        }
        return kind
    }

    public static func classify(_ html: String) -> PWRPageKind {
        let text = visibleText(html)
        let passwordFields = passwordInputCount(html)
        if matches(text, #"password\s+(has\s+)?expired|expired\s+password|your\s+password\s+is\s+(no longer valid|expired)"#) {
            return .expiredPassword
        }
        if passwordFields >= 2 || matches(text, #"(must|need to|required to|please)\s+change\s+(your\s+)?password|change\s+password\s+required|password\s+change\s+required|new\s+password"#) {
            return .changePassword
        }
        if matches(text, #"you.{0,3}ve\s+been\s+logged\s+out|pwr\s+logged\s+out|session\s+(has\s+)?(timed\s+out|expired)"#) {
            return .loggedOut
        }
        if passwordFields == 1 {
            return .signIn
        }
        if matches(text, #"already\s+logged\s+in|another\s+session|logged\s+in\s+(from|on)\s+another"#) {
            return .sessionConflict
        }
        if matches(text, #"server\s+error|an\s+error\s+(has\s+)?occurred|service\s+unavailable|http\s+error\s+[45]\d\d|something\s+went\s+wrong|unhandled\s+exception"#) {
            return .error
        }
        return .ok
    }

    public static func status(for kind: PWRPageKind) -> PWRSessionStatus {
        switch kind {
        case .signIn: return .signInFailed
        case .expiredPassword: return .passwordExpired
        case .changePassword: return .passwordChange
        case .loggedOut: return .loggedOut
        case .sessionConflict: return .sessionConflict
        case .error: return .pageError
        case .ok: return .ok
        }
    }

    private static func visibleText(_ html: String) -> String {
        html.replacingOccurrences(of: #"(?is)<(script|style)\b.*?</\1>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?s)<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    private static func passwordInputCount(_ html: String) -> Int {
        let pattern = #"<input\b[^>]*type\s*=\s*[\"']?password"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return 0 }
        return regex.numberOfMatches(in: html, options: [], range: NSRange(html.startIndex..<html.endIndex, in: html))
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

public enum PWRFormParser {
    public static func fieldValue(named name: String, in html: String) -> String? {
        let pattern = #"<input\b([^>]*)>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in regex.matches(in: html, options: [], range: range) {
            guard let attrRange = Range(match.range(at: 1), in: html) else { continue }
            let attrs = String(html[attrRange])
            guard attribute("name", in: attrs) == name else { continue }
            return attribute("value", in: attrs) ?? ""
        }
        return nil
    }

    public static func hiddenFields(in html: String) -> [(String, String)] {
        let pattern = #"<input\b([^>]*)>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var fields: [(String, String)] = []
        for match in regex.matches(in: html, options: [], range: range) {
            guard let attrRange = Range(match.range(at: 1), in: html) else { continue }
            let attrs = String(html[attrRange])
            let type = attribute("type", in: attrs)?.lowercased() ?? "text"
            guard type == "hidden" else { continue }
            guard let name = attribute("name", in: attrs), !name.isEmpty else { continue }
            fields.append((name, attribute("value", in: attrs) ?? ""))
        }
        return fields
    }

    public static func signInBody(html: String, username: String, password: String) -> Data {
        var fields = hiddenFields(in: html)
        fields.append((inputName(html, idOrName: "txtUsername", fallback: "txtUsername"), username))
        fields.append((passwordFieldName(html), password))
        let button = submitButton(html)
        fields.append((button.name, button.value))
        let encoded = fields.map { name, value in
            "\(escape(name))=\(escape(value))"
        }.joined(separator: "&")
        return Data(encoded.utf8)
    }

    /// `application/x-www-form-urlencoded`: percent-encode every name and value.
    public static func formBody(_ fields: [(String, String)]) -> Data {
        let encoded = fields.map { name, value in
            "\(formEscape(name))=\(formEscape(value))"
        }.joined(separator: "&")
        return Data(encoded.utf8)
    }

    public static func formAction(in html: String, pageURL: URL, baseURL: URL, fallback: String) -> String {
        let pattern = #"<form\b([^>]*)>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return fallback }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              let attrRange = Range(match.range(at: 1), in: html),
              let raw = attribute("action", in: String(html[attrRange])),
              !raw.isEmpty
        else {
            return fallback
        }
        let action = decodeEntities(raw)
        guard let resolved = URL(string: action, relativeTo: pageURL)?.absoluteURL,
              resolved.host == baseURL.host,
              resolved.path.hasPrefix("/PWR/")
        else {
            return fallback
        }
        guard let components = URLComponents(url: resolved, resolvingAgainstBaseURL: false) else { return fallback }
        var path = components.percentEncodedPath
        if let query = components.percentEncodedQuery, !query.isEmpty {
            path += "?" + query
        }
        return path
    }

    static func decodeEntities(_ text: String) -> String {
        var next = text
        let named = [
            "&amp;": "&", "&quot;": "\"", "&apos;": "'", "&#39;": "'",
            "&lt;": "<", "&gt;": ">",
        ]
        for (entity, value) in named {
            next = next.replacingOccurrences(of: entity, with: value)
        }
        guard let regex = try? NSRegularExpression(pattern: #"&#(x?[0-9A-Fa-f]+);"#) else { return next }
        let range = NSRange(next.startIndex..<next.endIndex, in: next)
        for match in regex.matches(in: next, options: [], range: range).reversed() {
            guard let whole = Range(match.range, in: next),
                  let digits = Range(match.range(at: 1), in: next)
            else { continue }
            let raw = String(next[digits])
            let value: UInt32?
            if raw.lowercased().hasPrefix("x") {
                value = UInt32(raw.dropFirst(), radix: 16)
            } else {
                value = UInt32(raw)
            }
            if let value, let scalar = UnicodeScalar(value) {
                next.replaceSubrange(whole, with: String(Character(scalar)))
            }
        }
        return next
    }

    private static func inputName(_ html: String, idOrName: String, fallback: String) -> String {
        let pattern = #"<input\b([^>]*)>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return fallback }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in regex.matches(in: html, options: [], range: range) {
            guard let attrRange = Range(match.range(at: 1), in: html) else { continue }
            let attrs = String(html[attrRange])
            let name = attribute("name", in: attrs)
            let id = attribute("id", in: attrs)
            if name == idOrName || id == idOrName {
                return name ?? fallback
            }
        }
        return fallback
    }

    private static func passwordFieldName(_ html: String) -> String {
        let pattern = #"<input\b([^>]*)>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return "txtPassword" }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in regex.matches(in: html, options: [], range: range) {
            guard let attrRange = Range(match.range(at: 1), in: html) else { continue }
            let attrs = String(html[attrRange])
            if attribute("type", in: attrs)?.lowercased() == "password" {
                return attribute("name", in: attrs) ?? "txtPassword"
            }
        }
        return "txtPassword"
    }

    private static func submitButton(_ html: String) -> (name: String, value: String) {
        let pattern = #"<input\b([^>]*)>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return ("btnLogin", "Login")
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in regex.matches(in: html, options: [], range: range) {
            guard let attrRange = Range(match.range(at: 1), in: html) else { continue }
            let attrs = String(html[attrRange])
            let name = attribute("name", in: attrs)
            let id = attribute("id", in: attrs)
            if name == "btnLogin" || id == "btnLogin" {
                return (name ?? "btnLogin", attribute("value", in: attrs) ?? "Login")
            }
        }
        return ("btnLogin", "Login")
    }

    private static func attribute(_ name: String, in attrs: String) -> String? {
        let pattern = #"\#(name)\s*=\s*(\"([^\"]*)\"|'([^']*)'|([^\s>]+))"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(attrs.startIndex..<attrs.endIndex, in: attrs)
        guard let match = regex.firstMatch(in: attrs, options: [], range: range) else { return nil }
        for index in 2...4 {
            if let valueRange = Range(match.range(at: index), in: attrs) {
                return String(attrs[valueRange])
            }
        }
        return nil
    }

    private static func escape(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func formEscape(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

public enum PWRAntiForgery {
    public static let accept = "application/json, text/javascript, */*; q=0.01"
    public static let jsonContentType = "application/json; charset=utf-8"

    /// Token from id=PwrCSRFToken text/value, or hidden input __RequestVerificationToken. Memory only.
    public static func token(in html: String) -> String? {
        if let element = firstMatch(html, pattern: #"id\s*=\s*[\"']PwrCSRFToken[\"'][^>]*value\s*=\s*[\"']([^\"']+)[\"']"#) {
            return element
        }
        if let text = firstMatch(html, pattern: #"id\s*=\s*[\"']PwrCSRFToken[\"'][^>]*>\s*([^<\s]+)\s*<"#) {
            return text
        }
        if let hidden = firstMatch(html, pattern: #"name\s*=\s*[\"']__RequestVerificationToken[\"'][^>]*value\s*=\s*[\"']([^\"']+)[\"']"#) {
            return hidden
        }
        return firstMatch(html, pattern: #"value\s*=\s*[\"']([^\"']+)[\"'][^>]*name\s*=\s*[\"']__RequestVerificationToken[\"']"#)
    }

    private static func firstMatch(_ html: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              match.numberOfRanges > 1,
              let valueRange = Range(match.range(at: 1), in: html)
        else { return nil }
        let value = String(html[valueRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

public enum PWRStoreAccess {
    public static let selectorPath = "/PWR/MobileJS/MobileJSWebService.asmx/GetPwrSpaPopupSelectionDataJSON"
    public static let selectorQuery = "scopeCode=%22sr_selectmany%22"
    public static let selectorRequest = selectorPath + "?" + selectorQuery

    /// Decode the body as JSON, decode `d` again, then read Data[].UNIQUEID values of the form sr_<store>.
    /// A malformed row makes the whole list unreadable. An empty list is readable but not allowed.
    public static func parse(_ data: Data) -> [String]? {
        guard let outer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let innerText = outer["d"] as? String,
              let innerData = innerText.data(using: .utf8),
              let inner = try? JSONSerialization.jsonObject(with: innerData) as? [String: Any],
              let rows = inner["Data"] as? [[String: Any]]
        else {
            return nil
        }
        var stores: [String] = []
        for row in rows {
            guard let unique = row["UNIQUEID"] as? String,
                  unique.hasPrefix("sr_"),
                  unique.dropFirst(3).allSatisfy(\.isNumber),
                  (3...6).contains(unique.dropFirst(3).count)
            else {
                return nil
            }
            stores.append(String(unique.dropFirst(3)))
        }
        return uniqued(stores).sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
    }

    public static func allows(_ store: String, in stores: [String]?) -> Bool {
        guard let stores, !stores.isEmpty else { return false }
        return stores.contains(store)
    }

    public static func missingStoreMessage(_ store: String) -> String {
        "This PWR login can't see store \(store)"
    }

    private static func uniqued(_ stores: [String]) -> [String] {
        var seen = Set<String>()
        return stores.filter { seen.insert($0).inserted }
    }
}

public enum PWRFirewall {
    /// Host and path scope only. This keeps the PWR session on the PWR host under /PWR/.
    public static func allows(url: URL, host: String?) -> Bool {
        guard let host, url.host == host else { return false }
        let path = url.path
        return path.hasPrefix("/PWR/") || path == "/PWR"
    }

    public static func isScoped(_ url: URL) -> Bool {
        let text = url.absoluteString
        return text.contains("sr_") || text.contains("scopeCode=") || text.contains("scope=")
    }
}

public enum PWRRedaction {
    public static func redact(_ text: String, secrets: [String]) -> String {
        var next = text
        for secret in secrets where !secret.isEmpty {
            next = next.replacingOccurrences(of: secret, with: "***")
        }
        return next
    }

    public static func maskedUser(_ username: String) -> String {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "***" }
        return "\(first)***"
    }
}

public struct PWRLogin: Equatable, Sendable {
    public var username: String
    public var password: String

    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
}

public protocol PWRCredentialStoring: AnyObject {
    func load() -> PWRLogin?
    func save(_ login: PWRLogin) throws
    func forget() throws
}

public final class MemoryCredentialStore: PWRCredentialStoring {
    private var login: PWRLogin?
    public private(set) var accessibility = PWRKeychainPolicy.accessibility
    public init() {}
    public func load() -> PWRLogin? { login }
    public func save(_ login: PWRLogin) throws {
        self.login = login
        accessibility = PWRKeychainPolicy.accessibility
    }
    public func forget() throws { login = nil }
}

public enum PWRKeychainPolicy {
    public static let accessibility = "kSecAttrAccessibleWhenUnlockedThisDeviceOnly"
    public static let service = "app.pizzapal.pwroutlet.pwr"
    public static let account = "pwr-login"
}

public enum PWRReportJSON {
    public static func decode(_ data: Data) -> Any? {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let dict = root as? [String: Any], let inner = dict["d"] as? String,
           let innerData = inner.data(using: .utf8) {
            return try? JSONSerialization.jsonObject(with: innerData)
        }
        return root
    }

    public static func logoutMinutes(_ data: Data) -> Int? {
        guard let object = decode(data) as? [String: Any] else { return nil }
        if let value = object["LogoutMinutes"] as? Int { return value }
        if let value = object["LogoutMinutes"] as? NSNumber { return value.intValue }
        return nil
    }
}

public enum PWRSalesGrid {
    public static func firstAllowedStore(
        from html: String,
        allowedStores: [String],
        overrides: SelectorOverrideStore = SelectorOverrideStore()
    ) -> String? {
        let decoded = KeysReportParse.decodedReply(html).html
        if let shown = KeysReportParse.shownStore(from: decoded) {
            if allowedStores.isEmpty || allowedStores.contains(shown) { return shown }
            return shown
        }
        return nil
    }

    public static func values(
        from html: String,
        expectedStore: String,
        allowedStores: [String],
        overrides: SelectorOverrideStore = SelectorOverrideStore()
    ) -> PWRSalesValues? {
        let headerClass = classToken(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "headers" })!)) ?? "dxgvHeader"
        let rowClass = classToken(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "rows" })!)) ?? "dxgvDataRow"
        let cellClass = classToken(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "grid" })!)) ?? "dxgv"
        let grid = DXGridParser.parse(html, headerClass: headerClass, rowClass: rowClass == "sales-row" ? "sales-row" : rowClass, cellClass: cellClass)
        let headers = grid.headers
        let rows = grid.rows
        guard !headers.isEmpty else { return nil }
        let storeIndex = headers.firstIndex(of: "Store") ?? 0
        let matchingIndex = rows.indices.first { index in
            let htmlRow = index < grid.rowHTML.count ? grid.rowHTML[index] : rows[index].joined(separator: " ")
            return KeysReportParse.rowMatchesStore(cells: rows[index], html: htmlRow, headers: headers, store: expectedStore)
        }
        guard let matchingIndex else { return nil }
        let row = rows[matchingIndex]
        func cell(_ names: [String]) -> String? {
            guard let value = DXGridParser.cell(in: row, headers: headers, names: names) else { return nil }
            return value.isEmpty ? nil : value
        }
        let storeCell = storeIndex < row.count ? row[storeIndex] : expectedStore
        let store = KeysReportParse.storeCellMatches(storeCell, store: expectedStore) ? expectedStore : (KeysReportParse.shownStore(from: html) ?? expectedStore)
        return PWRSalesValues(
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
    }

    private static func headerCells(_ html: String, overrides: SelectorOverrideStore) -> [String] {
        let className = classToken(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "headers" })!)) ?? "dxgvHeader"
        return cells(html, pattern: "class=\"[^\"]*\(NSRegularExpression.escapedPattern(for: className))[^\"]*\"[^>]*>(.*?)</t[dh]>")
    }

    private static func dataRows(_ html: String, overrides: SelectorOverrideStore) -> [[String]] {
        let rowClass = classToken(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "rows" })!)) ?? "dxgvDataRow"
        guard let regex = try? NSRegularExpression(pattern: "\(NSRegularExpression.escapedPattern(for: rowClass))[\\s\\S]*?</tr>", options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return regex.matches(in: html, options: [], range: range).compactMap { match in
            guard let rowRange = Range(match.range, in: html) else { return nil }
            let cellClass = classToken(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "grid" })!))
            let pattern = cellClass == nil || cellClass == "ASPxGridViewMainReport"
                ? #"class="dxgv"[^>]*>(.*?)</td>"#
                : "class=\"[^\"]*\(NSRegularExpression.escapedPattern(for: cellClass!))[^\"]*\"[^>]*>(.*?)</td>"
            return cells(String(html[rowRange]), pattern: pattern)
        }
    }

    private static func classToken(_ selector: String) -> String? {
        let parts = selector.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        for part in parts {
            if let dot = part.lastIndex(of: ".") {
                let token = String(part[part.index(after: dot)...]).split(separator: " ").first.map(String.init)
                if let token, !token.isEmpty { return token }
            }
        }
        return nil
    }

    private static func cells(_ html: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return regex.matches(in: html, options: [], range: range).compactMap { match in
            guard match.numberOfRanges > 1, let inner = Range(match.range(at: 1), in: html) else { return nil }
            return String(html[inner])
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }
}

public struct PWRRecordedRequest: Equatable, Sendable {
    public var method: String
    public var url: String
    public var xhr: Bool

    public init(method: String, url: String, xhr: Bool = false) {
        self.method = method
        self.url = url
        self.xhr = xhr
    }
}

public actor PWRNativeSession {
    public private(set) var signedIn = false
    public private(set) var userSignedOut = false
    public private(set) var latched = false
    public private(set) var latchStatus: PWRSessionStatus?
    public private(set) var accessibleStores: [String] = []
    public private(set) var lastSales: PWRSalesValues?
    public internal(set) var lastPageHTML = ""
    public internal(set) var lastPagePath = ""
    public internal(set) var requests: [PWRRecordedRequest] = []
    public internal(set) var logLines: [String] = []
    public private(set) var idleReloginCount = 0
    public private(set) var overrides = SelectorOverrideStore()

    let baseURL: URL
    var session: URLSession
    let queue: PWRActionQueue
    let diagnostics: DiagnosticsLog?
    let requestTimeout: TimeInterval
    var login: PWRLogin?
    private var hiddenFieldsHTML = ""
    var generation = 0
    private var antiForgeryToken: String?
    private var lastPageURL: URL?

    public init(
        baseURL: URL,
        queue: PWRActionQueue,
        session: URLSession? = nil,
        diagnostics: DiagnosticsLog? = nil,
        requestTimeout: TimeInterval = 25
    ) {
        self.baseURL = baseURL
        self.queue = queue
        self.session = session ?? Self.makeSession()
        self.diagnostics = diagnostics
        self.requestTimeout = requestTimeout
    }

    private static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        return URLSession(configuration: config)
    }

    public func currentGeneration() -> Int { generation }

    public func setOverrides(_ store: SelectorOverrideStore) {
        overrides = store
    }

    public func cookieSummaries() -> [String] {
        let cookies = session.configuration.httpCookieStorage?.cookies ?? []
        return cookies.map { cookie in
            DiagnosticsRedaction.cookieSummary(name: cookie.name, expires: cookie.expiresDate)
        }
    }

    public func inspectFetchedPage() -> ReaderSeesReport {
        ReaderSees.inspect(html: lastPageHTML, overrides: overrides)
    }

    public func matchCount(selector: String) -> Int {
        HTMLSelectorMatcher.count(html: lastPageHTML, selector: selector)
    }

    public func redactedOutline() -> String {
        DiagnosticsRedaction.redact(PageOutline.redact(html: lastPageHTML))
    }

    public func signIn(_ login: PWRLogin, explicit: Bool = true) async -> PWRSessionStatus {
        if userSignedOut && !explicit { return .loggedOut }
        if latched { return .latched }
        if explicit { userSignedOut = false }
        self.login = login
        diagnostics?.write(category: "pwr", "sign-in start")
        await queue.markSignedIn()
        do {
            let page = try await get(path: "/PWR/Login.aspx")
            hiddenFieldsHTML = page.body
            let kind = PWRPageClassifier.classify(page.body, url: page.url)
            if kind == .expiredPassword || kind == .changePassword || kind == .sessionConflict {
                let status = latch(PWRPageClassifier.status(for: kind))
                noteOutcome(status, kind: kind)
                return status
            }
            let body = PWRFormParser.signInBody(html: page.body, username: login.username, password: login.password)
            let action = PWRFormParser.formAction(in: page.body, pageURL: page.url, baseURL: baseURL, fallback: "/PWR/Login.aspx")
            let posted = try await post(path: action, body: body, contentType: "application/x-www-form-urlencoded")
            let landed = try await followAfterSignIn(posted)
            let landedKind = PWRPageClassifier.classify(landed.body, url: landed.url)
            if landedKind != .ok {
                let status = latch(PWRPageClassifier.status(for: landedKind))
                noteOutcome(status, kind: landedKind)
                return status
            }
            signedIn = true
            rememberPage(landed)
            if antiForgeryToken == nil {
                let shell = try await get(path: "/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1")
                rememberPage(shell)
            }
            let listStatus = await loadAccessibleStores()
            if listStatus != .ok {
                signedIn = false
                noteOutcome(listStatus, kind: landedKind)
                return listStatus
            }
            noteOutcome(.ok, kind: landedKind)
            return .ok
        } catch {
            if userSignedOut {
                diagnostics?.write(category: "pwr", "outcome signed out")
                return .loggedOut
            }
            let status = Self.status(forSignInError: error)
            if Self.shouldLatch(status) {
                _ = latch(status)
            }
            diagnostics?.write(category: "pwr", "outcome \(PWRSignInCopy.message(for: status))")
            return status
        }
    }

    private func noteOutcome(_ status: PWRSessionStatus, kind: PWRPageKind) {
        diagnostics?.write(category: "pwr", "page \(kind.rawValue)")
        diagnostics?.write(category: "pwr", "outcome \(PWRSignInCopy.message(for: status))")
    }

    private static func shouldLatch(_ status: PWRSessionStatus) -> Bool {
        switch status {
        case .signInFailed, .passwordExpired, .passwordChange, .sessionConflict, .pageError:
            return true
        default:
            return false
        }
    }

    private static func status(forSignInError error: Error) -> PWRSessionStatus {
        if let status = error as? PWRSessionStatus { return status }
        return PWRSignInCopy.status(for: error)
    }

    public func clearLatchForEditOrRetry() {
        latched = false
        latchStatus = nil
    }

    public func readCCCs(expectedStore: String) async -> (PWRSessionStatus, PWRCCCParse.Outcome) {
        let started = generation
        if latched { return (.latched, .unchecked) }
        guard signedIn else { return (.loggedOut, .unchecked) }
        guard PWRStoreAccess.allows(expectedStore, in: accessibleStores) else {
            return (.storeNotVisible(expectedStore), .unchecked)
        }
        let first = await readCCCsOnce(expectedStore: expectedStore, generation: started)
        if userSignedOut || generation != started { return (.loggedOut, .unchecked) }
        if first.0 == .loggedOut {
            let relogin = await silentReloginOnce(generation: started)
            if userSignedOut || generation != started { return (.loggedOut, .unchecked) }
            if relogin != .ok { return (.unreadable("Signed out of PWR. \(relogin.plainMessage)"), .unchecked) }
            let again = await readCCCsOnce(expectedStore: expectedStore, generation: started)
            if again.0 == .ok { idleReloginCount = 0 }
            return again
        }
        if first.0 == .ok { idleReloginCount = 0 }
        return first
    }

    private func readCCCsOnce(expectedStore: String, generation: Int) async -> (PWRSessionStatus, PWRCCCParse.Outcome) {
        do {
            let pagePath = "/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2"
            let page = try await get(path: pagePath, xhr: true)
            rememberPage(page)
            if sessionExpired(page) { return (.loggedOut, .unchecked) }
            let state = KeysGridCallback.pageState(from: page.body)
            let today = Date()
            let args = KeysGridCallback.cccArgs(store: expectedStore, begin: today, end: today)
            let callback = KeysGridCallback.callbackParam(args: args)
            let body = PWRFormParser.formBody(KeysGridCallback.cccFormFields(state: state, callbackParam: callback))
            let grid = try await post(path: pagePath, body: body, contentType: "application/x-www-form-urlencoded; charset=utf-8", xhr: true)
            if sessionExpired(grid) { return (.loggedOut, .unchecked) }
            let outcome = PWRCCCParse.parse(grid.body, store: expectedStore)
            if case .open(let count) = outcome {
                diagnostics?.write(category: "pwr", "ccc-rows unproven count \(count)")
            }
            if outcome == .unchecked { return (.unreadable("CCCs: couldn't check"), .unchecked) }
            return (.ok, outcome)
        } catch {
            return (.unreadable("CCCs: couldn't check"), .unchecked)
        }
    }

    public func readDriversNeeded(expectedStore: String) async -> (PWRSessionStatus, Int?) {
        let started = generation
        if latched { return (.latched, nil) }
        guard signedIn else { return (.loggedOut, nil) }
        let first = await readDriversOnce(expectedStore: expectedStore, generation: started)
        if userSignedOut || generation != started { return (.loggedOut, nil) }
        if first.0 == .loggedOut {
            let relogin = await silentReloginOnce(generation: started)
            if userSignedOut || generation != started { return (.loggedOut, nil) }
            if relogin != .ok { return (.unreadable("Signed out of PWR. \(relogin.plainMessage)"), nil) }
            let again = await readDriversOnce(expectedStore: expectedStore, generation: started)
            if again.0 == .ok { idleReloginCount = 0 }
            return again
        }
        if first.0 == .ok { idleReloginCount = 0 }
        return first
    }

    private func readDriversOnce(expectedStore: String, generation: Int) async -> (PWRSessionStatus, Int?) {
        do {
            let pagePath = PWRReportJSONRequest.keysRefererPath
            let page = try await get(path: pagePath, xhr: true)
            rememberPage(page)
            if sessionExpired(page) { return (.loggedOut, nil) }
            guard let token = PWRAntiForgery.token(in: page.body) else {
                diagnostics?.write(category: "pwr", "GetReportJSON 268 page token missing")
                return (.unreadable("PWR page token was missing"), nil)
            }
            antiForgeryToken = token
            let path = PWRReportJSONRequest.currentOrdersPath(store: expectedStore, day: Date())
            let referer = Self.makeURL(path: pagePath, baseURL: baseURL)
            diagnostics?.write(category: "pwr", "GetReportJSON 268 shape matches capture, unproven live")
            let response = try await get(path: path, xhr: true, token: token, referer: referer)
            if sessionExpired(response) { return (.loggedOut, nil) }
            if response.status != 200 { return (.unreadable("drivers needed"), nil) }
            guard let total = PWRRackParse.rackTotal(from: response.data) else {
                return (.unreadable("drivers needed"), nil)
            }
            return (.ok, total)
        } catch {
            return (.unreadable("drivers needed"), nil)
        }
    }

    public func readLabor(expectedStore: String) async -> (PWRSessionStatus, PWRLaborValues?) {
        let started = generation
        if latched { return (.latched, nil) }
        guard signedIn else { return (.loggedOut, nil) }
        guard !accessibleStores.isEmpty else { return (.storeListUnavailable, nil) }
        guard PWRStoreAccess.allows(expectedStore, in: accessibleStores) else {
            return (.storeNotVisible(expectedStore), nil)
        }
        let first = await readLaborOnce(expectedStore: expectedStore, generation: started)
        if userSignedOut || generation != started { return (.loggedOut, nil) }
        if first.0 == .loggedOut {
            let relogin = await silentReloginOnce(generation: started)
            if userSignedOut || generation != started { return (.loggedOut, nil) }
            if relogin != .ok {
                return (.unreadable("Signed out of PWR. \(relogin.plainMessage)"), nil)
            }
            let again = await readLaborOnce(expectedStore: expectedStore, generation: started)
            if again.0 == .ok { idleReloginCount = 0 }
            if again.0 == .loggedOut {
                return (.unreadable("Signed out of PWR. PWR logged this session out."), nil)
            }
            return again
        }
        if first.0 == .ok { idleReloginCount = 0 }
        return first
    }

    private func readLaborOnce(expectedStore: String, generation: Int) async -> (PWRSessionStatus, PWRLaborValues?) {
        do {
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            let pagePath = "/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2"
            let page = try await get(path: pagePath, xhr: true)
            rememberPage(page)
            if sessionExpired(page) {
                diagnostics?.write(category: "pwr", "Labor page landed on the login page")
                return (.loggedOut, nil)
            }
            if page.status != 200 {
                return (.unreadable("PWR error \(page.status) on Labor"), nil)
            }
            let state = KeysGridCallback.pageState(from: page.body)
            let today = Date()
            let args = KeysGridCallback.args(report: 926, store: expectedStore, option: "RealTime", begin: today, end: today)
            let callback = KeysGridCallback.laborCallbackParam(store: expectedStore, args: args)
            let body = PWRFormParser.formBody(KeysGridCallback.formFields(state: state, callbackParam: callback))
            diagnostics?.write(category: "pwr", "Labor args \(KeysGridCallback.argsShape(args)) callback proven-capture RPT=4")
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            let grid = try await post(
                path: pagePath,
                body: body,
                contentType: "application/x-www-form-urlencoded; charset=utf-8",
                xhr: true
            )
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            if sessionExpired(grid) { return (.loggedOut, nil) }
            if grid.status != 200 {
                return (.unreadable("PWR error \(grid.status) on Labor"), nil)
            }
            let laborGrid = DXGridParser.parse(grid.body)
            if laborGrid.rawRows.count > 0, laborGrid.rows.isEmpty {
                return (.unreadable("PWR grid headers could not be aligned"), nil)
            }
            guard let values = PWRLaborParse.values(from: grid.body, expectedStore: expectedStore) else {
                return (.unreadable("PWR returned no store row for Labor"), nil)
            }
            return (.ok, values)
        } catch let error as PWRSessionStatus {
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            return (error, nil)
        } catch {
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            return (.unreadable("PWR couldn't be read."), nil)
        }
    }

    public func readSales(expectedStore: String) async -> (PWRSessionStatus, PWRSalesValues?) {
        let started = generation
        if latched { return (.latched, nil) }
        guard signedIn else { return (.loggedOut, nil) }
        guard !accessibleStores.isEmpty else { return (.storeListUnavailable, nil) }
        guard PWRStoreAccess.allows(expectedStore, in: accessibleStores) else {
            return (.storeNotVisible(expectedStore), nil)
        }
        let first = await readSalesOnce(expectedStore: expectedStore, generation: started)
        if userSignedOut || generation != started { return (.loggedOut, nil) }
        if first.0 == .loggedOut {
            if userSignedOut || generation != started { return (.loggedOut, nil) }
            let relogin = await silentReloginOnce(generation: started)
            if relogin != .ok {
                return (.unreadable("Signed out of PWR. \(relogin.plainMessage)"), nil)
            }
            if userSignedOut || generation != started { return (.loggedOut, nil) }
            let again = await readSalesOnce(expectedStore: expectedStore, generation: started)
            if again.0 == .ok { idleReloginCount = 0 }
            if again.0 == .loggedOut {
                return (.unreadable("Signed out of PWR. PWR logged this session out."), nil)
            }
            return again
        }
        if first.0 == .ok { idleReloginCount = 0 }
        if case .unreadable = first.0 {
            return first
        }
        if let values = first.1, values.store != expectedStore {
            if userSignedOut || generation != started { return (.loggedOut, nil) }
            let retry = await readSalesOnce(expectedStore: expectedStore, generation: started)
            if let again = retry.1, again.store == expectedStore {
                return (.ok, again)
            }
            return (.unreadable(PWRStoreMatch.mismatchMessage(shown: values.store, expected: expectedStore)), nil)
        }
        return first
    }

    public func signOut(onStillWaiting: (@Sendable () async -> Void)? = nil) async {
        userSignedOut = true
        generation += 1
        lastSales = nil
        accessibleStores = []
        signedIn = false
        let token = antiForgeryToken
        let referer = lastPageURL
        antiForgeryToken = nil
        lastPageURL = nil
        await queue.signOut(onStillWaiting: onStillWaiting)
        session.invalidateAndCancel()
        session = Self.makeSession()
        lastPageHTML = ""
        lastPagePath = ""
        _ = try? await rawRequest(
            method: "POST",
            path: "/PWR/MobileJS/MobileJSWebService.asmx/LogoutUser",
            body: Data("{}".utf8),
            contentType: PWRAntiForgery.jsonContentType,
            record: true,
            xhr: true,
            token: token,
            referer: referer
        )
        _ = try? await rawRequest(method: "GET", path: "/PWR/Logout.aspx", body: nil, contentType: nil, record: true)
    }

    public func forget() async {
        login = nil
        await signOut()
        latched = false
        latchStatus = nil
    }

    public func scopedRequestCount() -> Int {
        requests.filter { request in
            guard request.xhr else { return false }
            guard let url = URL(string: request.url) else { return false }
            let query = url.query ?? ""
            return url.path == "/PWR/MobileJS/MobileKeys.aspx"
                && query == "RPT=747&RGID=1&RsgID=1"
        }.count
    }

    func noteSuccessfulReportRead() {
        idleReloginCount = 0
    }

    func silentReloginOnce(generation: Int) async -> PWRSessionStatus {
        if userSignedOut || self.generation != generation { return .loggedOut }
        guard idleReloginCount == 0, let login else {
            return latch(.loggedOut)
        }
        idleReloginCount += 1
        signedIn = false
        let status = await signIn(login, explicit: false)
        if userSignedOut || self.generation != generation { return .loggedOut }
        return status
    }

    private func loadAccessibleStores() async -> PWRSessionStatus {
        do {
            let response = try await get(path: PWRStoreAccess.selectorRequest, xhr: true)
            if response.status == 403 {
                accessibleStores = []
                diagnostics?.write(category: "pwr", "store list status 403")
                return .storeListRefused
            }
            guard let stores = PWRStoreAccess.parse(response.data), PWRStoreAccess.allows(stores.first ?? "", in: stores) else {
                accessibleStores = []
                return .storeListUnavailable
            }
            accessibleStores = stores
            return .ok
        } catch {
            accessibleStores = []
            return .storeListUnavailable
        }
    }

    func rememberPage(_ response: HTTPText) {
        lastPageURL = response.url
        if let token = PWRAntiForgery.token(in: response.body) {
            antiForgeryToken = token
        }
    }

    private func readSalesOnce(expectedStore: String, generation: Int) async -> (PWRSessionStatus, PWRSalesValues?) {
        do {
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            let pagePath = "/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1"
            let page = try await get(path: pagePath, xhr: true)
            rememberPage(page)
            if sessionExpired(page) {
                diagnostics?.write(category: "pwr", "Sales page landed on the login page")
                return (.loggedOut, nil)
            }
            diagnostics?.write(category: "pwr", "Sales page status \(page.status) GET proven")
            if page.status != 200 {
                return (.unreadable("PWR error \(page.status) on Sales"), nil)
            }
            let pageKind = PWRPageClassifier.classify(page.body, url: page.url)
            if pageKind != .ok {
                return (reportStatus(for: pageKind), nil)
            }
            let state = KeysGridCallback.pageState(from: page.body)
            let today = Date()
            let args = KeysGridCallback.args(
                report: 747,
                store: expectedStore,
                option: "RealTime",
                begin: today,
                end: today
            )
            let callback = KeysGridCallback.callbackParam(args: args)
            let bodyFields = KeysGridCallback.formFields(state: state, callbackParam: callback)
            let body = PWRFormParser.formBody(bodyFields)
            diagnostics?.write(
                category: "pwr",
                "Sales args \(KeysGridCallback.argsShape(args)) fields \(bodyFields.map(\.0).joined(separator: ",")) POST-order proven-from-Keys Sales-callback unproven RealTime unproven"
            )
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            let grid = try await post(
                path: pagePath,
                body: body,
                contentType: "application/x-www-form-urlencoded; charset=UTF-8",
                xhr: true
            )
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            diagnostics?.write(category: "pwr", "Sales grid status \(grid.status) bytes \(grid.body.utf8.count)")
            if grid.status != 200 {
                return (.unreadable("PWR error \(grid.status) on Sales"), nil)
            }
            if sessionExpired(grid) {
                return (.loggedOut, nil)
            }
            let gridKind = PWRPageClassifier.classify(grid.body, url: grid.url)
            if gridKind != .ok {
                return (reportStatus(for: gridKind), nil)
            }
            lastPageHTML = grid.body
            lastPagePath = "/PWR/MobileJS/MobileKeys.aspx"
            if let values = PWRSalesGrid.values(
                from: grid.body,
                expectedStore: expectedStore,
                allowedStores: accessibleStores,
                overrides: overrides
            ) {
                lastSales = values
                idleReloginCount = 0
                return (.ok, values)
            }
            if let shown = PWRSalesGrid.firstAllowedStore(from: grid.body, allowedStores: accessibleStores, overrides: overrides) {
                return (.ok, PWRSalesValues(store: shown))
            }
            let salesGrid = DXGridParser.parse(grid.body)
            if salesGrid.rawRows.count > 0, salesGrid.rows.isEmpty {
                return (.unreadable("PWR grid headers could not be aligned"), nil)
            }
            return (.unreadable("PWR returned no store row for Sales"), nil)
        } catch let error as PWRSessionStatus {
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            return (error, nil)
        } catch {
            if userSignedOut || generation != self.generation { return (.loggedOut, nil) }
            return (.unreadable("PWR couldn't be read."), nil)
        }
    }

    private func sessionExpired(_ response: HTTPText) -> Bool {
        if response.url.path.lowercased().hasSuffix("/login.aspx") { return true }
        let kind = PWRPageClassifier.classify(response.body, url: response.url)
        return kind == .signIn || kind == .loggedOut
    }

    private func reportStatus(for kind: PWRPageKind) -> PWRSessionStatus {
        if kind == .signIn || kind == .loggedOut { return .loggedOut }
        return PWRPageClassifier.status(for: kind)
    }

    private func classifyBody(_ response: HTTPText) -> PWRPageKind {
        if let text = String(data: response.data, encoding: .utf8), text.contains("\"d\"") {
            return .ok
        }
        return PWRPageClassifier.classify(response.body)
    }

    private func followAfterSignIn(_ posted: HTTPText) async throws -> HTTPText {
        let kind = PWRPageClassifier.classify(posted.body, url: posted.url)
        if kind != .ok && kind != .signIn {
            return posted
        }
        let path = posted.url.path.lowercased()
        if !path.hasSuffix("/login.aspx") {
            return posted
        }
        if posted.status == 302 || posted.status == 301 || posted.status == 303 {
            return try await get(path: "/PWR/default.aspx")
        }
        return posted
    }

    private func latch(_ status: PWRSessionStatus) -> PWRSessionStatus {
        latched = true
        latchStatus = status
        signedIn = false
        return status
    }

    struct HTTPText {
        var data: Data
        var body: String
        var status: Int
        var url: URL
    }

    func get(path: String, xhr: Bool = false, token: String? = nil, referer: URL? = nil) async throws -> HTTPText {
        let response = try await send(
            method: "GET",
            path: path,
            body: nil,
            contentType: xhr ? PWRAntiForgery.jsonContentType : nil,
            xhr: xhr,
            token: token,
            referer: referer
        )
        if !xhr { rememberPage(response) }
        return response
    }

    func post(path: String, body: Data, contentType: String, xhr: Bool = false) async throws -> HTTPText {
        try await send(method: "POST", path: path, body: body, contentType: contentType, xhr: xhr)
    }

    private func send(
        method: String,
        path: String,
        body: Data?,
        contentType: String?,
        xhr: Bool = false,
        token: String? = nil,
        referer: URL? = nil
    ) async throws -> HTTPText {
        if userSignedOut { throw PWRSessionStatus.loggedOut }
        let started = generation
        return try await queue.perform {
            let signedOut = await self.userSignedOut
            let current = await self.generation
            if signedOut || started != current {
                throw PWRSessionStatus.loggedOut
            }
            return try await self.rawRequest(
                method: method,
                path: path,
                body: body,
                contentType: contentType,
                record: true,
                xhr: xhr,
                token: token,
                referer: referer
            )
        }
    }

    private func rawRequest(
        method: String,
        path: String,
        body: Data?,
        contentType: String?,
        record: Bool,
        xhr: Bool = false,
        token: String? = nil,
        referer: URL? = nil
    ) async throws -> HTTPText {
        guard let url = Self.makeURL(path: path, baseURL: baseURL) else {
            throw PWRSessionStatus.unreadable("Bad PWR URL")
        }
        guard PWRFirewall.allows(url: url, host: baseURL.host) else {
            throw PWRSessionStatus.unreadable("Bad PWR URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = requestTimeout
        if let contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if xhr {
            request.setValue(PWRAntiForgery.accept, forHTTPHeaderField: "Accept")
            request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            if let token = token ?? antiForgeryToken {
                request.setValue(token, forHTTPHeaderField: "RequestVerificationToken")
            }
            if let referer = referer ?? lastPageURL {
                request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
            }
        }
        if record {
            requests.append(PWRRecordedRequest(method: method, url: url.absoluteString, xhr: xhr))
            var secrets = [login?.username, login?.password].compactMap { $0 }
            if let token = token ?? antiForgeryToken {
                secrets.append(token)
            }
            logLines.append(PWRRedaction.redact("\(method) \(url.path)", secrets: secrets))
        }
        let (data, response) = try await session.data(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        let finalURL = http?.url ?? url
        if record {
            diagnostics?.write(category: "pwr", "\(method) \(url.path) status \(status) landed \(finalURL.path)")
        }
        let text = String(data: data, encoding: .utf8) ?? ""
        if !text.isEmpty, text.contains("<") {
            lastPageHTML = text
            lastPagePath = finalURL.path
        }
        return HTTPText(data: data, body: text, status: status, url: finalURL)
    }

    public func fetchPageForKit(expectedStore: String) async -> PWRSessionStatus {
        let started = generation
        if userSignedOut || generation != started { return .loggedOut }
        if latched { return .latched }
        guard signedIn else { return .loggedOut }
        guard !accessibleStores.isEmpty else { return .storeListUnavailable }
        guard PWRStoreAccess.allows(expectedStore, in: accessibleStores) else {
            return .storeNotVisible(expectedStore)
        }
        do {
            if userSignedOut || generation != started { return .loggedOut }
            let scope = "sr_\(expectedStore)"
            let page = try await get(path: "/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1&scopeCode=\(scope)")
            if userSignedOut || generation != started { return .loggedOut }
            let kind = PWRPageClassifier.classify(page.body)
            return PWRPageClassifier.status(for: kind)
        } catch let status as PWRSessionStatus {
            if userSignedOut || generation != started { return .loggedOut }
            return status
        } catch {
            if userSignedOut || generation != started { return .loggedOut }
            return .unreadable("PWR couldn't be read.")
        }
    }

    /// Keep a query that is already percent-encoded. URL(string:) can drop or re-encode the quotes.
    static func makeURL(path: String, baseURL: URL) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else { return nil }
        if let mark = path.firstIndex(of: "?") {
            components.percentEncodedPath = String(path[..<mark])
            components.percentEncodedQuery = String(path[path.index(after: mark)...])
        } else {
            components.percentEncodedPath = path
            components.percentEncodedQuery = nil
        }
        return components.url
    }
}

extension PWRSessionStatus: Error {}
