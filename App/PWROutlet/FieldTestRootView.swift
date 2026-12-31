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
            ReceiptPreviewView(model: model)
                .tabItem { Label("Preview", systemImage: "doc") }
            SettingsScreen(model: model)
                .tabItem { Label("Settings", systemImage: "gear") }
                .accessibilityIdentifier("tab-settings")
        }
        .onAppear { model.start() }
    }
}
