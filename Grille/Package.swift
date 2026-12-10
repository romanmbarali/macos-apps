// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Grille3",
    platforms: [.macOS("26.0")],
    dependencies: [.package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.2.0")],
    targets: [
        .executableTarget(name: "Grille3", dependencies: ["SwiftTerm"], path: "Sources/Grille3",
                          swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
