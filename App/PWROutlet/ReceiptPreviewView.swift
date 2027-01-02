import SwiftUI
import OutletCore
#if canImport(UIKit)
import UIKit
#endif

struct ReceiptPreviewView: View {
    @ObservedObject var model: FieldTestModel
    @State private var widthDots: Int = 512
    @State private var image: CGImage?
    @State private var status: String = ""

    private let presets = [256, 360, 384, 512, 576, 513]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if model.liveSales == nil {
                    Text(PrintStatsGate.readFirstTitle)
                        .font(.headline)
                } else {
                    Text("Live receipt")
                        .font(.headline)
                    HStack {
                        Text("Width \(widthDots) dots")
                        Spacer()
                        Stepper(value: $widthDots, in: 256...832) {
                            Text("\(widthDots)")
                        }
                        .labelsHidden()
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(presets, id: \.self) { preset in
                                Button("\(preset)") {
                                    widthDots = preset
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    if let image {
                        ScrollView {
                            Image(decorative: image, scale: 1)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                                .background(Color.white)
                        }
                    } else {
                        Text(status.isEmpty ? "Rendering…" : status)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
            .navigationTitle("PWR Outlet")
            .onAppear(perform: refresh)
            .onChange(of: widthDots) { _, _ in
                refresh()
            }
            .onChange(of: model.salesLines) { _, _ in
                refresh()
            }
            .onChange(of: model.liveSales) { _, _ in
                refresh()
            }
        }
    }

    private func refresh() {
        guard let sales = model.liveSales else {
            image = nil
            status = PrintStatsGate.readFirstTitle
            return
        }
        do {
            let lines = FieldReceipts.statsLines(
                sales: sales,
                now: Date(),
                storeNumber: model.effectiveStoreNumber ?? sales.store,
                labor: model.liveLabor,
                ccc: model.liveCCC,
                rackTotal: model.liveRackTotal,
                rackReadable: model.liveRackReadable
            )
            let rendered = try ReceiptRenderer.render(lines: lines, widthDots: widthDots)
            image = makeImage(rendered)
            model.recordProposedPreview(rendered)
            status = ""
        } catch {
            image = nil
            status = "The receipt could not be rendered."
        }
    }

    private func makeImage(_ receipt: RenderedReceipt) -> CGImage? {
        var pixels = [UInt8](repeating: 255, count: receipt.width * receipt.height)
        for i in 0..<receipt.pixels.count {
            pixels[i] = receipt.pixels[i] == 1 ? 0 : 255
        }
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: receipt.width,
            height: receipt.height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: receipt.width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}
