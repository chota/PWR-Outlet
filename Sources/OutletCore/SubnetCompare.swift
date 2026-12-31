import Foundation

public enum SubnetCompare {
    public static func sameNetwork(phoneIP: String, mask: String, printerIP: String) -> Bool? {
        guard let phone = ipv4(phoneIP), let subnet = ipv4(mask), let printer = ipv4(printerIP) else {
            return nil
        }
        for i in 0..<4 where (phone[i] & subnet[i]) != (printer[i] & subnet[i]) {
            return false
        }
        return true
    }

    public static func hint(phoneIP: String, mask: String, printerIP: String) -> String {
        if let same = sameNetwork(phoneIP: phoneIP, mask: mask, printerIP: printerIP) {
            if same {
                return "The phone and the printer look like they are on the same network."
            }
            return "The phone and the printer look like they are on different networks."
        }
        return "The phone subnet and the printer address could not be compared."
    }

    public static func ipv4(_ text: String) -> [UInt8]? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard let value = UInt8(part) else { return nil }
            bytes.append(value)
        }
        return bytes
    }
}
