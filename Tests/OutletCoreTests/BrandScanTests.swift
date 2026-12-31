import Foundation
import XCTest
@testable import OutletCore

final class BrandScanTests: XCTestCase {
    func testRenderedTextAndAppStringsPassBrandScan() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let script = root.appendingPathComponent("scripts/brand_scan.sh")
        XCTAssertTrue(FileManager.default.fileExists(atPath: script.path))

        let scanRoot = FileManager.default.temporaryDirectory.appendingPathComponent("pwroutlet-brand-scan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scanRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scanRoot) }

        let lines = P1Callout.receiptLines(try FixtureSupport.calloutInput())
        let rendered = lines.joined(separator: "\n")
        try rendered.write(to: scanRoot.appendingPathComponent("rendered.txt"), atomically: true, encoding: .utf8)

        let rush = try FixtureSupport.mutatedInput { object in
            object["rush_de"] = ["readable": true, "rack_waiting": 2]
        }
        try P1Callout.render(rush).text.write(to: scanRoot.appendingPathComponent("rush.txt"), atomically: true, encoding: .utf8)

        let appStrings = """
        PWR Outlet
        Receipt preview
        Width
        2801
        """
        try appStrings.write(to: scanRoot.appendingPathComponent("app.strings"), atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path, scanRoot.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertEqual(process.terminationStatus, 0, output)

        XCTAssertFalse(rendered.lowercased().contains("manager"))

        for folder in ["Sources", "App"] {
            let scan = Process()
            scan.executableURL = URL(fileURLWithPath: "/bin/bash")
            scan.arguments = [script.path, root.appendingPathComponent(folder).path]
            let scanPipe = Pipe()
            scan.standardOutput = scanPipe
            scan.standardError = scanPipe
            try scan.run()
            scan.waitUntilExit()
            let scanOutput = String(data: scanPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            XCTAssertEqual(scan.terminationStatus, 0, scanOutput)
        }
    }
}
