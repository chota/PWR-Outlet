import Foundation
import OutletCore
import Combine

@MainActor
final class FieldTestModel: ObservableObject {
    @Published var storeStatus = "Location has not been read yet."
    @Published var storeDetail = ""
    @Published var overrideText = ""
    @Published var printers: [SavedPrinter] = []
    @Published var discovered: [DiscoveredPrinter] = []
    @Published var printerMessage = ""
    @Published var salesLines: [String] = []
    @Published var pwrStatus = "Sign in on the PWR page."
    @Published var selectedPrinterID: String?
    @Published var findingPrinters = false
    @Published var readingPWR = false
    @Published var manualDriver: PrinterDriverKind = .escpos
    @Published var waitSetting: PWRWaitSetting = .default
    @Published var labHost = ""
    @Published var labDriver: PrinterDriverKind = .escpos
    @Published var labMessage = ""
    @Published var portResults: [PortCheckResult] = []
    @Published var eposStatus: EPOSParsedStatus?
    @Published var feedLines = 3
    @Published var rawHex = ""
    @Published var rawConfirmed = false
    @Published var rawHistory: [String] = []
    @Published var typedBonjour = ""
    @Published var bonjourItems: [DiscoveredPrinter] = []
    @Published var networkSnapshot = PhoneNetworkSnapshot(
        wifiIP: "Unavailable",
        subnetMask: "Unavailable",
        router: "Unavailable",
        pathLabel: "Unknown",
        localNetwork: "Not checked yet"
    )
    @Published var httpsResults: [HTTPSCheckResult] = []
    @Published var httpsMessage = ""
    @Published var latencyMessage = ""
    @Published var pwrPath = ""
    @Published var signInState = "Unknown"
    @Published var cookieLines: [String] = []
    @Published var readerSeesLines: [String] = []
    @Published var kitMessage = ""
    @Published var lastSnapshotOutline = ""
    @Published var lastSnapshotImage: Data?
    @Published var overrides = SelectorOverrideStore()
    @Published var overrideDrafts: [String: String] = [:]
    @Published var overrideTestMessage = ""
    @Published var logLines: [DiagnosticsEntry] = []
    @Published var logFilter = "All"
    @Published var reports: [ProblemReport] = []
    @Published var showReporter = false
    @Published var desktopLayout = true
    @Published var pageZoom = 1.0

    let location = DeviceLocationClient()
    let lookup = DeviceStoreLookupClient()
    let discovery = DevicePrinterDiscovery()
    let transport = DevicePrinterTransport()
    let web = PWRWebController()
    let pathObserver = PathObserver()
    let reportStore: FileReportStore

    private let printerStore: FilePrinterStore
    private let sessionStore: FileStoreSessionStore
    private var session = StoreSessionState()
    private var lastFix: StoreFixResult?

    init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        printerStore = FilePrinterStore(url: folder.appendingPathComponent("saved-printers.json"))
        sessionStore = FileStoreSessionStore(url: folder.appendingPathComponent("store-session.json"))
        reportStore = FileReportStore(folder: folder.appendingPathComponent("reports", isDirectory: true))
    }

    var effectiveStoreNumber: String? {
        session.effectiveStoreNumber
    }

    func start() {
        session = sessionStore.load()
        printers = printerStore.load()
        if selectedPrinterID == nil {
            selectedPrinterID = printers.first?.id
        }
        if let override = session.overrideStoreNumber {
            overrideText = override
        }
        refreshCachedHeadline()
        location.requestWhenInUse()
        startToolkit()
    }

    func findStore() {
        storeStatus = "Finding the nearest store…"
        storeDetail = ""
        location.requestLocation { [weak self] result in
            Task { @MainActor in
                await self?.handleLocation(result)
            }
        }
    }

    func applyOverride() {
        guard let number = StoreOverride.normalized(overrideText) else {
            storeStatus = "Enter a store number."
            return
        }
        Task { await refreshOverride(number) }
    }

    func clearOverride() {
        session.overrideStoreNumber = nil
        overrideText = ""
        sessionStore.save(session)
        refreshCachedHeadline()
        findStore()
    }

    func readPWR() {
        guard !readingPWR else { return }
        guard let expected = effectiveStoreNumber else {
            pwrStatus = "Find a store or type a store number first."
            return
        }
        readingPWR = true
        pwrStatus = "Reading Sales…"
        Task {
            defer { readingPWR = false }
            DiagnosticsLog.shared.append(category: "pwr", message: "Read Sales for store \(expected)")
            let outcome = await web.readSales(expectedStore: expected)
            switch outcome {
            case .signedOut:
                pwrStatus = "PWR is signed out. Sign in on the PWR page."
                salesLines = []
            case .values(let values):
                pwrStatus = "PWR shows store \(values.store)"
                salesLines = values.displayLines
            case .mismatch(let shown, let expected):
                pwrStatus = PWRStoreMatch.mismatchMessage(shown: shown, expected: expected)
                salesLines = []
            case .unreadable(let reason):
                pwrStatus = reason
                salesLines = []
            }
        }
    }

    func signOutPWR() {
        salesLines = []
        pwrStatus = "Signed out of PWR. Sign in on the PWR page."
        Task { await web.signOut() }
    }

    func useStoreForTesting(_ store: String) {
        session.overrideStoreNumber = store
    }

    func startDiscovery() {
        findingPrinters = true
        printerMessage = "Looking for printers on the local network…"
        discovery.start { [weak self] items in
            Task { @MainActor in
                self?.discovered = items
                if items.isEmpty {
                    self?.printerMessage = "No printers found. You can still add one by address."
                } else {
                    self?.printerMessage = "Choose a printer to add it."
                }
            }
        }
    }

    func stopDiscovery() {
        discovery.stop()
        findingPrinters = false
    }

    func addDiscovered(_ item: DiscoveredPrinter) {
        addPrinter(host: item.host, port: item.port == 0 ? PrinterCatalog.defaultESCPOSPort : item.port)
    }

    func addManual(host: String, portText: String) {
        let port = Int(portText) ?? PrinterCatalog.defaultESCPOSPort
        addPrinter(host: host, port: port, driver: manualDriver)
    }

    func printer(id: String) -> SavedPrinter? {
        printers.first(where: { $0.id == id })
    }

    func updatePrinter(_ printer: SavedPrinter) {
        if let index = printers.firstIndex(where: { $0.id == printer.id }) {
            printers[index] = printer
            persistPrinters()
        }
    }

    func testPrint(_ printer: SavedPrinter) {
        printerMessage = "Sending test print…"
        Task {
            let lines = FieldReceipts.testPrintLines(label: printer.label, now: Date())
            await send(lines: lines, printer: printer)
        }
    }

    var liveSales: PWRSalesValues? {
        web.lastSales
    }

    var canPrintStats: Bool {
        PrintStatsGate.isEnabled(liveSales: liveSales)
    }

    var printStatsButtonTitle: String {
        PrintStatsGate.buttonTitle(liveSales: liveSales)
    }

    func printStats() {
        guard let sales = liveSales else {
            printerMessage = PrintStatsGate.readFirstTitle
            return
        }
        guard let id = selectedPrinterID, let printer = printers.first(where: { $0.id == id }) else {
            printerMessage = "Choose a printer first."
            return
        }
        printerMessage = "Sending stats…"
        Task {
            do {
                let lines = FieldReceipts.statsLines(sales: sales, now: Date())
                await send(lines: lines, printer: printer)
            } catch {
                printerMessage = "The stats receipt could not be built."
            }
        }
    }

    private func addPrinter(host: String, port: Int, driver: PrinterDriverKind? = nil) {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PrinterHostPolicy.isAllowed(trimmed, allowLoopback: false) else {
            printerMessage = PrinterFailure.hostNotAllowed.plainMessage
            return
        }
        guard let store = effectiveStoreNumber else {
            printerMessage = "Find a store or type a store number first."
            return
        }
        let location = PrinterLocation.defaultLocation
        let chosen = driver ?? (port == PrinterCatalog.defaultESCPOSPort ? .escpos : .epos)
        let printer = SavedPrinter(
            label: PrinterLocation.automaticLabel(storeNumber: store, location: location),
            storeNumber: store,
            location: location,
            driver: chosen,
            host: trimmed,
            port: port
        )
        printers.append(printer)
        persistPrinters()
        selectedPrinterID = printer.id
        printerMessage = "Saved \(printer.label)."
    }

    private func persistPrinters() {
        printerStore.save(printers)
    }

    private func send(lines: [String], printer: SavedPrinter) async {
        do {
            let receipt = try FieldReceipts.render(lines: lines, widthDots: printer.widthDots)
            let result = await PrinterJobSender.send(
                receipt: receipt,
                printer: printer,
                transport: transport,
                allowLoopback: false
            )
            switch result {
            case .printed:
                printerMessage = "Printed on \(printer.label)."
            case .sentUnconfirmed:
                printerMessage = "Sent to \(printer.label)."
            case .failed(let failure):
                printerMessage = failure.plainMessage
            case .unknown:
                printerMessage = "The printer did not confirm the job."
            }
            DiagnosticsLog.shared.append(category: "printer", message: "Print \(printer.label): \(printerMessage)")
        } catch {
            printerMessage = "The receipt could not be rendered."
        }
    }

    private func handleLocation(_ result: Result<GeoPoint, Error>) async {
        switch result {
        case .failure:
            storeStatus = "Location could not be read. You can type a store number."
        case .success(let point):
            if let override = session.overrideStoreNumber {
                await refreshOverride(override, point: point)
                return
            }
            do {
                let nearby = try await lookup.nearbyStores(at: point)
                guard let nearest = StoreGeometry.nearest(to: point, stores: nearby) else {
                    storeStatus = "No nearby store was found."
                    return
                }
                let profile = (try? await lookup.profile(storeNumber: nearest.storeNumber)) ?? nearest
                session.cachedStore = profile
                sessionStore.save(session)
                applyFix(point: point, store: profile, usedOverride: false)
                relabelPrinters()
            } catch {
                storeStatus = "The store lookup failed. You can type a store number."
            }
        }
    }

    private func refreshOverride(_ number: String, point: GeoPoint? = nil) async {
        do {
            let profile = try await lookup.profile(storeNumber: number)
            session.cachedStore = profile
            session.overrideStoreNumber = number
            sessionStore.save(session)
            if let point {
                applyFix(point: point, store: profile, usedOverride: true)
            } else {
                storeStatus = "Using store \(profile.storeNumber)"
                storeDetail = profile.address
            }
            relabelPrinters()
        } catch {
            session.overrideStoreNumber = number
            sessionStore.save(session)
            storeStatus = "Store \(number) could not be loaded."
            relabelPrinters()
        }
    }

    private func applyFix(point: GeoPoint, store: StoreRecord, usedOverride: Bool) {
        let fix = StoreGeometry.evaluate(point: point, store: store, usedOverride: usedOverride)
        lastFix = fix
        if usedOverride {
            storeStatus = fix.insideGeofence ? "At store \(store.storeNumber)" : "Using store \(store.storeNumber)"
        } else {
            storeStatus = fix.headline
        }
        storeDetail = fix.insideGeofence ? store.address : "\(store.address) · \(fix.detail)"
    }

    private func refreshCachedHeadline() {
        if let override = session.overrideStoreNumber {
            storeStatus = "Using store \(override)"
            storeDetail = session.cachedStore?.address ?? ""
        } else if let cached = session.cachedStore {
            storeStatus = "Last store \(cached.storeNumber)"
            storeDetail = cached.address
        }
    }

    private func relabelPrinters() {
        guard let store = effectiveStoreNumber else { return }
        printers = printers.map { printer in
            var next = printer
            next.refreshAutomaticLabel(storeNumber: store)
            return next
        }
        persistPrinters()
    }
}
