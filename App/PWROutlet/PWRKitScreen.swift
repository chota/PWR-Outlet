import SwiftUI
import OutletCore

struct PWRKitScreen: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        Form {
            Section("Session") {
                Text(model.pwrUserLabel)
                Text("Sign-in: \(model.signInState)")
                if model.signingIn {
                    ProgressView()
                        .accessibilityIdentifier("toolkit-pwr-sign-in-progress")
                }
                Text(model.pwrStatus)
                    .accessibilityIdentifier("toolkit-pwr-sign-in-status")
                Text(model.pickedStore.map { "Store \($0)" } ?? "Pick a store first")
                if model.accessibleStores.isEmpty {
                    Text("No store list yet.")
                } else {
                    Text("Stores this login can see: \(model.accessibleStores.joined(separator: ", "))")
                }
                ForEach(model.cookieLines, id: \.self) { line in
                    Text(line).font(.caption)
                }
                Button("Refresh session") { model.refreshPWRKit() }
                Button("Clear PWR session") { model.clearPWRSession() }
                Button("Copy URL") { model.copyPWRURL() }
            }
            Section("Reader") {
                Button("Show what the reader sees") { model.showReaderSees() }
                Button("Reload Sales") { model.readPWR() }
                    .disabled(!model.canReadSales)
                ForEach(model.readerSeesLines, id: \.self) { line in
                    Text(line).font(.caption)
                }
            }
            if !model.kitMessage.isEmpty {
                Section {
                    Text(model.kitMessage)
                }
            }
        }
        .navigationTitle("PWR kit")
        .accessibilityIdentifier("toolkit.pwr")
    }
}

struct DebugSnapshotPane: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        Form {
            Text("Debug only. The outline stays on this phone and is never shown in the normal flow.")
                .font(.caption)
            Button("Save page outline") { model.snapshotPage() }
            if !model.lastSnapshotOutline.isEmpty {
                Text(model.lastSnapshotOutline)
                    .font(.caption.monospaced())
            }
            if !model.kitMessage.isEmpty {
                Text(model.kitMessage)
            }
        }
        .navigationTitle("Debug snapshot")
        .accessibilityIdentifier("toolkit.debug-snapshot")
    }
}
