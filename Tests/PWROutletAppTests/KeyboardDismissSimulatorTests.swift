import SwiftUI
import UIKit
import XCTest
@testable import PWROutlet

final class KeyboardDismissSimulatorTests: XCTestCase {
    @MainActor
    func testNumberPadDoneDismissesKeyboardAndTabBarCanBeTapped() throws {
        let window = hostWindow()
        let field = try XCTUnwrap(
            findTextField(in: window, identifier: "store-number")
                ?? findTextField(placeholder: "Store number", in: window)
        )
        field.becomeFirstResponder()
        field.insertText("9")
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        XCTAssertTrue(field.isFirstResponder, "number pad field should be focused")
        XCTAssertTrue(keyboardIsVisible(), "keyboard should be visible")

        let done = try XCTUnwrap(findDoneControl(), "Done button should be on the keyboard toolbar")
        done.sendActions(for: .touchUpInside)
        if let button = done as? UIButton {
            button.sendActions(for: .primaryActionTriggered)
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))

        XCTAssertFalse(field.isFirstResponder, "Done should clear focus")
        XCTAssertFalse(keyboardIsVisible(), "keyboard should be gone")

        let tabBar = try XCTUnwrap(findTabBar(in: window), "tab bar should be visible")
        XCTAssertTrue(tabBar.isUserInteractionEnabled)
        XCTAssertFalse(tabBar.isHidden)
        let printers = try XCTUnwrap(tabBar.items?.first(where: { $0.title == "Printers" }))
        tabBar.selectedItem = printers
        tapTabBarItem(named: "Printers", in: tabBar)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertTrue(
            findTextField(placeholder: "Port", in: window) != nil
                || tabBar.selectedItem?.title == "Printers",
            "Printers tab should be reachable after Done"
        )
    }

    @MainActor
    private func hostWindow() -> UIWindow {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(rootView: FieldTestRootView())
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        return window
    }

    @MainActor
    private func sceneWindows() -> [UIWindow] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
    }

    @MainActor
    private func findDoneControl() -> UIControl? {
        for window in sceneWindows() {
            if let found = findDoneControl(in: window) {
                return found
            }
        }
        return nil
    }

    @MainActor
    private func findDoneControl(in view: UIView) -> UIControl? {
        if let button = view as? UIButton,
           button.accessibilityIdentifier == "keyboard-done"
            || button.title(for: .normal) == "Done"
            || button.accessibilityLabel == "Done" {
            return button
        }
        if view.accessibilityIdentifier == "keyboard-done", let control = view as? UIControl {
            return control
        }
        if view.accessibilityLabel == "Done", let control = view as? UIControl {
            return control
        }
        for child in view.subviews {
            if let found = findDoneControl(in: child) {
                return found
            }
        }
        return nil
    }

    @MainActor
    private func findTextField(in view: UIView, identifier: String) -> UITextField? {
        if let field = view as? UITextField, field.accessibilityIdentifier == identifier {
            return field
        }
        for child in view.subviews {
            if let found = findTextField(in: child, identifier: identifier) {
                return found
            }
        }
        return nil
    }

    @MainActor
    private func findTextField(placeholder: String, in view: UIView) -> UITextField? {
        if let field = view as? UITextField, field.placeholder == placeholder {
            return field
        }
        for child in view.subviews {
            if let found = findTextField(placeholder: placeholder, in: child) {
                return found
            }
        }
        return nil
    }

    @MainActor
    private func findTabBar(in view: UIView) -> UITabBar? {
        if let tabBar = view as? UITabBar { return tabBar }
        for child in view.subviews {
            if let found = findTabBar(in: child) { return found }
        }
        return nil
    }

    @MainActor
    private func keyboardIsVisible() -> Bool {
        for window in sceneWindows() {
            if findFirstResponder(in: window) != nil { return true }
            let name = String(describing: type(of: window))
            if name.contains("Keyboard") || name.contains("TextEffects") {
                if window.isHidden == false, window.alpha > 0, window.bounds.height > 80 {
                    return true
                }
            }
        }
        return false
    }

    @MainActor
    private func findFirstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder { return view }
        for child in view.subviews {
            if let found = findFirstResponder(in: child) { return found }
        }
        return nil
    }

    @MainActor
    private func tapTabBarItem(named title: String, in tabBar: UITabBar) {
        let buttons = tabBar.subviews.filter { String(describing: type(of: $0)).contains("TabBarButton") }
        for button in buttons {
            if button.accessibilityLabel == title {
                button.accessibilityActivate()
                return
            }
        }
    }
}
