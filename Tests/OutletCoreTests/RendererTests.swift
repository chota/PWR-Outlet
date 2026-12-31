import Foundation
import XCTest
@testable import OutletCore

final class RendererTests: XCTestCase {
    private let widths = [256, 360, 384, 512, 576, 513]

    func testWidthValidation() {
        XCTAssertThrowsError(try ReceiptWidth.validate(255))
        XCTAssertThrowsError(try ReceiptWidth.validate(833))
        XCTAssertEqual(try ReceiptWidth.validate(256), 256)
        XCTAssertEqual(try ReceiptWidth.validate(832), 832)
        XCTAssertEqual(try ReceiptWidth.validate(513), 513)
    }

    func testPureBlackAndWhiteAtRequiredWidths() throws {
        let lines = P1Callout.receiptLines(try FixtureSupport.calloutInput())
        for width in widths {
            let image = try ReceiptRenderer.render(lines: lines, widthDots: width)
            XCTAssertEqual(image.width, width)
            XCTAssertGreaterThan(image.height, 0)
            XCTAssertEqual(image.pixels.count, image.width * image.height)
            XCTAssertTrue(image.pixels.allSatisfy { $0 == 0 || $0 == 1 })
            XCTAssertTrue(image.pixels.contains(1), "receipt at \(width) should not be blank")

            let bytesPerRow = (width + 7) / 8
            XCTAssertEqual(image.bytesPerRow, bytesPerRow)
            XCTAssertEqual(image.packedRows.count, bytesPerRow * image.height)

            image.packedRows.withUnsafeBytes { raw in
                let bytes = raw.bindMemory(to: UInt8.self)
                for y in 0..<image.height {
                    for x in 0..<width {
                        let byte = bytes[y * bytesPerRow + (x / 8)]
                        let bit = (byte >> (7 - (x % 8))) & 1
                        XCTAssertEqual(bit, image.pixels[y * width + x], "pack mismatch at \(width) \(x),\(y)")
                    }
                    if width % 8 != 0 {
                        let padMask = UInt8((1 << (8 - (width % 8))) - 1)
                        let last = bytes[y * bytesPerRow + bytesPerRow - 1]
                        XCTAssertEqual(last & padMask, 0, "padding bits must be white at width \(width)")
                    }
                }
            }
        }
    }

    func testLongGuidanceLinesWrapWithoutLosingWords() throws {
        var lines = P1Callout.receiptLines(try FixtureSupport.calloutInput())
        lines.append("Labor is 31.2% with 5 on and 3.5 ideal. Are we keeping up with orders, or should an insider go home?")
        lines.append("🚗 2 delivery orders are on the rack waiting for a driver. Consider adding a DE or having someone else make deliveries.")
        lines.append("🧽 Before you leave: your period cleaning jobs for this period are unknown to me, so check the current period cleaning sheet.")

        let guidance = lines.filter { line in
            line.hasPrefix("Labor is ")
                || line.hasPrefix("🚗 ")
                || line.hasPrefix("🧽 ")
                || line.hasPrefix("Variance cost ")
                || line.hasPrefix("A delivery ")
        }

        for width in widths {
            let image = try ReceiptRenderer.render(lines: lines, widthDots: width)
            for source in guidance {
                guard let laid = image.layout.first(where: { $0.source == source }) else {
                    XCTFail("missing layout for \(source) at \(width)")
                    continue
                }
                let originalWords = words(in: source).filter { !ReceiptRenderer.p1Emoji.contains($0) }
                let wrappedWords = laid.wrapped.flatMap { words(in: $0) }
                XCTAssertEqual(wrappedWords, originalWords, "lost words at width \(width): \(source)")
                if laid.inkMaxX >= 0 {
                    XCTAssertGreaterThanOrEqual(laid.inkMinX, 0)
                    XCTAssertLessThan(laid.inkMaxX, image.width)
                    XCTAssertGreaterThanOrEqual(laid.inkMinY, 0)
                    XCTAssertLessThan(laid.inkMaxY, image.height)
                }
            }
            XCTAssertTrue(image.layout.contains(where: { $0.wrapped.count > 1 }), "expected wrapping at width \(width)")
        }
    }

    func testEveryP1EmojiIsRecognizableAndNonblank() throws {
        var signatures: [String: [UInt8]] = [:]
        for emoji in ReceiptRenderer.p1Emoji {
            let image = try ReceiptRenderer.renderEmoji(emoji, widthDots: 256)
            let black = image.pixels.filter { $0 == 1 }.count
            XCTAssertGreaterThan(black, 20, "\(emoji) rendered blank or nearly blank")
            XCTAssertTrue(image.pixels.allSatisfy { $0 == 0 || $0 == 1 })
            signatures[emoji] = image.pixels
        }
        let unique = Set(signatures.values.map { $0.map(String.init).joined() })
        XCTAssertEqual(unique.count, ReceiptRenderer.p1Emoji.count, "emoji icons should be distinct")
    }

    func testHeightGrowsWithContent() throws {
        let short = try ReceiptRenderer.render(lines: ["🌶️ 2801 @ 2:49 PM CT"], widthDots: 512)
        let long = try ReceiptRenderer.render(lines: P1Callout.receiptLines(try FixtureSupport.calloutInput()), widthDots: 512)
        XCTAssertGreaterThan(long.height, short.height)
    }

    private func words(in text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }
}
