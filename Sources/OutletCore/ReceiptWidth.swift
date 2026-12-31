import Foundation

public enum ReceiptWidthError: Error, Equatable {
    case outOfRange(Int)
}

public enum ReceiptWidth {
    public static let minimum = 256
    public static let maximum = 832

    public static func validate(_ dots: Int) throws -> Int {
        guard dots >= minimum && dots <= maximum else {
            throw ReceiptWidthError.outOfRange(dots)
        }
        return dots
    }
}
