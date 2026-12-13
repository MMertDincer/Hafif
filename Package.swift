// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Hafif",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Hafif",
            path: "Sources/Hafif",
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
            ]
        ),
        .testTarget(
            name: "HafifTests",
            dependencies: ["Hafif"],
            path: "Tests/HafifTests"
        ),
    ]
)
