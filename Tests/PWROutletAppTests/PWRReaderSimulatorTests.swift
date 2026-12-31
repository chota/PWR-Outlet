import SwiftUI
import UIKit
import XCTest
@testable import OutletCore
@testable import PWROutlet

final class PWRReaderSimulatorTests: XCTestCase {
    @MainActor
    func testReadSalesDisabledWhileReadIsRunning() async throws {
        let model = FieldTestModel(credentials: MemoryCredentialStore())
        model.useStoreForTesting("9001")
        XCTAssertFalse(model.readingPWR)
        model.readPWR()
        XCTAssertTrue(model.readingPWR, "Read Sales should disable while a read is running")
        let finishBy = Date().addingTimeInterval(8)
        while model.readingPWR && Date() < finishBy {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertFalse(model.readingPWR, "Read Sales should enable after the read finishes")
    }

    @MainActor
    func testNoVisibleWKWebViewOnNormalScreens() {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(rootView: FieldTestRootView())
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertFalse(containsWebView(window), "normal screens must not show a web view")
    }

    @MainActor
    private func containsWebView(_ view: UIView) -> Bool {
        let name = String(describing: type(of: view))
        if name.contains("WKWebView") || name.contains("WKContent") {
            return true
        }
        return view.subviews.contains { containsWebView($0) }
    }
}
