import XCTest

@testable import SkyPlayerCore

/// "What each route can do" of the plan, one line for each field. A single value holds for every column. The letters
/// hang on a fact of the build, see `meaning`.
///
/// test/capabilities_test.dart reads this table too: the Dart constant is its first column.
private let table = """
  field                          general       loopback      bypass  software      audio         mpv
  name                           aether        aether        aether  aether        aether        mpv
  hls                            true
  dash                           true
  dashLive                       true
  dashMultiPeriod                false
  clearKey                       true
  clearKeyMultiKey               M
  widevine                       false
  headers                        all           all           H       all           all           all
  videoInterceptor               false
  dnsOverHttps                   false
  serverCookies                  true
  authorizationStays             true
  byteBudget                     false         false         false   false         false         true
  backBuffer                     true          true          false   true          true          true
  diskCache                      true          true          false   true          true          false
  adaptiveBitrate                false         false         true    false         false         false
  videoSelection                 none          none          cap     none          none          pin
  preload                        true          true          false   true          true          false
  keepsPicture                   true
  seekPreviews                   true          true          false   true          false         false
  scrubbing                      false         false         false   false         false         true
  frameStep                      false         false         false   false         false         true
  liveEdgeSeek                   true          true          true    true          true          false
  dvrWindow                      true          true          true    true          true          false
  minRate                        0.25
  maxRate                        2.0           2.0           2.0     2.0           3.0           4.0
  maxVolume                      1.0           1.0           1.0     1.0           1.0           2.0
  audioDelay                     true          true          false   true          false         true
  audioDelayMostMs               2000          2000          -       2000          -             -
  audioPassthrough               false
  audioCompressor                true          true          false   true          false         C
  decoderModes                   auto,swPlusHw auto,swPlusHw auto    auto,swPlusHw auto,swPlusHw auto,swPlusHw,hwOnly
  tunneling                      false
  frameRateMatching              false
  toneMapping                    false
  deinterlace                    false         false         false   false         false         true
  hdrOutput                      D
  videoFits                      fit,crop,stretch
  videoTransform                 true
  rendersTextSubtitles           false         false         L       false         false         false
  externalSubtitles              true
  externalSubtitlesWithoutReload true
  subtitleStyleFields            -
  assStyleOverride               true
  subtitleDelay                  true
  embeddedSubtitleDelay          true          true          S       true          true          true
  subtitleEncoding               true
  secondarySubtitles             true          true          false   true          true          true
  pip                            true          true          true    true          false         P
  backgroundAudio                true
  mediaSession                   true
  stats                          true
  """

final class CapabilityTableTests: XCTestCase {
  /// The columns, in order. Nil is "general".
  private let routes: [SkyRoute?] = [nil, .aetherLoopback, .aetherBypass, .aetherSoftware, .aetherAudio, .mpv]

  private let rows = table.split(separator: "\n").dropFirst().map { line in
    let cells = line.split(separator: " ").map(String.init)
    return (field: cells[0], cells: Array(cells.dropFirst()))
  }

  /// What a cell says on `platform`, given the facts.
  private func meaning(of cell: String, on platform: SkyPlatform, _ facts: SkyBuildFacts) -> String {
    switch cell {
    case "M": "\(facts.mpvMultiKey)"
    case "H": facts.bypassSendsAllHeaders ? "all" : "userAgentAndReferer"
    case "C": "\(facts.mpvHasCompressor)"
    case "D": "\(facts.displaySupportsHdr)"
    case "S": "\(facts.bypassSubtitleDelay)"
    case "L": "\(!facts.bypassHidesText)"
    case "P": "\(platform == .iOS || facts.mpvPipOnMac)"
    default: cell
    }
  }

  /// A property's value as the table writes it.
  private func text(_ value: Any) -> String {
    if let limit = value as? Int64? { return limit.map { "\($0)" } ?? "-" }
    guard let list = value as? [Any] else { return "\(value)" }
    return list.isEmpty ? "-" : list.map { "\($0)" }.joined(separator: ",")
  }

  func testTheTableHasALineForEveryPropertyInItsOrder() {
    let properties = Mirror(reflecting: SkyCapabilities(name: "")).children.map(\.label)
    XCTAssertEqual(properties, rows.map(\.field))
    XCTAssertEqual(rows.count, 53, "the contract's message has as many fields")
    for row in rows { XCTAssertTrue([1, routes.count].contains(row.cells.count), row.field) }
  }

  /// With the facts as planned, and with each of them turned round on its own, so that it changes its own cells only.
  func testEveryRouteCanDoWhatTheTableSaysOnBothPlatforms() {
    let turns: [(String, (inout SkyBuildFacts) -> Void)] = [
      ("as planned", { _ in }),
      ("M turned", { $0.mpvFfmpegVersion = "8.0.1" }),
      ("H turned", { $0.bypassSendsAllHeaders.toggle() }),
      ("C turned", { $0.mpvHasCompressor.toggle() }),
      ("D turned", { $0.displaySupportsHdr.toggle() }),
      ("S turned", { $0.bypassSubtitleDelay.toggle() }),
      ("L turned", { $0.bypassHidesText.toggle() }),
      ("P turned", { $0.mpvPipOnMac.toggle() }),
    ]
    for platform in SkyPlatform.allCases {
      for (name, turn) in turns {
        var facts = SkyBuildFacts.planned
        turn(&facts)
        for (column, route) in routes.enumerated() {
          let answer =
            route.map { CapabilityTable.capabilities(for: $0, platform: platform, facts: facts) }
            ?? CapabilityTable.general(platform: platform, facts: facts)
          let wrong = zip(Mirror(reflecting: answer).children, rows).filter { property, row in
            let cell = row.cells.count == 1 ? row.cells[0] : row.cells[column]
            return text(property.value) != meaning(of: cell, on: platform, facts)
          }
          XCTAssertEqual(wrong.map(\.1.field), [], "\(route?.rawValue ?? "general") on \(platform), \(name)")
        }
      }
    }
  }

  func testAKeyForEachTrackNeedsFfmpeg81() {
    let versions = [
      ("7.1.2", false), ("8.0.1", false), ("8.1.0", true), ("8.1.4", true), ("8.10.0", true), ("9.0.2", true),
      ("10.0.0", true), ("", false), ("8", false), ("git-8.1", false),
    ]
    for (version, several) in versions {
      var facts = SkyBuildFacts.planned
      facts.mpvFfmpegVersion = version
      XCTAssertEqual(facts.mpvMultiKey, several, version)
    }
  }

  /// test/capabilities_test.dart takes M for true and D for false.
  func testThePlannedFactsAreThoseTheDartConstantStandsOn() {
    XCTAssertTrue(SkyBuildFacts.planned.mpvMultiKey)
    XCTAssertFalse(SkyBuildFacts.planned.displaySupportsHdr)
  }

  func testTheFactsOfABuildStartWithTheVersionOfItsFramework() {
    let facts = SkyBuildFacts(
      mpvHasCompressor: true, bypassSendsAllHeaders: true, bypassSubtitleDelay: true, bypassHidesText: true,
      mpvPipOnMac: false, displaySupportsHdr: false)
    XCTAssertEqual(facts.mpvFfmpegVersion, CoreInfo.mpvFfmpegVersion)
  }
}
