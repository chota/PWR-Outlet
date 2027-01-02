import SwiftUI
import OutletCore
import PhotosUI
import UniformTypeIdentifiers

struct ToolsScreen: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("PWR kit") { PWRKitScreen(model: model) }
                NavigationLink("Wait and report") { SettingsPane(model: model) }
                NavigationLink("Diagnostics log") { LogPane(model: model) }
                NavigationLink("Selector overrides") { SelectorPane(model: model) }
                NavigationLink("Reports") { ReportsPane(model: model) }
                NavigationLink("Receipt preview") { ReceiptPreviewView(model: model) }
                NavigationLink("Debug snapshot") { DebugSnapshotPane(model: model) }
                Button("Report a problem") { model.showReporter = true }
                Text("Build \(BuildStamp.commit)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .navigationTitle("Tools")
            .accessibilityIdentifier("toolkit.tools")
        }
    }
}

struct SettingsPane: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        Form {
            Section("Wait between PWR actions") {
                Picker("Wait", selection: $model.waitSetting) {
                    ForEach(PWRWaitSetting.allCases, id: \.self) { setting in
                        Text(setting.title).tag(setting)
                    }
                }
                .onChange(of: model.waitSetting) { _, setting in
                    model.applyWait(setting)
                }
            }
            Section("Problem reporter") {
                Button("Report a problem") { model.showReporter = true }
                Text("Shake the phone to open the same reporter.")
                    .font(.caption)
            }
        }
        .navigationTitle("Settings")
        .accessibilityIdentifier("toolkit.settings")
    }
}

struct LogPane: View {
    @ObservedObject var model: FieldTestModel
    private let filters = ["All", "pwr", "printer", "network", "app"]

    var body: some View {
        VStack {
            Picker("Filter", selection: $model.logFilter) {
                ForEach(filters, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .onChange(of: model.logFilter) { _, filter in
                model.refreshLog(filter: filter)
            }
            List(model.logLines) { entry in
                Text(entry.line).font(.caption.monospaced())
            }
            Button("Clear") { model.clearLog() }
                .padding()
        }
        .navigationTitle("Log")
        .accessibilityIdentifier("toolkit.log")
        .onAppear { model.refreshLog(filter: model.logFilter) }
    }
}

struct SelectorPane: View {
    @ObservedObject var model: FieldTestModel

    var body: some View {
        Form {
            ForEach(AppendixNCatalog.readerControls) { control in
                Section(control.title) {
                    TextField(
                        "CSS selector override",
                        text: Binding(
                            get: { model.overrideDrafts[control.id] ?? model.overrides.overrides[control.id] ?? "" },
                            set: { model.overrideDrafts[control.id] = $0 }
                        )
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    Button("Save") {
                        model.saveOverride(control, selector: model.overrideDrafts[control.id] ?? "")
                    }
                    Button("Test") { model.testOverride(control) }
                    Button("Reset") { model.resetOverride(control) }
                }
            }
            if !model.overrideTestMessage.isEmpty {
                Text(model.overrideTestMessage)
            }
        }
        .navigationTitle("Selectors")
        .accessibilityIdentifier("toolkit.selectors")
    }
}

struct ReportsPane: View {
    @ObservedObject var model: FieldTestModel
    @State private var shareURL: URL?
    @State private var shareMessage = ""

    var body: some View {
        List(ReportShare.newestFirst(model.reports)) { report in
            VStack(alignment: .leading, spacing: 6) {
                Text(report.title).font(.headline)
                Text(DiagnosticsLog.stamp(report.createdAt)).font(.caption)
                Text(report.status.rawValue).font(.caption)
                Button("Share report") {
                    if let url = model.shareReport(report) {
                        shareURL = url
                        shareMessage = ""
                    } else {
                        shareMessage = "The share bundle could not be built."
                    }
                }
                .accessibilityIdentifier("share-report")
            }
        }
        .navigationTitle("Reports")
        .accessibilityIdentifier("toolkit.reports")
        .safeAreaInset(edge: .bottom) {
            if !shareMessage.isEmpty {
                Text(shareMessage).font(.caption).padding()
            }
        }
        .sheet(isPresented: Binding(
            get: { shareURL != nil },
            set: { if !$0 { shareURL = nil } }
        )) {
            if let shareURL {
                ShareSheet(url: shareURL) {
                    self.shareURL = nil
                }
            }
        }
    }
}

struct ReporterSheet: View {
    @ObservedObject var model: FieldTestModel
    @State private var title = ""
    @State private var note = ""
    @State private var includeScreenshot = true
    @State private var screenshot: Data?
    @State private var extras: [(String, Data)] = []
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextField("Note", text: $note, axis: .vertical)
                Toggle("Include screenshot of this screen", isOn: $includeScreenshot)
                if screenshot != nil {
                    Button("Remove screenshot") {
                        screenshot = nil
                        includeScreenshot = false
                    }
                }
                PhotosPicker(selection: $photoItems, maxSelectionCount: 4, matching: .images) {
                    Text("Add photos")
                }
                Button("Add files") { importing = true }
                Button("Save report") {
                    model.saveAndShareReport(
                        title: title,
                        note: note,
                        includeScreenshot: includeScreenshot,
                        screenshot: screenshot,
                        extras: extras
                    )
                }
                if !model.reporterSaveMessage.isEmpty {
                    Text(model.reporterSaveMessage)
                        .accessibilityIdentifier("reporter-saved")
                }
            }
            .navigationTitle("Report a problem")
            .accessibilityIdentifier("reporter-sheet")
            .onAppear {
                screenshot = model.pendingScreenshot ?? captureScreen()
                model.reporterSaveMessage = ""
                model.reporterShareURL = nil
            }
            .onChange(of: photoItems) { _, items in
                Task { await loadPhotos(items) }
            }
            .sheet(isPresented: Binding(
                get: { model.reporterShareURL != nil },
                set: { if !$0 { model.finishReporterShare() } }
            )) {
                if let url = model.reporterShareURL {
                    ShareSheet(url: url) {
                        model.finishReporterShare()
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result {
                    for url in urls {
                        if url.startAccessingSecurityScopedResource() {
                            if let data = try? Data(contentsOf: url) {
                                extras.append((url.lastPathComponent, data))
                            }
                            url.stopAccessingSecurityScopedResource()
                        }
                    }
                }
            }
        }
    }

    private func captureScreen() -> Data? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first
        else { return nil }
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
        let image = renderer.image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        return image.pngData()
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                extras.append(("photo-\(extras.count + 1).jpg", data))
            }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    var onDismiss: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            onDismiss()
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
