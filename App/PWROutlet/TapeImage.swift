import Foundation
import OutletCore
import UIKit

enum TapeImage {
    static func cgImage(_ entry: TapeEntry) -> CGImage? {
        let pixels = entry.unpackedPixels()
        var gray = [UInt8](repeating: 255, count: pixels.count)
        for i in 0..<pixels.count {
            gray[i] = pixels[i] == 1 ? 0 : 255
        }
        let data = Data(gray)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: entry.widthDots,
            height: entry.height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: entry.widthDots,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    static func pngData(_ entry: TapeEntry) -> Data? {
        guard let image = cgImage(entry) else { return nil }
        return UIImage(cgImage: image).pngData()
    }

    static func pngURL(_ entry: TapeEntry) -> URL? {
        guard let data = pngData(entry) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tape-\(entry.id).png")
        try? data.write(to: url)
        return url
    }
}
