import Foundation
import XCTest
@testable import OutletCore

final class ShiftBug068Tests: XCTestCase {
    func testReadPathDoesNotSignInWhileSignedOut() {
        var gate = SignedOutGate()
        gate.markSignedOut()
        XCTAssertFalse(gate.canRead)
        XCTAssertFalse(gate.canPrintStats(liveSales: PWRSalesValues(store: "9001")))
        XCTAssertFalse(gate.allowsAutomaticSignIn)
        gate.explicitSignIn()
        XCTAssertTrue(gate.canRead)
    }

    func testBuildNoteHasNoTestDataLine() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let note = try String(contentsOf: root.appendingPathComponent("docs/build-notes/L-080-T1.md"), encoding: .utf8)
        XCTAssertFalse(note.contains("TEST DATA"))
    }
}
