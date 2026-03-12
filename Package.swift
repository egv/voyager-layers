// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VoyagerLayers",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(
            name: "voyager-layers",
            path: "Sources/VoyagerLayers",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("Cocoa"),
            ]
        ),
    ]
)
