import Foundation

public struct EPOSParsedStatus: Equatable, Sendable {
    public var success: Bool?
    public var code: String
    public var statusValue: UInt32
    public var online: Bool
    public var coverOpen: Bool
    public var paperNearEnd: Bool
    public var paperEnd: Bool
    public var drawerHigh: Bool
    public var errors: [String]
    public var rawXML: String

    public init(
        success: Bool?,
        code: String,
        statusValue: UInt32,
        online: Bool,
        coverOpen: Bool,
        paperNearEnd: Bool,
        paperEnd: Bool,
        drawerHigh: Bool,
        errors: [String],
        rawXML: String
    ) {
        self.success = success
        self.code = code
        self.statusValue = statusValue
        self.online = online
        self.coverOpen = coverOpen
        self.paperNearEnd = paperNearEnd
        self.paperEnd = paperEnd
        self.drawerHigh = drawerHigh
        self.errors = errors
        self.rawXML = rawXML
    }

    public var plainLines: [String] {
        var lines = [
            "Online: \(online ? "yes" : "no")",
            "Cover: \(coverOpen ? "open" : "closed")",
            "Paper near-end: \(paperNearEnd ? "yes" : "no")",
            "Paper end: \(paperEnd ? "yes" : "no")",
            "Drawer pin high: \(drawerHigh ? "yes" : "no")",
        ]
        if let success {
            lines.insert("Success: \(success ? "yes" : "no")", at: 0)
        }
        if !code.isEmpty {
            lines.append("Code: \(code)")
        }
        if errors.isEmpty {
            lines.append("Errors: none")
        } else {
            lines.append("Errors: \(errors.joined(separator: ", "))")
        }
        return lines
    }
}

public enum EPOSStatus {
    /// Empty ePOS-Print body used as a status request.
    public static func statusRequestXML() -> Data {
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
        <s:Body>
        <epos-print xmlns="http://www.epson-pos.com/schemas/2011/03/epos-print">
        </epos-print>
        </s:Body>
        </s:Envelope>
        """
        return Data(xml.utf8)
    }

    public static func parse(_ data: Data) -> EPOSParsedStatus {
        parse(String(decoding: data, as: UTF8.self))
    }

    public static func parse(_ xml: String) -> EPOSParsedStatus {
        let success = boolAttribute(xml, "success")
        let code = stringAttribute(xml, "code") ?? ""
        let statusValue = uintAttribute(xml, "status") ?? 0
        let online = (statusValue & 0x0000_0008) == 0 && (statusValue & 0x0000_0001) == 0
        let coverOpen = (statusValue & 0x0000_0020) != 0
        let drawerHigh = (statusValue & 0x0000_0004) != 0
        let paperNearEnd = (statusValue & 0x0002_0000) != 0 || (statusValue & 0x0008_0000) != 0
        let paperEnd = (statusValue & 0x0008_0000) != 0 || (statusValue & 0x0000_8000) != 0
        var errors: [String] = []
        if (statusValue & 0x0000_0001) != 0 { errors.append("no response") }
        if (statusValue & 0x0000_0400) != 0 { errors.append("mechanical error") }
        if (statusValue & 0x0000_0800) != 0 { errors.append("auto-cutter error") }
        if (statusValue & 0x0000_2000) != 0 { errors.append("unrecoverable error") }
        if (statusValue & 0x0000_4000) != 0 { errors.append("auto-recoverable error") }
        if coverOpen { errors.append("cover open") }
        if paperEnd { errors.append("paper end") }
        if success == false, errors.isEmpty {
            errors.append(code.isEmpty ? "printer rejected the request" : code)
        }
        let lowered = xml.lowercased()
        if lowered.contains("eptr_cover_open") { errors.append("cover open") }
        if lowered.contains("eptr_rec_empty") { errors.append("paper end") }
        let uniqueErrors = Array(NSOrderedSet(array: errors)) as? [String] ?? errors
        return EPOSParsedStatus(
            success: success,
            code: code,
            statusValue: statusValue,
            online: online && !coverOpen && !paperEnd,
            coverOpen: coverOpen || lowered.contains("eptr_cover_open"),
            paperNearEnd: paperNearEnd,
            paperEnd: paperEnd || lowered.contains("eptr_rec_empty"),
            drawerHigh: drawerHigh,
            errors: uniqueErrors,
            rawXML: xml
        )
    }

    private static func boolAttribute(_ xml: String, _ name: String) -> Bool? {
        guard let value = stringAttribute(xml, name)?.lowercased() else { return nil }
        if value == "true" || value == "1" { return true }
        if value == "false" || value == "0" { return false }
        return nil
    }

    private static func uintAttribute(_ xml: String, _ name: String) -> UInt32? {
        guard let value = stringAttribute(xml, name) else { return nil }
        return UInt32(value)
    }

    private static func stringAttribute(_ xml: String, _ name: String) -> String? {
        let patterns = [
            "\(name)=\"([^\"]*)\"",
            "\(name)='([^']*)'",
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(xml.startIndex..<xml.endIndex, in: xml)
            if let match = regex.firstMatch(in: xml, options: [], range: range),
               match.numberOfRanges > 1,
               let inner = Range(match.range(at: 1), in: xml)
            {
                return String(xml[inner])
            }
        }
        return nil
    }
}
