import Foundation
import Network
import OutletCore
#if canImport(Darwin)
import Darwin
#endif

struct PhoneNetworkSnapshot: Equatable {
    var wifiIP: String
    var subnetMask: String
    var router: String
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
            router: defaultGateway() ?? "Unavailable",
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
                    mask = ipv4String(netmask)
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

    private static func defaultGateway() -> String? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_DUMP, 0]
        var length = 0
        guard sysctl(&mib, u_int(mib.count), nil, &length, nil, 0) == 0, length > 0 else {
            return nil
        }
        var buffer = [UInt8](repeating: 0, count: length)
        let status = buffer.withUnsafeMutableBytes { raw in
            sysctl(&mib, u_int(mib.count), raw.baseAddress, &length, nil, 0)
        }
        guard status == 0 else { return nil }
        var offset = 0
        while offset + MemoryLayout<rt_msghdr>.size <= length {
            let header = buffer.withUnsafeBytes { raw -> rt_msghdr in
                raw.load(fromByteOffset: offset, as: rt_msghdr.self)
            }
            let messageLength = Int(header.rtm_msglen)
            if messageLength <= 0 { break }
            if header.rtm_flags & RTF_GATEWAY != 0 {
                var cursor = offset + MemoryLayout<rt_msghdr>.size
                var destination: String?
                var gateway: String?
                var addresses = header.rtm_addrs
                for index in 0..<RTAX_MAX {
                    let bit = Int32(1 << index)
                    if addresses & bit == 0 { continue }
                    guard cursor + MemoryLayout<sockaddr>.size <= length else { break }
                    let family = buffer[cursor + 1]
                    let size = Int(buffer[cursor])
                    let step = size == 0 ? 4 : ((size + 3) & ~3)
                    if family == UInt8(AF_INET), cursor + 8 <= length {
                        let ip = "\(buffer[cursor + 4]).\(buffer[cursor + 5]).\(buffer[cursor + 6]).\(buffer[cursor + 7])"
                        if index == RTAX_DST { destination = ip }
                        if index == RTAX_GATEWAY { gateway = ip }
                    }
                    cursor += step
                    addresses &= ~bit
                }
                if destination == "0.0.0.0", let gateway, gateway != "0.0.0.0" {
                    return gateway
                }
            }
            offset += messageLength
        }
        return nil
    }
}

final class PathObserver: ObservableObject {
    @Published var path: NWPath?
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.path = path
            }
        }
        monitor.start(queue: DispatchQueue(label: "pwroutlet.path"))
    }
}
