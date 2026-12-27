// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "CAprilTag",
    products: [.library(name: "CAprilTag", targets: ["CAprilTag"])],
    targets: [.target(name: "CAprilTag", cSettings: [.headerSearchPath(".")])]
)
