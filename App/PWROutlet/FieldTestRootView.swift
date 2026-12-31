import SwiftUI
import OutletCore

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
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("pwroutlet.deviceDidShake")
}
