import Foundation
import Network
import OutletCore

final class DevicePrinterDiscovery {
    private var browsers: [NWBrowser] = []
    private var found: [DiscoveredPrinter] = []
    private var onUpdate: (([DiscoveredPrinter]) -> Void)?

    func start(types: [String] = BonjourCatalog.declaredTypes, onUpdate: @escaping ([DiscoveredPrinter]) -> Void) {
        stop()
        self.onUpdate = onUpdate
        found = []
        for type in types where BonjourCatalog.declaredTypes.contains(type) {
            let descriptor = NWBrowser.Descriptor.bonjour(type: type, domain: nil)
            let browser = NWBrowser(for: descriptor, using: .tcp)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                self?.ingest(results: results, serviceType: type)
            }
            browser.start(queue: .main)
            browsers.append(browser)
        }
    }

    func stop() {
        browsers.forEach { $0.cancel() }
        browsers = []
        onUpdate = nil
    }

    private func ingest(results: Set<NWBrowser.Result>, serviceType: String) {
        for result in results {
            if case .service(let name, _, _, _) = result.endpoint {
                var txt: [String: String] = [:]
                if case .bonjour(let record) = result.metadata {
                    txt = record.dictionary
                }
                resolve(name: name, endpoint: result.endpoint, serviceType: serviceType, txt: txt)
            }
        }
        onUpdate?(found)
    }

    private func resolve(name: String, endpoint: NWEndpoint, serviceType: String, txt: [String: String]) {
        let connection = NWConnection(to: endpoint, using: .tcp)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            if case .ready = state {
                if let inner = connection.currentPath?.remoteEndpoint,
                   case .hostPort(let host, let port) = inner
                {
                    let item = DiscoveredPrinter(
                        name: name,
                        host: "\(host)",
                        port: Int(port.rawValue),
                        serviceType: serviceType,
                        txt: txt
                    )
                    self.probeAndStore(item)
                }
                connection.cancel()
            } else if case .failed = state {
                connection.cancel()
            }
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            connection.cancel()
        }
    }

    private func probeAndStore(_ item: DiscoveredPrinter) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let reply = try? PrinterLabClient.exchangeForProbe(host: item.host, port: 9100)
            let epos = PrinterLabClient.eposAnswers(host: item.host, port: 80)
            let result = ReceiptPrinterProbe.classify(escposReply: reply, eposAnswered: epos)
            var probed = item
            probed.receiptCapable = result.receiptCapable
            probed.probeLabel = result.label
            if result.driver == .escpos { probed.port = 9100 }
            DispatchQueue.main.async {
                guard let self else { return }
                self.found.removeAll { $0.host.lowercased() == probed.host.lowercased() }
                self.found.append(probed)
                self.found = PrinterDiscoveryMerge.uniqued(self.found)
                self.onUpdate?(self.found)
            }
        }
    }
}
