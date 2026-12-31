import Foundation

public enum DiagnosticsRedaction {
    public static func redact(_ text: String) -> String {
        var output = text
        output = redactPasswords(output)
        output = redactAntiForgery(output)
        output = redactCookieValues(output)
        output = redactPageText(output)
        output = redactCoordinates(output)
        output = redactPhones(output)
        output = redactAddresses(output)
        return output
    }

    public static func cookieSummary(name: String, expires: Date?) -> String {
        if let expires {
            return "cookie \(name) expires \(iso(expires))"
        }
        return "cookie \(name) expires session"
    }

    private static func redactPasswords(_ text: String) -> String {
        replace(text, pattern: #"(?i)(password|passwd|pwd|passcode)\s*[:=]\s*([^\s,;]+)"#, template: "$1=[redacted]")
            .replacingOccurrences(
                of: #"(?i)("password"\s*:\s*")([^"]+)(")"#,
                with: "$1[redacted]$3",
                options: .regularExpression
            )
    }

    private static func redactAntiForgery(_ text: String) -> String {
        var output = replace(
            text,
            pattern: #"(?i)(RequestVerificationToken|PwrCSRFToken|__RequestVerificationToken)\s*[:=]\s*([^\s,;\"']+)"#,
            template: "$1=[redacted]"
        )
        output = replace(
            output,
            pattern: #"(?i)(id\s*=\s*[\"']PwrCSRFToken[\"'][^>]*>)([^<]+)(<)"#,
            template: "$1[redacted]$3"
        )
        output = replace(
            output,
            pattern: #"(?i)(name\s*=\s*[\"']__RequestVerificationToken[\"'][^>]*value\s*=\s*[\"'])([^\"']+)([\"'])"#,
            template: "$1[redacted]$3"
        )
        return output
    }

    private static func redactCookieValues(_ text: String) -> String {
        var output = replace(
            text,
            pattern: #"(?i)(cookie\s*[:=]\s*)([^\s=;]+)=([^;\s]+)"#,
            template: "$1$2=[redacted]"
        )
        output = replace(
            output,
            pattern: #"(?i)(set-cookie\s*[:=]\s*)([^\s=;]+)=([^;\s]+)"#,
            template: "$1$2=[redacted]"
        )
        output = replace(
            output,
            pattern: #"(?i)\b([A-Za-z0-9_\-]{2,})=([A-Za-z0-9%+\/=_\-]{8,})"#,
            template: "$1=[redacted]"
        )
        return output
    }

    private static func redactPageText(_ text: String) -> String {
        var output = replace(
            text,
            pattern: #"(?is)<html\b[^>]*>.*?</html>"#,
            template: "[page text]"
        )
        output = replace(
            output,
            pattern: #"(?is)<table\b[^>]*>.*?</table>"#,
            template: "[page text]"
        )
        output = replace(output, pattern: #"<[^>]+>"#, template: " ")
        return output
    }

    private static func redactCoordinates(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"-?\d+\.\d{4,}"#) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var output = text
        let matches = regex.matches(in: text, options: [], range: range).reversed()
        for match in matches {
            guard let swiftRange = Range(match.range, in: output),
                  let value = Double(output[swiftRange])
            else { continue }
            let rounded = String(format: "%.3f", value)
            output.replaceSubrange(swiftRange, with: rounded)
        }
        return output
    }

    private static func redactPhones(_ text: String) -> String {
        replace(
            text,
            pattern: #"(?<!\d)(?:\+?1[\s\-.]?)?(?:\(?\d{3}\)?[\s\-.]?)\d{3}[\s\-.]?\d{4}(?!\d)"#,
            template: "[phone]"
        )
    }

    private static func redactAddresses(_ text: String) -> String {
        replace(
            text,
            pattern: #"\b\d{1,6}\s+[A-Za-z0-9.'\-]+\s+(?:Street|St|Avenue|Ave|Road|Rd|Boulevard|Blvd|Drive|Dr|Lane|Ln|Way|Court|Ct|Place|Pl)\b\.?"#,
            template: "[address]"
        )
    }

    private static func replace(_ text: String, pattern: String, template: String) -> String {
        text.replacingOccurrences(of: pattern, with: template, options: [.regularExpression])
    }

    private static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
