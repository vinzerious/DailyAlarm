// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DailyAlarmCore",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "DailyAlarmCore", targets: ["DailyAlarmCore"]),
    ],
    targets: [
        .target(name: "DailyAlarmCore"),
        .testTarget(name: "DailyAlarmCoreTests", dependencies: ["DailyAlarmCore"]),
    ]
)
