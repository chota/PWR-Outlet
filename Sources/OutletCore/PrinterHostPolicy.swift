import Foundation

public enum PrinterHostPolicy {
    public static func isAllowed(_ host: String, allowLoopback: Bool) -> Bool {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed.lowercased().hasSuffix(".local") { return true }
        if let ipv4 = parseIPv4(trimmed) {
            return isPrivateIPv4(ipv4, allowLoopback: allowLoopback)
        }
        if trimmed.contains(":") {
            return isPrivateIPv6(trimmed, allowLoopback: allowLoopback)
        }
        // Local hostnames without a public DNS suffix.
        if !trimmed.contains(".") { return true }
        return false
    }

    public static func redirectAllowed(from: URL, to: URL, allowLoopback: Bool) -> Bool {
        guard let host = to.host else { return false }
        if let fromHost = from.host, fromHost.caseInsensitiveCompare(host) == .orderedSame {
            return isAllowed(host, allowLoopback: allowLoopback)
        }
        return isAllowed(host, allowLoopback: allowLoopback)
    }

    private static func parseIPv4(_ host: String) -> [UInt8]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard let value = UInt8(part) else { return nil }
            bytes.append(value)
        }
        return bytes
    }

    private static func isPrivateIPv4(_ bytes: [UInt8], allowLoopback: Bool) -> Bool {
        if bytes[0] == 10 { return true }
        if bytes[0] == 192 && bytes[1] == 168 { return true }
        if bytes[0] == 172 && (16...31).contains(bytes[1]) { return true }
        if bytes[0] == 169 && bytes[1] == 254 { return true }
        if bytes[0] == 127 { return allowLoopback }
        return false
    }

    private static func isPrivateIPv6(_ host: String, allowLoopback: Bool) -> Bool {
        let lowered = host.lowercased()
        if lowered == "::1" { return allowLoopback }
        if lowered.hasPrefix("fe80:") { return true }
        if lowered.hasPrefix("fc") || lowered.hasPrefix("fd") { return true }
        return false
    }
}
