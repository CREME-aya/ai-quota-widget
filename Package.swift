// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AIQuotaWidget",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "QuotaCore", type: .static, targets: ["QuotaCore"]),
        .executable(name: "AIQuota", targets: ["QuotaApp"])
    ],
    targets: [
        .target(name: "QuotaCore"),
        .executableTarget(name: "QuotaApp", dependencies: ["QuotaCore"]),
        .testTarget(name: "QuotaCoreTests", dependencies: ["QuotaCore"])
    ]
)
