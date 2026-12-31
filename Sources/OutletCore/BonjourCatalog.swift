import Foundation

public enum BonjourCatalog {
    /// Declared in NSBonjourServices. Each type is a valid DNS-SD name.
    public static let declaredTypes = [
        "_pdl-datastream._tcp",
        "_printer._tcp",
        "_ipp._tcp",
        "_ipps._tcp",
        "_http._tcp",
        "_https._tcp",
        "_epson._tcp",
    ]

    public static func isValidType(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.hasPrefix("_"), trimmed.hasSuffix("._tcp") || trimmed.hasSuffix("._udp") else {
            return false
        }
        let name = String(trimmed.dropFirst().dropLast(5))
        guard (1...15).contains(name.count) else { return false }
        guard name.contains(where: { $0.isLetter }) else { return false }
        guard name.first != "-", name.last != "-" else { return false }
        guard !name.contains("--") else { return false }
        return name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
    }

    public static func browseType(fromTyped raw: String) -> String? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmed.hasPrefix("_") { trimmed = "_\(trimmed)" }
        if !trimmed.hasSuffix("._tcp") && !trimmed.hasSuffix("._udp") {
            trimmed += "._tcp"
        }
        guard isValidType(trimmed) else { return nil }
        guard declaredTypes.contains(trimmed) else { return nil }
        return trimmed
    }
}
