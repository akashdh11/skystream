// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "device_levels",
  platforms: [
    .iOS("15.0")
  ],
  products: [
    .library(name: "device-levels", targets: ["device_levels"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [
    .target(
      name: "device_levels",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
      ]
    )
  ]
)
