import Foundation

final class ReportCanvas {
    let width: Int
    let height: Int
    var gray: [UInt8]
    private let textFont: FontFace

    init(width: Int, height: Int, fontPx: Float) throws {
        self.width = width
        self.height = height
        self.gray = [UInt8](repeating: 0, count: width * height)
        let textData = try FontResources.data(named: "DejaVuSans-Bold.ttf")
        guard let textFont = FontFace(data: textData, pixelHeight: fontPx) else {
            throw RenderError.fontFailed("DejaVuSans-Bold.ttf")
        }
        self.textFont = textFont
    }

    func fillRect(x: Int, y: Int, width: Int, height: Int, black: Bool) {
        let value: UInt8 = black ? 255 : 0
        let x0 = max(0, x)
        let y0 = max(0, y)
        let x1 = min(self.width, x + width)
        let y1 = min(self.height, y + height)
        guard x0 < x1, y0 < y1 else { return }
        for row in y0..<y1 {
            for col in x0..<x1 {
                gray[row * self.width + col] = value
            }
        }
    }

    func measure(_ text: String, fontPx: Float) -> Float {
        let font = font(fontPx)
        var width: Float = 0
        for scalar in text.unicodeScalars {
            width += font.advance(Int(scalar.value))
        }
        return width
    }

    func drawText(
        _ text: String,
        x: Int,
        centerY: Int,
        fontPx: Float,
        white: Bool
    ) {
        let font = font(fontPx)
        let baseline = centerY + Int((font.ascent + font.descent) / 2)
        var cursor = x
        for scalar in text.unicodeScalars {
            drawGlyph(font: font, codepoint: Int(scalar.value), originX: cursor, baseline: baseline, white: white)
            cursor += Int(font.advance(Int(scalar.value)).rounded())
        }
    }

    func drawCentered(_ text: String, centerX: Int, centerY: Int, fontPx: Float, white: Bool = false) {
        let width = Int(measure(text, fontPx: fontPx).rounded())
        drawText(text, x: centerX - width / 2, centerY: centerY, fontPx: fontPx, white: white)
    }

    func fittedFont(_ text: String, maxWidth: Int, start: Float, minimum: Float) -> Float {
        var size = start
        while size > minimum && measure(text, fontPx: size) > Float(maxWidth) {
            size -= 1
        }
        return size
    }

    func finish(layout: [LaidOutLine]) -> RenderedReceipt {
        var pixels = [UInt8](repeating: 0, count: width * height)
        for i in 0..<gray.count {
            pixels[i] = gray[i] >= 128 ? 1 : 0
        }
        let packed = ReceiptRenderer.pack(pixels: pixels, width: width, height: height)
        return RenderedReceipt(
            width: width,
            height: height,
            pixels: pixels,
            packedRows: packed.data,
            bytesPerRow: packed.bytesPerRow,
            layout: layout
        )
    }

    private func font(_ px: Float) -> FontFace {
        if abs(px - textFont.pixelHeight) < 0.1 {
            return textFont
        }
        let data = (try? FontResources.data(named: "DejaVuSans-Bold.ttf")) ?? Data()
        return FontFace(data: data, pixelHeight: px) ?? textFont
    }

    private func drawGlyph(font: FontFace, codepoint: Int, originX: Int, baseline: Int, white: Bool) {
        guard let glyph = font.rasterize(codepoint) else { return }
        for row in 0..<glyph.height {
            for col in 0..<glyph.width {
                let coverage = glyph.pixels[row * glyph.width + col]
                if coverage < 128 { continue }
                let x = originX + glyph.xoff + col
                let y = baseline + glyph.yoff + row
                if x < 0 || y < 0 || x >= width || y >= height { continue }
                gray[y * width + x] = white ? 0 : 255
            }
        }
    }
}

enum ReportScale {
    static func px(_ value: Int, width: Int, design: Int = 576) -> Int {
        Int((Double(value) * Double(width) / Double(design)).rounded())
    }

    static func font(_ value: Float, width: Int, design: Int = 576) -> Float {
        max(10, (value * Float(width) / Float(design)).rounded())
    }
}
