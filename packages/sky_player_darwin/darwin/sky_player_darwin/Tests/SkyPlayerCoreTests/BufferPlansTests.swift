import XCTest

@testable import SkyPlayerCore

final class BufferPlansTests: XCTestCase {
  private let mib: Int64 = 1 << 20

  private func budget(
    bytes: Int64 = 90 << 20, min: Int64 = 15_000, max: Int64 = 180_000, start: Int64 = 1_000, after: Int64 = 3_000,
    back: Int64 = 0, disk: Int64 = 0
  ) -> SkyBudget {
    SkyBudget(
      maxBytes: bytes, minBufferMs: min, maxBufferMs: max, startBufferMs: start, afterRebufferMs: after,
      backBufferMs: back, diskCacheBytes: disk)
  }

  // MARK: Where AetherEngine reads the source itself

  func testAetherEngineCountsInSegmentsOfFourSeconds() {
    let segments: [(ms: Int64, Int)] = [
      (0, 4), (1_000, 4), (16_000, 4), (16_001, 5), (41_000, 11), (180_000, 45), (600_000, 150), (600_001, 150),
      (3_600_000, 150),
    ]
    for (ms, count) in segments {
      for isLive in [false, true] {
        XCTAssertEqual(AetherBufferPlan(budget(max: ms), isLive: isLive).forwardBufferSegments, count, "\(ms) ms")
      }
    }
  }

  func testAShortStartBufferMeansAPromptStart() {
    for (ms, promptly) in [(0, true), (1_000, true), (2_000, true), (2_001, false), (5_000, false)] {
      XCTAssertEqual(AetherBufferPlan(budget(start: Int64(ms)), isLive: false).vodStartsPromptly, promptly, "\(ms) ms")
    }
  }

  /// It has nothing in memory: both budgets are on disk.
  func testTheDiskHoldsWhatPlaysNextAndWhatHasPlayed() {
    for (disk, all) in [(256 * mib, 346 << 20), (0, 90 << 20), (-1, 90 << 20), (.max, Int.max)] as [(Int64, Int)] {
      XCTAssertEqual(AetherBufferPlan(budget(disk: disk), isLive: false).sessionCacheByteBudget, all, "\(disk) bytes")
    }
  }

  func testOnlyALiveStreamHasAWindowAndAWaitAfterAStall() {
    let film = budget(after: 3_000, back: 600_000)
    XCTAssertNil(AetherBufferPlan(film, isLive: false).dvrWindowSeconds)
    XCTAssertNil(AetherBufferPlan(film, isLive: false).liveRebufferResumeSeconds)
    XCTAssertNil(BypassBufferPlan(film, isLive: false).dvrWindowSeconds)
    XCTAssertNil(BypassBufferPlan(film, isLive: false).liveRebufferResumeSeconds)

    // Without a window the engine takes no seek at all, so there is always one.
    let windows: [(ms: Int64, Double)] = [
      (0, 30), (10_000, 30), (30_000, 30), (90_500, 90.5), (600_000, 600), (1_800_000, 1_800), (86_400_000, 1_800),
    ]
    for (ms, seconds) in windows {
      XCTAssertEqual(AetherBufferPlan(budget(back: ms), isLive: true).dvrWindowSeconds, seconds, "\(ms) ms")
      // The stream may move from AVPlayer to the engine's own reader.
      XCTAssertEqual(BypassBufferPlan(budget(back: ms), isLive: true).dvrWindowSeconds, seconds, "\(ms) ms")
    }
    XCTAssertEqual(AetherBufferPlan(budget(after: 3_500), isLive: true).liveRebufferResumeSeconds, 3.5)
    // One part is enough for that, and then AVPlayer would stand again behind each one.
    XCTAssertNil(BypassBufferPlan(budget(after: 3_500), isLive: true).liveRebufferResumeSeconds)
  }

  // MARK: Where AVPlayer reads the source

  func testAvPlayerReadsAheadForTwoMinutesAtMost() {
    let ahead: [(ms: Int64, Double)] = [(0, 0), (60_000, 60), (120_000, 120), (120_001, 120), (3_600_000, 120)]
    for (ms, seconds) in ahead {
      let film = BypassBufferPlan(budget(max: ms), isLive: false)
      XCTAssertEqual(film.preferredForwardBufferSeconds, seconds, "\(ms) ms")
      let live = BypassBufferPlan(budget(max: ms), isLive: true)
      XCTAssertEqual(live.preferredForwardBufferSeconds, 0, "\(ms) ms, live")
    }
  }

  // MARK: mpv

  func testAFilmOnMpv() {
    let plan = MpvBufferPlan(budget(back: 10_000), isDash: false, isLive: false)
    XCTAssertEqual(
      plan.options,
      [
        "cache-secs": "180.000",
        "demuxer-hysteresis-secs": "15.000",
        "demuxer-max-bytes": "\(65 * mib)",
        "demuxer-max-back-bytes": "\(25 * mib)",
        "cache-pause-initial": "yes",
        "cache-pause-wait": "1.000",
        "cache-on-disk": "no",
      ])
    XCTAssertEqual(plan.startWait, "1.000")
    XCTAssertEqual(plan.stallWait, "3.000")
  }

  func testMpvsTwoBuffersAreTogetherExactlyWhatIsAllowed() {
    for bytes in [0, 1, 2, 3, 100, mib, 100 * mib + 1, 2_048 * mib, .max] {
      for back: Int64 in [0, 1, 1_000, 30_000, 8_640_000_000, .max] {
        let options = MpvBufferPlan(budget(bytes: bytes, back: back), isDash: false, isLive: false).options
        let ahead = options["demuxer-max-bytes"].flatMap { Int64($0) } ?? -1
        let behind = options["demuxer-max-back-bytes"].flatMap { Int64($0) } ?? -1
        XCTAssertEqual(ahead, bytes &- behind, "\(bytes) bytes, \(back) ms")
        XCTAssertTrue((0...bytes / 3).contains(behind), "\(bytes) bytes, \(back) ms: \(behind) behind")
      }
    }
  }

  func testWhatHasPlayedTakesAThirdAtMost() {
    let behind: [(ms: Int64, Int64)] = [
      (0, 0), (1_000, 5 * mib / 2), (10_000, 25 * mib), (12_000, 30 * mib), (12_001, 30 * mib), (600_000, 30 * mib),
    ]
    for (ms, bytes) in behind {
      let options = MpvBufferPlan(budget(back: ms), isDash: false, isLive: false).options
      XCTAssertEqual(options["demuxer-max-back-bytes"], "\(bytes)", "\(ms) ms")
    }
  }

  func testMpvReadsOnWhenTheBufferHasRunDownToItsLeast() {
    for (min, max, rest) in [(15_000, 180_000, "15.000"), (50_000, 50_000, "0.000"), (60_000, 50_000, "0.000")] {
      let plan = MpvBufferPlan(budget(min: Int64(min), max: Int64(max)), isDash: true, isLive: false)
      XCTAssertEqual(plan.options["demuxer-hysteresis-secs"], rest, "\(min) of \(max) ms")
    }
  }

  func testMpvWaitsLongerBeforeALiveStreamAndHardlyInLiveDash() {
    let waits: [(isDash: Bool, isLive: Bool, startMs: Int64, start: String, stall: String)] = [
      (false, false, 0, "0.000", "3.000"),
      (false, false, 1_500, "1.500", "3.000"),
      (true, false, 1_500, "1.500", "3.000"),
      (false, true, 1_500, "6.000", "3.000"),
      (false, true, 8_000, "8.000", "3.000"),
      (true, true, 1_500, "2.000", "2.000"),
      (true, true, 8_000, "2.000", "2.000"),
    ]
    for (isDash, isLive, startMs, start, stall) in waits {
      let name = "\(isDash ? "DASH" : "not DASH"), \(isLive ? "live" : "a film"), \(startMs) ms"
      let plan = MpvBufferPlan(budget(start: startMs), isDash: isDash, isLive: isLive)
      XCTAssertEqual(plan.startWait, start, name)
      XCTAssertEqual(plan.options["cache-pause-wait"], start, name)
      XCTAssertEqual(plan.options["cache-pause-initial"], "yes", name)
      XCTAssertEqual(plan.stallWait, stall, name)
    }
  }

  /// With more, FFmpeg reads past the edge, and the stream ends within seconds.
  func testLiveDashReadsFiveSecondsAheadWhateverTheBudget() {
    for budget in [budget(), budget(min: 0, max: 0), budget(min: 1_000, max: 3_600_000)] {
      let options = MpvBufferPlan(budget, isDash: true, isLive: true).options
      XCTAssertEqual(options["cache-secs"], "5.000")
      XCTAssertEqual(options["demuxer-hysteresis-secs"], "5.000")
    }
  }

  // MARK: Any

  func testNoBudgetIsTooLargeOrTooSmall() {
    for value: Int64 in [.min, -1, 0, 1, .max] {
      let budget = SkyBudget(
        maxBytes: value, minBufferMs: value, maxBufferMs: value, startBufferMs: value, afterRebufferMs: value,
        backBufferMs: value, diskCacheBytes: value)
      for isLive in [false, true] {
        let aether = AetherBufferPlan(budget, isLive: isLive)
        XCTAssertTrue((4...150).contains(aether.forwardBufferSegments))
        XCTAssertGreaterThanOrEqual(aether.sessionCacheByteBudget, 0)
        XCTAssertTrue((0...120).contains(BypassBufferPlan(budget, isLive: isLive).preferredForwardBufferSeconds))
        XCTAssertGreaterThanOrEqual(aether.liveRebufferResumeSeconds ?? 0, 0)
        for isDash in [false, true] {
          let mpv = MpvBufferPlan(budget, isDash: isDash, isLive: isLive)
          for (option, text) in mpv.options where !["yes", "no"].contains(text) {
            // mpv counts a time with a minus from the end.
            XCTAssertTrue(text.allSatisfy { "0123456789.".contains($0) }, "\(option)=\(text)")
          }
        }
      }
    }
  }
}
