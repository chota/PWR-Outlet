import Foundation
import Network
import OutletCore

final class DevicePrinterDiscovery {
    private var browsers: [NWBrowser] = []
    private var found: [DiscoveredPrinter] = []
    private var onUpdate: (([DiscoveredPrinter]) -> Void)?

    func start(onUpdate: @escaping ([DiscoveredPrinter]) -> Void) {
        stop()
        self.onUpdate = onUpdate
        found = []
        for type in PrinterDiscoveryMerge.serviceTypes {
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
                resolve(name: name, endpoint: result.endpoint, serviceType: serviceType)
            }
        }
        onUpdate?(PrinterDiscoveryMerge.uniqued(found))
    }

    private func resolve(name: String, endpoint: NWEndpoint, serviceType: String) {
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
                        serviceType: serviceType
                    )
                    self.found.append(item)
                    self.onUpdate?(PrinterDiscoveryMerge.uniqued(self.found))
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
}
