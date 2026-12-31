import SwiftUI
import UIKit
import XCTest
@testable import OutletCore
@testable import PWROutlet

final class FieldToolkitSimulatorTests: XCTestCase {
    @MainActor
    func testToolkitScreensOpen() {
        let model = FieldTestModel(credentials: MemoryCredentialStore())
        model.start()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let screens: [AnyView] = [
            AnyView(FieldTestRootView()),
            AnyView(PrinterLabScreen(model: model)),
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
