import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

final class FakePWRServer: @unchecked Sendable {
    struct Recorded {
        var method: String
        var path: String
        var url: String
        var body: String
        var headers: [String: String]
    }

    var signInSucceeds = true
    var conflictOnRead = false
    var loggedOutOnce = false
    var loginLandingOnce = false
    var loginLandingAlways = false
    private var loginLandingServed = false
    var storeListJSON = #"{"d":"{\"Data\":[{\"UNIQUEID\":\"sr_2801\"},{\"UNIQUEID\":\"sr_2727\"}]}"}"#
    var gridStoreOnly: String?
    var keysStoreOnly: String?
    var keysDelayMilliseconds: Int = 0
    var keysSummaryHTML: ((String) -> String)?
    var loadAndGoHTML: ((String) -> String)?
    var reportDelay: TimeInterval = 0
    var reportReturnsLoggedOut = false
    var keysReportJSONStatus500 = false
    var rackStatus500 = false
    var rackMissingKey = false
    var keysPageStatus500 = false
    var keysGridStatus500 = false
    var loginDelay: TimeInterval = 0
    var loginHTML: String?
    var shellHTML: String?
    var shellTokenAfterFirstLoad = false
    var storeListAlways403 = false
    private var shellLoads = 0

    private var serverFD: Int32 = -1
    private let lock = NSLock()
    private(set) var requests: [Recorded] = []
    private var loggedOutServed = false
    private(set) var port: UInt16 = 0
    var holdSalesRead = false
    private let salesGate = NSCondition()
    private var salesReadSeen = false
    private var salesReadReleased = false

    static let salesReadURL = "/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1"

    func isSalesRead(_ request: Recorded) -> Bool {
        request.method == "GET"
            && request.url == Self.salesReadURL
            && request.headers["x-requested-with"] == "XMLHttpRequest"
    }

    func waitForSalesRead(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        salesGate.lock()
        defer { salesGate.unlock() }
        while !salesReadSeen {
            if !salesGate.wait(until: deadline) { return salesReadSeen }
        }
        return true
    }

    func releaseSalesRead() {
        salesGate.lock()
        salesReadReleased = true
        salesGate.broadcast()
        salesGate.unlock()
    }

    var baseURL: URL {
        URL(string: "http://127.0.0.1:\(port)")!
    }

    init() throws {
        serverFD = socket(AF_INET, sockStreamType, 0)
        guard serverFD >= 0 else { throw POSIXError(.EIO) }
        var yes: Int32 = 1
        setsockopt(serverFD, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(serverFD, 8) == 0 else { throw POSIXError(.EIO) }
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(serverFD, $0, &len)
            }
        }
        port = UInt16(bigEndian: bound.sin_port)
        Thread { [weak self] in self?.acceptLoop() }.start()
    }

    func resetLoggedOutFlag() {
        loggedOutServed = false
    }

    func stop() {
        if serverFD >= 0 {
            close(serverFD)
            serverFD = -1
        }
    }

    private func acceptLoop() {
        while serverFD >= 0 {
            let client = accept(serverFD, nil, nil)
            if client < 0 { break }
            handle(client)
            close(client)
        }
    }

    private func handle(_ client: Int32) {
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = recv(client, &buffer, buffer.count, 0)
            if n <= 0 { break }
            collected.append(contentsOf: buffer[0..<n])
            if let range = collected.range(of: Data("\r\n\r\n".utf8)) {
                let header = String(decoding: collected[..<range.lowerBound], as: UTF8.self)
                let length = contentLength(header)
                if collected.count - range.upperBound >= length { break }
            }
        }
        guard let headerEnd = collected.range(of: Data("\r\n\r\n".utf8)) else { return }
        let header = String(decoding: collected[..<headerEnd.lowerBound], as: UTF8.self)
        let body = String(decoding: collected[headerEnd.upperBound...], as: UTF8.self)
        let lines = header.split(separator: "\r\n")
        let requestLine = lines.first?.split(separator: " ") ?? []
        let method = requestLine.first.map(String.init) ?? "GET"
        let target = requestLine.dropFirst().first.map(String.init) ?? "/"
        let path = target.split(separator: "?").first.map(String.init) ?? target
        let headers = headerMap(header)
        let recorded = Recorded(method: method, path: path, url: target, body: body, headers: headers)
        lock.lock()
        requests.append(recorded)
        lock.unlock()
        if isSalesRead(recorded) {
            salesGate.lock()
            salesReadSeen = true
            salesGate.broadcast()
            salesGate.unlock()
        }
        let response = route(method: method, path: path, target: target, body: body, headers: headers)
        _ = response.withUnsafeBytes { raw in
            send(client, raw.baseAddress, response.count, 0)
        }
    }

    private func route(method: String, path: String, target: String, body: String, headers: [String: String]) -> Data {
        if method == "GET", path == "/PWR/Login.aspx" {
            if loginDelay > 0 { Thread.sleep(forTimeInterval: loginDelay) }
            return html(loginHTML ?? FakePWRPages.signIn)
        }
        if method == "POST", path == "/PWR/Login.aspx" {
            if signInSucceeds, body.contains("txtUsername=fixture-user"), body.contains("txtPassword=fixture-pass") {
                return redirect("/PWR/default.aspx")
            }
            return html(FakePWRPages.signIn + "<span id=\"errorLabel\">Sign-in failed</span>")
        }
        if method == "GET", path == "/PWR/default.aspx" {
            return redirect("/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1")
        }
        if method == "GET", path == "/PWR/MobileJS/MobileKeys.aspx" {
            shellLoads += 1
            if shellTokenAfterFirstLoad && shellLoads == 1 {
                return html(FakePWRPages.shellWithoutToken)
            }
            if let shellHTML {
                return html(shellHTML)
            }
            if headers["x-requested-with"] == "XMLHttpRequest",
               loginLandingAlways || (loginLandingOnce && !loginLandingServed) {
                loginLandingServed = true
                return redirect("/PWR/Login.aspx")
            }
            if target.contains("RPT=4") || target.contains("RPT=710") {
                if keysPageStatus500 {
                    return text("error", type: "text/plain", status: "500 Internal Server Error")
                }
                return html(FakePWRPages.shell)
            }
            if headers["x-requested-with"] == "XMLHttpRequest" {
                if holdSalesRead {
                    salesGate.lock()
                    while !salesReadReleased {
                        salesGate.wait()
                    }
                    salesGate.unlock()
                }
                if reportReturnsLoggedOut { return html(FakePWRPages.loggedOut) }
                if loggedOutOnce && !loggedOutServed {
                    loggedOutServed = true
                    return html(FakePWRPages.loggedOut)
                }
            }
            return html(FakePWRPages.salesGrid)
        }
        if method == "GET", path.hasSuffix("/GetPwrSpaPopupSelectionDataJSON") {
            if storeListAlways403 || !xhrAllowed(headers) || target != "/PWR/MobileJS/MobileJSWebService.asmx/GetPwrSpaPopupSelectionDataJSON?scopeCode=%22sr_selectmany%22" {
                return text("forbidden", type: "text/plain", status: "403 Forbidden")
            }
            return text(storeListJSON, type: "application/json")
        }
        if method == "GET", path.hasSuffix("/GetReportJSON") {
            if !xhrAllowed(headers) {
                return text("forbidden", type: "text/plain", status: "403 Forbidden")
            }
            if keysReportJSONStatus500, target.contains("rptID=4") || target.contains("rptID=710") {
                return text("error", type: "text/plain", status: "500 Internal Server Error")
            }
            if target.contains("rptID=268") {
                if rackStatus500 {
                    return text("error", type: "text/plain", status: "500 Internal Server Error")
                }
                let name = rackMissingKey ? "current-orders-268-missing-rack.fixture.json" : "current-orders-active.fixture.json"
                let fixture = (try? String(contentsOf: FixtureSupport.fixtureURL(name), encoding: .utf8)) ?? ""
                return text(fixture, type: "application/json")
            }
            if reportDelay > 0 { Thread.sleep(forTimeInterval: reportDelay) }
            if reportReturnsLoggedOut { return html(FakePWRPages.loggedOut) }
            if conflictOnRead { return html(FakePWRPages.conflict) }
            if loggedOutOnce && !loggedOutServed {
                loggedOutServed = true
                return html(FakePWRPages.loggedOut)
            }
            return text(#"{"d":"{\"LogoutMinutes\":30}"}"#, type: "application/json")
        }
        if method == "POST", path == "/PWR/MobileJS/MobileKeys.aspx" {
            if !xhrAllowed(headers) {
                return text("forbidden", type: "text/plain", status: "403 Forbidden")
            }
            if conflictOnRead { return html(FakePWRPages.conflict) }
            if body.contains("122") {
                let fixture = (try? String(contentsOf: FixtureSupport.fixtureURL("ccc-case-list-detail-empty.fixture.txt"), encoding: .utf8)) ?? ""
                return text(fixture, type: "text/plain")
            }
            if body.contains("926") {
                let fixture = (try? String(contentsOf: FixtureSupport.fixtureURL("real-time-labor-926-callback.fixture.txt"), encoding: .utf8)) ?? ""
                return text(fixture, type: "text/plain")
            }
            if target.contains("RPT=4") || target.contains("RPT=710") {
                if keysGridStatus500 {
                    return text("error", type: "text/plain", status: "500 Internal Server Error")
                }
                if keysDelayMilliseconds > 0 {
                    Thread.sleep(forTimeInterval: Double(keysDelayMilliseconds) / 1000.0)
                }
                if target.contains("RPT=710") {
                    let html = loadAndGoHTML?(target + "\n" + body) ?? FakePWRPages.loadAndGo(store: keysStoreOnly ?? "2801")
                    return text(html, type: "text/plain")
                }
                var html = keysSummaryHTML?(target + "\n" + body) ?? FakePWRPages.keysSummary(store: keysStoreOnly ?? "2801")
                if !html.contains("report-date-range"), !html.contains("data-unverified-day"),
                   let range = KeysFixturePages.callbackRange(from: target + "\n" + body) {
                    html = "<div id=\"report-date-range\">\(range)</div>" + html
                }
                return text(html, type: "text/plain")
            }
            if keysGridStatus500 {
                return text("error", type: "text/plain", status: "500 Internal Server Error")
            }
            if let only = gridStoreOnly {
                return text(FakePWRPages.salesGrid(onlyStore: only), type: "text/plain")
            }
            return text(FakePWRPages.salesGrid, type: "text/plain")
        }
        if method == "POST", path.hasSuffix("/LogoutUser") {
            if !xhrAllowed(headers) {
                return text("forbidden", type: "text/plain", status: "403 Forbidden")
            }
            return text("{}", type: "application/json")
        }
        if method == "GET", path == "/PWR/Logout.aspx" {
            return html(FakePWRPages.loggedOut)
        }
        return text("missing", type: "text/plain", status: "404 Not Found")
    }

    private func html(_ body: String) -> Data {
        text(body, type: "text/html")
    }

    private func redirect(_ location: String) -> Data {
        let header = "HTTP/1.1 302 Found\r\nLocation: \(location)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        return Data(header.utf8)
    }

    private func text(_ body: String, type: String, status: String = "200 OK") -> Data {
        let payload = Data(body.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        var data = Data(header.utf8)
        data.append(payload)
        return data
    }

    private func xhrAllowed(_ headers: [String: String]) -> Bool {
        headers["accept"] == "application/json, text/javascript, */*; q=0.01"
            && headers["x-requested-with"] == "XMLHttpRequest"
            && headers["requestverificationtoken"] == "csrf-fixture-token"
            && (headers["content-type"]?.contains("application/json") == true
                || headers["content-type"]?.contains("application/x-www-form-urlencoded") == true)
    }

    private func headerMap(_ header: String) -> [String: String] {
        var map: [String: String] = [:]
        for line in header.split(separator: "\r\n").dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2 {
                map[parts[0].trimmingCharacters(in: .whitespaces).lowercased()] = parts[1].trimmingCharacters(in: .whitespaces)
            }
        }
        return map
    }

    private func contentLength(_ header: String) -> Int {
        for line in header.split(separator: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2, parts[0].lowercased() == "content-length" {
                return Int(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0
            }
        }
        return 0
    }
}

#if canImport(Glibc)
private let sockStreamType = Int32(SOCK_STREAM.rawValue)
#else
private let sockStreamType = SOCK_STREAM
#endif
