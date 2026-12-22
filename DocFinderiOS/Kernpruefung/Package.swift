// swift-tools-version: 6.0
// Prüfstand für den Suchkern: übersetzt DIESELBEN Dateien wie die App
// (Sources/Kern ist ein Verweis auf DocFinder/Kern) und testet sie ohne
// Oberfläche — auf dem Mac wie auf Linux:   swift test
// Zum Bauen der App wird dieses Paket NICHT gebraucht.
import PackageDescription

let package = Package(
    name: "Kernpruefung",
    platforms: [.macOS(.v15), .iOS(.v18)],
    targets: [
        .systemLibrary(name: "CSQLite"),
        .systemLibrary(name: "CZlib"),
        .target(
            name: "Kern",
            dependencies: [
                .target(name: "CSQLite", condition: .when(platforms: [.linux])),
                .target(name: "CZlib", condition: .when(platforms: [.linux])),
            ]
        ),
        .testTarget(name: "KernTests", dependencies: ["Kern"], resources: [.copy("Proben")]),
    ],
    swiftLanguageModes: [.v5]
)
