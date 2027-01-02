import SwiftUI
import OutletCore

struct PrintersScreen: View {
    @ObservedObject var model: FieldTestModel
    @State private var host = ""
    @State private var port = "9100"
    @FocusState private var focusedField: Field?

    enum Field: Hashable {
        case host
        case port
        case label(String)
        case location(String)
        case width(String)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !model.printerMessage.isEmpty {
                    Section {
                        Text(model.printerMessage)
                            .accessibilityIdentifier("printer-message")
                    }
                }
                Section("Find") {
                    Button(model.findingPrinters ? "Stop looking" : "Find printers") {
                        focusedField = nil
                        if model.findingPrinters {
                            model.stopDiscovery()
                        } else {
                            model.startDiscovery()
                        }
                    }
                    ForEach(model.discovered, id: \.host) { item in
                        if item.receiptCapable {
                            Button("Add \(item.name) (\(item.host):\(item.port))") {
                                model.addDiscovered(item)
                            }
                            .buttonStyle(.borderless)
                        } else {
                            Text("\(item.name) (\(item.host)) · \(item.probeLabel)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Add by address") {
                    TextField("IP or host", text: $host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .host)
                    TextField("Port", text: $port)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .port)
                        .accessibilityIdentifier("printer-port")
                    Picker("Driver", selection: $model.manualDriver) {
                        Text("ESC/POS").tag(PrinterDriverKind.escpos)
                        Text("ePOS").tag(PrinterDriverKind.epos)
                    }
                    Button("Save printer") {
                        focusedField = nil
                        model.addManual(host: host, portText: port)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("printer-save")
                }
                Section("Tape only") {
                    Text("Prints to the Tape tab and opens no network connection.")
                        .font(.caption)
                    Stepper(
                        "Width \(model.tapeOnlyWidth) dots",
                        value: Binding(
                            get: { model.tapeOnlyWidth },
                            set: { model.updatePrinter(TapeOnlyPrinter.printer(widthDots: $0)) }
                        ),
                        in: 256...832
                    )
                    Button("Test print") {
                        model.selectedPrinterID = TapeOnlyPrinter.id
                        model.testPrint(model.tapeOnlyPrinter())
                    }
                    .accessibilityIdentifier("printer-tape-only")
                }
                Section("Saved printers") {
                    ForEach(model.printers) { printer in
                        PrinterRow(printer: printer, model: model, focusedField: $focusedField)
                            .swipeActions {
                                Button("Delete", role: .destructive) {
                                    model.deletePrinter(id: printer.id)
                                }
                            }
                    }
                }
                Section("Print stats") {
                    Picker("Printer", selection: $model.selectedPrinterID) {
                        Text("Choose").tag(Optional<String>.none)
                        ForEach(model.selectablePrinters) { printer in
                            Text(printer.label).tag(Optional(printer.id))
                        }
                    }
                    Button(model.printStatsButtonTitle) {
                        model.printStats()
                    }
                    .disabled(!model.canPrintStats)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Printers")
            .onDisappear { model.stopDiscovery() }
        }
        .keyboardDoneToolbar($focusedField, fallbackWhenNumberPadFocused: numberPadFocused)
    }

    private var numberPadFocused: Bool {
        switch focusedField {
        case .port, .width:
            return true
        default:
            return false
        }
    }
}

private struct PrinterRow: View {
    @State var printer: SavedPrinter
    @ObservedObject var model: FieldTestModel
    var focusedField: FocusState<PrintersScreen.Field?>.Binding
    @State private var widthText = ""
    @State private var syncingFromList = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Label", text: $printer.label)
                .focused(focusedField, equals: .label(printer.id))
                .onChange(of: printer.label) { previous, next in
                    if PrinterLabelEdit.marksEdited(
                        previous: previous,
                        next: next,
                        syncingFromList: syncingFromList
                    ) {
                        printer.labelEdited = true
                        model.updatePrinter(printer)
                    }
                }
            Picker("Location", selection: $printer.location) {
                ForEach(locationChoices, id: \.self) { choice in
                    Text(choice).tag(choice)
                }
            }
            .onChange(of: printer.location) { _, location in
                guard !syncingFromList else { return }
                if !printer.labelEdited {
                    printer.label = PrinterLocation.automaticLabel(
                        storeNumber: current.storeNumber,
                        location: location
                    )
                }
                model.updatePrinter(printer)
            }
            TextField("Custom location", text: $printer.location)
                .focused(focusedField, equals: .location(printer.id))
                .onChange(of: printer.location) { _, location in
                    guard !syncingFromList else { return }
                    if !printer.labelEdited {
                        printer.label = PrinterLocation.automaticLabel(
                            storeNumber: current.storeNumber,
                            location: location
                        )
                    }
                    model.updatePrinter(printer)
                }
            Picker("Driver", selection: $printer.driver) {
                Text("ESC/POS").tag(PrinterDriverKind.escpos)
                Text("ePOS").tag(PrinterDriverKind.epos)
            }
            .onChange(of: printer.driver) { _, _ in
                guard !syncingFromList else { return }
                model.updatePrinter(printer)
            }
            TextField("Width", text: $widthText)
                .keyboardType(.numberPad)
                .focused(focusedField, equals: .width(printer.id))
                .accessibilityIdentifier("printer-width")
                .onChange(of: widthText) { _, text in
                    guard !syncingFromList else { return }
                    guard let width = Int(text), width > 0 else { return }
                    printer.widthDots = width
                    model.updatePrinter(printer)
                }
            Text(verbatim: "\(current.host):\(String(current.port)) · \(current.model) · \(current.widthDots) dots")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Edit") {
                focusedField.wrappedValue = .label(printer.id)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("printer-edit")
            Button("Test print") {
                model.testPrint(current)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("printer-test-print")
        }
        .onAppear { syncFromList() }
        .onChange(of: model.printers) { _, _ in
            syncFromList()
        }
    }

    private var current: SavedPrinter {
        model.printer(id: printer.id) ?? printer
    }

    private var locationChoices: [String] {
        var items = PrinterLocation.choices
        if !items.contains(printer.location) {
            items.append(printer.location)
        }
        return items
    }

    private func syncFromList() {
        syncingFromList = true
        printer = PrinterLabelEdit.syncingFromList(printer, list: model.printers)
        widthText = String(printer.widthDots)
        DispatchQueue.main.async {
            syncingFromList = false
        }
    }
}
