import Foundation

/// Keys Summary grid callback. Lengths are UTF-16 counts, computed before form encoding.
public enum KeysGridCallback {
    public static let fieldOrder = [
        "__EVENTTARGET",
        "__EVENTARGUMENT",
        "__VIEWSTATE",
        "__VIEWSTATEGENERATOR",
        "ASPxGridViewMainReport",
        "ASPxGridViewMainReport$DXContextMenu_Columns",
        "ASPxGridViewMainReport$DXContextMenu_Rows",
        "ASPxGridViewMainReport$DXContextMenu_GroupFooter",
        "ASPxPopupControl1State",
        "download_token_value_id",
        "LegalMsgPopupState",
        "DXScript",
        "DXCss",
        "__CALLBACKID",
        "__CALLBACKPARAM",
    ]

    public static func callbackDate(_ date: Date) -> String {
        ReportCalendar.slashDate(date)
    }

    /// Real Time Sales and Labor captures use MM/DD/YYYY.
    public static func paddedCallbackDate(_ date: Date) -> String {
        ReportCalendar.pwrDate(date)
    }

    public static func args(
        report: Int,
        store: String,
        option: String,
        begin: Date,
        end: Date
    ) -> String {
        let dateText = (report == 926 || report == 747)
            ? "\(paddedCallbackDate(begin)):\(paddedCallbackDate(end))"
            : "\(callbackDate(begin)):\(callbackDate(end))"
        return "\(report)|1|sr_\(store)|\(store)|\(option)|\(dateText)||||"
    }

    public static func callbackParam(args: String) -> String {
        let command = "14|CUSTOMCALLBACK\(args.utf16.count)|\(args)"
        return "c0:KV|2;[];FR|2;-1;CT|2;{};CR|2;{};GB|\(command.utf16.count);\(command);"
    }

    /// Captured Real Time Labor callback. KV length is the UTF-16 count of ["store"].
    public static func cccArgs(store: String, begin: Date, end: Date) -> String {
        "122|0|sr_\(store)|\(store)|ShowMostRecent|\(callbackDate(begin)):\(callbackDate(end))||All:CustCareTree||"
    }

    public static func cccFormFields(state: PageState, callbackParam: String) -> [(String, String)] {
        [
            ("__EVENTTARGET", state.eventTarget),
            ("__EVENTARGUMENT", state.eventArgument),
            ("__VIEWSTATE", state.viewState),
            ("__VIEWSTATEGENERATOR", state.viewStateGenerator),
            ("ASPxGridViewMainReport", ""),
            ("ASPxGridViewMainReport$DXHFPState", ""),
            ("ASPxGridViewMainReport$DXContextMenu_Columns", ""),
            ("ASPxGridViewMainReport$DXContextMenu_Rows", ""),
            ("ASPxGridViewMainReport$DXContextMenu_GroupFooter", ""),
            ("ASPxPopupControl1State", ""),
            ("download_token_value_id", state.downloadToken),
            ("LegalMsgPopupState", ""),
            ("DXScript", ""),
            ("DXCss", ""),
            ("__CALLBACKID", "ASPxGridViewMainReport"),
            ("__CALLBACKPARAM", callbackParam),
        ]
    }

    public static func laborCallbackParam(store: String, args: String) -> String {
        let command = "14|CUSTOMCALLBACK\(args.utf16.count)|\(args)"
        let selected = "[\"\(store)\"]"
        return "c0:KV|\(selected.utf16.count);\(selected);FR|2;-1;CT|2;{};CR|2;{};GB|\(command.utf16.count);\(command);"
    }

    public static func argsShape(_ args: String) -> String {
        String(args.map { $0.isNumber ? "9" : $0 })
    }

    public struct PageState: Equatable, Sendable {
        public var eventTarget: String
        public var eventArgument: String
        public var viewState: String
        public var viewStateGenerator: String
        public var downloadToken: String
        public var defaultScopeCode: String
        public var defaultScopeDesc: String
        public var defaultBeginDate: String
        public var defaultEndDate: String
        public var defaultDateOption: String
    }

    public static func pageState(from html: String) -> PageState {
        PageState(
            eventTarget: PWRFormParser.fieldValue(named: "__EVENTTARGET", in: html) ?? "",
            eventArgument: PWRFormParser.fieldValue(named: "__EVENTARGUMENT", in: html) ?? "",
            viewState: PWRFormParser.fieldValue(named: "__VIEWSTATE", in: html) ?? "",
            viewStateGenerator: PWRFormParser.fieldValue(named: "__VIEWSTATEGENERATOR", in: html) ?? "",
            downloadToken: PWRFormParser.fieldValue(named: "download_token_value_id", in: html) ?? "",
            defaultScopeCode: divText(html, id: "PwrDefaultScopeCode"),
            defaultScopeDesc: divText(html, id: "PwrDefaultScopeDesc"),
            defaultBeginDate: divText(html, id: "PwrDefaultBeginDate"),
            defaultEndDate: divText(html, id: "PwrDefaultEndDate"),
            defaultDateOption: divText(html, id: "PwrDefaultDateOption")
        )
    }

    public static func formFields(state: PageState, callbackParam: String) -> [(String, String)] {
        [
            ("__EVENTTARGET", state.eventTarget),
            ("__EVENTARGUMENT", state.eventArgument),
            ("__VIEWSTATE", state.viewState),
            ("__VIEWSTATEGENERATOR", state.viewStateGenerator),
            ("ASPxGridViewMainReport", ""),
            ("ASPxGridViewMainReport$DXContextMenu_Columns", ""),
            ("ASPxGridViewMainReport$DXContextMenu_Rows", ""),
            ("ASPxGridViewMainReport$DXContextMenu_GroupFooter", ""),
            ("ASPxPopupControl1State", ""),
            ("download_token_value_id", state.downloadToken),
            ("LegalMsgPopupState", ""),
            ("DXScript", ""),
            ("DXCss", ""),
            ("__CALLBACKID", "ASPxGridViewMainReport"),
            ("__CALLBACKPARAM", callbackParam),
        ]
    }

    public static func latestDates(state: PageState, yesterday: Date) -> (Date, Date) {
        let option = state.defaultDateOption
        let latestOption = option == "BusLatest" || option == "Latest Date"
        if latestOption,
           let begin = parseDefaultDate(state.defaultBeginDate),
           let end = parseDefaultDate(state.defaultEndDate) {
            return (begin, end)
        }
        return (yesterday, yesterday)
    }

    public static func parseDefaultDate(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let iso = ReportCalendar.parseISODate(trimmed) { return iso }
        let bits = trimmed.split(separator: "/")
        guard bits.count == 3,
              let month = Int(bits[0]),
              let day = Int(bits[1]),
              let year = Int(bits[2])
        else { return nil }
        return ReportCalendar.calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    private static func divText(_ html: String, id: String) -> String {
        let pattern = #"<div\b[^>]*\bid=[\"']\#(id)[\"'][^>]*>([\s\S]*?)</div>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return "" }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: html)
        else { return "" }
        return String(html[valueRange])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
