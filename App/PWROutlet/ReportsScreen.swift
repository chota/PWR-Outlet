import SwiftUI
import OutletCore
#if canImport(UIKit)
import UIKit
#endif

struct ReportsScreen: View {
    @ObservedObject var model: FieldTestModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case unused
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Store") {
                    Text(model.pickedStoreNumber.map { "Store \($0)" } ?? "Pick a store first.")
                        .accessibilityIdentifier("report-store")
                }
                Section("Reports") {
                    Button("Club Time Report") {
                        model.startReport(.clubTime)
                    }
                    .accessibilityIdentifier("report-club-time")
                    Button("Daily metrics") {
                        model.startReport(.dailyMetrics)
                    }
                    .accessibilityIdentifier("report-daily-metrics")
                    DatePicker(
                        "MBR Goals day",
                        selection: $model.mbrDate,
                        in: ...ReportCalendar.yesterday(from: Date()),
                        displayedComponents: .date
                    )
                    .accessibilityIdentifier("report-mbr-date")
                    Button("MBR Goals") {
                        model.startReport(.mbrGoals)
                    }
                    .accessibilityIdentifier("report-mbr-goals")
                }
                if model.reportGathering {
                    Section("Gathering") {
                        Text("\(model.reportPercent)%")
                            .font(.headline)
                            .accessibilityIdentifier("report-percent")
                        Text(model.reportStep)
                            .accessibilityIdentifier("report-step")
                        Button("Cancel") {
                            model.cancelReport()
                        }
                        .accessibilityIdentifier("report-cancel")
                    }
                }
                if !model.reportMessage.isEmpty {
                    Section("Status") {
                        Text(model.reportMessage)
                            .accessibilityIdentifier("report-message")
                    }
                }
                if let preview = model.reportPreview {
                    Section("Print preview") {
                        if let printer = model.selectedPrinter() {
                            Text("\(printer.label) · \(printer.widthDots) dots")
                        }
                        ScrollView {
                            if let image = reportImage(preview) {
                                Image(decorative: image, scale: 1)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity)
                                    .background(Color.white)
                                    .accessibilityIdentifier("report-preview")
                            }
                        }
                        .frame(minHeight: 240)
                        Button("Print") {
                            model.printReport()
                        }
                        .accessibilityIdentifier("report-print")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Reports")
        }
        .keyboardDoneToolbar($focusedField)
    }

    private func reportImage(_ receipt: RenderedReceipt) -> CGImage? {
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
