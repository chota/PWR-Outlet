import Foundation
@testable import OutletCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

final class LoopbackPrinterTransport: PrinterTransport, @unchecked Sendable {
    func sendRaw(host: String, port: Int, payload: Data, timeout: TimeInterval) async throws {
        try sendTCP(host: host, port: port, payload: payload, timeout: timeout)
    }

    func postXML(url: URL, body: Data, timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.httpBody = body
        request.setValue("text/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await URLSession.shared.data(for: request)
        return data
    }
}

final class FakeTCPPrinter: @unchecked Sendable {
    private var serverFD: Int32 = -1
    private var thread: Thread?
    private let lock = NSLock()
    private var jobs: [Data] = []
    private(set) var port: UInt16 = 0

    func start() throws -> UInt16 {
        serverFD = socket(AF_INET, sockStreamType, 0)
        guard serverFD >= 0 else { throw POSIXError(.EIO) }
        var yes: Int32 = 1
        setsockopt(serverFD, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(serverFD, 4) == 0 else { throw POSIXError(.EIO) }
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(serverFD, $0, &len)
            }
        }
        port = UInt16(bigEndian: bound.sin_port)
        let thread = Thread { [weak self] in self?.acceptLoop() }
        thread.start()
        self.thread = thread
        return port
    }

    func stop() {
        if serverFD >= 0 {
            close(serverFD)
            serverFD = -1
        }
    }

    func waitForJob(timeout: TimeInterval = 3) -> Data? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            lock.lock()
            let job = jobs.first
            lock.unlock()
            if let job { return job }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return nil
    }

    private func acceptLoop() {
        while serverFD >= 0 {
            let client = accept(serverFD, nil, nil)
            if client < 0 { break }
            var collected = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = recv(client, &buffer, buffer.count, 0)
                if n <= 0 { break }
                collected.append(contentsOf: buffer[0..<n])
            }
            close(client)
            lock.lock()
            jobs.append(collected)
            lock.unlock()
        }
    }
}

final class FakeHTTPPrinter: @unchecked Sendable {
    private var serverFD: Int32 = -1
    private let lock = NSLock()
    private var body: Data?
    private(set) var lastPath: String?
    private(set) var port: UInt16 = 0

    func start() throws -> UInt16 {
        serverFD = socket(AF_INET, sockStreamType, 0)
        guard serverFD >= 0 else { throw POSIXError(.EIO) }
        var yes: Int32 = 1
        setsockopt(serverFD, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(serverFD, 4) == 0 else { throw POSIXError(.EIO) }
        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(serverFD, $0, &len)
            }
        }
        port = UInt16(bigEndian: bound.sin_port)
        Thread { [weak self] in self?.acceptLoop() }.start()
        return port
    }

    func stop() {
        if serverFD >= 0 {
            close(serverFD)
            serverFD = -1
        }
    }

    func waitForBody(timeout: TimeInterval = 3) -> Data? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            lock.lock()
            let value = body
            lock.unlock()
            if let value { return value }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return nil
    }

    private func acceptLoop() {
        while serverFD >= 0 {
            let client = accept(serverFD, nil, nil)
            if client < 0 { break }
            handle(client)
            close(client)
        }
    }

    private func handle(_ client: Int32) {
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = recv(client, &buffer, buffer.count, 0)
            if n <= 0 { break }
            collected.append(contentsOf: buffer[0..<n])
            if let range = collected.range(of: Data("\r\n\r\n".utf8)) {
                let header = String(decoding: collected[..<range.lowerBound], as: UTF8.self)
                let length = contentLength(header)
                let bodyStart = range.upperBound
                if collected.count - bodyStart >= length {
                    break
                }
            }
        }
        let text = String(decoding: collected, as: UTF8.self)
        if let line = text.split(separator: "\r\n").first {
            let parts = line.split(separator: " ")
            if parts.count >= 2 {
                lock.lock()
                lastPath = String(parts[1])
                lock.unlock()
            }
        }
        if let range = collected.range(of: Data("\r\n\r\n".utf8)) {
            lock.lock()
            body = collected[range.upperBound...]
            lock.unlock()
        }
        let responseBody = "<response success=\"true\" code=\"\" status=\"0\"/>"
        let response = "HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\nContent-Length: \(responseBody.utf8.count)\r\nConnection: close\r\n\r\n\(responseBody)"
        _ = response.withCString { ptr in
            send(client, ptr, strlen(ptr), 0)
        }
    }

    private func contentLength(_ header: String) -> Int {
        for line in header.split(separator: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2, parts[0].lowercased() == "content-length" {
                return Int(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0
            }
        }
        return 0
    }
}

private var sockStreamType: Int32 {
    #if canImport(Glibc)
    return Int32(SOCK_STREAM.rawValue)
    #else
    return SOCK_STREAM
    #endif
}

private func sendTCP(host: String, port: Int, payload: Data, timeout: TimeInterval) throws {
    let fd = socket(AF_INET, sockStreamType, 0)
    guard fd >= 0 else { throw PrinterFailure.notOnNetwork }
    defer { close(fd) }
    var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    var addr = sockaddr_in()
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = in_port_t(UInt16(port).bigEndian)
    addr.sin_addr = in_addr(s_addr: inet_addr(host))
    let connected = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    if connected != 0 {
        if errno == ECONNREFUSED { throw PrinterFailure.refused }
        if errno == ETIMEDOUT { throw PrinterFailure.timeout }
        throw PrinterFailure.notOnNetwork
    }
    try payload.withUnsafeBytes { raw in
        var sent = 0
        let total = raw.count
        let base = raw.bindMemory(to: UInt8.self).baseAddress!
        while sent < total {
            let n = send(fd, base + sent, total - sent, 0)
            if n <= 0 { throw PrinterFailure.timeout }
            sent += n
        }
    }
}
