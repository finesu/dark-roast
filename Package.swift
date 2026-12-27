// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DarkRoast",
    platforms: [.macOS(.v14)],
    targets: [
        // Everything lives in the library so the tests can reach it. The executable only starts it.
        .target(name: "DarkRoastKit"),
        .executableTarget(name: "DarkRoast", dependencies: ["DarkRoastKit"]),
        .testTarget(name: "DarkRoastKitTests", dependencies: ["DarkRoastKit"]),
    ]
)
