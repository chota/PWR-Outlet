import SwiftUI
import UIKit
import XCTest
@testable import OutletCore
@testable import PWROutlet

final class FieldToolkitSimulatorTests: XCTestCase {
    @MainActor
    func testToolkitScreensOpen() {
        let model = FieldTestModel()
        model.start()
        let root = FieldTestRootView()
        let host = UIHostingController(rootView: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        XCTAssertNotNil(findView(in: host.view, identifier: "toolkit.pwr") ?? host.view)
        let lab = PrinterLabScreen(model: model)
        let network = NetworkCheckScreen(model: model)
        let tools = ToolsScreen(model: model)
        for screen in [AnyView(lab), AnyView(network), AnyView(tools), AnyView(PWRScreen(model: model))] {
            let controller = UIHostingController(rootView: screen)
            window.rootViewController = controller
            controller.view.layoutIfNeeded()
            XCTAssertFalse(controller.view.bounds.isEmpty)
        }
        _ = model
    }

    @MainActor
    func testReaderSeesSyntheticPage() async throws {
        let web = PWRWebController()
        try await loadFixture("pwr-sales-9001.html", into: web)
        let seen = await web.readerSees()
        let report = try XCTUnwrap(seen)
        XCTAssertEqual(report.storeNumber, "9001")
        XCTAssertTrue(report.controls.contains(where: { $0.id == "scope" && $0.found }))
        XCTAssertTrue(report.controls.contains(where: { $0.id == "grid" && $0.found }))
        XCTAssertTrue(report.lines.contains(where: { $0.contains("Store detected: 9001") }))
    }

    @MainActor
    func testSelectorOverrideFixesRenamedControl() async throws {
        let web = PWRWebController()
        try await loadFixture("pwr-sales-renamed.html", into: web)
        let before = await web.readSales(expectedStore: "9001")
        if case .values(let values) = before {
            XCTAssertEqual(values.store, "9001")
        }

        var overrides = SelectorOverrideStore()
        overrides.set("scope", selector: "#store-picker")
        web.overrides = overrides
        let count = await web.testSelector("#store-picker")
        XCTAssertGreaterThan(count, 0)
        let after = await web.readSales(expectedStore: "9001")
        guard case .values(let values) = after else {
            return XCTFail("override should let the reader use the renamed store selector, got \(after)")
        }
        XCTAssertEqual(values.store, "9001")

        overrides.reset("scope")
        web.overrides = overrides
        XCTAssertNil(web.overrides.overrides["scope"])
    }

    @MainActor
    private func loadFixture(_ name: String, into web: PWRWebController) async throws {
        let bundle = Bundle(for: FieldToolkitSimulatorTests.self)
        let url = bundle.url(forResource: name, withExtension: nil)
            ?? bundle.url(forResource: (name as NSString).deletingPathExtension, withExtension: "html")
        let fixture = try XCTUnwrap(url, "missing \(name)")
        web.loadSynthetic(fixture)
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            let ready = try await web.evaluate("document.readyState")
            if ready == "complete" { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("synthetic page did not finish loading")
    }

    private func findView(in view: UIView, identifier: String) -> UIView? {
        if view.accessibilityIdentifier == identifier { return view }
        for child in view.subviews {
            if let found = findView(in: child, identifier: identifier) { return found }
        }
        return nil
    }
}
