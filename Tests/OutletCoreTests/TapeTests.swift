import Foundation
import XCTest
@testable import OutletCore

final class TapeTests: XCTestCase {
    func testTapeBitmapMatchesESCPOSAndEPOSDriverBytes() throws {
        let lines = FieldReceipts.testPrintLines(label: "Tape only", now: Date(timeIntervalSince1970: 1_800_000_000))
        let receipt = try FieldReceipts.render(lines: lines, widthDots: 512)
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = TapeStore(folder: folder)

        let entry = TapePrint.record(
            store: store,
            receipt: receipt,
            printerLabel: TapeOnlyPrinter.label,
            status: .tapeOnly,
            title: "Test print"
        )
        XCTAssertEqual(entry.packedRows, receipt.packedRows)
        XCTAssertEqual(entry.widthDots, receipt.width)
        XCTAssertEqual(entry.height, receipt.height)

        let escpos = ESCPOSEncoder.encode(receipt: receipt, cut: true, bandHeight: 256)
        XCTAssertEqual(TapeBitmap.packedRowsFromESCPOS(escpos), receipt.packedRows)

        let epos = EPOSEncoder.encode(receipt: receipt, cut: true)
        XCTAssertEqual(TapeBitmap.packedRowsFromEPOS(epos), receipt.packedRows)

        let ruler = try PrinterLabPatterns.ruler(widthDots: 512)
        let rulerJob = try PrinterLabPatterns.escposJob(
            pattern: .widthRuler,
            printer: TapeOnlyPrinter.printer(widthDots: 512),
            feedLines: 3
        )
        XCTAssertEqual(TapeBitmap.packedRowsFromESCPOS(rulerJob), ruler.packedRows)
        let rulerEPOS = try PrinterLabPatterns.eposJob(
            pattern: .widthRuler,
            printer: TapeOnlyPrinter.printer(widthDots: 512),
            feedLines: 3
        )
        XCTAssertEqual(TapeBitmap.packedRowsFromEPOS(rulerEPOS), ruler.packedRows)
    }

    func testTapeOnlyOpensNoSocket() async throws {
        let receipt = try FieldReceipts.render(lines: ["PWR Outlet test"], widthDots: 512)
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = TapeStore(folder: folder)
        let transport = CountingTransport()

        let result = await TapePrint.send(
            receipt: receipt,
            printer: TapeOnlyPrinter.printer(),
            store: store,
            transport: transport,
            allowLoopback: false,
            title: "Test print"
        )
        XCTAssertEqual(result, .sentUnconfirmed)
        XCTAssertEqual(transport.connects, 0)
        XCTAssertEqual(store.snapshot().count, 1)
        XCTAssertEqual(store.snapshot().first?.status, .tapeOnly)
        XCTAssertEqual(store.snapshot().first?.packedRows, receipt.packedRows)
    }

    func testAllFourStatusesAreRecorded() async throws {
        let receipt = try FieldReceipts.render(lines: ["PWR Outlet test"], widthDots: 384)
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = TapeStore(folder: folder)

        TapePrint.record(
            store: store,
            receipt: receipt,
            printerLabel: "Preview",
            status: .proposed,
            title: "Preview"
        )

        let ok = CountingTransport()
        let printer = SavedPrinter(
            label: "Store printer",
            storeNumber: "9001",
            location: "Cut Table",
            driver: .escpos,
            host: "192.168.10.20",
            port: 9100,
            widthDots: 384
        )
        let sent = await TapePrint.send(
            receipt: receipt,
            printer: printer,
            store: store,
            transport: ok,
            allowLoopback: false
        )
        XCTAssertEqual(sent, .sentUnconfirmed)
        XCTAssertEqual(ok.connects, 1)

        let failing = CountingTransport()
        failing.fail = true
        let failed = await TapePrint.send(
            receipt: receipt,
            printer: printer,
            store: store,
            transport: failing,
            allowLoopback: false
        )
        if case .failed = failed {
            // recorded below
        } else {
            XCTFail("expected a failed send")
        }

        _ = await TapePrint.send(
            receipt: receipt,
            printer: TapeOnlyPrinter.printer(widthDots: 384),
            store: store,
            transport: CountingTransport(),
            allowLoopback: false
        )

        let statuses = store.snapshot().map(\.status)
        XCTAssertEqual(statuses, [.proposed, .sent, .failed, .tapeOnly])
        XCTAssertEqual(store.snapshot()[2].statusLabel.hasPrefix("Failed"), true)
    }

    func testCapKeepsLast200AndDropsEntriesOlderThanSevenDays() throws {
        let receipt = try FieldReceipts.render(lines: ["PWR Outlet test"], widthDots: 256)
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = TapeStore(folder: folder)
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        TapePrint.record(
            store: store,
            receipt: receipt,
            printerLabel: TapeOnlyPrinter.label,
            status: .tapeOnly,
            title: "old",
            now: now.addingTimeInterval(-(8 * 24 * 60 * 60))
        )
        for index in 0..<201 {
            TapePrint.record(
                store: store,
                receipt: receipt,
                printerLabel: TapeOnlyPrinter.label,
                status: .tapeOnly,
                title: "n\(index)",
                now: now.addingTimeInterval(TimeInterval(index))
            )
        }
        store.prune(now: now.addingTimeInterval(201))
        let kept = store.snapshot()
        XCTAssertEqual(kept.count, 200)
        XCTAssertEqual(kept.first?.title, "n1")
        XCTAssertEqual(kept.last?.title, "n200")
        XCTAssertFalse(kept.contains(where: { $0.title == "old" }))
    }

    func testEntriesSurviveRelaunch() throws {
        let receipt = try FieldReceipts.render(lines: ["PWR Outlet test"], widthDots: 512)
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = TapeStore(folder: folder)
        let saved = TapePrint.record(
            store: first,
            receipt: receipt,
            printerLabel: TapeOnlyPrinter.label,
            status: .tapeOnly,
            title: "Test print"
        )

        let relaunched = TapeStore(folder: folder)
        XCTAssertEqual(relaunched.snapshot().count, 1)
        XCTAssertEqual(relaunched.snapshot().first?.id, saved.id)
        XCTAssertEqual(relaunched.snapshot().first?.packedRows, receipt.packedRows)
        XCTAssertEqual(relaunched.snapshot().first?.status, .tapeOnly)
    }

    func testClockLabelUsesCentralTime() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let label = TapeClock.label(date)
        XCTAssertTrue(label.hasSuffix(" CT"))
        XCTAssertTrue(label.contains(":"))
    }

    private func temporaryFolder() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tape-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

private final class CountingTransport: PrinterTransport, @unchecked Sendable {
    var connects = 0
    var fail = false

    func sendRaw(host: String, port: Int, payload: Data, timeout: TimeInterval) async throws {
        connects += 1
        if fail { throw PrinterFailure.timeout }
    }

    func postXML(url: URL, body: Data, timeout: TimeInterval) async throws -> Data {
        connects += 1
        if fail { throw PrinterFailure.timeout }
        return Data("success=\"true\"".utf8)
    }
}
