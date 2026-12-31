import Foundation

/// Redacted HTML outline: tags, ids, classes, and table headers. No cell text.
public enum PageOutline {
    public static func redact(html: String) -> String {
        var lines: [String] = []
        let tagPattern = "<([A-Za-z0-9]+)([^>]*)>"
        guard let regex = try? NSRegularExpression(pattern: tagPattern, options: []) else {
            return ""
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        regex.enumerateMatches(in: html, options: [], range: range) { match, _, _ in
            guard let match,
                  let tagRange = Range(match.range(at: 1), in: html),
                  let attrRange = Range(match.range(at: 2), in: html)
            else { return }
            let tag = String(html[tagRange]).lowercased()
            let attrs = String(html[attrRange])
            let ident = attribute(attrs, "id")
            let className = attribute(attrs, "class")
            var line = tag
            if let ident { line += " #\(ident)" }
            if let className { line += " .\(className.replacingOccurrences(of: " ", with: "."))" }
            lines.append(line)
        }
        let headers = headerTexts(html)
        if !headers.isEmpty {
            lines.append("table headers: \(headers.joined(separator: " | "))")
        }
        return lines.joined(separator: "\n")
    }

    public static let outlineScript = """
    (function() {
      var lines = [];
      var nodes = document.querySelectorAll('*');
      for (var i = 0; i < nodes.length; i++) {
        var el = nodes[i];
        var line = el.tagName.toLowerCase();
        if (el.id) { line += ' #' + el.id; }
        if (el.className && typeof el.className === 'string' && el.className.trim()) {
          line += ' .' + el.className.trim().split(/\\s+/).join('.');
        }
        lines.push(line);
      }
      var headers = [];
      var headerNodes = document.querySelectorAll('th, .dxgvHeader');
      for (var h = 0; h < headerNodes.length; h++) {
        var text = (headerNodes[h].innerText || headerNodes[h].textContent || '').trim();
        if (text) { headers.push(text); }
      }
      if (headers.length) { lines.push('table headers: ' + headers.join(' | ')); }
      return lines.join('\\n');
    })()
    """

    private static func attribute(_ attrs: String, _ name: String) -> String? {
        let pattern = "\(name)\\s*=\\s*[\"']([^\"']*)[\"']"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(attrs.startIndex..<attrs.endIndex, in: attrs)
        guard let match = regex.firstMatch(in: attrs, options: [], range: range),
              let inner = Range(match.range(at: 1), in: attrs)
        else { return nil }
        return String(attrs[inner])
    }

    private static func headerTexts(_ html: String) -> [String] {
        let pattern = "class=\"[^\"]*dxgvHeader[^\"]*\"[^>]*>(.*?)</t[dh]>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else {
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
