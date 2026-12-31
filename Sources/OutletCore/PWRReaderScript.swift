import Foundation

public enum PWRReaderScript {
    public static let signedOutCheck = """
    (function() {
      var login = document.querySelector('#txtUsername');
      var body = (document.body && document.body.innerText) ? document.body.innerText : '';
      if (login || body.indexOf('PWR Logged Out') >= 0) { return 'signedOut'; }
      return 'ok';
    })()
    """

    public static let openRealTime = clickNamed("Real Time")
    public static let openSalesTab = clickNamed("Sales")

    public static func openRealTime(overrides: SelectorOverrideStore) -> String {
        clickNamed("Real Time", selector: overrides.selector(for: AppendixNCatalog.readerControls[0]))
    }

    public static func openSalesTab(overrides: SelectorOverrideStore) -> String {
        clickNamed("Sales", selector: overrides.selector(for: AppendixNCatalog.readerControls[1]))
    }

    public static let openScope = """
    (function() {
      var scope = document.querySelector('#scope-selection');
      if (scope && scope.tagName !== 'SELECT') { scope.click(); }
      return 'ok';
    })()
    """

    public static func selectStore(_ store: String, overrides: SelectorOverrideStore = SelectorOverrideStore()) -> String {
        let safe = store.filter(\.isNumber)
        let selector = overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "scope" })!)
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        return """
        (function() {
          var wanted = '\(safe)';
          var scope = document.querySelector('\(selector)');
          if (scope && scope.tagName === 'SELECT') {
            scope.value = wanted;
            scope.dispatchEvent(new Event('change', { bubbles: true }));
            return 'ok';
          }
          var nodes = Array.prototype.slice.call(document.querySelectorAll('a, span, div, li, td, label'));
          for (var i = 0; i < nodes.length; i++) {
            var label = (nodes[i].innerText || nodes[i].textContent || '').trim();
            if (label === wanted) { nodes[i].click(); return 'ok'; }
          }
          return 'missing';
        })()
        """
    }

    private static func clickNamed(_ text: String, selector: String = "a, span, div, li, td, .dx-item.dx-tab") -> String {
        let safeSelector = selector
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        return """
        (function() {
          var nodes = Array.prototype.slice.call(document.querySelectorAll('\(safeSelector)'));
          for (var i = 0; i < nodes.length; i++) {
            var label = (nodes[i].innerText || nodes[i].textContent || '').trim();
            if (label === '\(text)') { nodes[i].click(); return 'ok'; }
          }
          return 'missing';
        })()
        """
    }

    public static func selectToday(overrides: SelectorOverrideStore = SelectorOverrideStore()) -> String {
        let selector = escape(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "date" })!))
        return """
    (function() {
      var date = document.querySelector('\(selector)');
      if (!date) { date = document.querySelector('#date-selection'); }
      if (date && date.tagName === 'SELECT') {
        date.value = 'Today';
        date.dispatchEvent(new Event('change', { bubbles: true }));
        return 'ok';
      }
      var nodes = Array.prototype.slice.call(document.querySelectorAll('a, span, div, li, td, option'));
      for (var i = 0; i < nodes.length; i++) {
        var label = (nodes[i].innerText || nodes[i].textContent || '').trim();
        if (label === 'Today') { nodes[i].click(); return 'ok'; }
      }
      return 'ok';
    })()
    """
    }

    public static func readSales(overrides: SelectorOverrideStore = SelectorOverrideStore()) -> String {
        let grid = escape(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "grid" })!))
        let headersSel = escape(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "headers" })!))
        let rowsSel = escape(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "rows" })!))
        let scopeSel = escape(overrides.selector(for: AppendixNCatalog.readerControls.first(where: { $0.id == "scope" })!))
        return """
    (function() {
      var login = document.querySelector('#txtUsername');
      if (login) { return JSON.stringify({ signedOut: true }); }
      var headerNodes = document.querySelectorAll('\(headersSel)');
      if (!headerNodes.length) { headerNodes = document.querySelectorAll('#ASPxGridViewMainReport .dxgvHeader, .dxgvHeader'); }
      var headers = [];
      for (var i = 0; i < headerNodes.length; i++) {
        var text = (headerNodes[i].innerText || headerNodes[i].textContent || '').trim();
        if (text) { headers.push(text); }
      }
      var row = document.querySelector('\(rowsSel)');
      if (!row) { row = document.querySelector('\(grid) tr.dxgvDataRow, tr.dxgvDataRow'); }
      if (!row) { return JSON.stringify({ error: 'missing-grid' }); }
      var cells = row.querySelectorAll('td.dxgv, td');
      var values = [];
      for (var c = 0; c < cells.length; c++) {
        values.push((cells[c].innerText || cells[c].textContent || '').trim());
      }
      function cell(names) {
        for (var n = 0; n < names.length; n++) {
          var idx = headers.indexOf(names[n]);
          if (idx >= 0 && idx < values.length) { return values[idx]; }
        }
        return null;
      }
      var store = cell(['Store']) || '';
      var scope = document.querySelector('\(scopeSel)');
      if (!scope) { scope = document.querySelector('#scope-selection'); }
      if ((!store || store === '') && scope && scope.value) { store = scope.value; }
      return JSON.stringify({
        store: store,
        royalty: cell(["Today's Royalty Sales"]),
        orders: cell(["Today's Ord Ct", "Today's Ord Cnt"]),
        futureCount: cell(["Today's Future Timed Order Ct"]),
        otdLast30: cell(['OTD Last 30']),
        loadLast30: cell(['Load Last 30']),
        eadt: cell(['eADT']),
        extremeDeliveries: cell(['# Extreme Deliveries']),
        avgLoad: cell(['Avg Load']),
        asOfEastern: cell(['As Of (Eastern Time)'])
      });
    })()
    """
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
    }
}
