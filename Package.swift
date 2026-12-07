// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchPlay",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "NotchPlay",
            path: "Sources/NotchPlay",
            resources: [.process("Resources")],
            linkerSettings: [
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"]),
                .linkedFramework("MediaRemote")
            ]
        )
    ]
)
