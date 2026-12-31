import Foundation
import Network
import OutletCore

struct DevicePrinterTransport: PrinterTransport {
    func sendRaw(host: String, port: Int, payload: Data, timeout: TimeInterval) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let connection = NWConnection(
                host: NWEndpoint.Host(host),
                port: NWEndpoint.Port(rawValue: UInt16(port)) ?? 9100,
                using: .tcp
            )
            let queue = DispatchQueue(label: "pwroutlet.printer.tcp")
            var finished = false
            func finish(_ error: Error?) {
                guard !finished else { return }
                finished = true
                connection.cancel()
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) {
                finish(PrinterFailure.timeout)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.send(content: payload, completion: .contentProcessed { error in
                        finish(error)
                    })
                case .failed(let error):
                    finish(error)
                case .waiting(let error):
                    finish(error)
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
    }

    func postXML(url: URL, body: Data, timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("text/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("\"\"", forHTTPHeaderField: "SOAPAction")
        request.httpBody = body
        let session = URLSession(configuration: .ephemeral, delegate: LocalOnlyRedirectDelegate(), delegateQueue: nil)
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw PrinterFailure.notOnNetwork
            }
            if let finalURL = http.url, let host = finalURL.host,
               !PrinterHostPolicy.isAllowed(host, allowLoopback: false)
            {
                throw PrinterFailure.hostNotAllowed
            }
            return data
        } catch let error as URLError {
            switch error.code {
            case .timedOut:
                throw PrinterFailure.timeout
            case .cannotConnectToHost:
                throw PrinterFailure.refused
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost:
                throw PrinterFailure.notOnNetwork
            default:
                throw error
            }
        }
    }
}

private final class LocalOnlyRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url, let host = url.host,
              PrinterHostPolicy.isAllowed(host, allowLoopback: false)
        else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
