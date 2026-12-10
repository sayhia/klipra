// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Klipra",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Klipra", targets: ["Klipra"])
    ],
    targets: [
        .executableTarget(
            name: "Klipra",
            path: "Sources/Klipra",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "KlipraTests",
            dependencies: ["Klipra"],
            path: "Tests/KlipraTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
