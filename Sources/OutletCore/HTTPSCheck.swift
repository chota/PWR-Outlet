import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct HTTPSCheckResult: Equatable, Sendable {
    public var label: String
    public var reachable: Bool
    public var milliseconds: Int
    public var dnsMilliseconds: Int
    public var detail: String

    public init(label: String, reachable: Bool, milliseconds: Int, dnsMilliseconds: Int, detail: String) {
        self.label = label
        self.reachable = reachable
        self.milliseconds = milliseconds
        self.dnsMilliseconds = dnsMilliseconds
        self.detail = detail
    }

    public var line: String {
        if reachable {
            return "\(label): reachable in \(milliseconds) ms, DNS \(dnsMilliseconds) ms"
        }
        return "\(label): \(detail)"
    }
}

public enum HTTPSCheck {
    public static func tlsPlainWords(_ error: Error) -> String {
        let text = String(describing: error).lowercased()
        if text.contains("certificate") || text.contains("ssl") || text.contains("tls") {
            if text.contains("expired") { return "The secure connection failed because the certificate is expired." }
            if text.contains("hostname") || text.contains("name") { return "The secure connection failed because the host name did not match." }
            if text.contains("untrusted") || text.contains("unknown") { return "The secure connection failed because the certificate is not trusted." }
            return "The secure connection failed."
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut: return "The request timed out."
            case .notConnectedToInternet: return "The phone is not connected to the internet."
            case .cannotFindHost: return "The host name could not be found."
            case .cannotConnectToHost: return "The host refused the connection."
            case .secureConnectionFailed: return "The secure connection failed."
            case .serverCertificateUntrusted: return "The secure connection failed because the certificate is not trusted."
            case .serverCertificateHasBadDate: return "The secure connection failed because the certificate date is not valid."
            case .serverCertificateHasUnknownRoot: return "The secure connection failed because the certificate is not trusted."
            default: break
            }
        }
        return "The host could not be reached."
    }

    public static func dnsMilliseconds(host: String) -> Int {
        let started = Date()
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = sockStream()
        var result: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, nil, &hints, &result)
        if let result { freeaddrinfo(result) }
        _ = status
        return Int((Date().timeIntervalSince(started) * 1000).rounded())
    }

    public static func check(label: String, url: URL, timeout: TimeInterval = 8) async -> HTTPSCheckResult {
        let host = url.host ?? ""
        let dns = dnsMilliseconds(host: host)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        let started = Date()
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let ms = Int((Date().timeIntervalSince(started) * 1000).rounded())
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let ok = (200..<500).contains(code)
            return HTTPSCheckResult(
                label: label,
                reachable: ok,
                milliseconds: ms,
                dnsMilliseconds: dns,
                detail: ok ? "HTTP \(code)" : "HTTP \(code)"
            )
        } catch {
            let ms = Int((Date().timeIntervalSince(started) * 1000).rounded())
            return HTTPSCheckResult(
                label: label,
                reachable: false,
                milliseconds: ms,
                dnsMilliseconds: dns,
                detail: tlsPlainWords(error)
            )
        }
    }

    private static func sockStream() -> Int32 {
        #if canImport(Glibc)
        return Int32(SOCK_STREAM.rawValue)
        #else
        return SOCK_STREAM
        #endif
    }
}

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
