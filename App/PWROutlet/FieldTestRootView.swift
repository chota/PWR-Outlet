import SwiftUI
import OutletCore
import UIKit
import ObjectiveC

struct FieldTestRootView: View {
    @StateObject private var model = FieldTestModel()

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
            NetworkCheckScreen(model: model)
                .tabItem { Label("Network", systemImage: "wifi") }
            ToolsScreen(model: model)
                .tabItem { Label("Tools", systemImage: "gear") }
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

/// Installs shake detection on the existing window. No view becomes first responder.
struct ShakeWindowHook: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            ShakeWindow.install(on: uiView.window)
        }
    }
}

final class ShakeWindow: UIWindow {
    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }

    static func install(on window: UIWindow?) {
        guard let window else { return }
        if object_getClass(window) != ShakeWindow.self {
            object_setClass(window, ShakeWindow.self)
        }
    }
}
