import Foundation
import XCTest
@testable import OutletCore
@testable import PWROutlet

final class OnDemandReportSimulatorTests: XCTestCase {
    @MainActor
    func testGatherPreviewCancelAndPrintUseFakeSession() async throws {
        let model = FieldTestModel(credentials: MemoryCredentialStore())
        model.useStoreForTesting("2801")
        let session = FakeReportSession()
        session.delayMilliseconds = 40
        model.reportSessionOverride = session
        let printer = SavedPrinter(
            label: "2801 - Cut Table",
            storeNumber: "2801",
            location: "Cut Table",
            driver: .escpos,
            host: "127.0.0.1",
            port: 9100,
            widthDots: 384
        )
        model.printers = [printer]
        model.selectedPrinterID = printer.id
        let transport = RecordingTransport()
        model.reportTransportOverride = transport
        model.reportAllowLoopback = true

        model.startReport(.dailyMetrics)
        let sawProgress = await waitUntil(timeout: 8) { model.reportGathering && model.reportPercent >= 0 && !model.reportStep.isEmpty }
        XCTAssertTrue(sawProgress, "gathering should show a percentage and current step")
        model.cancelReport()
        let cancelled = await waitUntil(timeout: 8) { !model.reportGathering }
        XCTAssertTrue(cancelled, "cancel should stop gathering")
        XCTAssertNil(model.reportPreview)
        XCTAssertEqual(model.reportMessage, "Report cancelled.")

        session.delayMilliseconds = 0
        model.startReport(.dailyMetrics)
        let previewed = await waitUntil(timeout: 12) { model.reportPreview != nil && !model.reportGathering }
        XCTAssertTrue(previewed, "preview should appear after gathering")
        XCTAssertEqual(model.reportPercent, 100)
        let preview = try XCTUnwrap(model.reportPreview)
        XCTAssertEqual(preview.width, 384)
        XCTAssertTrue(preview.pixels.allSatisfy { $0 == 0 || $0 == 1 })
        XCTAssertTrue(transport.payloads.isEmpty, "nothing prints before Print is tapped")

        model.printReport()
        let printed = await waitUntil(timeout: 8) { !transport.payloads.isEmpty }
        XCTAssertTrue(printed, "Print should send the previewed bitmap")
        let prepared = ReportPrintPath.prepare(receipt: preview, printer: printer)
        XCTAssertEqual(transport.payloads.first, prepared.encoded)
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval, _ condition: @escaping () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return condition()
    }
}

final class FakeReportSession: PWRReportSession, @unchecked Sendable {
    var delayMilliseconds = 0

    func reportSignedIn() async -> Bool { true }
    func reportAccessibleStores() async -> [String] { ["2801"] }

    func readKeysSummary(expectedStore: String, scope: KeysDateScope) async -> KeysReadOutcome {
        if delayMilliseconds > 0 {
            try? await Task.sleep(nanoseconds: UInt64(delayMilliseconds) * 1_000_000)
        }
        return .summary(
            KeysSummaryRow(
                store: expectedStore,
                orderCount: "10",
                singlesPct: "61.0",
                extPct: "20.0",
                avgLoad: "7.0",
                avgWait: "3.0",
                clubTime: "10.0",
                rangeShown: "12/21-01/03"
            )
        )
    }

    func readLoadAndGo(expectedStore: String, scope: KeysDateScope) async -> KeysReadOutcome {
        .loadAndGo(LoadAndGoFooters(store: expectedStore, actualInsiders: "10", actualDrivers: "10"))
    }
}

final class RecordingTransport: PrinterTransport, @unchecked Sendable {
    var payloads: [Data] = []

    func sendRaw(host: String, port: Int, payload: Data, timeout: TimeInterval) async throws {
        payloads.append(payload)
    }

    func postXML(url: URL, body: Data, timeout: TimeInterval) async throws -> Data {
        payloads.append(body)
        return Data("success=\"true\"".utf8)
    }
}
