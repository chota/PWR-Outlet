import Foundation

public struct LaidOutLine: Equatable, Sendable {
    public var source: String
    public var wrapped: [String]
    public var inkMinX: Int
    public var inkMaxX: Int
    public var inkMinY: Int
    public var inkMaxY: Int
}

public struct RenderedReceipt: Equatable, Sendable {
    public var width: Int
    public var height: Int
    /// Row-major pixels: 0 = white, 1 = black. Count is width * height.
    public var pixels: [UInt8]
    /// Packed 1-bit rows, MSB first, black = 1, white pad bits.
    public var packedRows: Data
    public var bytesPerRow: Int
    public var layout: [LaidOutLine]

    public var text: String {
        layout.map(\.source).joined(separator: "\n")
    }
}

public enum ReceiptRenderer {
    public static let p1Emoji: [String] = [
        "🌶️", "⏱️", "💵", "🧾", "📅", "👥", "🚨", "📦", "📊", "🧮", "⚖️", "🕒", "🧽", "🏅", "🚗", "🛎️",
    ]

    public static func render(lines: [String], widthDots: Int) throws -> RenderedReceipt {
        let width = try ReceiptWidth.validate(widthDots)
        let scale = Double(width) / 512.0
        let margin = max(4, Int((16.0 * scale).rounded()))
        let bodyPx = Float(max(11.0, (22.0 * scale).rounded()))
        let iconPx = Float(max(20.0, (32.0 * scale).rounded()))
        let gap = max(2, Int((6.0 * scale).rounded()))
        let contentWidth = width - margin * 2

        let textData = try FontResources.data(named: "DejaVuSans-Bold.ttf")
        let emojiData = try FontResources.data(named: "NotoEmoji-Regular.ttf")
        guard let textFont = FontFace(data: textData, pixelHeight: bodyPx) else {
            throw RenderError.fontFailed("DejaVuSans-Bold.ttf")
        }
        guard let emojiFont = FontFace(data: emojiData, pixelHeight: iconPx) else {
            throw RenderError.fontFailed("NotoEmoji-Regular.ttf")
        }

        let lineHeight = Int(ceil(Double(textFont.ascent - textFont.descent))) + gap
        let iconAdvance = Int(iconPx.rounded()) + max(2, Int((6.0 * scale).rounded()))

        struct Prepared {
            var source: String
            var emoji: String?
            var wrapped: [String]
        }

        var prepared: [Prepared] = []
        for line in lines {
            let split = splitEmoji(line)
            let textWidth = contentWidth - (split.emoji == nil ? 0 : iconAdvance)
            let wrapped = wrap(split.rest, font: textFont, maxWidth: Float(max(8, textWidth)))
            prepared.append(Prepared(source: line, emoji: split.emoji, wrapped: wrapped.isEmpty ? [""] : wrapped))
        }

        let top = margin
        var height = top + margin
        for item in prepared {
            height += max(lineHeight, Int(iconPx.rounded()) + gap) * item.wrapped.count
        }
        height = max(height, top + margin + lineHeight)

        var gray = [UInt8](repeating: 0, count: width * height)
        var layout: [LaidOutLine] = []
        var y = top

        for item in prepared {
            let blockHeight = max(lineHeight, Int(iconPx.rounded()) + gap)
            var inkMinX = width
            var inkMaxX = -1
            var inkMinY = height
            var inkMaxY = -1

            if let emoji = item.emoji, let scalar = emojiCodepoint(emoji) {
                let drawn = drawGlyph(
                    font: emojiFont,
                    codepoint: scalar,
                    originX: margin,
                    baseline: y + Int(emojiFont.ascent.rounded()),
                    canvas: &gray,
                    width: width,
                    height: height
                )
                inkMinX = min(inkMinX, drawn.minX)
                inkMaxX = max(inkMaxX, drawn.maxX)
                inkMinY = min(inkMinY, drawn.minY)
                inkMaxY = max(inkMaxY, drawn.maxY)
            }

            let textX = margin + (item.emoji == nil ? 0 : iconAdvance)
            for (index, piece) in item.wrapped.enumerated() {
                let baseline = y + index * blockHeight + Int(textFont.ascent.rounded())
                let drawn = drawText(
                    piece,
                    font: textFont,
                    originX: textX,
                    baseline: baseline,
                    canvas: &gray,
                    width: width,
                    height: height
                )
                inkMinX = min(inkMinX, drawn.minX)
                inkMaxX = max(inkMaxX, drawn.maxX)
                inkMinY = min(inkMinY, drawn.minY)
                inkMaxY = max(inkMaxY, drawn.maxY)
            }

            layout.append(
                LaidOutLine(
                    source: item.source,
                    wrapped: item.wrapped,
                    inkMinX: inkMaxX >= 0 ? inkMinX : 0,
                    inkMaxX: inkMaxX,
                    inkMinY: inkMaxY >= 0 ? inkMinY : 0,
                    inkMaxY: inkMaxY
                )
            )
            y += blockHeight * item.wrapped.count
        }

        // Threshold at 50% as the last step. Coverage >= 128 becomes black.
        var pixels = [UInt8](repeating: 0, count: width * height)
        for i in 0..<gray.count {
            pixels[i] = gray[i] >= 128 ? 1 : 0
        }

        let packed = pack(pixels: pixels, width: width, height: height)
        return RenderedReceipt(
            width: width,
            height: height,
            pixels: pixels,
            packedRows: packed.data,
            bytesPerRow: packed.bytesPerRow,
            layout: layout
        )
    }

    public static func renderEmoji(_ emoji: String, widthDots: Int = 256) throws -> RenderedReceipt {
        try render(lines: [emoji], widthDots: widthDots)
    }

    public static func pack(pixels: [UInt8], width: Int, height: Int) -> (data: Data, bytesPerRow: Int) {
        let bytesPerRow = (width + 7) / 8
        var data = Data(count: bytesPerRow * height)
        data.withUnsafeMutableBytes { raw in
            guard let out = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            for y in 0..<height {
                for x in 0..<width {
                    if pixels[y * width + x] != 0 {
                        let byteIndex = y * bytesPerRow + (x / 8)
                        let bit = 7 - (x % 8)
                        out[byteIndex] |= UInt8(1 << bit)
                    }
                }
            }
        }
        return (data, bytesPerRow)
    }
}

private extension ReceiptRenderer {
    struct InkBox {
        var minX: Int
        var maxX: Int
        var minY: Int
        var maxY: Int
    }

    static func splitEmoji(_ line: String) -> (emoji: String?, rest: String) {
        for emoji in p1Emoji.sorted(by: { $0.count > $1.count }) {
            if line.hasPrefix(emoji) {
                let rest = String(line.dropFirst(emoji.count)).trimmingCharacters(in: .whitespaces)
                return (emoji, rest)
            }
        }
        // Also accept the same emoji without a variation selector mismatch by scalar prefix.
        if let first = line.first, first.unicodeScalars.contains(where: { $0.properties.isEmoji && $0.value > 0x238C }) {
            let emoji = String(first)
            let rest = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            return (emoji, rest)
        }
        return (nil, line)
    }

    static func emojiCodepoint(_ emoji: String) -> Int? {
        let scalars = emoji.unicodeScalars.filter { $0.value != 0xFE0F && $0.value != 0xFE0E }
        guard let first = scalars.first else { return nil }
        return Int(first.value)
    }

    static func wrap(_ text: String, font: FontFace, maxWidth: Float) -> [String] {
        if text.isEmpty { return [""] }
        let words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var lines: [String] = []
        var current = ""
        for word in words {
            let trial = current.isEmpty ? word : current + " " + word
            if measure(trial, font: font) <= maxWidth || current.isEmpty {
                current = trial
            } else {
                lines.append(current)
                current = word
            }
        }
        if !current.isEmpty || lines.isEmpty {
            lines.append(current)
        }
        return lines
    }

    static func measure(_ text: String, font: FontFace) -> Float {
        var width: Float = 0
        for scalar in text.unicodeScalars {
            width += font.advance(Int(scalar.value))
        }
        return width
    }

    static func drawText(
        _ text: String,
        font: FontFace,
        originX: Int,
        baseline: Int,
        canvas: inout [UInt8],
        width: Int,
        height: Int
    ) -> InkBox {
        var x = originX
        var box = InkBox(minX: width, maxX: -1, minY: height, maxY: -1)
        for scalar in text.unicodeScalars {
            let drawn = drawGlyph(
                font: font,
                codepoint: Int(scalar.value),
                originX: x,
                baseline: baseline,
                canvas: &canvas,
                width: width,
                height: height
            )
            box.minX = min(box.minX, drawn.minX)
            box.maxX = max(box.maxX, drawn.maxX)
            box.minY = min(box.minY, drawn.minY)
            box.maxY = max(box.maxY, drawn.maxY)
            x += Int(font.advance(Int(scalar.value)).rounded())
        }
        return box
    }

    static func drawGlyph(
        font: FontFace,
        codepoint: Int,
        originX: Int,
        baseline: Int,
        canvas: inout [UInt8],
        width: Int,
        height: Int
    ) -> InkBox {
        var box = InkBox(minX: width, maxX: -1, minY: height, maxY: -1)
        guard let glyph = font.rasterize(codepoint) else { return box }
        for row in 0..<glyph.height {
            for col in 0..<glyph.width {
                let coverage = glyph.pixels[row * glyph.width + col]
                if coverage == 0 { continue }
                let x = originX + glyph.xoff + col
                let y = baseline + glyph.yoff + row
                if x < 0 || y < 0 || x >= width || y >= height { continue }
                let index = y * width + x
                if coverage > canvas[index] {
                    canvas[index] = coverage
                }
                box.minX = min(box.minX, x)
                box.maxX = max(box.maxX, x)
                box.minY = min(box.minY, y)
                box.maxY = max(box.maxY, y)
            }
        }
        return box
    }
}
