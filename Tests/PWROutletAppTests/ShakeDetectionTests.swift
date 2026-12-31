import UIKit
import XCTest
@testable import PWROutlet

final class ShakeDetectionTests: XCTestCase {
    func testWindowSceneAndPlainResponderHaveNoOutletSelector() {
        let outletSelectors = [
            "outletMotionEnded:with:",
            "outletMotionEnded:",
        ]
        for name in outletSelectors {
            let selector = NSSelectorFromString(name)
            XCTAssertFalse(
                UIWindowScene.instancesRespond(to: selector),
                "UIWindowScene must not respond to \(name)"
            )
            XCTAssertFalse(
                UIResponder().responds(to: selector),
                "A plain UIResponder must not respond to \(name)"
            )
        }
        XCTAssertTrue(UIWindow.instancesRespond(to: #selector(UIResponder.motionEnded(_:with:))))
        XCTAssertTrue(ShakeDetectingWindow.instancesRespond(to: #selector(UIResponder.motionEnded(_:with:))))
    }

    @MainActor
    func testShakeWindowCallsSuperAndPostsShake() {
        let window = ShakeDetectingWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let expectation = expectation(forNotification: .deviceDidShake, object: nil)
        window.motionEnded(.motionShake, with: nil)
        wait(for: [expectation], timeout: 1)
    }

    @MainActor
    func testReporterPresenterFindsPresentedSheet() {
        let root = UIViewController()
        let sheet = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = root
        window.makeKeyAndVisible()
        root.present(sheet, animated: false)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertTrue(ReporterPresenter.topmostViewController(from: root) === sheet)
        sheet.dismiss(animated: false)
    }
}
