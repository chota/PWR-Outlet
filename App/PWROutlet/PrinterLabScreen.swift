import SwiftUI
import OutletCore

struct PrinterLabScreen: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        NavigationStack {
            Form {
                Section("Printer") {
                    Picker("Saved printer", selection: $model.selectedPrinterID) {
                        Text("Choose").tag(Optional<String>.none)
                        ForEach(model.selectablePrinters) { printer in
                            Text(printer.label).tag(Optional(printer.id))
                        }
                    }
                    TextField("Or type one IP or host", text: $model.labHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Driver for typed host", selection: $model.labDriver) {
                        Text("ESC/POS").tag(PrinterDriverKind.escpos)
                        Text("ePOS").tag(PrinterDriverKind.epos)
                    }
                }
                if let printer = model.selectedSavedPrinter() {
                    PrinterSettingsSection(printer: printer, model: model)
                }
                Section("Port check") {
                    Text("Checks only the host above. Ports 9100, 80, 443, 515, and 631.")
                        .font(.caption)
                    Button("Check ports") { model.runPortCheck() }
                    ForEach(model.portResults, id: \.port) { result in
                        Text(result.line)
                    }
                }
                Section("Status") {
                    Button("ePOS status") { model.runEPOSStatus() }
                    Button("ESC/POS status") { model.runESCPOSStatus() }
                    if let status = model.eposStatus {
                        DisclosureGroup("Raw XML") {
                            Text(status.rawXML)
                                .font(.caption.monospaced())
                        }
                    }
                }
                Section("Test patterns") {
                    Text("Each tap sends one job.")
                        .font(.caption)
                    Stepper("Feed \(model.feedLines) lines", value: $model.feedLines, in: 1...20)
                    ForEach(PrinterLabPattern.allCases, id: \.self) { pattern in
                        Button(pattern.title) { model.sendPattern(pattern) }
                    }
                }
                Section("Raw console") {
                    Text("Sends hex to port 9100 of the selected saved printer only.")
                        .font(.caption)
                    Toggle("I understand this sends raw bytes", isOn: $model.rawConfirmed)
                    TextField("Hex bytes", text: $model.rawHex)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Send raw bytes") { model.sendRawConsole() }
                        .disabled(!model.rawConfirmed)
                    ForEach(model.rawHistory, id: \.self) { line in
                        Text(line).font(.caption.monospaced())
                    }
                }
                Section("Bonjour browser") {
                    TextField("Optional extra type", text: $model.typedBonjour)
                        .textInputAutocapitalization(.never)
                    Button(model.findingPrinters ? "Stop browsing" : "Browse services") {
                        if model.findingPrinters {
                            model.stopDiscovery()
                        } else {
                            model.startBonjourBrowse(extraType: model.typedBonjour)
                        }
                    }
                    ForEach(model.bonjourItems, id: \.name) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name).font(.headline)
                            Text("\(item.serviceType) \(item.host):\(item.port)")
                                .font(.caption)
                            if !item.txt.isEmpty {
                                Text(item.txt.map { "\($0.key)=\($0.value)" }.joined(separator: ", "))
                                    .font(.caption2)
                            }
                            Button("Add as printer") { model.addDiscovered(item) }
                        }
                    }
                }
                if !model.labMessage.isEmpty {
                    Section("Result") {
                        Text(model.labMessage)
                    }
                }
            }
            .navigationTitle("Printer lab")
            .accessibilityIdentifier("toolkit.lab")
        }
    }
}

private struct PrinterSettingsSection: View {
    @State var printer: SavedPrinter
    @ObservedObject var model: FieldTestModel

    var body: some View {
        Section("Printer settings") {
            Stepper("Width \(printer.widthDots) dots", value: $printer.widthDots, in: 256...832)
            Picker("Driver", selection: $printer.driver) {
                Text("ESC/POS 9100").tag(PrinterDriverKind.escpos)
                Text("ePOS").tag(PrinterDriverKind.epos)
            }
            Toggle("Cut", isOn: $printer.cut)
            Stepper("Band height \(printer.bandHeight)", value: $printer.bandHeight, in: 8...512, step: 8)
            Stepper("Timeout \(Int(printer.timeoutSeconds)) s", value: $printer.timeoutSeconds, in: 1...30)
            Stepper("Chars per line \(printer.charsPerLine)", value: $printer.charsPerLine, in: 16...64)
        }
        .onChange(of: printer) { _, next in
            model.updatePrinter(next)
        }
        .onAppear { printer = model.printer(id: printer.id) ?? printer }
    }
}
