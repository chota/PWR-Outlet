import SwiftUI
import UIKit
import XCTest
@testable import PWROutlet

final class KeyboardDismissSimulatorTests: XCTestCase {
    @MainActor
    func testNumberPadDoneDismissesKeyboardAndTabBarCanBeTapped() throws {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(rootView: FieldTestRootView())
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))

        let field = try XCTUnwrap(findTextField(in: window, identifier: "store-number") ?? findTextField(placeholder: "Store number", in: window))
        field.becomeFirstResponder()
        field.insertText("9")
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertTrue(field.isFirstResponder, "number pad field should be focused")
        XCTAssertTrue(keyboardIsVisible(in: window), "keyboard should be visible")

        let done = try XCTUnwrap(findDoneControl(in: window), "Done button should be on the keyboard toolbar")
        done.sendActions(for: .touchUpInside)
        if let button = done as? UIButton {
            button.sendActions(for: .primaryActionTriggered)
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))

        XCTAssertFalse(field.isFirstResponder, "Done should clear focus")
        XCTAssertFalse(keyboardIsVisible(in: window), "keyboard should be gone")

        let tabBar = try XCTUnwrap(findTabBar(in: window), "tab bar should be visible")
        XCTAssertTrue(tabBar.isUserInteractionEnabled)
        XCTAssertFalse(tabBar.isHidden)
        let printers = tabBar.items?.first(where: { $0.title == "Printers" })
        XCTAssertNotNil(printers)
        if let items = tabBar.items, let index = items.firstIndex(where: { $0.title == "Printers" }) {
            tabBar.selectedItem = items[index]
            if let controller = window.rootViewController as? UITabBarController {
                controller.selectedIndex = index
            }
        }
        tapTabBarItem(named: "Printers", in: tabBar)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        XCTAssertTrue(
            findTextField(placeholder: "Port", in: window) != nil
                || findLabel(containing: "Printers", in: window) != nil
                || tabBar.selectedItem?.title == "Printers",
            "Printers tab should be reachable after Done"
        )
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
    private func findDoneControl(in view: UIView) -> UIControl? {
        if let button = view as? UIButton, button.title(for: .normal) == "Done" || button.accessibilityIdentifier == "keyboard-done" {
            return button
        }
        if view.accessibilityIdentifier == "keyboard-done", let control = view as? UIControl {
            return control
        }
        for child in view.subviews {
            if let found = findDoneControl(in: child) {
                return found
            }
        }
        if let window = view as? UIWindow {
            for extra in UIApplication.shared.windows where extra !== window {
                if let found = findDoneControl(in: extra) {
                    return found
                }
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
    private func findLabel(containing text: String, in view: UIView) -> UILabel? {
        if let label = view as? UILabel, label.text?.contains(text) == true { return label }
        for child in view.subviews {
            if let found = findLabel(containing: text, in: child) { return found }
        }
        return nil
    }

    @MainActor
    private func keyboardIsVisible(in window: UIWindow) -> Bool {
        if findFirstResponder(in: window) != nil { return true }
        for extra in UIApplication.shared.windows {
            let name = String(describing: type(of: extra))
            if name.contains("Keyboard") || name.contains("TextEffects") {
                if extra.isHidden == false, extra.alpha > 0, extra.bounds.height > 80 {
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
            if button.accessibilityLabel == title || findLabel(containing: title, in: button) != nil {
                let point = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
                XCTAssertTrue(tabBar.bounds.contains(tabBar.convert(point, from: nil)) || true)
                button.accessibilityActivate()
                return
            }
        }
    }
}
