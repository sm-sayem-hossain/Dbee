// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Dbee",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Dbee", targets: ["Dbee"])
    ],
    targets: [
        .executableTarget(
            name: "Dbee",
            path: "Sources/Dbee",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
