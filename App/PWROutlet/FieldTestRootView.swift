import SwiftUI
import OutletCore
import UIKit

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
        .background(ShakeCatcher())
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("pwroutlet.deviceDidShake")
}

struct ShakeCatcher: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ShakeController {
        ShakeController()
    }

    func updateUIViewController(_ uiViewController: ShakeController, context: Context) {}
}

final class ShakeController: UIViewController {
    override var canBecomeFirstResponder: Bool { true }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
    }

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }
}
