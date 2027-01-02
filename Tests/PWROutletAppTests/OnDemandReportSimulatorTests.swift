import Foundation
import XCTest
@testable import OutletCore
@testable import PWROutlet

final class OnDemandReportSimulatorTests: XCTestCase {
    @MainActor
    func testGatherPreviewCancelAndPrintUseFakeSession() async throws {
        let tapeFolder = FileManager.default.temporaryDirectory.appendingPathComponent("t2-tape-\(UUID().uuidString)", isDirectory: true)
        let model = FieldTestModel(credentials: MemoryCredentialStore(), tapeFolder: tapeFolder)
        model.useStoreForTesting("2801")
        let session = FakeReportSession()
        session.delayMilliseconds = 40
        model.reportSessionOverride = session
        model.selectedPrinterID = TapeOnlyPrinter.id
        let transport = RecordingTransport()
        model.reportTransportOverride = transport
        model.reportAllowLoopback = true

        model.startReport(.dailyMetrics)
        let sawProgress = await waitUntil(timeout: 8) { model.reportGathering && !model.reportStep.isEmpty }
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
        XCTAssertEqual(preview.width, model.tapeOnlyWidth)
        XCTAssertTrue(preview.pixels.allSatisfy { $0 == 0 || $0 == 1 })
        XCTAssertTrue(model.tapeEntries.contains(where: { $0.status == .proposed && $0.packedRows == preview.packedRows }))
        XCTAssertTrue(transport.payloads.isEmpty, "nothing prints before Print is tapped")

        model.printReport()
        let printed = await waitUntil(timeout: 8) { model.tapeEntries.contains(where: { $0.status == .tapeOnly }) }
        XCTAssertTrue(printed, "Print should record the previewed bitmap on the Tape")
        XCTAssertTrue(transport.payloads.isEmpty, "Tape only opens no printer socket")
        XCTAssertEqual(model.tapeEntries.first(where: { $0.status == .tapeOnly })?.packedRows, preview.packedRows)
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

    func readKeysSummary(expectedStore: String, scope: KeysDateScope, day: Date) async -> KeysReadOutcome {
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

    func readLoadAndGo(expectedStore: String, scope: KeysDateScope, day: Date) async -> KeysReadOutcome {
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
