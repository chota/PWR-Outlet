import Combine
import Foundation
import Network
import OutletCore
#if canImport(Darwin)
import Darwin
#endif

struct PhoneNetworkSnapshot: Equatable {
    var wifiIP: String
    var subnetMask: String
    var pathLabel: String
    var localNetwork: String
}

enum DeviceNetworkInfo {
    static func snapshot(path: NWPath?) -> PhoneNetworkSnapshot {
        let addresses = interfaceIPv4()
        let wifi = addresses.first(where: { $0.name.hasPrefix("en") }) ?? addresses.first
        let pathLabel: String
        if let path {
            if path.usesInterfaceType(.wifi) {
                pathLabel = "Wi-Fi"
            } else if path.usesInterfaceType(.cellular) {
                pathLabel = "Cellular"
            } else if path.status == .satisfied {
                pathLabel = "Connected"
            } else {
                pathLabel = "Not connected"
            }
        } else {
            pathLabel = wifi == nil ? "Unknown" : "Wi-Fi"
        }
        return PhoneNetworkSnapshot(
            wifiIP: wifi?.ip ?? "Unavailable",
            subnetMask: wifi?.mask ?? "Unavailable",
            pathLabel: pathLabel,
            localNetwork: "Not checked yet"
        )
    }

    static func probeLocalNetwork(host: String, timeout: TimeInterval = 1.0) -> String {
        let result = PortCheck.probe(host: host, port: 9100, timeout: timeout)
        switch result.state {
        case .open:
            return "Local network allowed. The printer port answered."
        case .closed:
            return "Local network allowed. The printer port is closed."
        case .timeout:
            return "The local network check timed out. If a prompt appeared, allow local network access. You can also open Settings."
        }
    }

    private struct IPv4Info {
        var name: String
        var ip: String
        var mask: String
    }

    private static func interfaceIPv4() -> [IPv4Info] {
        var items: [IPv4Info] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(first) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let flags = Int32(current.pointee.ifa_flags)
            if let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
               (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0
            {
                let name = String(cString: current.pointee.ifa_name)
                let ip = ipv4String(addr)
                var mask = "Unavailable"
                if let netmask = current.pointee.ifa_netmask {
                    mask = ipv4String(netmask) ?? "Unavailable"
                }
                if let ip {
                    items.append(IPv4Info(name: name, ip: ip, mask: mask))
                }
            }
            cursor = current.pointee.ifa_next
        }
        return items
    }

    private static func ipv4String(_ addr: UnsafePointer<sockaddr>) -> String? {
        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let result = getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
        guard result == 0 else { return nil }
        return String(cString: hostname)
    }
}

final class PathObserver: ObservableObject {
    @Published var path: NWPath?
    private let monitor = NWPathMonitor()
    private var started = false

    /// Starts only after the user asks for a network refresh.
    func startIfNeeded() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.path = path
            }
        }
        monitor.start(queue: DispatchQueue(label: "pwroutlet.path"))
    }
}
