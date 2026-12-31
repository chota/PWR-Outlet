import Foundation

public struct ESCPOSBitFlag: Equatable, Sendable {
    public var name: String
    public var on: Bool

    public init(name: String, on: Bool) {
        self.name = name
        self.on = on
    }
}

public struct ESCPOSDecodedStatus: Equatable, Sendable {
    public var kind: String
    public var rawHex: String
    public var flags: [ESCPOSBitFlag]
    public var summary: String

    public init(kind: String, rawHex: String, flags: [ESCPOSBitFlag], summary: String) {
        self.kind = kind
        self.rawHex = rawHex
        self.flags = flags
        self.summary = summary
    }

    public var plainLines: [String] {
        var lines = ["\(kind): \(summary)", "Raw \(rawHex)"]
        for flag in flags {
            lines.append("\(flag.name): \(flag.on ? "yes" : "no")")
        }
        return lines
    }
}

public struct GSIParsed: Equatable, Sendable {
    public var n: Int
    public var rawHex: String
    public var text: String

    public init(n: Int, rawHex: String, text: String) {
        self.n = n
        self.rawHex = rawHex
        self.text = text
    }
}

public enum ESCPOSStatus {
    public static let dle: UInt8 = 0x10
    public static let eot: UInt8 = 0x04
    public static let gs: UInt8 = 0x1D
    public static let iCommand: UInt8 = 0x49

    public static func dleEOTQuery(_ n: UInt8) -> Data {
        Data([dle, eot, n])
    }

    public static func gsIQuery(_ n: UInt8) -> Data {
        Data([gs, iCommand, n])
    }

    public static func hex(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    public static func decodeDLEEOT(n: Int, bytes: Data) -> ESCPOSDecodedStatus {
        let byte = bytes.first ?? 0
        let raw = hex(Data([byte]))
        switch n {
        case 1:
            return decodePrinter(byte: byte, raw: raw)
        case 2:
            return decodeOffline(byte: byte, raw: raw)
        case 3:
            return decodeError(byte: byte, raw: raw)
        case 4:
            return decodePaper(byte: byte, raw: raw)
        default:
            return ESCPOSDecodedStatus(
                kind: "DLE EOT \(n)",
                rawHex: hex(bytes),
                flags: [],
                summary: "Unknown status request"
            )
        }
    }

    public static func parseGSI(n: Int, bytes: Data) -> GSIParsed {
        let raw = hex(bytes)
        if n >= 65 {
            let text = stringPayload(bytes)
            let label: String
            switch n {
            case 65: label = "Firmware"
            case 66: label = "Maker"
            case 67: label = "Model name"
            case 68: label = "Serial"
            case 69: label = "Font"
            default: label = "GS I \(n)"
            }
            return GSIParsed(n: n, rawHex: raw, text: text.isEmpty ? "\(label): not reported" : "\(label): \(text)")
        }
        let value = bytes.first ?? 0
        switch n {
        case 1:
            return GSIParsed(n: n, rawHex: raw, text: "Model ID \(value)")
        case 2:
            return GSIParsed(n: n, rawHex: raw, text: typeText(value))
        case 3:
            return GSIParsed(n: n, rawHex: raw, text: "Firmware ID \(value)")
        default:
            return GSIParsed(n: n, rawHex: raw, text: "GS I \(n): \(raw)")
        }
    }

    private static func decodePrinter(byte: UInt8, raw: String) -> ESCPOSDecodedStatus {
        let drawerHigh = bit(byte, 2)
        let offline = bit(byte, 3)
        let waiting = bit(byte, 5)
        let flags = [
            ESCPOSBitFlag(name: "Drawer pin high", on: drawerHigh),
            ESCPOSBitFlag(name: "Offline", on: offline),
            ESCPOSBitFlag(name: "Waiting for online recovery", on: waiting),
        ]
        let summary = offline ? "Printer is offline" : "Printer is online"
        return ESCPOSDecodedStatus(kind: "Printer status", rawHex: raw, flags: flags, summary: summary)
    }

    private static func decodeOffline(byte: UInt8, raw: String) -> ESCPOSDecodedStatus {
        let cover = bit(byte, 2)
        let feed = bit(byte, 3)
        let paperEndStop = bit(byte, 5)
        let error = bit(byte, 6)
        let flags = [
            ESCPOSBitFlag(name: "Cover open", on: cover),
            ESCPOSBitFlag(name: "Paper feed button pressed", on: feed),
            ESCPOSBitFlag(name: "Stopped for paper end", on: paperEndStop),
            ESCPOSBitFlag(name: "Error", on: error),
        ]
        var parts: [String] = []
        if cover { parts.append("cover open") }
        if feed { parts.append("feed button pressed") }
        if paperEndStop { parts.append("stopped, paper end") }
        if error { parts.append("error") }
        let summary = parts.isEmpty ? "No offline cause" : parts.joined(separator: ", ")
        return ESCPOSDecodedStatus(kind: "Offline cause", rawHex: raw, flags: flags, summary: summary)
    }

    private static func decodeError(byte: UInt8, raw: String) -> ESCPOSDecodedStatus {
        let mechanical = bit(byte, 2)
        let cutter = bit(byte, 3)
        let unrecoverable = bit(byte, 5)
        let recoverable = bit(byte, 6)
        let flags = [
            ESCPOSBitFlag(name: "Mechanical error", on: mechanical),
            ESCPOSBitFlag(name: "Auto-cutter error", on: cutter),
            ESCPOSBitFlag(name: "Unrecoverable error", on: unrecoverable),
            ESCPOSBitFlag(name: "Auto-recoverable error", on: recoverable),
        ]
        var parts: [String] = []
        if mechanical { parts.append("mechanical error") }
        if cutter { parts.append("auto-cutter error") }
        if unrecoverable { parts.append("unrecoverable error") }
        if recoverable { parts.append("auto-recoverable error") }
        let summary = parts.isEmpty ? "No error cause" : parts.joined(separator: ", ")
        return ESCPOSDecodedStatus(kind: "Error cause", rawHex: raw, flags: flags, summary: summary)
    }

    private static func decodePaper(byte: UInt8, raw: String) -> ESCPOSDecodedStatus {
        let nearEnd = bit(byte, 2) && bit(byte, 3)
        let paperEnd = bit(byte, 5) && bit(byte, 6)
        let flags = [
            ESCPOSBitFlag(name: "Paper near-end", on: nearEnd),
            ESCPOSBitFlag(name: "Paper end", on: paperEnd),
        ]
        let summary: String
        if paperEnd {
            summary = "Paper end"
        } else if nearEnd {
            summary = "Paper near-end"
        } else {
            summary = "Paper present"
        }
        return ESCPOSDecodedStatus(kind: "Paper sensor", rawHex: raw, flags: flags, summary: summary)
    }

    private static func bit(_ byte: UInt8, _ index: Int) -> Bool {
        (byte & (1 << index)) != 0
    }

    private static func typeText(_ value: UInt8) -> String {
        var parts: [String] = ["Type ID \(value)"]
        if value & 0x01 != 0 { parts.append("multi-byte characters") }
        if value & 0x02 != 0 { parts.append("auto-cutter") }
        if value & 0x04 != 0 { parts.append("DIP switch") }
        return parts.joined(separator: ", ")
    }

    private static func stringPayload(_ bytes: Data) -> String {
        var slice = bytes
        if slice.first == 0x5F || slice.first == 0x3B {
            slice = slice.dropFirst()
        }
        if let nul = slice.firstIndex(of: 0) {
            slice = slice[..<nul]
        }
        return String(decoding: slice, as: UTF8.self)
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
    }
}
