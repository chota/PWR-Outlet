import Foundation
import XCTest

final class NetworkHostsTests: XCTestCase {
    func testNetworkHostsFileContainsOnlyHostAndURLConstants() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("Sources/OutletCore/NetworkHosts.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        let allowed = try NSRegularExpression(
            pattern: #"^\s*(?://.*|import Foundation|public enum NetworkHosts \{|public static let [A-Za-z][A-Za-z0-9]* = "[^"]+"|\})?\s*$"#
        )
        for (index, raw) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let line = String(raw)
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            XCTAssertNotNil(
                allowed.firstMatch(in: line, options: [], range: range),
                "NetworkHosts.swift:\(index + 1) is not a host or URL constant: \(line)"
            )
        }
        XCTAssertTrue(text.contains("pwrHost"))
        XCTAssertTrue(text.contains("findAddressURL"))
        XCTAssertTrue(text.contains("storeLocatorURL"))
        XCTAssertTrue(text.contains("storeProfilePrefix"))
        XCTAssertFalse(text.contains("graphql"))
    }
}
