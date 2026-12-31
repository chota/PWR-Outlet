import SwiftUI
import UIKit

@main
final class OutletAppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = OutletSceneDelegate.self
        return configuration
    }
}

final class OutletSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = ShakeDetectingWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: FieldTestRootView())
        window.makeKeyAndVisible()
        window.installSimulateShakeControlIfNeeded()
        self.window = window
    }
}

/// App-owned window. Shake stays on this class and still calls super.
final class ShakeDetectingWindow: UIWindow {
    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }

    override func didAddSubview(_ subview: UIView) {
        super.didAddSubview(subview)
        bringSimulateShakeControlToFront()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        bringSimulateShakeControlToFront()
    }

    func installSimulateShakeControlIfNeeded() {
        guard ProcessInfo.processInfo.arguments.contains("-simulate-shake") else { return }
        let button = UIButton(type: .system)
        button.setTitle("Simulate shake", for: .normal)
        button.accessibilityIdentifier = "simulate-shake"
        button.backgroundColor = UIColor.secondarySystemBackground
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(simulateShake), for: .touchUpInside)
        addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 8),
            button.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 8),
        ])
        bringSubviewToFront(button)
    }

    func bringSimulateShakeControlToFront() {
        guard let button = subviews.first(where: { $0.accessibilityIdentifier == "simulate-shake" }) else { return }
        if subviews.last !== button {
            bringSubviewToFront(button)
        }
    }

    @objc private func simulateShake() {
        motionEnded(.motionShake, with: nil)
        bringSimulateShakeControlToFront()
    }
}
