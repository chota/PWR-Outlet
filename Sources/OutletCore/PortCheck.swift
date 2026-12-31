import Foundation

public enum PortCheckState: String, Equatable, Sendable {
    case open
    case closed
    case timeout
}

public struct PortCheckResult: Equatable, Sendable {
    public var host: String
    public var port: Int
    public var state: PortCheckState
    public var milliseconds: Int

    public init(host: String, port: Int, state: PortCheckState, milliseconds: Int) {
        self.host = host
        self.port = port
        self.state = state
        self.milliseconds = milliseconds
    }

    public var line: String {
        "Port \(port): \(state.rawValue) (\(milliseconds) ms)"
    }
}

/// TCP connect to one host only. Never walks a subnet or address range.
public enum PortCheck {
    public static let printerPorts = [9100, 80, 443, 515, 631]

    public static func check(
        host: String,
        ports: [Int] = printerPorts,
        timeout: TimeInterval = 1.5,
        allowLoopback: Bool = false
    ) -> [PortCheckResult] {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PrinterHostPolicy.isAllowed(trimmed, allowLoopback: allowLoopback) || allowLoopback && trimmed == "127.0.0.1" else {
            return ports.map {
                PortCheckResult(host: trimmed, port: $0, state: .closed, milliseconds: 0)
            }
        }
        return ports.map { port in
            probe(host: trimmed, port: port, timeout: timeout)
        }
    }

    public static func probe(host: String, port: Int, timeout: TimeInterval) -> PortCheckResult {
        let started = Date()
        do {
            let fd = try TCPSupport.open(host: host, port: port, timeout: timeout)
            close(fd)
            let ms = Int((Date().timeIntervalSince(started) * 1000).rounded())
            return PortCheckResult(host: host, port: port, state: .open, milliseconds: max(0, ms))
        } catch let failure as PrinterFailure {
            let ms = Int((Date().timeIntervalSince(started) * 1000).rounded())
            let state: PortCheckState
            switch failure {
            case .timeout:
                state = .timeout
            case .refused:
                state = .closed
            default:
                state = ms >= Int(timeout * 1000) - 20 ? .timeout : .closed
            }
            return PortCheckResult(host: host, port: port, state: state, milliseconds: max(0, ms))
        } catch {
            let ms = Int((Date().timeIntervalSince(started) * 1000).rounded())
            return PortCheckResult(host: host, port: port, state: .closed, milliseconds: max(0, ms))
        }
    }

    public static func latencyTries(host: String, port: Int, tries: Int = 10, timeout: TimeInterval = 1.5) -> (min: Int, avg: Int, max: Int, samples: [Int]) {
        var samples: [Int] = []
        for _ in 0..<tries {
            let result = probe(host: host, port: port, timeout: timeout)
            samples.append(result.milliseconds)
        }
        let minValue = samples.min() ?? 0
        let maxValue = samples.max() ?? 0
        let avg = samples.isEmpty ? 0 : samples.reduce(0, +) / samples.count
        return (minValue, avg, maxValue, samples)
    }
}

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
