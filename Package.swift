// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Clipnoir",
    platforms: [.macOS("26.0")],
    products: [.library(name: "ClipnoirCore", targets: ["ClipnoirCore"]),
               .executable(name: "Clipnoir", targets: ["Clipnoir"])],
    targets: [.target(name: "ClipnoirCore"),
              .executableTarget(name: "Clipnoir", dependencies: ["ClipnoirCore"]),
              .testTarget(name: "ClipnoirCoreTests", dependencies: ["ClipnoirCore"]),
              .testTarget(name: "ClipnoirTests", dependencies: ["Clipnoir", "ClipnoirCore"])],
    swiftLanguageModes: [.v6]
)
