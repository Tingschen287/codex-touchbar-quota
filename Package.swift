// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CodexTouchBarQuota",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .executable(name: "CodexQuotaBar", targets: ["CodexQuotaBar"])
    ],
    targets: [
        .executableTarget(
            name: "CodexQuotaBar",
            path: "Sources/CodexQuotaBar",
            exclude: ["Info.plist"]
        ),
        .testTarget(
            name: "CodexQuotaBarTests",
            dependencies: ["CodexQuotaBar"],
            path: "Tests/CodexQuotaBarTests"
        )
    ]
)
