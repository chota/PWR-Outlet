import SwiftUI
import UIKit
import OutletCore

struct NetworkCheckScreen: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        NavigationStack {
            Form {
                Section("Phone") {
                    Text("Connection: \(model.networkSnapshot.pathLabel)")
                    Text("Wi-Fi IP: \(model.networkSnapshot.wifiIP)")
                    Text("Subnet mask: \(model.networkSnapshot.subnetMask)")
                    Text("Router: \(model.networkSnapshot.router)")
                    Text("Local network: \(model.networkSnapshot.localNetwork)")
                    Button("Refresh network") { model.refreshNetwork() }
                    Button("Check local network") { model.checkLocalNetwork() }
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                Section("Reachability") {
                    Button("Check PWR and store lookup") { model.runHTTPSChecks() }
                    if !model.httpsMessage.isEmpty {
                        Text(model.httpsMessage)
                    }
                }
                Section("Printer") {
                    Button("TCP latency, 10 tries") { model.runPrinterLatency() }
                    if !model.latencyMessage.isEmpty {
                        Text(model.latencyMessage)
                    }
                    Button("Same network?") { model.labMessage = model.sameNetworkHint() }
                    Text(model.sameNetworkHint())
                }
            }
            .navigationTitle("Network")
            .accessibilityIdentifier("toolkit.network")
            .onAppear { model.refreshNetwork() }
        }
    }
}
