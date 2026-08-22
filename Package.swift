// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "NetworkWatch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NetworkWatch", targets: ["NetworkWatch"])
    ],
    targets: [
        .executableTarget(
            name: "NetworkWatch",
            path: "Sources/NetworkWatch"
        )
    ]
)
