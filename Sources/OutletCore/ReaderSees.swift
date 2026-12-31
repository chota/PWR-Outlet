import Foundation

public struct ReaderControlSighting: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var found: Bool
    public var count: Int

    public init(id: String, title: String, found: Bool, count: Int) {
        self.id = id
        self.title = title
        self.found = found
        self.count = count
    }

    public var line: String {
        "\(title): \(found ? "found" : "missing") (\(count))"
    }
}

public struct ReaderSeesReport: Equatable, Sendable {
    public var storeNumber: String?
    public var signedOut: Bool
    public var controls: [ReaderControlSighting]

    public init(storeNumber: String?, signedOut: Bool, controls: [ReaderControlSighting]) {
        self.storeNumber = storeNumber
        self.signedOut = signedOut
        self.controls = controls
    }

    public var lines: [String] {
        var lines = controls.map(\.line)
        if let storeNumber, !storeNumber.isEmpty {
            lines.append("Store detected: \(storeNumber)")
        } else {
            lines.append("Store detected: none")
        }
        if signedOut {
            lines.append("PWR is signed out.")
        }
        return lines
    }
}

public enum ReaderSees {
    public static func inspect(html: String, overrides: SelectorOverrideStore) -> ReaderSeesReport {
        let signedOut = html.localizedCaseInsensitiveContains("txtUsername")
            || html.localizedCaseInsensitiveContains("PWR Logged Out")
        var sightings: [ReaderControlSighting] = []
        for control in AppendixNCatalog.readerControls {
            let count = overrides.matchCount(control: control, html: html)
            sightings.append(
                ReaderControlSighting(id: control.id, title: control.title, found: count > 0, count: count)
            )
        }
        let store = detectStore(html)
        return ReaderSeesReport(storeNumber: store, signedOut: signedOut, controls: sightings)
    }

    public static func inspectScript(overrides: SelectorOverrideStore) -> String {
        var checks: [String] = []
        for control in AppendixNCatalog.readerControls {
            let selector = escape(overrides.selector(for: control))
            let hint = escape(control.nameHint ?? "")
            checks.append(
                """
                (function() {
                  var selector = '\(selector)';
                  var hint = '\(hint)';
                  var nodes = [];
                  try { nodes = Array.prototype.slice.call(document.querySelectorAll(selector)); } catch (e) { nodes = []; }
                  if (hint) {
                    nodes = nodes.filter(function(n) {
                      var label = (n.innerText || n.textContent || '').trim();
                      return label === hint;
                    });
                  }
                  return { id: '\(control.id)', title: '\(escape(control.title))', count: nodes.length };
                })()
                """
            )
        }
        return """
        (function() {
          var login = document.querySelector('#txtUsername');
          var body = (document.body && document.body.innerText) ? document.body.innerText : '';
          var signedOut = !!(login || body.indexOf('PWR Logged Out') >= 0);
          var store = '';
          var scope = document.querySelector('\(escape(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "scope" })!)))');
          if (scope && scope.value) { store = String(scope.value); }
          var headers = Array.prototype.slice.call(document.querySelectorAll('.dxgvHeader'));
          var headerText = headers.map(function(h) { return (h.innerText || h.textContent || '').trim(); });
          var row = document.querySelector('tr.dxgvDataRow');
          if (row) {
            var cells = row.querySelectorAll('td');
            var idx = headerText.indexOf('Store');
            if (idx >= 0 && idx < cells.length) {
              store = (cells[idx].innerText || cells[idx].textContent || '').trim() || store;
            }
          }
          var checks = [\(checks.joined(separator: ","))];
          return JSON.stringify({ signedOut: signedOut, store: store, controls: checks });
        })()
        """
    }

    public static func report(fromJSON json: String) -> ReaderSeesReport? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let signedOut = object["signedOut"] as? Bool ?? false
        let store = object["store"] as? String
        var sightings: [ReaderControlSighting] = []
        if let controls = object["controls"] as? [[String: Any]] {
            for item in controls {
                let id = item["id"] as? String ?? ""
                let title = item["title"] as? String ?? id
                let count = item["count"] as? Int ?? 0
                sightings.append(ReaderControlSighting(id: id, title: title, found: count > 0, count: count))
            }
        }
        return ReaderSeesReport(storeNumber: store, signedOut: signedOut, controls: sightings)
    }

    private static func detectStore(_ html: String) -> String? {
        if case .values(let values) = PWRSalesParser.parseHTML(html) {
            return values.store
        }
        if let regex = try? NSRegularExpression(pattern: "id=[\"']scope-selection[\"'][^>]*>[\\s\\S]*?value=[\"'](\\d+)[\"']", options: [.caseInsensitive]) {
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            if let match = regex.firstMatch(in: html, options: [], range: range),
               let inner = Range(match.range(at: 1), in: html)
            {
                return String(html[inner])
            }
        }
        return nil
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
    }
}
