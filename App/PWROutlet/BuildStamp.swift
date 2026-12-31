import Foundation

enum BuildStamp {
    static var commit: String {
        if let value = Bundle.main.object(forInfoDictionaryKey: "OutletCommit") as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, trimmed != "unknown" {
                return trimmed
            }
        }
        if let url = Bundle.main.url(forResource: "OutletCommit", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8)
        {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return "unknown"
    }
}
