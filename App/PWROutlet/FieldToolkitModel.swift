import Foundation
import OutletCore
import UIKit

extension FieldTestModel {
    func startToolkit() {
        waitSetting = PWRWaitSetting.load()
        Task { await PWRActionQueue.shared.setWait(waitSetting) }
        overrides = loadOverrides()
        Task { await pwr.setOverrides(overrides) }
        reports = ReportShare.newestFirst(reportStore.load())
        logLines = DiagnosticsLog.shared.snapshot()
        DiagnosticsLog.shared.append(category: "app", message: "Toolkit ready \(BuildStamp.commit)")
    }

    func applyWait(_ setting: PWRWaitSetting) {
        waitSetting = setting
        setting.save()
        Task { await PWRActionQueue.shared.setWait(setting) }
        DiagnosticsLog.shared.append(category: "pwr", message: "Wait between PWR actions: \(setting.title)")
    }

    func runPortCheck() {
        let host = labHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else {
            labMessage = "Enter one printer host."
            return
        }
        labMessage = "Checking ports on that host…"
        Task.detached {
            let results = PortCheck.check(host: host, allowLoopback: false)
            await MainActor.run {
                self.portResults = results
                self.labMessage = results.map(\.line).joined(separator: "\n")
                DiagnosticsLog.shared.append(category: "network", message: "Port check \(host): \(self.labMessage)")
            }
        }
    }

    func runEPOSStatus() {
        guard let printer = labPrinter() else { return }
        if TapeOnlyPrinter.isTapeOnly(printer) {
            labMessage = "Tape only has no printer to query."
            return
        }
        labMessage = "Reading ePOS status…"
        Task {
            do {
                let status = try await PrinterLabClient.queryEPOS(
                    host: printer.host,
                    port: printer.driver == .epos ? printer.port : 80,
                    timeout: printer.timeoutSeconds
                )
                eposStatus = status
                labMessage = status.plainLines.joined(separator: "\n")
                DiagnosticsLog.shared.append(category: "printer", message: "ePOS status \(printer.label)")
            } catch {
                labMessage = PrinterJobSender.mapTransportError(error).plainMessage
            }
        }
    }

    func runESCPOSStatus() {
        guard let printer = labPrinter() else { return }
        if TapeOnlyPrinter.isTapeOnly(printer) {
            labMessage = "Tape only has no printer to query."
            return
        }
        labMessage = "Reading ESC/POS status…"
        Task.detached {
            do {
                let lines = try PrinterLabClient.queryESCPOS(
                    host: printer.host,
                    port: 9100,
                    timeout: printer.timeoutSeconds
                )
                await MainActor.run {
                    self.labMessage = lines.joined(separator: "\n")
                    DiagnosticsLog.shared.append(category: "printer", message: "ESC/POS status \(printer.label)")
                }
            } catch {
                await MainActor.run {
                    self.labMessage = PrinterJobSender.mapTransportError(error).plainMessage
                }
            }
        }
    }

    func sendPattern(_ pattern: PrinterLabPattern) {
        guard let printer = labPrinter() else { return }
        labMessage = "Sending \(pattern.title)…"
        Task {
            let started = Date()
            do {
                let receipt = try PrinterLabPatterns.tapeReceipt(
                    pattern: pattern,
                    printer: printer,
                    feedLines: feedLines
                )
                if TapeOnlyPrinter.isTapeOnly(printer) {
                    TapePrint.record(
                        store: tapeStore,
                        receipt: receipt,
                        printerLabel: TapeOnlyPrinter.label,
                        status: .tapeOnly,
                        title: pattern.title
                    )
                    tapeEntries = tapeStore.snapshot()
                    labMessage = "Added \(pattern.title) to the tape."
                    DiagnosticsLog.shared.append(category: "printer", message: labMessage)
                    return
                }
                let payload: Data
                if printer.driver == .escpos {
                    payload = try PrinterLabPatterns.escposJob(pattern: pattern, printer: printer, feedLines: feedLines)
                } else {
                    payload = try PrinterLabPatterns.eposJob(pattern: pattern, printer: printer, feedLines: feedLines)
                }
                let result = await PrinterLabClient.sendJob(printer: printer, payload: payload, allowLoopback: false)
                let ms = Int(Date().timeIntervalSince(started) * 1000)
                switch result {
                case .printed:
                    labMessage = "Printed \(pattern.title) on \(printer.label)."
                    TapePrint.record(
                        store: tapeStore,
                        receipt: receipt,
                        printerLabel: printer.label,
                        status: .sent,
                        title: pattern.title
                    )
                case .sentUnconfirmed:
                    labMessage = "Sent \(pattern.title) to \(printer.label)."
                    TapePrint.record(
                        store: tapeStore,
                        receipt: receipt,
                        printerLabel: printer.label,
                        status: .sent,
                        title: pattern.title
                    )
                case .failed(let failure):
                    labMessage = failure.plainMessage
                    TapePrint.record(
                        store: tapeStore,
                        receipt: receipt,
                        printerLabel: printer.label,
                        status: .failed,
                        failureReason: failure.plainMessage,
                        title: pattern.title
                    )
                case .unknown:
                    labMessage = "The printer did not confirm the job."
                    TapePrint.record(
                        store: tapeStore,
                        receipt: receipt,
                        printerLabel: printer.label,
                        status: .failed,
                        failureReason: labMessage,
                        title: pattern.title
                    )
                }
                tapeEntries = tapeStore.snapshot()
                DiagnosticsLog.shared.append(
                    category: "printer",
                    message: "Job \(pattern.title) \(payload.count) bytes, \(ms) ms, \(labMessage)"
                )
            } catch {
                labMessage = "The pattern could not be built."
            }
        }
    }

    func sendRawConsole() {
        guard rawConfirmed else {
            labMessage = "Confirm the raw console before sending."
            return
        }
        guard let printer = selectedSavedPrinter() else {
            labMessage = "Choose a saved printer first."
            return
        }
        if TapeOnlyPrinter.isTapeOnly(printer) {
            labMessage = "Tape only has no printer port. Choose a saved printer for the raw console."
            return
        }
        guard let bytes = NVCommandGuard.parseHex(rawHex) else {
            labMessage = "Enter hex bytes."
            return
        }
        let verdict = NVCommandGuard.inspect(bytes)
        guard verdict.allowed else {
            labMessage = verdict.reason
            DiagnosticsLog.shared.append(category: "printer", message: verdict.reason)
            return
        }
        do {
            try PrinterLabClient.sendRaw(host: printer.host, bytes: bytes, timeout: printer.timeoutSeconds)
            let hex = ESCPOSStatus.hex(bytes)
            rawHistory.insert(hex, at: 0)
            labMessage = "Sent \(bytes.count) bytes to \(printer.label) on port 9100."
            DiagnosticsLog.shared.append(category: "printer", message: "Raw console sent \(hex)")
        } catch {
            labMessage = PrinterJobSender.mapTransportError(error).plainMessage
        }
    }

    func startBonjourBrowse(extraType: String?) {
        var types = BonjourCatalog.declaredTypes
        if let extraType, let typed = BonjourCatalog.browseType(fromTyped: extraType) {
            if !types.contains(typed) { types.append(typed) }
            labMessage = "Browsing declared types, including \(typed)."
        } else if let extraType, !extraType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            labMessage = "That type is not declared, so it was not added to this browse."
        }
        findingPrinters = true
        discovery.start(types: types) { [weak self] items in
            Task { @MainActor in
                self?.discovered = items
                self?.bonjourItems = items
            }
        }
    }

    func refreshNetwork() {
        pathObserver.startIfNeeded()
        let snap = DeviceNetworkInfo.snapshot(path: pathObserver.path)
        networkSnapshot = snap
        DiagnosticsLog.shared.append(category: "network", message: "Path \(snap.pathLabel), IP \(snap.wifiIP)")
    }

    func checkLocalNetwork() {
        let host = labHost.isEmpty ? (printers.first?.host ?? "") : labHost
        guard !host.isEmpty else {
            networkSnapshot.localNetwork = "Add a printer or type a host, then check again."
            return
        }
        networkSnapshot.localNetwork = "Checking local network…"
        Task.detached {
            let message = DeviceNetworkInfo.probeLocalNetwork(host: host)
            await MainActor.run {
                self.networkSnapshot.localNetwork = message
            }
        }
    }

    func runHTTPSChecks() {
        httpsMessage = "Checking reachability…"
        Task {
            let pwr = await HTTPSCheck.check(label: "PWR", url: URL(string: NetworkHosts.pwrRootURL)!)
            let lookup = await HTTPSCheck.check(label: "Store lookup", url: URL(string: NetworkHosts.storeLocatorURL)!)
            httpsResults = [pwr, lookup]
            httpsMessage = [pwr.line, lookup.line].joined(separator: "\n")
            DiagnosticsLog.shared.append(category: "network", message: httpsMessage)
        }
    }

    func runPrinterLatency() {
        guard let printer = labPrinter() ?? printers.first else {
            latencyMessage = "Choose a printer first."
            return
        }
        if TapeOnlyPrinter.isTapeOnly(printer) {
            latencyMessage = "Tape only has no printer to measure."
            return
        }
        latencyMessage = "Measuring printer latency…"
        Task.detached {
            let stats = PortCheck.latencyTries(host: printer.host, port: printer.port, tries: 10, timeout: printer.timeoutSeconds)
            await MainActor.run {
                self.latencyMessage = "Printer latency min \(stats.min) ms, avg \(stats.avg) ms, max \(stats.max) ms"
                DiagnosticsLog.shared.append(category: "network", message: self.latencyMessage)
            }
        }
    }

    func sameNetworkHint() -> String {
        guard let printer = labPrinter() ?? printers.first else {
            return "Choose a printer to compare networks."
        }
        return SubnetCompare.hint(
            phoneIP: networkSnapshot.wifiIP,
            mask: networkSnapshot.subnetMask,
            printerIP: printer.host
        )
    }

    func refreshPWRKit() {
        let generation = pwrKitGeneration
        Task {
            guard pwrSessionOpen, generation == pwrKitGeneration else {
                signInState = "Signed out"
                cookieLines = []
                accessibleStores = []
                return
            }
            let signedOut = await pwr.userSignedOut
            let signedIn = await pwr.signedIn
            guard pwrSessionOpen, generation == pwrKitGeneration, !signedOut else {
                signInState = "Signed out"
                cookieLines = []
                accessibleStores = []
                return
            }
            signInState = signedIn ? PWRSignInCopy.signedIn : (pwrStatus.isEmpty ? "Signed out" : pwrStatus)
            cookieLines = await pwr.cookieSummaries()
            pwrPath = await pwr.lastPagePath
            accessibleStores = StorePick.choices(accessible: await pwr.accessibleStores)
        }
    }

    func showReaderSees() {
        guard pwrSessionOpen else {
            readerSeesLines = ["Sign in to PWR first."]
            return
        }
        let generation = pwrKitGeneration
        Task {
            guard pwrSessionOpen, generation == pwrKitGeneration else {
                readerSeesLines = ["Sign in to PWR first."]
                return
            }
            guard let store = effectiveStoreNumber else {
                readerSeesLines = ["Pick a store first."]
                return
            }
            await pwr.setOverrides(overrides)
            let status = await pwr.fetchPageForKit(expectedStore: store)
            guard pwrSessionOpen, generation == pwrKitGeneration else {
                readerSeesLines = ["Sign in to PWR first."]
                return
            }
            if status != .ok {
                readerSeesLines = [status.plainMessage]
                return
            }
            let report = await pwr.inspectFetchedPage()
            readerSeesLines = report.lines
        }
    }

    func snapshotPage() {
        guard pwrSessionOpen else {
            kitMessage = "Sign in to PWR first."
            return
        }
        let generation = pwrKitGeneration
        Task {
            guard pwrSessionOpen, generation == pwrKitGeneration else {
                kitMessage = "Sign in to PWR first."
                return
            }
            guard let store = effectiveStoreNumber else {
                kitMessage = "Pick a store first."
                return
            }
            let status = await pwr.fetchPageForKit(expectedStore: store)
            guard pwrSessionOpen, generation == pwrKitGeneration else {
                kitMessage = "Sign in to PWR first."
                return
            }
            if status != .ok {
                kitMessage = status.plainMessage
                return
            }
            let outline = await pwr.redactedOutline()
            lastSnapshotOutline = outline
            let folder = reportStore.reportFolder("snapshots")
            try? outline.write(to: folder.appendingPathComponent("outline.txt"), atomically: true, encoding: .utf8)
            kitMessage = "Debug outline saved on this phone only."
            DiagnosticsLog.shared.append(category: "pwr", message: "Debug snapshot outline saved locally")
        }
    }

    func testOverride(_ control: AppendixNControl) {
        guard pwrSessionOpen else {
            overrideTestMessage = "Sign in to PWR first."
            return
        }
        let selector = overrides.selector(for: control)
        let generation = pwrKitGeneration
        Task {
            guard pwrSessionOpen, generation == pwrKitGeneration else {
                overrideTestMessage = "Sign in to PWR first."
                return
            }
            let signedOut = await pwr.userSignedOut
            guard !signedOut, pwrSessionOpen, generation == pwrKitGeneration else {
                overrideTestMessage = "Sign in to PWR first."
                return
            }
            let count = await pwr.matchCount(selector: selector)
            overrideTestMessage = "\(control.title): \(count) match\(count == 1 ? "" : "es")"
        }
    }

    func saveOverride(_ control: AppendixNControl, selector: String) {
        overrides.set(control.id, selector: selector)
        persistOverrides()
        Task { await pwr.setOverrides(overrides) }
    }

    func resetOverride(_ control: AppendixNControl) {
        overrides.reset(control.id)
        persistOverrides()
        Task { await pwr.setOverrides(overrides) }
        overrideTestMessage = "\(control.title) reset."
    }

    func clearPWRSession() {
        // Same sign-out path as the Sign out button.
        signOutPWR()
        cookieLines = []
        readerSeesLines = []
        kitMessage = "PWR session cleared."
    }

    func copyPWRURL() {
        Task {
            let path = await pwr.lastPagePath
            UIPasteboard.general.string = path
            kitMessage = path.isEmpty ? "No PWR page yet." : "URL copied."
        }
    }

    func refreshLog(filter: String) {
        logFilter = filter
        logLines = DiagnosticsLog.shared.filtered(category: filter == "All" ? nil : filter)
    }

    func clearLog() {
        DiagnosticsLog.shared.clear()
        logLines = []
    }

    @discardableResult
    func saveReport(title: String, note: String, includeScreenshot: Bool, screenshot: Data?, extras: [(String, Data)]) -> ProblemReport? {
        var report = ProblemReport(
            title: title.isEmpty ? "Problem report" : title,
            note: note,
            includeScreenshot: includeScreenshot,
            storeNumber: effectiveStoreNumber,
            printerSummary: printers.map { "\($0.label) \($0.widthDots) dots \($0.driver.rawValue)" }.joined(separator: "; "),
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0",
            commit: BuildStamp.commit,
            deviceModel: UIDevice.current.model,
            systemVersion: UIDevice.current.systemVersion
        )
        let folder = reportStore.reportFolder(report.id)
        if includeScreenshot, let screenshot {
            let name = "current.png"
            do {
                try screenshot.write(to: folder.appendingPathComponent(name))
                report.screenshotName = name
            } catch {
                reporterSaveMessage = "The screenshot could not be saved."
                return nil
            }
        }
        var extraNames: [String] = []
        for extra in extras {
            do {
                try extra.1.write(to: folder.appendingPathComponent(extra.0))
                extraNames.append(extra.0)
            } catch {
                reporterSaveMessage = "An attached file could not be saved."
                return nil
            }
        }
        if let tapePNG = pendingTapePNG {
            let name = "tape.png"
            do {
                try tapePNG.write(to: folder.appendingPathComponent(name))
                extraNames.append(name)
                pendingTapePNG = nil
            } catch {
                reporterSaveMessage = "The tape image could not be saved."
                return nil
            }
        }
        report.extraFiles = extraNames
        reports.insert(report, at: 0)
        reports = ReportShare.newestFirst(reports)
        reportStore.save(reports)
        return report
    }

    func saveAndShareReport(title: String, note: String, includeScreenshot: Bool, screenshot: Data?, extras: [(String, Data)]) {
        reporterSaveMessage = ""
        reporterShareURL = nil
        guard let report = saveReport(
            title: title,
            note: note,
            includeScreenshot: includeScreenshot,
            screenshot: screenshot,
            extras: extras
        ) else {
            if reporterSaveMessage.isEmpty {
                reporterSaveMessage = "The report could not be saved."
            }
            return
        }
        reporterSaveMessage = "Saved. Also in Tools > Reports."
        guard let url = shareReport(report) else {
            reporterSaveMessage = "The report was saved, but the share bundle could not be built."
            return
        }
        reporterShareURL = url
    }

    func finishReporterShare() {
        reporterShareURL = nil
        showReporter = false
        reporterSaveMessage = ""
    }

    func shareReport(_ report: ProblemReport) -> URL? {
        let folder = reportStore.reportFolder(report.id)
        let logText = DiagnosticsLog.shared.text(entries: DiagnosticsLog.shared.lastMinutes(30))
        var screenshot: Data?
        if let name = report.screenshotName {
            screenshot = try? Data(contentsOf: folder.appendingPathComponent(name))
        }
        var extras: [(String, Data)] = []
        for name in report.extraFiles {
            if let data = try? Data(contentsOf: folder.appendingPathComponent(name)) {
                extras.append((name, data))
            }
        }
        let zip = ReportBundle.zip(report: report, logText: logText, screenshot: screenshot, extras: extras)
        guard let url = ReportShare.writeBundle(reportID: report.id, zip: zip) else {
            return nil
        }
        if let index = reports.firstIndex(where: { $0.id == report.id }) {
            reports[index].status = .shared
            reportStore.save(reports)
        }
        return url
    }

    func labPrinter() -> SavedPrinter? {
        if let printer = selectedSavedPrinter() {
            if TapeOnlyPrinter.isTapeOnly(printer) {
                return printer
            }
            var next = printer
            let typed = labHost.trimmingCharacters(in: .whitespacesAndNewlines)
            if !typed.isEmpty { next.host = typed }
            if let port = Int(labPort), port > 0 { next.port = port }
            return next
        }
        let typed = labHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else {
            labMessage = "Choose a saved printer or type one host."
            return nil
        }
        let port = Int(labPort) ?? (labDriver == .escpos ? 9100 : 80)
        return SavedPrinter(
            label: "Typed host",
            storeNumber: effectiveStoreNumber ?? "0000",
            location: "Lab",
            driver: labDriver,
            host: typed,
            port: port
        )
    }

    func selectedSavedPrinter() -> SavedPrinter? {
        if let id = selectedPrinterID {
            return printer(id: id)
        }
        return tapeOnlyPrinter()
    }

    private func persistOverrides() {
        if let data = try? JSONEncoder().encode(overrides.overrides) {
            UserDefaults.standard.set(data, forKey: "pwr-selector-overrides")
        }
    }

    private func loadOverrides() -> SelectorOverrideStore {
        guard let data = UserDefaults.standard.data(forKey: "pwr-selector-overrides"),
              let dict = try? JSONDecoder().decode([String: String].self, from: data)
        else {
            return SelectorOverrideStore()
        }
        return SelectorOverrideStore(overrides: dict)
    }
}
