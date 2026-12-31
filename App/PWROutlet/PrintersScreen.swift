import SwiftUI
import OutletCore

struct PrintersScreen: View {
    @ObservedObject var model: FieldTestModel
    @State private var host = ""
    @State private var port = "9100"

    var body: some View {
        NavigationStack {
            Form {
                Section("Find") {
                    Button(model.findingPrinters ? "Stop looking" : "Find printers") {
                        if model.findingPrinters {
                            model.stopDiscovery()
                        } else {
                            model.startDiscovery()
                        }
                    }
                    ForEach(model.discovered, id: \.host) { item in
                        Button("Add \(item.name) (\(item.host):\(item.port))") {
                            model.addDiscovered(item)
                        }
                    }
                }
                Section("Add by address") {
                    TextField("IP or host", text: $host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port", text: $port)
                        .keyboardType(.numberPad)
                    Button("Save printer") {
                        model.addManual(host: host, portText: port)
                    }
                }
                Section("Saved printers") {
                    ForEach(model.printers) { printer in
                        PrinterRow(printer: printer, model: model)
                    }
                }
                Section("Print stats") {
                    Picker("Printer", selection: $model.selectedPrinterID) {
                        Text("Choose").tag(Optional<String>.none)
                        ForEach(model.printers) { printer in
                            Text(printer.label).tag(Optional(printer.id))
                        }
                    }
                    Button("Print stats") {
                        model.printStats()
                    }
                }
                if !model.printerMessage.isEmpty {
                    Section {
                        Text(model.printerMessage)
                    }
                }
            }
            .navigationTitle("Printers")
            .onDisappear { model.stopDiscovery() }
        }
    }
}

private struct PrinterRow: View {
    @State var printer: SavedPrinter
    @ObservedObject var model: FieldTestModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Label", text: $printer.label)
                .onChange(of: printer.label) { _, _ in
                    printer.labelEdited = true
                    model.updatePrinter(printer)
                }
            Picker("Location", selection: $printer.location) {
                ForEach(PrinterLocation.choices, id: \.self) { choice in
                    Text(choice).tag(choice)
                }
            }
            .onChange(of: printer.location) { _, location in
                if !printer.labelEdited {
                    printer.label = PrinterLocation.automaticLabel(
                        storeNumber: printer.storeNumber,
                        location: location
                    )
                }
                model.updatePrinter(printer)
            }
            Text("\(printer.host):\(printer.port) · \(printer.model) · \(printer.widthDots) dots")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Test print") {
                model.testPrint(printer)
            }
        }
        .onAppear { printer = model.printers.first(where: { $0.id == printer.id }) ?? printer }
    }
}
