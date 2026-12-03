// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BatteryStatus",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "BatteryStatus", targets: ["BatteryStatus"]),
        .executable(name: "batt", targets: ["batt"]),
        .library(name: "BatteryCore", targets: ["BatteryCore"]),
    ],
    targets: [
        .target(
            name: "BatteryCore",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "BatteryStatus",
            dependencies: ["BatteryCore"],
            linkerSettings: [.linkedFramework("ServiceManagement")]
        ),
        .executableTarget(
            name: "batt",
            dependencies: ["BatteryCore"]
        ),
        .testTarget(
            name: "BatteryCoreTests",
            dependencies: ["BatteryCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
