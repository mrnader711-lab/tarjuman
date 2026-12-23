// swift-tools-version:5.7
import PackageDescription

// The screen-reading logic that does not need a phone: sorting text into dialogue, phone, book, etc.
// The app and the broadcast extension compile these same files directly.
let package = Package(
    name: "TarjumanCore",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "TarjumanCore", targets: ["TarjumanCore"])],
    targets: [
        .target(name: "TarjumanCore"),
        .testTarget(name: "TarjumanCoreTests", dependencies: ["TarjumanCore"]),
    ]
)
