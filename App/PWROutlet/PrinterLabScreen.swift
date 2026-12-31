import SwiftUI
import OutletCore

struct PrinterLabScreen: View {
    @ObservedObject var model: FieldTestModel
    @FocusState private var focusedField: Field?

    enum Field: Hashable {
        case host
        case port
        case width
        case bandHeight
        case timeout
        case charsPerLine
        case hex
        case bonjour
    }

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
                        .focused($focusedField, equals: .host)
                    TextField("Port", text: $model.labPort)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .port)
                        .accessibilityIdentifier("lab-port")
                    Picker("Driver for typed host", selection: $model.labDriver) {
                        Text("ESC/POS").tag(PrinterDriverKind.escpos)
                        Text("ePOS").tag(PrinterDriverKind.epos)
                    }
                }
                if let printer = model.selectedSavedPrinter() {
                    PrinterSettingsSection(
                        printer: printer,
                        model: model,
                        focusedField: $focusedField
                    )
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
                        .focused($focusedField, equals: .hex)
                    Button("Send raw bytes") { model.sendRawConsole() }
                        .disabled(!model.rawConfirmed)
                    ForEach(model.rawHistory, id: \.self) { line in
                        Text(line).font(.caption.monospaced())
                    }
                }
                Section("Bonjour browser") {
                    TextField("Optional extra type", text: $model.typedBonjour)
                        .textInputAutocapitalization(.never)
                        .focused($focusedField, equals: .bonjour)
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
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnOutsideTap($focusedField)
            .navigationTitle("Printer lab")
            .accessibilityIdentifier("toolkit.lab")
        }
        .keyboardDoneToolbar($focusedField, fallbackWhenNumberPadFocused: numberPadFocused)
    }

    private var numberPadFocused: Bool {
        switch focusedField {
        case .port, .width, .bandHeight, .timeout, .charsPerLine:
            return true
        default:
            return false
        }
    }
}

private struct PrinterSettingsSection: View {
    @State var printer: SavedPrinter
    @ObservedObject var model: FieldTestModel
    var focusedField: FocusState<PrinterLabScreen.Field?>.Binding
    @State private var widthText = ""
    @State private var bandText = ""
    @State private var timeoutText = ""
    @State private var charsText = ""

    var body: some View {
        Section("Printer settings") {
            TextField("Width", text: $widthText)
                .keyboardType(.numberPad)
                .focused(focusedField, equals: .width)
                .accessibilityIdentifier("lab-width")
                .onChange(of: widthText) { _, text in
                    guard let width = Int(text), (256...832).contains(width) else { return }
                    printer.widthDots = width
                    model.updatePrinter(printer)
                }
            Picker("Driver", selection: $printer.driver) {
                Text("ESC/POS 9100").tag(PrinterDriverKind.escpos)
                Text("ePOS").tag(PrinterDriverKind.epos)
            }
            Toggle("Cut", isOn: $printer.cut)
            TextField("Band height", text: $bandText)
                .keyboardType(.numberPad)
                .focused(focusedField, equals: .bandHeight)
                .accessibilityIdentifier("lab-band-height")
                .onChange(of: bandText) { _, text in
                    guard let band = Int(text), band >= 8 else { return }
                    printer.bandHeight = band
                    model.updatePrinter(printer)
                }
            TextField("Timeout", text: $timeoutText)
                .keyboardType(.numberPad)
                .focused(focusedField, equals: .timeout)
                .accessibilityIdentifier("lab-timeout")
                .onChange(of: timeoutText) { _, text in
                    guard let timeout = Int(text), timeout > 0 else { return }
                    printer.timeoutSeconds = Double(timeout)
                    model.updatePrinter(printer)
                }
            TextField("Chars per line", text: $charsText)
                .keyboardType(.numberPad)
                .focused(focusedField, equals: .charsPerLine)
                .accessibilityIdentifier("lab-chars")
                .onChange(of: charsText) { _, text in
                    guard let chars = Int(text), chars > 0 else { return }
                    printer.charsPerLine = chars
                    model.updatePrinter(printer)
                }
        }
        .onChange(of: printer.driver) { _, _ in
            model.updatePrinter(printer)
        }
        .onChange(of: printer.cut) { _, _ in
            model.updatePrinter(printer)
        }
        .onAppear { syncFromPrinter() }
        .onChange(of: model.selectedPrinterID) { _, _ in
            syncFromPrinter()
        }
    }

    private func syncFromPrinter() {
        printer = model.printer(id: printer.id) ?? printer
        widthText = String(printer.widthDots)
        bandText = String(printer.bandHeight)
        timeoutText = String(Int(printer.timeoutSeconds))
        charsText = String(printer.charsPerLine)
    }
}
