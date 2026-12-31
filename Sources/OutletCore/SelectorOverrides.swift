import Foundation

public struct AppendixNControl: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var defaultSelector: String
    public var nameHint: String?

    public init(id: String, title: String, defaultSelector: String, nameHint: String? = nil) {
        self.id = id
        self.title = title
        self.defaultSelector = defaultSelector
        self.nameHint = nameHint
    }
}

public enum AppendixNCatalog {
    public static let readerControls: [AppendixNControl] = [
        AppendixNControl(id: "realTime", title: "Real Time", defaultSelector: "a, span, div, li, td, .dx-item.dx-tab", nameHint: "Real Time"),
        AppendixNControl(id: "salesTab", title: "Sales tab", defaultSelector: ".dx-item.dx-tab, a, span", nameHint: "Sales"),
        AppendixNControl(id: "scope", title: "Store selector", defaultSelector: "#scope-selection"),
        AppendixNControl(id: "date", title: "Date selector", defaultSelector: "#date-selection"),
        AppendixNControl(id: "rowType", title: "Row type filter", defaultSelector: "#row_type_selection"),
        AppendixNControl(id: "grid", title: "Sales grid", defaultSelector: "#ASPxGridViewMainReport"),
        AppendixNControl(id: "headers", title: "Grid headers", defaultSelector: "#ASPxGridViewMainReport .dxgvHeader, .dxgvHeader"),
        AppendixNControl(id: "rows", title: "Grid data rows", defaultSelector: "#ASPxGridViewMainReport tr.dxgvDataRow, tr.dxgvDataRow"),
        AppendixNControl(id: "login", title: "Sign-in field", defaultSelector: "#txtUsername"),
    ]
}

public struct SelectorOverrideStore: Equatable, Sendable {
    public var overrides: [String: String]

    public init(overrides: [String: String] = [:]) {
        self.overrides = overrides
    }

    public func selector(for control: AppendixNControl) -> String {
        let value = overrides[control.id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? control.defaultSelector : value
    }

    public mutating func set(_ controlID: String, selector: String) {
        let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            overrides.removeValue(forKey: controlID)
        } else {
            overrides[controlID] = trimmed
        }
    }

    public mutating func reset(_ controlID: String) {
        overrides.removeValue(forKey: controlID)
    }

    public mutating func resetAll() {
        overrides.removeAll()
    }

    public func matchCount(control: AppendixNControl, html: String) -> Int {
        HTMLSelectorMatcher.count(html: html, selector: selector(for: control), nameHint: overrides[control.id] == nil ? control.nameHint : nil)
    }
}

public enum HTMLSelectorMatcher {
    public static func count(html: String, selector: String, nameHint: String? = nil) -> Int {
        let parts = selector.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var total = 0
        for part in parts {
            total += countOne(html: html, selector: part, nameHint: nameHint)
        }
        return total
    }

    private static func countOne(html: String, selector: String, nameHint: String?) -> Int {
        if selector.hasPrefix("#") {
            let ident = String(selector.dropFirst())
            return countAttribute(html, name: "id", value: ident)
        }
        if selector.hasPrefix(".") {
            let className = String(selector.dropFirst())
            return countClass(html, className)
        }
        if let hash = selector.firstIndex(of: "#") {
            let tag = String(selector[..<hash])
            let ident = String(selector[selector.index(after: hash)...])
            return countTagAndID(html, tag: tag, id: ident)
        }
        if selector.contains(".") {
            let bits = selector.split(separator: ".", maxSplits: 1).map(String.init)
            if bits.count == 2 {
                return countTagAndClass(html, tag: bits[0], className: bits[1])
            }
        }
        if selector.contains(" ") {
            let bits = selector.split(separator: " ").map(String.init)
            if bits.count == 2, bits[0].hasPrefix("#"), bits[1].hasPrefix(".") {
                let parent = String(bits[0].dropFirst())
                if countAttribute(html, name: "id", value: parent) == 0 { return 0 }
                return countClass(html, String(bits[1].dropFirst()))
            }
        }
        let tagCount = countTag(html, selector)
        if let nameHint, !nameHint.isEmpty {
            return html.contains(">\(nameHint)<") || html.contains(">\(nameHint) ") ? max(tagCount > 0 ? 1 : 0, html.contains(nameHint) ? 1 : 0) : 0
        }
        return tagCount
    }

    private static func countAttribute(_ html: String, name: String, value: String) -> Int {
        let pattern = "\(name)\\s*=\\s*[\"']\(NSRegularExpression.escapedPattern(for: value))[\"']"
        return matches(html, pattern)
    }

    private static func countClass(_ html: String, _ className: String) -> Int {
        let pattern = "class\\s*=\\s*[\"'][^\"']*\\b\(NSRegularExpression.escapedPattern(for: className))\\b[^\"']*[\"']"
        return matches(html, pattern)
    }

    private static func countTag(_ html: String, _ tag: String) -> Int {
        matches(html, "<\(NSRegularExpression.escapedPattern(for: tag))\\b")
    }

    private static func countTagAndID(_ html: String, tag: String, id: String) -> Int {
        matches(html, "<\(NSRegularExpression.escapedPattern(for: tag))\\b[^>]*id\\s*=\\s*[\"']\(NSRegularExpression.escapedPattern(for: id))[\"']")
    }

    private static func countTagAndClass(_ html: String, tag: String, className: String) -> Int {
        matches(html, "<\(NSRegularExpression.escapedPattern(for: tag))\\b[^>]*class\\s*=\\s*[\"'][^\"']*\\b\(NSRegularExpression.escapedPattern(for: className))\\b")
    }

    private static func matches(_ html: String, _ pattern: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return 0 }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return regex.numberOfMatches(in: html, options: [], range: range)
    }
}
