// swift-tools-version: 5.9
// The rules of AMS Photo Companion: the messages between iPhone and iPad/Mac, the picture checks
// (brightness graph, too-bright stripes, sharpness marks), camera ladders and the guide texts.
// No screens and no camera here, so `swift test --package-path Core` runs anywhere in seconds.
import PackageDescription

let package = Package(
    name: "PhotoCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "PhotoCore", targets: ["PhotoCore"])],
    targets: [
        .target(name: "PhotoCore"),
        .testTarget(name: "PhotoCoreTests", dependencies: ["PhotoCore"]),
    ]
)
