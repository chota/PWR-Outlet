import Foundation

/// Builds GetReportJSON queries in the captured order and percent-encoding.
/// The query is assembled as text so URLComponents does not re-encode it.
public enum PWRReportJSONRequest {
    public static let keysRefererPath = "/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2"

    public static func currentOrdersPath(store: String, day: Date) -> String {
        path(
            rptID: 268,
            dashID: 41,
            store: store,
            dateOptionName: "RealTime",
            begin: day,
            end: day,
            rowTypeSelections: "Rank-Fran:RankTypeService|All:RTOrderAge",
            isNewReport: false
        )
    }

    public static func path(
        rptID: Int,
        dashID: Int,
        store: String,
        dateOptionName: String,
        begin: Date,
        end: Date,
        rowTypeSelections: String,
        isNewReport: Bool
    ) -> String {
        let beginText = ReportCalendar.isoDate(begin)
        let endText = ReportCalendar.isoDate(end)
        let query = [
            "rptID=\(rptID)",
            "dashID=\(dashID)",
            "scopeCode=\(quoted("sr_\(store)"))",
            "scopeDesc=\(quoted("Store-\(store)"))",
            "scopeCode2=\(quoted(""))",
            "dateOptionName=\(quoted(dateOptionName))",
            "beginDate=\(singleQuoted(beginText))",
            "endDate=\(singleQuoted(endText))",
            "rowTypeSelections=\(quoted(rowTypeSelections))",
            "isNewReport=\(isNewReport ? "true" : "false")",
        ].joined(separator: "&")
        return "/PWR/MobileJS/MobileJSWebService.asmx/GetReportJSON?\(query)"
    }

    /// JSON double quotes, percent-encoded. Colons and pipes are encoded too.
    static func quoted(_ value: String) -> String {
        "%22\(encode(value))%22"
    }

    static func singleQuoted(_ value: String) -> String {
        "%27\(encode(value))%27"
    }

    static func encode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
