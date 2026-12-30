// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "swift-mcp-matter",
    platforms: [
        .macOS("15.4"),
    ],
    products: [
        .executable(name: "swift-mcp-matter", targets: ["swift-mcp-matter"]),
    ],
    dependencies: [
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "1.0.0"),
    ],
    targets: [
        .executableTarget(
            name: "swift-mcp-matter",
            dependencies: [
                .product(name: "MCP", package: "swift-sdk"),
            ],
            exclude: ["Info.plist"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .linkedFramework("Matter"),
                .linkedFramework("Security"),
                .linkedFramework("Foundation"),
                .linkedFramework("Network"),
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/swift-mcp-matter/Info.plist",
                ]),
            ]
        ),
        .testTarget(
            name: "MatterTests",
            dependencies: ["swift-mcp-matter"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
