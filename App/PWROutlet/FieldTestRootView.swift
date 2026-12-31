import SwiftUI
import OutletCore

struct FieldTestRootView: View {
    @StateObject private var model = FieldTestModel()

    var body: some View {
        TabView {
            StoreScreen(model: model)
                .tabItem { Label("Store", systemImage: "location") }
            PWRScreen(model: model)
                .tabItem { Label("PWR", systemImage: "globe") }
            PrintersScreen(model: model)
                .tabItem { Label("Printers", systemImage: "printer") }
            ReceiptPreviewView(model: model)
                .tabItem { Label("Preview", systemImage: "doc") }
        }
        .onAppear { model.start() }
    }
}
