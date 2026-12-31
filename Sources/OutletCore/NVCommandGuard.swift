import Foundation

public struct NVGuardResult: Equatable, Sendable {
    public var allowed: Bool
    public var reason: String

    public init(allowed: Bool, reason: String) {
        self.allowed = allowed
        self.reason = reason
    }
}

/// Refuses raw bytes that would write printer memory or NV settings.
public enum NVCommandGuard {
    public static func inspect(_ data: Data) -> NVGuardResult {
        inspect([UInt8](data))
    }

    public static func inspect(_ bytes: [UInt8]) -> NVGuardResult {
        var i = 0
        while i < bytes.count {
            if let hit = match(bytes, at: i) {
                return NVGuardResult(allowed: false, reason: hit)
            }
            i += 1
        }
        return NVGuardResult(allowed: true, reason: "")
    }

    public static func parseHex(_ text: String) -> Data? {
        let cleaned = text
            .replacingOccurrences(of: "0x", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ",", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let parts = cleaned.split(whereSeparator: { $0.isWhitespace })
        if parts.count == 1, parts[0].count % 2 == 0, parts[0].allSatisfy(\.isHexDigit) {
            return dataFromHexPairs(String(parts[0]))
        }
        var bytes: [UInt8] = []
        for part in parts {
            guard let value = UInt8(part, radix: 16) else { return nil }
            bytes.append(value)
        }
        return Data(bytes)
    }

    private static func dataFromHexPairs(_ text: String) -> Data? {
        var bytes: [UInt8] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            guard let value = UInt8(text[index..<next], radix: 16) else { return nil }
            bytes.append(value)
            index = next
        }
        return Data(bytes)
    }

    private static func match(_ bytes: [UInt8], at i: Int) -> String? {
        // GS ( E user setting mode: 1D 28 45
        if has(bytes, at: i, [0x1D, 0x28, 0x45]) {
            return "Refused GS ( E: that writes printer user settings."
        }
        // FS g 1 write NV graphics / NV user data: 1C 67 31
        if has(bytes, at: i, [0x1C, 0x67, 0x31]) {
            return "Refused FS g1: that writes NV memory."
        }
        // GS ( C NV user memory. Write/delete functions only.
        if has(bytes, at: i, [0x1D, 0x28, 0x43]), i + 5 < bytes.count {
            let fn = bytes[i + 5]
            if fn == 0 || fn == 1 {
                return "Refused GS ( C write: that changes NV user memory."
            }
        } else if has(bytes, at: i, [0x1D, 0x28, 0x43]) {
            return "Refused GS ( C: that command edits NV user memory."
        }
        // ESC = n peripheral / NV select: 1B 3D
        if has(bytes, at: i, [0x1B, 0x3D]) {
            return "Refused ESC =: that changes printer memory selection."
        }
        // FS q define NV bit image
        if has(bytes, at: i, [0x1C, 0x71]) {
            return "Refused FS q: that writes NV bit images."
        }
        // GS ( M customize
        if has(bytes, at: i, [0x1D, 0x28, 0x4D]) {
            return "Refused GS ( M: that writes customized printer values."
        }
        // GS ( K print density / customize
        if has(bytes, at: i, [0x1D, 0x28, 0x4B]) {
            return "Refused GS ( K: that writes printer settings."
        }
        // ESC @ initialize (clears memory state)
        if has(bytes, at: i, [0x1B, 0x40]) {
            return "Refused ESC @: that resets the printer."
        }
        // FS ( C / FS ( E style NV
        if has(bytes, at: i, [0x1C, 0x28, 0x43]) || has(bytes, at: i, [0x1C, 0x28, 0x45]) {
            return "Refused FS ( command: that writes NV settings."
        }
        return nil
    }

    private static func has(_ bytes: [UInt8], at i: Int, _ needle: [UInt8]) -> Bool {
        guard i + needle.count <= bytes.count else { return false }
        for (offset, value) in needle.enumerated() where bytes[i + offset] != value {
            return false
        }
        return true
    }
}
