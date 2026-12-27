import XCTest

@testable import SkyPlayerCore

final class RouteVerdictTests: XCTestCase {
  func testOnlyMacOSHandsTheSoftwareRouteOver() {
    XCTAssertEqual(RouteVerdict(.aetherSoftware, on: .macOS), .handOver)
    XCTAssertEqual(RouteVerdict(.aetherSoftware, on: .iOS), .show)
  }

  func testEverythingElseShowsOnBoth() {
    for platform in SkyPlatform.allCases {
      for route in [SkyRoute.aetherLoopback, .aetherBypass, .aetherAudio] {
        XCTAssertEqual(RouteVerdict(route, on: platform), .show, "\(route) on \(platform)")
      }
    }
  }

  func testNothingShowsBeforeThereIsARoute() {
    for platform in SkyPlatform.allCases { XCTAssertEqual(RouteVerdict(nil, on: platform), .wait) }
  }

  func testWhatIsHandedOverGoesToMpv() {
    let source = SkySource(url: URL(string: "https://host/film")!, mediaType: .progressive)
    for hasBeenReady in [false, true] {
      var budget = FallbackBudget()
      let next = budget.take(
        after: FailureMapper.notForAVPlayer.failure, of: source, on: .aetherSoftware, hasBeenReady: hasBeenReady,
        onlyAetherMinds: false)
      XCTAssertEqual(next, .mpv(.fallback))
    }
  }
}
