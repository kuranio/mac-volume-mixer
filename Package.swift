// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sordina",
    platforms: [.macOS(.v15)],
    targets: [.executableTarget(name: "Sordina", swiftSettings: [.swiftLanguageMode(.v5)])]
)
