import Foundation

public enum PrinterLabPattern: String, CaseIterable, Sendable {
    case widthRuler
    case ditherSwatch
    case textSizes
    case fontAB
    case codePage
    case barcode
    case qr
    case cutFull
    case cutPartial
    case feed
    case darkness

    public var title: String {
        switch self {
        case .widthRuler: return "Width ruler"
        case .ditherSwatch: return "1-bit dither swatch"
        case .textSizes: return "Text sizes and bold"
        case .fontAB: return "Font A/B sample"
        case .codePage: return "Code page sample"
        case .barcode: return "Barcode CODE128"
        case .qr: return "QR"
        case .cutFull: return "Cut full"
        case .cutPartial: return "Cut partial"
        case .feed: return "Feed lines"
        case .darkness: return "Darkness set"
        }
    }
}

public enum PrinterLabPatterns {
    public static func ruler(widthDots: Int) throws -> RenderedReceipt {
        let width = try ReceiptWidth.validate(widthDots)
        let height = 48
        var pixels = [UInt8](repeating: 0, count: width * height)
        for x in 0..<width {
            let tall = x % 8 == 0
            let markHeight = tall ? 28 : 12
            for y in 0..<markHeight {
                pixels[y * width + x] = 1
            }
        }
        // Label every 8-dot mark with the dot index, drawn as a 3x5 digit block.
        var x = 0
        while x < width {
            drawNumber(x, atX: min(x, max(0, width - 12)), atY: 32, pixels: &pixels, width: width, height: height)
            x += 8
        }
        return pack(width: width, height: height, pixels: pixels, text: "Width ruler \(width) dots")
    }

    public static func ditherSwatch(widthDots: Int) throws -> RenderedReceipt {
        let width = try ReceiptWidth.validate(widthDots)
        let height = 64
        var pixels = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let level = Double(x) / Double(max(1, width - 1))
                let threshold = bayer(x: x, y: y)
                pixels[y * width + x] = level > threshold ? 1 : 0
            }
        }
        return pack(width: width, height: height, pixels: pixels, text: "1-bit dither swatch")
    }

    public static func darkness(widthDots: Int) throws -> RenderedReceipt {
        let width = try ReceiptWidth.validate(widthDots)
        let bands = 8
        let bandHeight = 12
        let height = bands * bandHeight
        var pixels = [UInt8](repeating: 0, count: width * height)
        for band in 0..<bands {
            let density = Double(band + 1) / Double(bands)
            for y in 0..<bandHeight {
                for x in 0..<width {
                    let on = Double((x + y + band) % 8) / 8.0 < density
                    pixels[(band * bandHeight + y) * width + x] = on ? 1 : 0
                }
            }
        }
        return pack(width: width, height: height, pixels: pixels, text: "Darkness set")
    }

    /// Bitmap shown on the Tape for a pattern. Raster patterns use the same
    /// packed rows the driver would send.
    public static func tapeReceipt(
        pattern: PrinterLabPattern,
        printer: SavedPrinter,
        feedLines: Int
    ) throws -> RenderedReceipt {
        switch pattern {
        case .widthRuler:
            return try ruler(widthDots: printer.widthDots)
        case .ditherSwatch:
            return try ditherSwatch(widthDots: printer.widthDots)
        case .darkness:
            return try darkness(widthDots: printer.widthDots)
        case .textSizes, .fontAB, .codePage:
            return try ReceiptRenderer.render(
                lines: textLines(kind: pattern, charsPerLine: printer.charsPerLine),
                widthDots: printer.widthDots
            )
        case .barcode:
            return try ReceiptRenderer.render(lines: ["Barcode CODE128", "ABC123"], widthDots: printer.widthDots)
        case .qr:
            return try ReceiptRenderer.render(lines: ["QR", "PWR Outlet"], widthDots: printer.widthDots)
        case .cutFull:
            return try ReceiptRenderer.render(lines: ["Full cut"], widthDots: printer.widthDots)
        case .cutPartial:
            return try ReceiptRenderer.render(lines: ["Partial cut"], widthDots: printer.widthDots)
        case .feed:
            let n = max(1, min(20, feedLines))
            return try ReceiptRenderer.render(lines: ["Feed \(n) lines"], widthDots: printer.widthDots)
        }
    }

    public static func textLines(kind: PrinterLabPattern, charsPerLine: Int) -> [String] {
        let width = max(8, charsPerLine)
        switch kind {
        case .textSizes:
            return [
                "Text sizes and bold",
                String(repeating: "A", count: min(width, 16)),
                "Bold sample line",
                "Normal sample line",
            ]
        case .fontAB:
            return [
                "Font A sample ABCDEFG 012345",
                "Font B sample ABCDEFG 012345",
            ]
        case .codePage:
            return [
                "ASCII  !\"#$%&'()*+,-./0123456789",
                "ASCII  ABCDEFGHIJKLMNOPQRSTUVWXYZ",
                "Bitmap emoji line",
            ]
        default:
            return [kind.title]
        }
    }

    public static func escposJob(
        pattern: PrinterLabPattern,
        printer: SavedPrinter,
        feedLines: Int
    ) throws -> Data {
        var data = Data()
        switch pattern {
        case .widthRuler:
            data.append(try raster(try ruler(widthDots: printer.widthDots), printer: printer))
        case .ditherSwatch:
            data.append(try raster(try ditherSwatch(widthDots: printer.widthDots), printer: printer))
        case .darkness:
            data.append(try raster(try darkness(widthDots: printer.widthDots), printer: printer))
        case .textSizes:
            data.append(contentsOf: [0x1B, 0x21, 0x00])
            data.append(contentsOf: Array("Text sizes\n".utf8))
            data.append(contentsOf: [0x1B, 0x21, 0x10])
            data.append(contentsOf: Array("Double height\n".utf8))
            data.append(contentsOf: [0x1B, 0x21, 0x20])
            data.append(contentsOf: Array("Double width\n".utf8))
            data.append(contentsOf: [0x1B, 0x21, 0x30])
            data.append(contentsOf: Array("Double both\n".utf8))
            data.append(contentsOf: [0x1B, 0x21, 0x00, 0x1B, 0x45, 0x01])
            data.append(contentsOf: Array("Bold sample\n".utf8))
            data.append(contentsOf: [0x1B, 0x45, 0x00])
        case .fontAB:
            data.append(contentsOf: [0x1B, 0x4D, 0x00])
            data.append(contentsOf: Array("Font A ABCDEFG 012345\n".utf8))
            data.append(contentsOf: [0x1B, 0x4D, 0x01])
            data.append(contentsOf: Array("Font B ABCDEFG 012345\n".utf8))
            data.append(contentsOf: [0x1B, 0x4D, 0x00])
        case .codePage:
            data.append(contentsOf: [0x1B, 0x74, 0x00])
            data.append(contentsOf: Array("ASCII !\"#$%&'()*+,-./0-9\n".utf8))
            data.append(contentsOf: Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ\n".utf8))
            let emoji = try ReceiptRenderer.render(lines: ["🧾 Bitmap emoji line"], widthDots: printer.widthDots)
            data.append(try raster(emoji, printer: printer))
        case .barcode:
            data.append(contentsOf: [0x1D, 0x68, 0x50, 0x1D, 0x77, 0x02, 0x1D, 0x48, 0x02])
            let payload = Array("{BABC123".utf8)
            data.append(contentsOf: [0x1D, 0x6B, 0x49, UInt8(payload.count)])
            data.append(contentsOf: payload)
            data.append(0x0A)
        case .qr:
            data.append(qrBytes("PWR Outlet"))
        case .cutFull:
            data.append(contentsOf: Array("Full cut\n".utf8))
            data.append(contentsOf: [0x1D, 0x56, 0x00])
        case .cutPartial:
            data.append(contentsOf: Array("Partial cut\n".utf8))
            data.append(contentsOf: [0x1D, 0x56, 0x01])
        case .feed:
            let n = UInt8(max(1, min(20, feedLines)))
            data.append(contentsOf: Array("Feed \(n) lines\n".utf8))
            data.append(contentsOf: [0x1B, 0x64, n])
        }
        if pattern != .cutFull && pattern != .cutPartial && printer.cut {
            data.append(contentsOf: [0x1D, 0x56, 0x41, 0x03])
        }
        return data
    }

    public static func eposJob(
        pattern: PrinterLabPattern,
        printer: SavedPrinter,
        feedLines: Int
    ) throws -> Data {
        var inner = ""
        switch pattern {
        case .widthRuler:
            inner += imageXML(try ruler(widthDots: printer.widthDots))
        case .ditherSwatch:
            inner += imageXML(try ditherSwatch(widthDots: printer.widthDots))
        case .darkness:
            inner += imageXML(try darkness(widthDots: printer.widthDots))
        case .textSizes, .fontAB, .codePage:
            let receipt = try ReceiptRenderer.render(
                lines: textLines(kind: pattern, charsPerLine: printer.charsPerLine),
                widthDots: printer.widthDots
            )
            inner += imageXML(receipt)
        case .barcode:
            inner += "<barcode type=\"code128\" hri=\"below\">ABC123</barcode>"
        case .qr:
            inner += "<symbol type=\"qrcode_model_2\" level=\"level_m\">PWR Outlet</symbol>"
        case .cutFull:
            inner += "<text>Full cut&#10;</text><cut type=\"feed\"/>"
        case .cutPartial:
            inner += "<text>Partial cut&#10;</text><cut type=\"no_feed\"/>"
        case .feed:
            inner += "<feed line=\"\(max(1, min(20, feedLines)))\"/>"
        }
        if pattern != .cutFull && pattern != .cutPartial && printer.cut {
            inner += "<cut type=\"feed\"/>"
        }
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
        <s:Body>
        <epos-print xmlns="http://www.epson-pos.com/schemas/2011/03/epos-print">
        \(inner)
        </epos-print>
        </s:Body>
        </s:Envelope>
        """
        return Data(xml.utf8)
    }

    private static func raster(_ receipt: RenderedReceipt, printer: SavedPrinter) throws -> Data {
        var data = Data()
        var row = 0
        let band = max(8, printer.bandHeight)
        while row < receipt.height {
            let rows = min(band, receipt.height - row)
            data.append(contentsOf: ESCPOSEncoder.rasterBand(receipt: receipt, startRow: row, rowCount: rows))
            row += rows
        }
        return data
    }

    private static func imageXML(_ receipt: RenderedReceipt) -> String {
        let payload = receipt.packedRows.base64EncodedString()
        return "<image width=\"\(receipt.width)\" height=\"\(receipt.height)\" color=\"color_1\" mode=\"mono\">\(payload)</image>"
    }

    private static func qrBytes(_ text: String) -> Data {
        let payload = Array(text.utf8)
        var data = Data()
        // Model 2
        data.append(contentsOf: [0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00])
        // Size 4
        data.append(contentsOf: [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, 0x04])
        // Error correction M
        data.append(contentsOf: [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31])
        let storeLen = payload.count + 3
        data.append(contentsOf: [0x1D, 0x28, 0x6B, UInt8(storeLen & 0xFF), UInt8((storeLen >> 8) & 0xFF), 0x31, 0x50, 0x30])
        data.append(contentsOf: payload)
        data.append(contentsOf: [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30])
        data.append(0x0A)
        return data
    }

    private static func pack(width: Int, height: Int, pixels: [UInt8], text: String) -> RenderedReceipt {
        let bytesPerRow = (width + 7) / 8
        var packed = Data(count: bytesPerRow * height)
        packed.withUnsafeMutableBytes { raw in
            let out = raw.bindMemory(to: UInt8.self)
            for y in 0..<height {
                for x in 0..<width where pixels[y * width + x] != 0 {
                    let byteIndex = y * bytesPerRow + (x / 8)
                    let bit = 7 - (x % 8)
                    out[byteIndex] |= UInt8(1 << bit)
                }
            }
        }
        return RenderedReceipt(
            width: width,
            height: height,
            pixels: pixels,
            packedRows: packed,
            bytesPerRow: bytesPerRow,
            layout: [LaidOutLine(source: text, wrapped: [text], inkMinX: 0, inkMaxX: width - 1, inkMinY: 0, inkMaxY: height - 1)]
        )
    }

    private static func bayer(x: Int, y: Int) -> Double {
        let matrix = [
            [0, 8, 2, 10],
            [12, 4, 14, 6],
            [3, 11, 1, 9],
            [15, 7, 13, 5],
        ]
        return Double(matrix[y % 4][x % 4]) / 16.0
    }

    private static func drawNumber(_ value: Int, atX: Int, atY: Int, pixels: inout [UInt8], width: Int, height: Int) {
        let text = String(value)
        var x = atX
        for char in text {
            drawDigit(char, atX: x, atY: atY, pixels: &pixels, width: width, height: height)
            x += 4
        }
    }

    private static func drawDigit(_ char: Character, atX: Int, atY: Int, pixels: inout [UInt8], width: Int, height: Int) {
        let glyphs: [Character: [UInt8]] = [
            "0": [0b111, 0b101, 0b101, 0b101, 0b111],
            "1": [0b010, 0b110, 0b010, 0b010, 0b111],
            "2": [0b111, 0b001, 0b111, 0b100, 0b111],
            "3": [0b111, 0b001, 0b111, 0b001, 0b111],
            "4": [0b101, 0b101, 0b111, 0b001, 0b001],
            "5": [0b111, 0b100, 0b111, 0b001, 0b111],
            "6": [0b111, 0b100, 0b111, 0b101, 0b111],
            "7": [0b111, 0b001, 0b001, 0b001, 0b001],
            "8": [0b111, 0b101, 0b111, 0b101, 0b111],
            "9": [0b111, 0b101, 0b111, 0b001, 0b111],
        ]
        guard let rows = glyphs[char] else { return }
        for (dy, row) in rows.enumerated() {
            for dx in 0..<3 {
                if row & (1 << (2 - dx)) != 0 {
                    let x = atX + dx
                    let y = atY + dy
                    if x >= 0, y >= 0, x < width, y < height {
                        pixels[y * width + x] = 1
                    }
                }
            }
        }
    }
}
