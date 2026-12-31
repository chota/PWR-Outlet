import Foundation

public enum PrinterDriverKind: String, Codable, Equatable, Sendable, CaseIterable {
    case escpos
    case epos
}

public struct PrinterModelInfo: Equatable, Sendable {
    public var name: String
    public var width80: Int
    public var width58: Int?

    public init(name: String, width80: Int, width58: Int?) {
        self.name = name
        self.width80 = width80
        self.width58 = width58
    }
}

public enum PrinterCatalog {
    public static let defaultModel = "TM-T88VI"
    public static let defaultWidthDots = 512
    public static let defaultDriver = PrinterDriverKind.epos
    public static let defaultESCPOSPort = 9100
    public static let defaultEPOSPort = 80
    public static let eposPath = "/cgi-bin/epos/service.cgi"
    public static let eposQuery = "devid=local_printer"

    public static let models: [PrinterModelInfo] = [
        PrinterModelInfo(name: "TM-T88VI", width80: 512, width58: 360),
        PrinterModelInfo(name: "TM-T88V", width80: 512, width58: 360),
        PrinterModelInfo(name: "TM-T20", width80: 576, width58: 420),
        PrinterModelInfo(name: "TM-T20II", width80: 576, width58: 420),
        PrinterModelInfo(name: "TM-m30", width80: 576, width58: 420),
        PrinterModelInfo(name: "TM-m30II", width80: 576, width58: 420),
        PrinterModelInfo(name: "TM-m50II", width80: 512, width58: 360),
        PrinterModelInfo(name: "TM-P20II", width80: 384, width58: nil),
        PrinterModelInfo(name: "Generic ESC/POS", width80: 512, width58: 384),
    ]

    public static func widthDots(model: String, paper58: Bool) -> Int {
        guard let info = models.first(where: { $0.name == model }) else {
            return defaultWidthDots
        }
        if paper58, let width58 = info.width58 {
            return width58
        }
        return info.width80
    }
}

public enum PrinterLocation {
    public static let choices = ["Cut Table", "DE Printer", "Makeline", "Front Counter"]
    public static let defaultLocation = "Cut Table"

    public static func automaticLabel(storeNumber: String, location: String) -> String {
        "\(storeNumber) - \(location)"
    }
}

public struct SavedPrinter: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var storeNumber: String
    public var location: String
    public var model: String
    public var driver: PrinterDriverKind
    public var host: String
    public var port: Int
    public var widthDots: Int
    public var cut: Bool
    public var labelEdited: Bool

    public init(
        id: String = UUID().uuidString,
        label: String,
        storeNumber: String,
        location: String,
        model: String = PrinterCatalog.defaultModel,
        driver: PrinterDriverKind = PrinterCatalog.defaultDriver,
        host: String,
        port: Int,
        widthDots: Int = PrinterCatalog.defaultWidthDots,
        cut: Bool = true,
        labelEdited: Bool = false
    ) {
        self.id = id
        self.label = label
        self.storeNumber = storeNumber
        self.location = location
        self.model = model
        self.driver = driver
        self.host = host
        self.port = port
        self.widthDots = widthDots
        self.cut = cut
        self.labelEdited = labelEdited
    }

    public mutating func refreshAutomaticLabel(storeNumber: String) {
        self.storeNumber = storeNumber
        if !labelEdited {
            label = PrinterLocation.automaticLabel(storeNumber: storeNumber, location: location)
        }
    }
}

public enum PrinterLabelEdit {
    /// A saved-list refresh is not a rename. Only a person's own label change marks edited.
    public static func marksEdited(previous: String, next: String, syncingFromList: Bool) -> Bool {
        !syncingFromList && previous != next
    }

    public static func applyingUserLabel(_ printer: SavedPrinter, label: String) -> SavedPrinter {
        var next = printer
        if marksEdited(previous: printer.label, next: label, syncingFromList: false) {
            next.label = label
            next.labelEdited = true
        }
        return next
    }

    public static func syncingFromList(_ printer: SavedPrinter, list: [SavedPrinter]) -> SavedPrinter {
        list.first(where: { $0.id == printer.id }) ?? printer
    }
}

public protocol PrinterStoring: AnyObject {
    func load() -> [SavedPrinter]
    func save(_ printers: [SavedPrinter])
}

public final class MemoryPrinterStore: PrinterStoring {
    private var printers: [SavedPrinter] = []
    public init() {}
    public func load() -> [SavedPrinter] { printers }
    public func save(_ printers: [SavedPrinter]) { self.printers = printers }
}

public final class FilePrinterStore: PrinterStoring {
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() -> [SavedPrinter] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([SavedPrinter].self, from: data)) ?? []
    }

    public func save(_ printers: [SavedPrinter]) {
        guard let data = try? JSONEncoder().encode(printers) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

public struct DiscoveredPrinter: Equatable, Sendable {
    public var name: String
    public var host: String
    public var port: Int
    public var serviceType: String

    public init(name: String, host: String, port: Int, serviceType: String) {
        self.name = name
        self.host = host
        self.port = port
        self.serviceType = serviceType
    }
}

public enum PrinterDiscoveryMerge {
    public static let serviceTypes = [
        "_pdl-datastream._tcp",
        "_printer._tcp",
        "_http._tcp",
    ]

    public static func uniqued(_ items: [DiscoveredPrinter]) -> [DiscoveredPrinter] {
        var seen = Set<String>()
        var result: [DiscoveredPrinter] = []
        for item in items {
            let key = "\(item.host.lowercased()):\(item.port)"
            if seen.insert(key).inserted {
                result.append(item)
            }
        }
        return result
    }
}
