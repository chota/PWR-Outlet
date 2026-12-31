import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

enum TCPSupport {
    static var streamType: Int32 {
        #if canImport(Glibc)
        return Int32(SOCK_STREAM.rawValue)
        #else
        return SOCK_STREAM
        #endif
    }

    static func open(host: String, port: Int, timeout: TimeInterval) throws -> Int32 {
        let fd = socket(AF_INET, streamType, 0)
        guard fd >= 0 else { throw PrinterFailure.notOnNetwork }
        var flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        addr.sin_addr = in_addr(s_addr: inet_addr(host))
        let started = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                #if canImport(Glibc)
                Glibc.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                #else
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                #endif
            }
        }
        if started == 0 {
            flags = fcntl(fd, F_GETFL, 0)
            _ = fcntl(fd, F_SETFL, flags & ~O_NONBLOCK)
            return fd
        }
        if errno != EINPROGRESS && errno != EALREADY && errno != EWOULDBLOCK {
            let err = errno
            close(fd)
            throw mapErrno(err)
        }
        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let ms = Int32(max(1, timeout * 1000))
        let ready = poll(&pfd, 1, ms)
        if ready == 0 {
            close(fd)
            throw PrinterFailure.timeout
        }
        if ready < 0 {
            close(fd)
            throw PrinterFailure.notOnNetwork
        }
        var soError: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &len)
        if soError != 0 {
            close(fd)
            throw mapErrno(soError)
        }
        flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags & ~O_NONBLOCK)
        var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        return fd
    }

    static func sendAll(_ fd: Int32, _ payload: Data) throws {
        try payload.withUnsafeBytes { raw in
            var sent = 0
            let total = raw.count
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            while sent < total {
                let n = send(fd, base + sent, total - sent, 0)
                if n <= 0 { throw PrinterFailure.timeout }
                sent += n
            }
        }
    }

    static func receive(_ fd: Int32, maxBytes: Int, timeout: TimeInterval) -> Data {
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: min(1024, max(1, maxBytes)))
        let deadline = Date().addingTimeInterval(timeout)
        while collected.count < maxBytes && Date() < deadline {
            let n = recv(fd, &buffer, buffer.count, 0)
            if n > 0 {
                collected.append(contentsOf: buffer[0..<n])
                if collected.contains(0) { break }
            } else {
                break
            }
        }
        return collected
    }

    static func mapErrno(_ err: Int32) -> PrinterFailure {
        if err == ECONNREFUSED { return .refused }
        if err == ETIMEDOUT { return .timeout }
        if err == ENETUNREACH || err == EHOSTUNREACH || err == ENETDOWN {
            return .notOnNetwork
        }
        return .notOnNetwork
    }
}
