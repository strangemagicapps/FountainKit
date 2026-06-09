// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "FountainKit",
    platforms: [
        .macOS(.v27),
    ],
    products: [
        .library(name: "FountainKit", targets: ["FountainKit"]),
        .library(name: "FountainUI", targets: ["FountainUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/Defaults", from: "9.0.0"),
    ],
    targets: [
        .target(name: "FountainKit"),
        .testTarget(name: "FountainKitTests", dependencies: ["FountainKit"]),
        .target(
            name: "FountainUI",
            dependencies: [
                "FountainKit",
                .product(name: "Defaults", package: "Defaults"),
            ]
        ),
        .testTarget(
            name: "FountainUITests",
            dependencies: [
                "FountainUI",
                .product(name: "Defaults", package: "Defaults"),
            ]
        ),
    ]
)
