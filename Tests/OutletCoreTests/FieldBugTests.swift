import Foundation
import XCTest
@testable import OutletCore

final class FieldBugTests: XCTestCase {
    func testFindPrintersDedupesByHostAndClassifiesReceiptReplies() {
        let items = [
            DiscoveredPrinter(name: "Office", host: "10.0.0.8", port: 631, serviceType: "_ipp._tcp"),
            DiscoveredPrinter(name: "Office", host: "10.0.0.8", port: 80, serviceType: "_http._tcp"),
            DiscoveredPrinter(name: "Counter", host: "10.0.0.9", port: 9100, serviceType: "_pdl-datastream._tcp"),
        ]
        let unique = PrinterDiscoveryMerge.uniqued(items)
        XCTAssertEqual(unique.map(\.host), ["10.0.0.8", "10.0.0.9"])

        let receipt = ReceiptPrinterProbe.classify(escposReply: Data([0x16]), eposAnswered: false)
        XCTAssertTrue(receipt.receiptCapable)
        XCTAssertEqual(receipt.driver, .escpos)

        let epos = ReceiptPrinterProbe.classify(escposReply: nil, eposAnswered: true)
        XCTAssertTrue(epos.receiptCapable)
        XCTAssertEqual(epos.driver, .epos)

        let other = ReceiptPrinterProbe.classify(escposReply: Data(), eposAnswered: false)
        XCTAssertFalse(other.receiptCapable)
        XCTAssertEqual(other.label, "not a receipt printer")
    }

    func testSavingSameHostAndPortUpdatesAndLaunchCollapsesDuplicates() {
        let first = printer(id: "a", label: "Old name", host: "10.0.0.9", port: 9100)
        let second = printer(id: "b", label: "Newer name", host: "10.0.0.9", port: 9100)
        let collapsed = SavedPrinterBook.collapse([first, second])
        XCTAssertEqual(collapsed.count, 1)
        XCTAssertEqual(collapsed[0].label, "Newer name")

        let saved = SavedPrinterBook.saving(
            printer(id: "c", label: "Saved again", host: "10.0.0.9", port: 9100),
            into: collapsed
        )
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved[0].id, collapsed[0].id)
        XCTAssertEqual(saved[0].label, "Saved again")
    }

    func testSalesGridReadsWithoutGetReportJSONAndNamesA500() async throws {
        let server = try FakePWRServer()
        server.keysReportJSONStatus500 = true
        defer { server.stop() }
        let session = await signedIn(server)
        let read = await session.readSales(expectedStore: "2801")
        XCTAssertEqual(read.0, .ok)
        XCTAssertEqual(read.1?.store, "2801")
        XCTAssertEqual(read.1?.orders, "52")
        XCTAssertFalse(server.requests.contains(where: { $0.path.hasSuffix("/GetReportJSON") }))

        let failing = try FakePWRServer()
        failing.keysGridStatus500 = true
        defer { failing.stop() }
        let failedSession = await signedIn(failing)
        let failed = await failedSession.readSales(expectedStore: "2801")
        XCTAssertEqual(failed.0, .unreadable("PWR error 500 on Sales"))
        XCTAssertNotEqual(failed.0.plainMessage, "missing")
    }

    func testDiagnosticsLogSurvivesRelaunchWithOneTimestampPerLine() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("diagnostics.log")
        let stacked = """
        2026-12-31 12:40:24 PM CT [log] 2026-12-31 12:59:58 AM CT [app] ready
        2026-12-31 12:40:24 PM CT [log] 2026-12-30 9:19:18 PM CT [app] Toolkit ready
        """
        try stacked.write(to: url, atomically: true, encoding: .utf8)

        let first = DiagnosticsLog(url: url)
        first.append(category: "app", message: "launch one")
        let second = DiagnosticsLog(url: url)
        second.append(category: "app", message: "launch two")
        let third = DiagnosticsLog(url: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        let lines = text.split(separator: "\n").map(String.init)
        XCTAssertFalse(lines.isEmpty)
        for line in lines {
            let stamps = line.components(separatedBy: " CT [")
            XCTAssertEqual(stamps.count, 2, line)
            XCTAssertFalse(line.contains("[log]"), line)
        }
        XCTAssertTrue(text.hasSuffix("\n"))
        XCTAssertTrue(third.contents().contains("launch two"))
        XCTAssertEqual(lines.filter { $0.contains("launch one") }.count, 1)
        XCTAssertEqual(lines.filter { $0.contains("launch two") }.count, 1)
    }

    func testDiagnosticsLogStaysUnderTheCapWithoutDuplicateLines() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let log = DiagnosticsLog(directory: folder)
        let payload = String(repeating: "x", count: 400)
        var written = 0
        while written < DiagnosticsLog.maxBytes + 8_000 {
            log.append(category: "app", message: "\(written)-\(payload)")
            written += payload.utf8.count + 40
        }
        let data = try Data(contentsOf: log.fileURL)
        XCTAssertLessThanOrEqual(data.count, DiagnosticsLog.maxBytes)
        let text = String(decoding: data, as: UTF8.self)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init).filter { !$0.isEmpty }
        XCTAssertFalse(lines.isEmpty)
        XCTAssertEqual(Set(lines).count, lines.count)
        XCTAssertEqual(lines, log.snapshot().map(\.line))
    }

    func testScreenshotCheckRejectsUniformWhite() {
        let white = Data(repeating: 255, count: 16)
        XCTAssertTrue(ScreenshotCheck.isUniformlyWhite(white))
        var pixels = Data(repeating: 255, count: 16)
        pixels[3] = 10
        XCTAssertFalse(ScreenshotCheck.isUniformlyWhite(pixels))
    }

    private func printer(id: String, label: String, host: String, port: Int) -> SavedPrinter {
        SavedPrinter(id: id, label: label, storeNumber: "2801", location: "Counter", host: host, port: port)
    }

    private func signedIn(_ server: FakePWRServer) async -> PWRNativeSession {
        let queue = PWRActionQueue(clock: FieldBugClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let status = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(status, .ok)
        return session
    }
}

private struct FieldBugClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async { await Task.yield() }
}
