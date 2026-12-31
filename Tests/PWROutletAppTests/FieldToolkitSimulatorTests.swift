import SwiftUI
import UIKit
import XCTest
@testable import OutletCore
@testable import PWROutlet

final class FieldToolkitSimulatorTests: XCTestCase {
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 60
    }

    @MainActor
    func testToolkitScreensOpen() {
        let model = FieldTestModel(credentials: MemoryCredentialStore())
        model.start()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let screens: [AnyView] = [
            AnyView(FieldTestRootView()),
            AnyView(PrinterLabScreen(model: model)),
            AnyView(TapeScreen(model: model)),
            AnyView(NetworkCheckScreen(model: model)),
            AnyView(ToolsScreen(model: model)),
            AnyView(PWRKitScreen(model: model)),
            AnyView(SettingsScreen(model: model)),
        ]
        for screen in screens {
            let controller = UIHostingController(rootView: screen)
            window.rootViewController = controller
            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            XCTAssertFalse(controller.view.bounds.isEmpty)
            XCTAssertFalse(containsWebView(controller.view), "toolkit screens must not show a web view")
        }
    }

    @MainActor
    func testTapeOnlyPrintShowsEntry() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tape-sim-\(UUID().uuidString)", isDirectory: true)
        let model = FieldTestModel(credentials: MemoryCredentialStore(), tapeFolder: folder)
        model.start()
        model.clearTape()
        model.selectedPrinterID = TapeOnlyPrinter.id
        model.testPrint(model.tapeOnlyPrinter())
        let finishBy = Date().addingTimeInterval(8)
        while model.tapeEntries.isEmpty && Date() < finishBy {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let entry = try XCTUnwrap(model.tapeEntries.last)
        XCTAssertEqual(entry.status, .tapeOnly)
        XCTAssertEqual(entry.printerLabel, "Tape only")
        XCTAssertEqual(entry.packedRows.isEmpty, false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let host = UIHostingController(rootView: TapeScreen(model: model))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        XCTAssertFalse(host.view.bounds.isEmpty)
        XCTAssertEqual(model.tapeEntries.count, 1)
    }

    @MainActor
    func testSaveReportProducesShareURLAndRequestsShareSheet() throws {
        let model = FieldTestModel(credentials: MemoryCredentialStore())
        model.start()
        model.showReporter = true
        model.saveAndShareReport(
            title: "Share check",
            note: "Need a share sheet",
            includeScreenshot: false,
            screenshot: nil,
            extras: []
        )
        XCTAssertEqual(model.reporterSaveMessage, "Saved. Also in Tools > Reports.")
        XCTAssertNotNil(model.reporterShareURL)
        XCTAssertTrue(model.showReporter, "reporter stays open until the share sheet closes")
        let saved = try XCTUnwrap(model.reports.first)
        XCTAssertNotNil(model.shareReport(saved), "Reports row share should return a bundle URL")
        model.finishReporterShare()
        XCTAssertFalse(model.showReporter)
        XCTAssertNil(model.reporterShareURL)
    }

    func testBuildStampIsNotAHardcodedLiteral() {
        XCTAssertNotEqual(BuildStamp.commit, "c6febb47")
        XCTAssertNotEqual(BuildStamp.commit, "c6febb478b8f21c29590c6cc289164dc52d3c50e")
        XCTAssertFalse(BuildStamp.commit.isEmpty)
        let report = ProblemReport(title: "Stamp check", note: "Build stamp", commit: BuildStamp.commit)
        let zip = ReportBundle.zip(report: report, logText: "ready", screenshot: nil, extras: [])
        let markdown = String(decoding: ZipStore.list(zip).first(where: { $0.path == "report.md" })!.data, as: UTF8.self)
        XCTAssertTrue(markdown.contains("- Commit: \(BuildStamp.commit)"))
        XCTAssertFalse(markdown.contains("c6febb47"))
    }

    func testReaderSeesSyntheticPage() throws {
        let html = try fixture("pwr-sales-9001.html")
        let report = ReaderSees.inspect(html: html, overrides: SelectorOverrideStore())
        XCTAssertEqual(report.storeNumber, "9001")
        XCTAssertTrue(report.controls.contains(where: { $0.id == "scope" && $0.found }))
        XCTAssertTrue(report.controls.contains(where: { $0.id == "grid" && $0.found }))
        XCTAssertTrue(report.lines.contains(where: { $0.contains("Store detected: 9001") }))
    }

    func testSelectorOverrideFixesRenamedControl() throws {
        let html = try fixture("pwr-sales-renamed.html")
        var overrides = SelectorOverrideStore()
        let scope = AppendixNCatalog.readerControls.first(where: { $0.id == "scope" })!
        XCTAssertEqual(overrides.matchCount(control: scope, html: html), 0)
        overrides.set("scope", selector: "#store-picker")
        XCTAssertGreaterThan(overrides.matchCount(control: scope, html: html), 0)
        overrides.reset("scope")
        XCTAssertNil(overrides.overrides["scope"])
    }

    private func fixture(_ name: String) throws -> String {
        let bundle = Bundle(for: FieldToolkitSimulatorTests.self)
        let url = try XCTUnwrap(
            bundle.url(forResource: name, withExtension: nil)
                ?? bundle.url(forResource: (name as NSString).deletingPathExtension, withExtension: "html")
        )
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func containsWebView(_ view: UIView) -> Bool {
        let typeName = String(describing: type(of: view))
        if typeName.contains("WKWebView") || typeName.contains("WKContent") {
            return true
        }
        return view.subviews.contains { containsWebView($0) }
    }
}
