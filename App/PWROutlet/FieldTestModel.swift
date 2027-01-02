import Foundation
import OutletCore
import Combine

@MainActor
final class FieldTestModel: ObservableObject {
    @Published var storeStatus = "Location has not been read yet."
    @Published var storeDetail = ""
    @Published var pickedStore: String?
    @Published var pwrSignedIn = false
    @Published var suggestStoreFromLocation = false
    @Published var locationRequestCount = 0
    @Published var printers: [SavedPrinter] = []
    @Published var discovered: [DiscoveredPrinter] = []
    @Published var printerMessage = ""
    @Published var salesLines: [String] = []
    @Published var liveSales: PWRSalesValues?
    @Published var liveLabor: PWRLaborValues?
    var liveCCC: PWRCCCParse.Outcome?
    var liveRackTotal: Int?
    var liveRackReadable = false
    @Published var pwrStatus = "PWR is signed out."
    @Published var pwrUserLabel = "Not signed in"
    @Published var lastReadLabel = "No read yet"
    @Published var selectedPrinterID: String?
    @Published var findingPrinters = false
    @Published var readingPWR = false
    @Published var manualDriver: PrinterDriverKind = .escpos
    @Published var waitSetting: PWRWaitSetting = .default
    @Published var usernameText = ""
    @Published var passwordText = ""
    @Published var accessibleStores: [String] = []
    @Published var signInLatched = false
    @Published var signingIn = false
    @Published var labHost = ""
    @Published var labPort = "9100"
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
    @Published var overrides = SelectorOverrideStore()
    @Published var overrideDrafts: [String: String] = [:]
    @Published var overrideTestMessage = ""
    @Published var logLines: [DiagnosticsEntry] = []
    @Published var logFilter = "All"
    @Published var reports: [ProblemReport] = []
    @Published var showReporter = false
    var pendingScreenshot: Data?
    @Published var reportKind: OnDemandReportKind?
    @Published var reportGathering = false
    @Published var reportPercent = 0
    @Published var reportStep = ""
    @Published var reportMessage = ""
    @Published var reportPreview: RenderedReceipt?
    @Published var reportPrepared: PreparedReportPrint?
    @Published var mbrDate = ReportCalendar.yesterday(from: Date())
    @Published var mbrGoals = MBRGoalsTable.load()
    var lastReportOutcome: ReportGatherOutcome?
    @Published var reporterSaveMessage = ""
    @Published var reporterShareURL: URL?
    @Published var tapeEntries: [TapeEntry] = []
    @Published var tapeOnlyWidth = PrinterCatalog.defaultWidthDots
    @Published var pendingTapePNG: Data?

    let location = DeviceLocationClient()
    let lookup = DeviceStoreLookupClient()
    let discovery = DevicePrinterDiscovery()
    let transport = DevicePrinterTransport()
    let pathObserver = PathObserver()
    let reportStore: FileReportStore
    let tapeStore: TapeStore

    private let printerStore: FilePrinterStore
    private let sessionStore: FileStoreSessionStore
    private let credentials: PWRCredentialStoring
    let pwr: PWRNativeSession
    private let diagnostics: DiagnosticsLog
    private var signInGate = PWRSignInGate()
    private let pickedStoreStore: PickedStoreStoring
    private var session = StoreSessionState()
    private var signedOutGate = SignedOutGate()
    private var lastFix: StoreFixResult?
    private var sessionGate = PWRSessionGate()
    private var reportCancel = ReportCancelFlag()
    var reportSessionOverride: PWRReportSession?
    var reportTransportOverride: PrinterTransport?
    var reportAllowLoopback = false

    init(
        credentials: PWRCredentialStoring = KeychainCredentialStore(),
        pwrBaseURL: URL = URL(string: NetworkHosts.pwrOrigin)!,
        tapeFolder: URL? = nil
    ) {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        printerStore = FilePrinterStore(url: folder.appendingPathComponent("saved-printers.json"))
        sessionStore = FileStoreSessionStore(url: folder.appendingPathComponent("store-session.json"))
        reportStore = FileReportStore(folder: folder.appendingPathComponent("reports", isDirectory: true))
        tapeStore = TapeStore(folder: tapeFolder ?? folder.appendingPathComponent("tape", isDirectory: true))
        self.credentials = credentials
        diagnostics = DiagnosticsLog.shared
        diagnostics.write(category: "app", "ready")
        pwr = PWRNativeSession(baseURL: pwrBaseURL, queue: .shared, diagnostics: diagnostics)
        pickedStoreStore = DefaultsPickedStore()
        tapeEntries = tapeStore.snapshot()
        if let stored = UserDefaults.standard.object(forKey: "tape-only-width") as? Int {
            tapeOnlyWidth = stored
        }
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            try? credentials.forget()
            usernameText = ""
            passwordText = ""
        }
        if ProcessInfo.processInfo.arguments.contains("-uitest-seed-printer") {
            seedPrinterForUITest()
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"),
           ProcessInfo.processInfo.arguments.contains("-uitest-reset-tape") {
            resetTapeForUITest()
        }
        #endif
    }

    /// UI-test only. Seeds one synthetic saved printer so Test print has a real row.
    func seedPrinterForUITest() {
        let printer = SavedPrinter(
            id: "uitest-printer",
            label: "2801 - Counter",
            storeNumber: "2801",
            location: "Counter",
            host: "192.0.2.10",
            port: 9100
        )
        printerStore.save([printer])
        printers = [printer]
        pickedStoreStore.save("2801")
        pickedStore = "2801"
    }

    /// UI-test only. Clears leftover Simulator tape rows and seeds one synthetic entry.
    func resetTapeForUITest() {
        #if DEBUG
        tapeStore.clear()
        let receipt = try? FieldReceipts.render(lines: ["PWR Outlet test"], widthDots: 256)
        tapeStore.append(
            TapeEntry(
                id: "uitest-tape-entry",
                printerLabel: TapeOnlyPrinter.label,
                widthDots: receipt?.width ?? 256,
                height: receipt?.height ?? 8,
                bytesPerRow: receipt?.bytesPerRow ?? 32,
                status: .tapeOnly,
                title: "UI test",
                packedRows: receipt?.packedRows ?? Data(repeating: 0, count: 32 * 8)
            )
        )
        tapeEntries = tapeStore.snapshot()
        #endif
    }

    static func forLaunch() -> FieldTestModel {
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-pwr-base-url"), args.indices.contains(index + 1),
           let url = URL(string: args[index + 1]) {
            return FieldTestModel(pwrBaseURL: url)
        }
        return FieldTestModel()
    }

    var selectablePrinters: [SavedPrinter] {
        [tapeOnlyPrinter()] + printers
    }

    func tapeOnlyPrinter() -> SavedPrinter {
        TapeOnlyPrinter.printer(widthDots: tapeOnlyWidth)
    }

    var effectiveStoreNumber: String? {
        pickedStore
    }

    var canReadSales: Bool {
        signedOutGate.canRead && !readingPWR && pickedStore != nil
    }

    /// Shared picked store. Reports read this value, not a typed field or location.
    var pickedStoreNumber: String? {
        effectiveStoreNumber
    }

    var pwrSessionOpen: Bool {
        signedOutGate.canRead
    }

    var pwrKitGeneration: Int {
        sessionGate.generation
    }

    func start() {
        session = sessionStore.load()
        printers = SavedPrinterBook.collapse(printerStore.load())
        if printers != printerStore.load() {
            printerStore.save(printers)
        }
        tapeStore.prune()
        tapeEntries = tapeStore.snapshot()
        if selectedPrinterID == nil {
            selectedPrinterID = TapeOnlyPrinter.id
        }
        pickedStore = pickedStoreStore.load()
        suggestStoreFromLocation = LocationSuggestSetting.load()
        if let saved = credentials.load() {
            usernameText = saved.username
            passwordText = ""
            pwrUserLabel = "Saved login \(PWRRedaction.maskedUser(saved.username))"
        }
        refreshCachedHeadline()
        startToolkit()
    }

    func setSuggestStoreFromLocation(_ enabled: Bool) {
        suggestStoreFromLocation = enabled
        LocationSuggestSetting.save(enabled)
        guard enabled else { return }
        locationRequestCount += 1
        location.requestWhenInUse()
        findStore()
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

    func pickStore(_ store: String) {
        guard accessibleStores.contains(store) else { return }
        pickedStore = store
        pickedStoreStore.save(store)
        session.overrideStoreNumber = store
        sessionStore.save(session)
        storeStatus = "Store \(store)"
        relabelPrinters()
    }

    func applyWaitSetting(_ setting: PWRWaitSetting) {
        waitSetting = setting
        setting.save()
        Task { await PWRActionQueue.shared.setWait(setting) }
    }

    func signInPWR() {
        diagnostics.write(category: "pwr", "Sign in tapped")
        guard signInGate.begin() else { return }
        signingIn = true
        let typedUser = usernameText.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = credentials.load()
        let username = typedUser.isEmpty ? (saved?.username ?? "") : typedUser
        let password = passwordText.isEmpty ? (saved?.password ?? "") : passwordText
        guard !username.isEmpty, !password.isEmpty else {
            pwrStatus = "Enter the PWR username and password."
            signingIn = false
            signInGate.end()
            return
        }
        let login = PWRLogin(username: username, password: password)
        do {
            try credentials.save(login)
        } catch {
            pwrStatus = "The PWR login could not be saved."
            signingIn = false
            signInGate.end()
            return
        }
        passwordText = ""
        pwrStatus = PWRSignInCopy.progress
        Task {
            await pwr.clearLatchForEditOrRetry()
            let status = await pwr.signIn(login, explicit: true)
            signInLatched = await pwr.latched
            await refreshPWRStatus(status)
            signingIn = false
            signInGate.end()
        }
    }

    var canTryAgain: Bool {
        PWRTryAgainGate(signedOut: signedOutGate.signedOut, latched: signInLatched).isAvailable
    }

    func tryAgainPWR() {
        guard canTryAgain else { return }
        guard signInGate.begin() else { return }
        signingIn = true
        pwrStatus = PWRSignInCopy.progress
        Task {
            await pwr.clearLatchForEditOrRetry()
            guard let saved = credentials.load() else {
                pwrStatus = "Enter the PWR username and password."
                signingIn = false
                signInGate.end()
                return
            }
            let status = await pwr.signIn(saved, explicit: true)
            signInLatched = await pwr.latched
            await refreshPWRStatus(status)
            signingIn = false
            signInGate.end()
        }
    }

    func forgetPWRLogin() {
        try? credentials.forget()
        usernameText = ""
        passwordText = ""
        accessibleStores = []
        liveSales = nil
        salesLines = []
        pwrUserLabel = "Not signed in"
        lastReadLabel = "No read yet"
        pwrStatus = "PWR login forgotten."
        signedOutGate.markSignedOut()
        pwrSignedIn = false
        signInLatched = false
        Task { await pwr.forget() }
    }

    func readPWR() {
        guard canReadSales else { return }
        guard signedOutGate.canRead else {
            pwrStatus = "Sign in to PWR first."
            return
        }
        guard let expected = effectiveStoreNumber else {
            pwrStatus = "Pick a store first."
            return
        }
        readingPWR = true
        pwrStatus = "Reading Sales…"
        let generation = sessionGate.generation
        Task {
            defer { readingPWR = false }
            DiagnosticsLog.shared.append(category: "pwr", message: "Read Sales for store \(expected)")
            let isSignedIn = await pwr.signedIn
            if !isSignedIn {
                pwrStatus = "Sign in to PWR first."
                return
            }
            await pwr.setOverrides(overrides)
            let result = await pwr.readSales(expectedStore: expected)
            let outcome: PWRReadOutcome
            switch result.0 {
            case .ok:
                if let values = result.1 {
                    outcome = .values(values)
                } else {
                    outcome = .unreadable("PWR returned no store row for Sales")
                }
            case .loggedOut:
                outcome = .signedOut
            case .unreadable(let reason) where reason.hasPrefix("Signed out of PWR"):
                outcome = .unreadable(reason)
            default:
                outcome = .unreadable(result.0.plainMessage)
            }
            guard sessionGate.apply(outcome, generation: generation) else { return }
            liveSales = sessionGate.liveSales
            if case .values = outcome {
                let labor = await pwr.readLabor(expectedStore: expected)
                liveLabor = labor.0 == .ok ? labor.1 : nil
                let ccc = await pwr.readCCCs(expectedStore: expected)
                liveCCC = ccc.0 == .ok ? ccc.1 : .unchecked
                let rack = await pwr.readDriversNeeded(expectedStore: expected)
                liveRackReadable = rack.0 == .ok
                liveRackTotal = rack.1
            } else {
                liveLabor = nil
                liveCCC = nil
                liveRackReadable = false
                liveRackTotal = nil
            }
            switch outcome {
            case .signedOut:
                pwrStatus = "PWR is signed out."
                salesLines = []
            case .values(let values):
                pwrStatus = "PWR shows store \(values.store)"
                salesLines = values.displayLines
                lastReadLabel = "Last read \(Self.clock.string(from: Date()))"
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
        sessionGate.beginSignOut()
        signedOutGate.markSignedOut()
        reportCancel.cancel()
        reportPreview = nil
        reportPrepared = nil
        lastReportOutcome = nil
        pwrSignedIn = false
        liveSales = nil
        salesLines = []
        accessibleStores = []
        lastReadLabel = "No read yet"
        pwrStatus = "Signing out of PWR."
        Task {
            await pwr.signOut(onStillWaiting: { [weak self] in
                await MainActor.run {
                    self?.pwrStatus = PWRSignOutStatus.waiting
                }
            })
            pwrStatus = PWRSignOutStatus.signedOut
            signInState = "Signed out"
        }
    }

    func useStoreForTesting(_ store: String) {
        pickedStore = store
        accessibleStores = [store]
        signedOutGate.explicitSignIn()
        pwrSignedIn = true
    }

    func startReport(_ kind: OnDemandReportKind) {
        guard !reportGathering else { return }
        guard signedOutGate.canRead else {
            reportMessage = "Sign in to PWR first."
            return
        }
        guard let store = pickedStoreNumber else {
            reportMessage = "Pick a store first."
            return
        }
        if kind == .mbrGoals, ReportCalendar.isTodayOrFuture(mbrDate, now: Date()) {
            reportMessage = "Pick a past day. Today and future dates are not available."
            return
        }
        reportKind = kind
        reportGathering = true
        reportPercent = 0
        reportStep = "Starting"
        reportMessage = ""
        reportPreview = nil
        reportPrepared = nil
        reportCancel = ReportCancelFlag()
        let cancel = reportCancel
        let date = mbrDate
        let goals = mbrGoals
        let generation = sessionGate.generation
        Task {
            let reader: PWRReportSession
            if let reportSessionOverride {
                reader = reportSessionOverride
            } else {
                let isSignedIn = await pwr.signedIn
                if !signedOutGate.canRead || !isSignedIn {
                    reportGathering = false
                    reportMessage = "Sign in to PWR first."
                    return
                }
                reader = pwr
            }
            let gatherer = ReportGatherer(session: reader, goals: goals, now: Date())
            let outcome = await gatherer.gather(
                kind: kind,
                store: store,
                mbrDate: date,
                cancel: cancel,
                progress: { progress in
                    Task { @MainActor in
                        guard self.sessionGate.generation == generation, self.signedOutGate.canRead else { return }
                        self.reportPercent = progress.percent
                        self.reportStep = progress.step
                    }
                }
            )
            guard sessionGate.generation == generation, signedOutGate.canRead else {
                reportGathering = false
                reportPreview = nil
                reportPrepared = nil
                lastReportOutcome = nil
                return
            }
            reportGathering = false
            lastReportOutcome = outcome
            switch outcome {
            case .cancelled:
                reportMessage = "Report cancelled."
                reportPreview = nil
                reportPrepared = nil
            case .failed(let reason):
                reportMessage = reason
                reportPreview = nil
                reportPrepared = nil
            default:
                renderCurrentReport()
            }
        }
    }

    func cancelReport() {
        reportCancel.cancel()
        reportStep = "Cancelling after the current read"
    }

    func refreshReportPreview() {
        renderCurrentReport()
    }

    private func renderCurrentReport() {
        guard let outcome = lastReportOutcome else { return }
        do {
            let printer = selectedPrinter()
            let width = printer?.widthDots ?? PrinterCatalog.defaultWidthDots
            guard let receipt = try OnDemandReportRender.render(outcome, widthDots: width) else {
                reportMessage = "The report could not be rendered."
                return
            }
            reportPreview = receipt
            if let printer {
                reportPrepared = ReportPrintPath.prepare(receipt: receipt, printer: printer)
            } else {
                reportPrepared = nil
            }
            recordProposedPreview(receipt)
            reportPercent = 100
            reportStep = "Preview ready"
            reportMessage = printer == nil ? "Choose a printer, then tap Print." : ""
        } catch {
            reportMessage = "The report could not be rendered."
        }
    }

    func printReport() {
        guard signedOutGate.canRead else {
            reportMessage = "Sign in to PWR first."
            return
        }
        guard let prepared = reportPrepared ?? reportPreview.flatMap({ receipt in
            selectedPrinter().map { ReportPrintPath.prepare(receipt: receipt, printer: $0) }
        }) else {
            reportMessage = "Gather a report first."
            return
        }
        reportMessage = "Sending report…"
        let transport = reportTransportOverride ?? transport
        let allowLoopback = reportAllowLoopback
        let generation = sessionGate.generation
        Task {
            guard sessionGate.generation == generation, signedOutGate.canRead else { return }
            let result = await TapePrint.send(
                receipt: prepared.receipt,
                printer: prepared.printer,
                store: tapeStore,
                transport: transport,
                allowLoopback: allowLoopback,
                title: reportKind?.title ?? "Report"
            )
            tapeEntries = tapeStore.snapshot()
            if TapeOnlyPrinter.isTapeOnly(prepared.printer) {
                reportMessage = "Added to the tape."
            } else {
                switch result {
                case .printed:
                    reportMessage = "Printed on \(prepared.printer.label)."
                case .sentUnconfirmed:
                    reportMessage = "Sent to \(prepared.printer.label)."
                case .failed(let failure):
                    reportMessage = failure.plainMessage
                case .unknown:
                    reportMessage = "The printer did not confirm the job."
                }
            }
        }
    }

    func saveMBRGoals(_ table: MBRGoalsTable) {
        var next = table
        next.markEdited()
        mbrGoals = next
        next.save()
    }

    func selectedPrinter() -> SavedPrinter? {
        if let id = selectedPrinterID, TapeOnlyPrinter.isTapeOnly(id: id) {
            return tapeOnlyPrinter()
        }
        guard let id = selectedPrinterID else { return tapeOnlyPrinter() }
        return printers.first(where: { $0.id == id }) ?? tapeOnlyPrinter()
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
        guard item.receiptCapable else {
            printerMessage = ReceiptPrinterProbe.notReceipt
            return
        }
        addPrinter(host: item.host, port: item.port == 0 ? PrinterCatalog.defaultESCPOSPort : item.port)
    }

    func deletePrinter(id: String) {
        printers.removeAll { $0.id == id }
        persistPrinters()
        if selectedPrinterID == id { selectedPrinterID = TapeOnlyPrinter.id }
        printerMessage = "Deleted"
    }

    func addManual(host: String, portText: String) {
        let port = Int(portText) ?? PrinterCatalog.defaultESCPOSPort
        addPrinter(host: host, port: port, driver: manualDriver)
    }

    func printer(id: String) -> SavedPrinter? {
        if TapeOnlyPrinter.isTapeOnly(id: id) {
            return tapeOnlyPrinter()
        }
        return printers.first(where: { $0.id == id })
    }

    func updatePrinter(_ printer: SavedPrinter) {
        if TapeOnlyPrinter.isTapeOnly(printer) {
            tapeOnlyWidth = printer.widthDots
            UserDefaults.standard.set(printer.widthDots, forKey: "tape-only-width")
            return
        }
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

    var canPrintStats: Bool {
        signedOutGate.canPrintStats(liveSales: liveSales)
    }

    var printStatsButtonTitle: String {
        PrintStatsGate.buttonTitle(liveSales: liveSales)
    }

    func printStats() {
        guard let sales = liveSales else {
            printerMessage = PrintStatsGate.readFirstTitle
            return
        }
        guard let id = selectedPrinterID, let printer = printer(id: id) else {
            printerMessage = "Choose a printer first."
            return
        }
        printerMessage = "Sending stats…"
        Task {
            do {
                let lines = FieldReceipts.statsLines(
                    sales: sales,
                    now: Date(),
                    storeNumber: effectiveStoreNumber ?? sales.store,
                    labor: liveLabor,
                    ccc: liveCCC,
                    rackTotal: liveRackTotal,
                    rackReadable: liveRackReadable
                )
                await send(lines: lines, printer: printer)
            } catch {
                printerMessage = "The stats receipt could not be built."
            }
        }
    }

    private func refreshPWRStatus(_ status: PWRSessionStatus) async {
        accessibleStores = StorePick.choices(accessible: await pwr.accessibleStores)
        if status == .ok, let saved = credentials.load() {
            signedOutGate.explicitSignIn()
            pwrSignedIn = true
            pwrUserLabel = "Signed in as \(PWRRedaction.maskedUser(saved.username))"
            pwrStatus = PWRSignInCopy.signedIn
            signInState = PWRSignInCopy.signedIn
            if let picked = StorePick.preselect(
                suggested: suggestStoreFromLocation ? session.cachedStore?.storeNumber : nil,
                accessible: accessibleStores,
                currentPick: pickedStore
            ) {
                pickStore(picked)
            } else if let pickedStore, !accessibleStores.contains(pickedStore) {
                self.pickedStore = nil
                pickedStoreStore.save(nil)
            }
        } else {
            pwrSignedIn = false
            pwrStatus = PWRSignInCopy.message(for: status)
            signInState = pwrStatus
        }
    }

    private func addPrinter(host: String, port: Int, driver: PrinterDriverKind? = nil) {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PrinterHostPolicy.isAllowed(trimmed, allowLoopback: false) else {
            printerMessage = PrinterFailure.hostNotAllowed.plainMessage
            return
        }
        guard let store = effectiveStoreNumber else {
            printerMessage = "Pick a store first."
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
        printers = SavedPrinterBook.saving(printer, into: printers)
        persistPrinters()
        selectedPrinterID = printers.first(where: { $0.host == printer.host && $0.port == printer.port })?.id ?? printer.id
        printerMessage = "Saved"
    }

    private func persistPrinters() {
        printerStore.save(printers)
    }

    func recordProposedPreview(_ receipt: RenderedReceipt) {
        TapePrint.record(
            store: tapeStore,
            receipt: receipt,
            printerLabel: selectedPrinterLabel(),
            status: .proposed,
            title: "Preview"
        )
        tapeEntries = tapeStore.snapshot()
    }

    func clearTape() {
        tapeStore.clear()
        tapeEntries = []
    }

    func attachTapeToReport(_ entry: TapeEntry) {
        pendingTapePNG = TapeImage.pngData(entry)
        showReporter = true
    }

    private func selectedPrinterLabel() -> String {
        if let id = selectedPrinterID, let printer = printer(id: id) {
            return printer.label
        }
        return TapeOnlyPrinter.label
    }

    private func send(lines: [String], printer: SavedPrinter) async {
        do {
            let receipt = try FieldReceipts.render(lines: lines, widthDots: printer.widthDots)
            let result = await TapePrint.send(
                receipt: receipt,
                printer: printer,
                store: tapeStore,
                transport: transport,
                allowLoopback: false,
                title: lines.first ?? "Receipt"
            )
            tapeEntries = tapeStore.snapshot()
            if TapeOnlyPrinter.isTapeOnly(printer) {
                printerMessage = "Added to the tape."
            } else {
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
            }
            DiagnosticsLog.shared.append(category: "printer", message: "Print \(printer.label): \(printerMessage)")
        } catch {
            printerMessage = "The receipt could not be rendered."
        }
    }

    private func handleLocation(_ result: Result<GeoPoint, Error>) async {
        switch result {
        case .failure(let error):
            if error is LocationError {
                storeStatus = StoreLookupStatusText.locationDenied
            } else {
                storeStatus = StoreLookupStatusText.locationUnread
            }
        case .success(let point):
            if let override = session.overrideStoreNumber {
                await refreshOverride(override, point: point)
                return
            }
            do {
                let nearby = try await lookup.nearbyStores(at: point)
                guard let nearest = StoreGeometry.nearest(to: point, stores: nearby) else {
                    storeStatus = StoreLookupStatusText.zeroStores
                    return
                }
                let profile = (try? await lookup.profile(storeNumber: nearest.storeNumber)) ?? nearest
                session.cachedStore = profile
                sessionStore.save(session)
                applyFix(point: point, store: profile, usedOverride: false)
                if suggestStoreFromLocation,
                   let suggested = StorePick.preselect(
                    suggested: profile.storeNumber,
                    accessible: accessibleStores,
                    currentPick: pickedStore
                   ) {
                    pickStore(suggested)
                }
            } catch let failure as StoreLookupFailure {
                storeStatus = StoreLookupStatusText.message(for: failure)
            } catch {
                storeStatus = StoreLookupStatusText.lookupFailed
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

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()
}
