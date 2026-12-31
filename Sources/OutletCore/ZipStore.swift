import Foundation

public struct ZipEntry: Equatable, Sendable {
    public var path: String
    public var data: Data

    public init(path: String, data: Data) {
        self.path = path
        self.data = data
    }
}

/// Uncompressed ZIP writer and reader for local report bundles.
public enum ZipStore {
    public static func archive(_ entries: [ZipEntry]) -> Data {
        var local = Data()
        var central = Data()
        var offset: UInt32 = 0
        for entry in entries {
            let name = Data(entry.path.utf8)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)
            var header = Data()
            header.append(contentsOf: [0x50, 0x4B, 0x03, 0x04])
            header.append(u16(20))
            header.append(u16(0))
            header.append(u16(0))
            header.append(u16(0))
            header.append(u16(0))
            header.append(u32(crc))
            header.append(u32(size))
            header.append(u32(size))
            header.append(u16(UInt16(name.count)))
            header.append(u16(0))
            header.append(name)
            local.append(header)
            local.append(entry.data)

            var dir = Data()
            dir.append(contentsOf: [0x50, 0x4B, 0x01, 0x02])
            dir.append(u16(20))
            dir.append(u16(20))
            dir.append(u16(0))
            dir.append(u16(0))
            dir.append(u16(0))
            dir.append(u16(0))
            dir.append(u32(crc))
            dir.append(u32(size))
            dir.append(u32(size))
            dir.append(u16(UInt16(name.count)))
            dir.append(u16(0))
            dir.append(u16(0))
            dir.append(u16(0))
            dir.append(u16(0))
            dir.append(u32(0))
            dir.append(u32(offset))
            dir.append(name)
            central.append(dir)
            offset += UInt32(header.count + entry.data.count)
        }
        var end = Data()
        end.append(contentsOf: [0x50, 0x4B, 0x05, 0x06])
        end.append(u16(0))
        end.append(u16(0))
        end.append(u16(UInt16(entries.count)))
        end.append(u16(UInt16(entries.count)))
        end.append(u32(UInt32(central.count)))
        end.append(u32(UInt32(local.count)))
        end.append(u16(0))
        var out = Data()
        out.append(local)
        out.append(central)
        out.append(end)
        return out
    }

    public static func list(_ data: Data) -> [ZipEntry] {
        var entries: [ZipEntry] = []
        var index = 0
        let bytes = [UInt8](data)
        while index + 30 <= bytes.count {
            if bytes[index] == 0x50, bytes[index + 1] == 0x4B, bytes[index + 2] == 0x03, bytes[index + 3] == 0x04 {
                let nameLen = Int(u16(bytes, index + 26))
                let extraLen = Int(u16(bytes, index + 28))
                let size = Int(u32(bytes, index + 18))
                let nameStart = index + 30
                let dataStart = nameStart + nameLen + extraLen
                guard dataStart + size <= bytes.count, nameStart + nameLen <= bytes.count else { break }
                let name = String(decoding: bytes[nameStart..<(nameStart + nameLen)], as: UTF8.self)
                let payload = Data(bytes[dataStart..<(dataStart + size)])
                entries.append(ZipEntry(path: name, data: payload))
                index = dataStart + size
            } else {
                break
            }
        }
        return entries
    }

    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = (crc >> 8) ^ crcTable[idx]
        }
        return crc ^ 0xFFFF_FFFF
    }

    private static func u16(_ value: UInt16) -> Data {
        Data([UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)])
    }

    private static func u32(_ value: UInt32) -> Data {
        Data([
            UInt8(value & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 24) & 0xFF),
        ])
    }

    private static func u16(_ bytes: [UInt8], _ index: Int) -> UInt16 {
        UInt16(bytes[index]) | (UInt16(bytes[index + 1]) << 8)
    }

    private static func u32(_ bytes: [UInt8], _ index: Int) -> UInt32 {
        UInt32(bytes[index])
            | (UInt32(bytes[index + 1]) << 8)
            | (UInt32(bytes[index + 2]) << 16)
            | (UInt32(bytes[index + 3]) << 24)
    }

    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB8_8320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()
}
