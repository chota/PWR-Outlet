import Foundation
import OutletCore
import WebKit

@MainActor
final class PWRWebController: NSObject, WKNavigationDelegate, WKScriptMessageHandler, PWRPageEvaluating {
    let webView: WKWebView
    private(set) var lastSales: PWRSalesValues?
    private let dataStore: WKWebsiteDataStore
    var allowFilePages = false
    var overrides = SelectorOverrideStore()
    var desktopLayout = true
    var pageZoom: CGFloat = 1.0

    override init() {
        let key = "pwr-outlet-web-store-id"
        let stored = UserDefaults.standard.string(forKey: key)
        let identifier = stored.flatMap(UUID.init(uuidString:)) ?? UUID()
        UserDefaults.standard.set(identifier.uuidString, forKey: key)
        dataStore = WKWebsiteDataStore(forIdentifier: identifier)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.defaultWebpagePreferences.preferredContentMode = .desktop
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        let capture = """
        (function() {
          function send(kind, text) {
            try { window.webkit.messageHandlers.pwrDiag.postMessage(kind + ': ' + text); } catch (e) {}
          }
          var oldError = console.error;
          console.error = function() {
            send('console', Array.prototype.slice.call(arguments).join(' '));
            if (oldError) { oldError.apply(console, arguments); }
          };
          window.addEventListener('error', function(ev) {
            send('js', (ev && ev.message) ? ev.message : 'script error');
          });
        })();
        """
        config.userContentController.addUserScript(
            WKUserScript(source: capture, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        )
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        webView.configuration.userContentController.add(self, name: "pwrDiag")
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        if let url = URL(string: NetworkHosts.pwrAppURL) {
            webView.load(URLRequest(url: url))
        }
    }

    func loadSynthetic(_ url: URL) {
        allowFilePages = true
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    func signOut() async {
        lastSales = nil
        await PWRActionQueue.shared.signOut()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await dataStore.removeData(ofTypes: types, modifiedSince: .distantPast)
        if let url = URL(string: NetworkHosts.pwrLoginURL) {
            webView.load(URLRequest(url: url))
        }
    }

    func readSales(expectedStore: String) async -> PWRReadOutcome {
        if await PWRActionQueue.shared.isSignedOut {
            let probe = try? await PWRActionQueue.shared.probe {
                try await self.evaluate(PWRReaderScript.signedOutCheck)
            }
            if probe == "signedOut" || probe == nil {
                return .signedOut
            }
            await PWRActionQueue.shared.markSignedIn()
        }
        let reader = PWRSalesReader(queue: .shared, page: self, overrides: overrides)
        let outcome = await reader.read(expectedStore: expectedStore)
        if case .values(let values) = outcome {
            lastSales = values
        } else {
            lastSales = nil
        }
        return outcome
    }

    func currentPathForToolbar() -> String {
        guard let url = webView.url else { return "No page" }
        let host = url.host ?? ""
        let path = url.path.isEmpty ? "/" : url.path
        return host + path
    }

    func currentURLForLog() -> String {
        webView.url?.absoluteString ?? ""
    }

    func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    func reloadPage() {
        webView.reload()
    }

    func applyLayout() {
        webView.configuration.defaultWebpagePreferences.preferredContentMode = desktopLayout ? .desktop : .mobile
        webView.pageZoom = pageZoom
        webView.reload()
    }

    func cookieSummaries() async -> [String] {
        await withCheckedContinuation { continuation in
            dataStore.httpCookieStore.getAllCookies { cookies in
                let lines = cookies.map { cookie in
                    DiagnosticsRedaction.cookieSummary(name: cookie.name, expires: cookie.expiresDate)
                }
                continuation.resume(returning: lines)
            }
        }
    }

    func signInState() async -> String {
        let result = try? await evaluate(PWRReaderScript.signedOutCheck)
        if result == "signedOut" { return "Signed out" }
        if result == "ok" { return "Signed in" }
        return "Unknown"
    }

    func readerSees() async -> ReaderSeesReport? {
        let json = try? await PWRActionQueue.shared.perform {
            try await self.evaluate(ReaderSees.inspectScript(overrides: self.overrides))
        }
        guard let json else { return nil }
        return ReaderSees.report(fromJSON: json)
    }

    func testSelector(_ selector: String) async -> Int {
        let safe = selector.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
        let script = """
        (function() {
          try { return String(document.querySelectorAll('\(safe)').length); }
          catch (e) { return '0'; }
        })()
        """
        let value = try? await PWRActionQueue.shared.perform {
            try await self.evaluate(script)
        }
        return Int(value ?? "0") ?? 0
    }

    func snapshotOutline() async -> String {
        (try? await evaluate(PageOutline.outlineScript)) ?? ""
    }

    func snapshotImage() async -> Data? {
        await withCheckedContinuation { continuation in
            webView.takeSnapshot(with: nil) { image, _ in
                continuation.resume(returning: image?.pngData())
            }
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let text = DiagnosticsRedaction.redact(String(describing: message.body))
        DiagnosticsLog.shared.append(category: "pwr", message: text)
    }

    nonisolated func evaluate(_ script: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.main.async {
                self.webView.evaluateJavaScript(script) { result, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let text = result as? String {
                        continuation.resume(returning: text)
                    } else if let result {
                        continuation.resume(returning: String(describing: result))
                    } else {
                        continuation.resume(returning: "")
                    }
                }
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if allowFilePages, url.isFileURL {
            decisionHandler(.allow)
            return
        }
        if url.host == NetworkHosts.pwrHost, url.scheme == "https" {
            decisionHandler(.allow)
            return
        }
        DiagnosticsLog.shared.append(category: "pwr", message: "Blocked navigation")
        decisionHandler(.cancel)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.canShowMIMEType {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        DiagnosticsLog.shared.append(category: "pwr", message: "Navigation failed: \(HTTPSCheck.tlsPlainWords(error))")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        DiagnosticsLog.shared.append(category: "pwr", message: "Navigation failed: \(HTTPSCheck.tlsPlainWords(error))")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DiagnosticsLog.shared.append(category: "pwr", message: "Loaded \(currentPathForToolbar())")
        if let query = webView.url?.query, !query.isEmpty {
            DiagnosticsLog.shared.append(category: "pwr", message: "Query \(DiagnosticsRedaction.redact(query))")
        }
    }
}
