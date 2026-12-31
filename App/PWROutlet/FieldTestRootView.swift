import SwiftUI
import OutletCore
import UIKit
import ObjectiveC

struct FieldTestRootView: View {
    @StateObject private var model = FieldTestModel.forLaunch()

    var body: some View {
        TabView {
            StoreScreen(model: model)
                .tabItem { Label("Store", systemImage: "location") }
                .accessibilityIdentifier("tab-store")
            PrintersScreen(model: model)
                .tabItem { Label("Printers", systemImage: "printer") }
                .accessibilityIdentifier("tab-printers")
            ReportsScreen(model: model)
                .tabItem { Label("Reports", systemImage: "doc.text") }
                .accessibilityIdentifier("tab-reports")
            TapeScreen(model: model)
                .tabItem { Label("Tape", systemImage: "scroll") }
                .accessibilityIdentifier("tab-tape")
            PrinterLabScreen(model: model)
                .tabItem { Label("Lab", systemImage: "wrench") }
                .accessibilityIdentifier("tab-lab")
            NetworkCheckScreen(model: model)
                .tabItem { Label("Network", systemImage: "wifi") }
                .accessibilityIdentifier("tab-network")
            ToolsScreen(model: model)
                .tabItem { Label("Tools", systemImage: "gear") }
                .accessibilityIdentifier("tab-tools")
            SettingsScreen(model: model)
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .accessibilityIdentifier("tab-settings")
        }
        .onAppear { model.start() }
        .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
            model.showReporter = true
        }
        .sheet(isPresented: $model.showReporter) {
            ReporterSheet(model: model)
        }
        .background(ShakeWindowHook())
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("pwroutlet.deviceDidShake")
}

/// Installs shake detection without changing the window class and without
/// making any view first responder.
struct ShakeWindowHook: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            guard uiView.window != nil else { return }
            ShakeDetector.install()
        }
    }
}

enum ShakeDetector {
    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true
        let originalSelector = #selector(UIResponder.motionEnded(_:with:))
        let replacementSelector = #selector(UIWindow.outletMotionEnded(_:with:))
        guard
            let original = class_getInstanceMethod(UIWindow.self, originalSelector),
            let replacement = class_getInstanceMethod(UIWindow.self, replacementSelector)
        else { return }
        method_exchangeImplementations(original, replacement)
    }
}

extension UIWindow {
    @objc func outletMotionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        outletMotionEnded(motion, with: event)
    }
}
