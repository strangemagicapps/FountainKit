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
    targets: [
        .target(name: "FountainKit"),
        .testTarget(name: "FountainKitTests", dependencies: ["FountainKit"],
                    resources: [.copy("Fixtures")]),
        .target(name: "FountainUI", dependencies: ["FountainKit"]),
        .testTarget(name: "FountainUITests", dependencies: ["FountainUI"]),
    ]
)
