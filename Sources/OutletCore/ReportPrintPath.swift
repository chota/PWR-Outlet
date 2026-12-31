import Foundation

/// Shared preview and print path. Preview uses the same 1-bit bitmap the
/// selected printer's driver will encode. Print sends that bitmap only on tap.
public struct PreparedReportPrint: Equatable, Sendable {
    public var receipt: RenderedReceipt
    public var encoded: Data
    public var printer: SavedPrinter

    public init(receipt: RenderedReceipt, encoded: Data, printer: SavedPrinter) {
        self.receipt = receipt
        self.encoded = encoded
        self.printer = printer
    }
}

public enum ReportPrintPath {
    public static func encode(receipt: RenderedReceipt, printer: SavedPrinter) -> Data {
        switch printer.driver {
        case .escpos:
            return ESCPOSEncoder.encode(receipt: receipt, cut: printer.cut, bandHeight: printer.bandHeight)
        case .epos:
            return EPOSEncoder.encode(receipt: receipt, cut: printer.cut)
        }
    }

    public static func prepare(receipt: RenderedReceipt, printer: SavedPrinter) -> PreparedReportPrint {
        PreparedReportPrint(receipt: receipt, encoded: encode(receipt: receipt, printer: printer), printer: printer)
    }

    public static func send(
        prepared: PreparedReportPrint,
        transport: PrinterTransport,
        allowLoopback: Bool
    ) async -> PrinterSendResult {
        await PrinterJobSender.send(
            receipt: prepared.receipt,
            printer: prepared.printer,
            transport: transport,
            allowLoopback: allowLoopback
        )
    }
}
