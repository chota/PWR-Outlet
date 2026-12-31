import Foundation
@testable import OutletCore

enum FixtureSupport {
    static func fixtureURL(_ name: String) -> URL {
        let bundle = Bundle.module
        let candidates = [
            bundle.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"),
            bundle.url(forResource: name, withExtension: nil),
        ]
        for url in candidates {
            if let url { return url }
        }
        fatalError("missing fixture \(name)")
    }

    static func calloutInput() throws -> P1Input {
        try P1InputLoader.load(from: fixtureURL("p1-callout.input.json"))
    }

    static func expectedCalloutLines() throws -> [String] {
        let text = try String(contentsOf: fixtureURL("p1-callout.expected.txt"), encoding: .utf8)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let start = lines.firstIndex(where: { $0.hasPrefix("🌶️ ") }) else {
            fatalError("expected fixture has no store header")
        }
        var slice = Array(lines[start...])
        while slice.last == "" {
            slice.removeLast()
        }
        return slice
    }

    static func mutatedInput(_ mutate: (inout [String: Any]) -> Void) throws -> P1Input {
        let data = try Data(contentsOf: fixtureURL("p1-callout.input.json"))
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        mutate(&object)
        let encoded = try JSONSerialization.data(withJSONObject: object)
        return try P1InputLoader.load(from: encoded)
    }
}
