import Foundation

public enum ReportStatus: String, Codable, Equatable, Sendable {
    case new
    case shared
}

public struct ProblemReport: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var note: String
    public var createdAt: Date
    public var status: ReportStatus
    public var includeScreenshot: Bool
    public var screenshotName: String?
    public var extraFiles: [String]
    public var storeNumber: String?
    public var printerSummary: String
    public var appVersion: String
    public var commit: String
    public var deviceModel: String
    public var systemVersion: String

    public init(
        id: String = UUID().uuidString,
        title: String,
        note: String,
        createdAt: Date = Date(),
        status: ReportStatus = .new,
        includeScreenshot: Bool = true,
        screenshotName: String? = nil,
        extraFiles: [String] = [],
        storeNumber: String? = nil,
        printerSummary: String = "",
        appVersion: String = "0.1.0",
        commit: String = "",
        deviceModel: String = "",
        systemVersion: String = ""
    ) {
        self.id = id
        self.title = title
        self.note = note
        self.createdAt = createdAt
        self.status = status
        self.includeScreenshot = includeScreenshot
        self.screenshotName = screenshotName
        self.extraFiles = extraFiles
        self.storeNumber = storeNumber
        self.printerSummary = printerSummary
        self.appVersion = appVersion
        self.commit = commit
        self.deviceModel = deviceModel
        self.systemVersion = systemVersion
    }
}

public enum ReportBundle {
    public static func markdown(_ report: ProblemReport, logText: String) -> String {
        let lines = [
            "# \(DiagnosticsRedaction.redact(report.title))",
            "",
            DiagnosticsRedaction.redact(report.note),
            "",
            "- Status: \(report.status.rawValue)",
            "- Created: \(DiagnosticsLog.stamp(report.createdAt))",
            "- App version: \(report.appVersion)",
            "- Commit: \(report.commit)",
            "- Device: \(report.deviceModel)",
            "- System: \(report.systemVersion)",
            "- Store: \(report.storeNumber ?? "none")",
            "- Printers: \(report.printerSummary)",
            "",
            "## Diagnostics (last 30 minutes)",
            "",
            DiagnosticsRedaction.redact(logText),
        ]
        return lines.joined(separator: "\n")
    }

    public static func zip(
        report: ProblemReport,
        logText: String,
        screenshot: Data?,
        extras: [(String, Data)]
    ) -> Data {
        var entries = [
            ZipEntry(path: "report.md", data: Data(markdown(report, logText: logText).utf8)),
            ZipEntry(path: "log.txt", data: Data(DiagnosticsRedaction.redact(logText).utf8)),
        ]
        if report.includeScreenshot, let screenshot {
            entries.append(ZipEntry(path: "screenshots/current.png", data: screenshot))
        }
        for extra in extras {
            entries.append(ZipEntry(path: "screenshots/\(extra.0)", data: extra.1))
        }
        return ZipStore.archive(entries)
    }
}

public enum ReportShare {
    public static func writeBundle(reportID: String, zip: Data, folder: URL = FileManager.default.temporaryDirectory) -> URL? {
        let url = folder.appendingPathComponent("PWR-Outlet-report-\(reportID).zip")
        do {
            try zip.write(to: url, options: .atomic)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return url
        } catch {
            return nil
        }
    }

    public static func newestFirst(_ reports: [ProblemReport]) -> [ProblemReport] {
        reports.sorted { $0.createdAt > $1.createdAt }
    }
}

public final class FileReportStore {
    private let folder: URL
    private let indexURL: URL

    public init(folder: URL) {
        self.folder = folder
        self.indexURL = folder.appendingPathComponent("reports.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    public func load() -> [ProblemReport] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        return (try? JSONDecoder().decode([ProblemReport].self, from: data)) ?? []
    }

    public func save(_ reports: [ProblemReport]) {
        guard let data = try? JSONEncoder().encode(reports) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    public func reportFolder(_ id: String) -> URL {
        let url = folder.appendingPathComponent(id, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
