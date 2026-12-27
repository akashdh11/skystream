import XCTest

@testable import SkyPlayerCore

final class AetherBuildTests: XCTestCase {
  private func build(on platform: SkyPlatform = .iOS, _ edit: (inout SkySettings) -> Void = { _ in }) -> AetherBuild {
    var settings = SkySettings()
    edit(&settings)
    return AetherBuild(settings, on: platform)
  }

  private let night = SkyCompressor(thresholdDb: -30, ratio: 4, attackMs: 5, releaseMs: 250, makeupDb: 10)

  func testTheDelayIsHeldToWhatTheEngineTakes() {
    XCTAssertEqual(build { $0.audioDelayMs = -250 }.audioDelaySeconds, -0.25)
    XCTAssertEqual(build { $0.audioDelayMs = 60_000 }.audioDelaySeconds, 2)
    XCTAssertEqual(build { $0.audioDelayMs = -60_000 }.audioDelaySeconds, -2)
  }

  /// On macOS nobody would see its picture, see `RouteVerdict`.
  func testItDecodesByItselfOnlyWhereTheViewerWantsItAndNeverOnAMac() {
    for mode in SkyDecoderMode.allCases {
      let here = build { $0.options.decoderMode = mode }
      XCTAssertEqual(here.decodesItself, mode == .swPlusHw, mode.rawValue)
      XCTAssertFalse(build(on: .macOS) { $0.options.decoderMode = mode }.decodesItself, mode.rawValue)
    }
  }

  func testAChangeOfTheSoundOrTheDecoderOpensTheFilmAnew() {
    let plain = build()
    let changed = [
      build { $0.audioDelayMs = 100 }, build { $0.options.compressor = night },
      build { $0.options.decoderMode = .swPlusHw },
    ]
    for route in [SkyRoute.aetherLoopback, .aetherSoftware] {
      XCTAssertFalse(plain.needsReload(from: plain, on: route))
      for new in changed {
        XCTAssertTrue(new.needsReload(from: plain, on: route))
        XCTAssertTrue(plain.needsReload(from: new, on: route), "and back")
      }
    }
  }

  /// What a call can change while the film plays, or what isn't the engine's.
  func testNothingElseDoes() {
    let other = build {
      $0.rate = 1.5
      $0.volume = 0.2
      $0.subtitleDelayMs = 500
      $0.options.seekPreviews = true
      $0.options.deinterlace = .off
      $0.options.decoderMode = .hwOnly
      $0.fit = .crop
    }
    XCTAssertFalse(other.needsReload(from: build(), on: .aetherLoopback))
    let beyond = build { $0.audioDelayMs = 9_000 }
    XCTAssertFalse(beyond.needsReload(from: build { $0.audioDelayMs = 5_000 }, on: .aetherLoopback))
  }

  /// There AVPlayer has the sound, and none of it reaches it. The next load takes it along.
  func testWhereAVPlayerHasTheSoundNothingIsOpenedAnew() {
    let new = build {
      $0.audioDelayMs = 100
      $0.options.compressor = night
    }
    for route in [SkyRoute.aetherBypass, .aetherAudio, .mpv] {
      XCTAssertFalse(new.needsReload(from: build(), on: route), route.rawValue)
    }
    XCTAssertFalse(new.needsReload(from: build(), on: nil), "nobody knows yet what plays it")
  }

  func testALoadTakesTheSettingsOfItsMomentAlong() {
    let source = SkySource(url: URL(string: "https://media.test/film.mkv")!, mediaType: .progressive)
    let budget = SkyBudget(
      maxBytes: 64 << 20, minBufferMs: 15_000, maxBufferMs: 60_000, startBufferMs: 1_000, afterRebufferMs: 3_000,
      backBufferMs: 60_000, diskCacheBytes: 0)
    var load = SkyLoad(request: SkyOpenRequest(source: source, budget: budget))
    load.settings.audioDelayMs = 300
    load.settings.options.compressor = night
    let plan = AetherLoadPlan(load, on: .iOS)
    XCTAssertEqual(plan.build, AetherBuild(load.settings, on: .iOS))
    XCTAssertEqual(plan.build.audioDelaySeconds, 0.3)
    XCTAssertEqual(plan.build.compressor, night)
  }
}
