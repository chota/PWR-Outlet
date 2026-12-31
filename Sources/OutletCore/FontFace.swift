import CStbTrueType
import Foundation

final class FontFace {
    private let font: OpaquePointer
    let pixelHeight: Float
    let scale: Float
    let ascent: Float
    let descent: Float
    let lineGap: Float

    init?(data: Data, pixelHeight: Float) {
        let created: OpaquePointer? = data.withUnsafeBytes { buffer in
            guard let base = buffer.bindMemory(to: UInt8.self).baseAddress else { return nil }
            return outlet_font_create(base, Int32(data.count))
        }
        guard let created else { return nil }
        self.font = created
        self.pixelHeight = pixelHeight
        self.scale = outlet_font_scale_for_pixel_height(created, pixelHeight)
        var ascent: Float = 0
        var descent: Float = 0
        var lineGap: Float = 0
        outlet_font_vmetrics(created, scale, &ascent, &descent, &lineGap)
        self.ascent = ascent
        self.descent = descent
        self.lineGap = lineGap
    }

    deinit {
        outlet_font_destroy(font)
    }

    func hasGlyph(_ codepoint: Int) -> Bool {
        outlet_font_glyph_index(font, Int32(codepoint)) != 0
    }

    func advance(_ codepoint: Int) -> Float {
        outlet_font_advance(font, Int32(codepoint), scale)
    }

    struct GlyphBitmap {
        var pixels: [UInt8]
        var width: Int
        var height: Int
        var xoff: Int
        var yoff: Int
        var advance: Float
    }

    func rasterize(_ codepoint: Int) -> GlyphBitmap? {
        var bitmap: UnsafeMutablePointer<UInt8>?
        var width: Int32 = 0
        var height: Int32 = 0
        var xoff: Int32 = 0
        var yoff: Int32 = 0
        var advance: Float = 0
        let ok = outlet_font_rasterize(font, Int32(codepoint), scale, &bitmap, &width, &height, &xoff, &yoff, &advance)
        guard ok != 0 else { return nil }
        defer {
            if let bitmap {
                outlet_bitmap_free(bitmap)
            }
        }
        let count = Int(width * height)
        var pixels: [UInt8] = []
        if let bitmap, count > 0 {
            pixels = Array(UnsafeBufferPointer(start: bitmap, count: count))
        }
        return GlyphBitmap(
            pixels: pixels,
            width: Int(width),
            height: Int(height),
            xoff: Int(xoff),
            yoff: Int(yoff),
            advance: advance
        )
    }
}

enum FontResources {
    static func data(named name: String) throws -> Data {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var urls: [URL?] = []
        #if SWIFT_PACKAGE
        urls.append(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Resources"))
        urls.append(Bundle.module.url(forResource: name, withExtension: nil))
        urls.append(Bundle.module.url(forResource: base, withExtension: ext, subdirectory: "Resources"))
        #endif
        urls.append(Bundle.main.url(forResource: base, withExtension: ext))
        urls.append(Bundle.main.url(forResource: name, withExtension: nil))
        for url in urls {
            if let url {
                return try Data(contentsOf: url)
            }
        }
        throw RenderError.missingFont(name)
    }
}

public enum RenderError: Error, Equatable {
    case missingFont(String)
    case fontFailed(String)
}
