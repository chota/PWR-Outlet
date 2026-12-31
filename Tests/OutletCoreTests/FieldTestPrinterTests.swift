import Foundation
import XCTest
@testable import OutletCore

final class FieldTestPrinterTests: XCTestCase {
    func testTwoSavedPrintersSurviveRelaunch() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("printers-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        let first = FilePrinterStore(url: url)
        let printers = [
            SavedPrinter(
                id: "p1",
                label: "2801 - Cut Table",
                storeNumber: "2801",
                location: "Cut Table",
                driver: .epos,
                host: "192.168.10.20",
                port: 80
            ),
            SavedPrinter(
                id: "p2",
                label: "2801 - DE Printer",
                storeNumber: "2801",
                location: "DE Printer",
                driver: .escpos,
                host: "192.168.10.21",
                port: 9100
            ),
        ]
        first.save(printers)

        let relaunched = FilePrinterStore(url: url)
        XCTAssertEqual(relaunched.load(), printers)
    }

    func testESCPOSAndEPOSAgainstLoopbackPrinters() async throws {
        let lines = FieldReceipts.testPrintLines(label: "2801 - Cut Table", now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(lines[0], "2801 - Cut Table")
        XCTAssertTrue(lines[1].hasPrefix("Printed "))
        XCTAssertTrue(lines[1].hasSuffix(" CT"))
        XCTAssertEqual(lines[2], "PWR Outlet test")

        let receipt = try FieldReceipts.render(lines: lines, widthDots: 512)
        let tcp = FakeTCPPrinter()
        let tcpPort = try tcp.start()
        defer { tcp.stop() }

        let http = FakeHTTPPrinter()
        let httpPort = try http.start()
        defer { http.stop() }

        let transport = LoopbackPrinterTransport()
        let escpos = SavedPrinter(
            label: "2801 - Cut Table",
            storeNumber: "2801",
            location: "Cut Table",
            driver: .escpos,
            host: "127.0.0.1",
            port: Int(tcpPort),
            widthDots: 512
        )
        let escResult = await PrinterJobSender.send(
            receipt: receipt,
            printer: escpos,
            transport: transport,
            allowLoopback: true
        )
        XCTAssertEqual(escResult, .sentUnconfirmed)
        let captured = try XCTUnwrap(tcp.waitForJob())
        XCTAssertEqual(captured, ESCPOSEncoder.encode(receipt: receipt, cut: true))
        XCTAssertTrue(captured.starts(with: Data([0x1D, 0x76, 0x30])))
        XCTAssertTrue(captured.suffix(4).elementsEqual([0x1D, 0x56, 0x41, 0x03]))
        XCTAssertFalse(ESCPOSEncoder.containsForbiddenCommands(captured))

        let epos = SavedPrinter(
            label: "2801 - Cut Table",
            storeNumber: "2801",
            location: "Cut Table",
            driver: .epos,
            host: "127.0.0.1",
            port: Int(httpPort),
            widthDots: 512
        )
        let eposResult = await PrinterJobSender.send(
            receipt: receipt,
            printer: epos,
            transport: transport,
            allowLoopback: true
        )
        XCTAssertEqual(eposResult, .printed)
        let body = try XCTUnwrap(http.waitForBody())
        let xml = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(xml.contains("<image width=\"512\""))
        XCTAssertTrue(xml.contains("<cut type=\"feed\"/>"))
        XCTAssertTrue(xml.contains(receipt.packedRows.base64EncodedString()))
        XCTAssertEqual(http.lastPath, "/cgi-bin/epos/service.cgi?devid=local_printer")
    }

    func testLoopbackRejectedWithoutTestTransportFlag() async throws {
        let receipt = try FieldReceipts.render(lines: ["PWR Outlet test"], widthDots: 512)
        let printer = SavedPrinter(
            label: "2801 - Cut Table",
            storeNumber: "2801",
            location: "Cut Table",
            driver: .escpos,
            host: "127.0.0.1",
            port: 9100
        )
        let result = await PrinterJobSender.send(
            receipt: receipt,
            printer: printer,
            transport: LoopbackPrinterTransport(),
            allowLoopback: false
        )
        XCTAssertEqual(result, .failed(.hostNotAllowed))
    }
}
