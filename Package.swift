// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PWROutlet",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(name: "OutletCore", targets: ["OutletCore"]),
    ],
    targets: [
        .target(
            name: "CStbTrueType",
            path: "Sources/CStbTrueType",
            publicHeadersPath: "include"
        ),
        .target(
            name: "OutletCore",
            dependencies: ["CStbTrueType"],
            path: "Sources/OutletCore",
            resources: [
                // .process keeps the iOS Simulator resource bundle signable.
                // .copy("Resources") makes Xcode treat the folder as a bundle
                // and Simulator CodeSign fails with "bundle format unrecognized".
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "OutletCoreTests",
            dependencies: ["OutletCore"],
            path: "Tests/OutletCoreTests",
            resources: [
                .copy("Fixtures"),
            ]
        ),
    ]
)
