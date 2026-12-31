import Foundation
import OutletCore
import WebKit

@MainActor
final class PWRWebController: NSObject, WKNavigationDelegate, PWRPageEvaluating {
    let webView: WKWebView
    private(set) var lastSales: PWRSalesValues?
    private(set) var sessionGeneration = 0
    private let dataStore: WKWebsiteDataStore
    var allowFilePages = false
    private let evaluations = EvaluationBox()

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
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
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
        sessionGeneration += 1
        lastSales = nil
        await PWRActionQueue.shared.signOut { [weak self] in
            await MainActor.run {
                self?.stopWebWork()
            }
        }
        await stopWebWork()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await dataStore.removeData(ofTypes: types, modifiedSince: .distantPast)
        if let url = URL(string: NetworkHosts.pwrLoginURL) {
            webView.load(URLRequest(url: url))
        }
    }

    func stopWebWork() {
        webView.stopLoading()
        evaluations.cancelAll()
    }

    func readSales(expectedStore: String) async -> PWRReadOutcome {
        let generation = sessionGeneration
        if await PWRActionQueue.shared.isSignedOut {
            let probe = try? await PWRActionQueue.shared.probe {
                try await self.evaluate(PWRReaderScript.signedOutCheck)
            }
            if probe == "signedOut" || probe == nil {
                return .signedOut
            }
            await PWRActionQueue.shared.markSignedIn()
        }
        let reader = PWRSalesReader(queue: .shared, page: self)
        let outcome = await reader.read(expectedStore: expectedStore)
        guard generation == sessionGeneration else {
            lastSales = nil
            return .signedOut
        }
        if case .values(let values) = outcome {
            lastSales = values
        } else {
            lastSales = nil
        }
        return outcome
    }

    nonisolated func evaluate(_ script: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let id = evaluations.store(continuation)
            DispatchQueue.main.async {
                self.webView.evaluateJavaScript(script) { result, error in
                    guard let continuation = self.evaluations.take(id) else { return }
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
}

private final class EvaluationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var nextID = 0
    private var pending: [Int: CheckedContinuation<String, Error>] = [:]

    func store(_ continuation: CheckedContinuation<String, Error>) -> Int {
        lock.lock()
        nextID += 1
        let id = nextID
        pending[id] = continuation
        lock.unlock()
        return id
    }

    func take(_ id: Int) -> CheckedContinuation<String, Error>? {
        lock.lock()
        defer { lock.unlock() }
        return pending.removeValue(forKey: id)
    }

    func cancelAll() {
        lock.lock()
        let items = pending
        pending.removeAll()
        lock.unlock()
        for continuation in items.values {
            continuation.resume(throwing: PWRQueueError.cancelled)
        }
    }
}
