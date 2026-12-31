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
}
