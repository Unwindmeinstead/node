// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DarkNotes",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "DarkNotes",
            targets: ["DarkNotes"]
        ),
    ],
    targets: [
        .executableTarget(
            name: "DarkNotes",
            path: "Sources"
        )
    ]
)

