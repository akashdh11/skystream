// swift-tools-version: 5.9

import Foundation
import PackageDescription

let package = Package(
  name: "sky_player_darwin",
  platforms: [
    .iOS("18.0"),
    .macOS("15.0"),
  ],
  targets: [
    .target(name: "SkyPlayerCore"),
    .testTarget(name: "SkyPlayerCoreTests", dependencies: ["SkyPlayerCore"]),
  ]
)

// `SKY_PLAYER_CORE_ONLY=1 swift test` stops here: the core and its tests need no download and no framework. The rest
// only builds inside an app, where Flutter's tool puts the package FlutterFramework beside this one.
if ProcessInfo.processInfo.environment["SKY_PLAYER_CORE_ONLY"] != "1" {
  package.products += [
    .library(name: "sky-player-darwin", targets: ["sky_player_darwin"])
  ]
  package.dependencies += [
    .package(name: "FlutterFramework", path: "../FlutterFramework"),
    // It has several releases a day, so the version is exact, and so is that of its FFmpeg, which it only pins to
    // the minor. No target of ours may name an FFmpeg library: the engine's frameworks serve the engine alone.
    .package(url: "https://github.com/superuser404notfound/AetherEngine", exact: "7.85.0"),
    .package(url: "https://github.com/superuser404notfound/FFmpegBuild", exact: "4.2.2"),
  ]
  package.targets += [
    // libmpv with an FFmpeg and a libass of its own, made by tool/libmpv. It exports mpv_* and ass_*, nothing else.
    .binaryTarget(name: "SkyMpv", path: "Frameworks/SkyMpv.xcframework"),
    .target(
      name: "sky_player_darwin",
      dependencies: [
        "SkyPlayerCore",
        "SkyMpv",
        .product(name: "FlutterFramework", package: "FlutterFramework"),
        .product(name: "AetherEngine", package: "AetherEngine"),
      ],
      resources: [.process("Resources/PrivacyInfo.xcprivacy")]
    ),
  ]
}
