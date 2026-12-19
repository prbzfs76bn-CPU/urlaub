// swift-tools-version:5.9
// Gemeinsamer Kern für Mac- und iPhone-App: Erkennung, Ordnerstruktur, Vorschau, Protokoll.
// Nur Foundation, damit er überall läuft und getestet werden kann.
import PackageDescription

let package = Package(
    name: "AufraeumerKern",
    defaultLocalization: "de",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "AufraeumerKern", targets: ["AufraeumerKern"]),
    ],
    targets: [
        .target(name: "AufraeumerKern"),
        .testTarget(
            name: "AufraeumerKernTests",
            dependencies: ["AufraeumerKern"],
            resources: [.copy("Testdateien")]
        ),
    ]
)
