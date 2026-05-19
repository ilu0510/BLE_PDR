// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WayfindingCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "Layer1Acquisition",    targets: ["Layer1Acquisition"]),
        .library(name: "Layer2RSSI",           targets: ["Layer2RSSI"]),
        .library(name: "Layer25CarryMode",     targets: ["Layer25CarryMode"]),
        .library(name: "Layer3Ranging",        targets: ["Layer3Ranging"]),
        .library(name: "Layer4aTrilateration", targets: ["Layer4aTrilateration"]),
        .library(name: "VenueBundle",          targets: ["VenueBundle"]),
        .library(name: "FusionSeam",           targets: ["FusionSeam"]),
    ],
    targets: [
        // Layer 1: no dependencies (pure platform API wrappers)
        .target(name: "Layer1Acquisition",
                dependencies: [],
                path: "Sources/Layer1Acquisition"),

        // Layer 2: depends on Layer 1 for the Layer1BLESample input type
        .target(name: "Layer2RSSI",
                dependencies: ["Layer1Acquisition"],
                path: "Sources/Layer2RSSI"),

        // Layer 2.5: depends on Layer 1 (Layer1IMUSample) and Layer 2 (for co-location)
        .target(name: "Layer25CarryMode",
                dependencies: ["Layer1Acquisition", "Layer2RSSI"],
                path: "Sources/Layer25CarryMode"),

        // Layer 3: depends on Layer 2 (input schema) and VenueBundle (parameter lookup).
        // Does NOT depend on Layer25CarryMode — CarryModeStateSnapshot is defined locally
        // in Layer3Processor.swift to avoid a circular dep (L2.5 → L3 and L3 → L2.5).
        .target(name: "Layer3Ranging",
                dependencies: ["Layer2RSSI", "VenueBundle"],
                path: "Sources/Layer3Ranging"),

        // Layer 4a: depends on Layer 3 output schema and VenueBundle for coordinates
        .target(name: "Layer4aTrilateration",
                dependencies: ["Layer3Ranging", "VenueBundle"],
                path: "Sources/Layer4aTrilateration"),

        // VenueBundle: no dependencies (plain Codable JSON model)
        .target(name: "VenueBundle",
                dependencies: [],
                path: "Sources/VenueBundle",
                resources: [.copy("SampleVenueBundle.json")]),

        // FusionSeam: future Layer 5 + PDR interfaces
        .target(name: "FusionSeam",
                dependencies: ["Layer4aTrilateration"],
                path: "Sources/FusionSeam"),

        // ── Test targets ──────────────────────────────────────────────────────
        .testTarget(name: "Layer2Tests",
                    dependencies: ["Layer2RSSI", "Layer1Acquisition"],
                    path: "Tests/Layer2Tests"),

        .testTarget(name: "Layer3Tests",
                    dependencies: ["Layer3Ranging", "Layer2RSSI", "VenueBundle", "Layer1Acquisition"],
                    path: "Tests/Layer3Tests"),

        .testTarget(name: "Layer25Tests",
                    dependencies: ["Layer25CarryMode", "Layer1Acquisition"],
                    path: "Tests/Layer25Tests"),

        .testTarget(name: "ClockTests",
                    dependencies: ["Layer1Acquisition"],
                    path: "Tests/ClockTests"),
    ]
)
