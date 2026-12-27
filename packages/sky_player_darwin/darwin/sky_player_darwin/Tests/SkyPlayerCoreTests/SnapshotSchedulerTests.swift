import XCTest

@testable import SkyPlayerCore

final class SnapshotSchedulerTests: XCTestCase {
  private func film(_ state: SkyPlaybackState, at ms: Int64 = 0, buffered: Int64 = 0, paused: Bool = false)
    -> SkySnapshot
  {
    SkySnapshot(
      state: state, paused: paused, positionMs: ms, playing: state == .ready && !paused, durationMs: 600_000,
      bufferedMs: buffered, isSeekable: true)
  }

  /// A channel leaves the live edge at a moment of its own, and that may be the look at which the looking ends.
  func testNothingIsLeftUntoldInAPause() {
    var scheduler = SnapshotScheduler()
    var channel = film(.ready, buffered: 5000, paused: true)
    (channel.isLive, channel.atLiveEdge) = (true, true)
    for second in 0...4 { _ = scheduler.offer(channel, now: Double(second)) }
    channel.liveOffsetMs = 9900
    XCTAssertTrue(scheduler.offer(channel, now: 4.9))
    channel.atLiveEdge = false
    XCTAssertFalse(scheduler.offer(channel, now: 5.1), "too soon after the last one")
    XCTAssertEqual(scheduler.interval(), 1)
    XCTAssertTrue(scheduler.offer(channel, now: 6.1))
    XCTAssertNil(scheduler.interval())
  }

  func testTheFirstOneGoesOutAtOnceAndTheSameOneNeverAgain() {
    var scheduler = SnapshotScheduler()
    XCTAssertTrue(scheduler.offer(film(.opening), now: 0))
    for tick in 1...100 { XCTAssertFalse(scheduler.offer(film(.opening), now: Double(tick) * 0.25)) }
  }

  func testWhileItWaitsForDataFourASecondGoOutAndNoMore() {
    for state in [SkyPlaybackState.opening, .buffering] {
      var scheduler = SnapshotScheduler()
      _ = scheduler.offer(film(state), now: 0)
      XCTAssertEqual(scheduler.interval(), 0.25)
      // An engine that reports every frame.
      var sent = 0
      for frame in 1...600 where scheduler.offer(film(state, buffered: Int64(frame)), now: Double(frame) / 60) {
        sent += 1
      }
      XCTAssertLessThanOrEqual(sent, 40, "\(state)")
      XCTAssertGreaterThanOrEqual(sent, 36, "\(state)")
    }
  }

  /// A timer is never on time to the millisecond. Were that held against it, every second snapshot would be lost.
  func testATimerThatIsALittleEarlyIsOnTime() {
    var scheduler = SnapshotScheduler()
    _ = scheduler.offer(film(.buffering), now: 0.006)
    var sent = 0
    for tick in 1...40 {
      let late = tick % 2 == 0 ? 0.006 : 0.0
      if scheduler.offer(film(.buffering, buffered: Int64(tick)), now: Double(tick) * 0.25 + late) { sent += 1 }
    }
    XCTAssertEqual(sent, 40)
  }

  func testSteadyPlayTakesOneASecond() {
    var scheduler = SnapshotScheduler()
    _ = scheduler.offer(film(.ready), now: 0)
    XCTAssertEqual(scheduler.interval(), 1)
    var sent = 0
    for tick in 1...240 where scheduler.offer(film(.ready, at: Int64(tick) * 250), now: Double(tick) * 0.25) {
      sent += 1
    }
    XCTAssertEqual(sent, 60)
  }

  func testWhatTheViewerWaitsForGoesOutAtOnce() {
    let before = film(.ready, at: 1000)
    var changes: [(String, SkySnapshot)] = []
    func change(_ name: String, _ edit: (inout SkySnapshot) -> Void) {
      var after = before
      edit(&after)
      changes.append((name, after))
    }
    change("state") { $0.state = .buffering }
    change("paused") { $0.paused = true }
    change("playing") { $0.playing = false }
    change("rate") { $0.rate = 1.5 }
    change("volume") { $0.volume = 0.5 }
    change("route") { $0.route = .mpv }
    for (name, after) in changes {
      var scheduler = SnapshotScheduler()
      _ = scheduler.offer(before, now: 0)
      XCTAssertTrue(scheduler.offer(after, now: 0.001), name)
    }

    var scheduler = SnapshotScheduler()
    _ = scheduler.offer(before, now: 0)
    var moved = before
    moved.positionMs = 1250
    moved.durationMs = 601_000
    moved.bufferedMs = 9000
    XCTAssertFalse(scheduler.offer(moved, now: 0.25), "everything else waits for its second")
    XCTAssertTrue(scheduler.offer(moved, now: 1))
  }

  /// Dart waits for the number of its seek, also where nothing else has changed.
  func testASeekThatWasTakenOrHasLandedGoesOutAtOnce() {
    var scheduler = SnapshotScheduler()
    _ = scheduler.offer(film(.buffering, at: 5000), now: 0)
    XCTAssertTrue(scheduler.offer(film(.buffering, at: 5000), seekChanged: true, now: 0.01))
    XCTAssertFalse(scheduler.offer(film(.buffering, at: 5000), now: 0.02))
  }

  func testInAPauseItLooksEverySecondUntilTheBufferStopsGrowing() {
    var scheduler = SnapshotScheduler()
    _ = scheduler.offer(film(.ready), now: 0)
    XCTAssertTrue(scheduler.offer(film(.ready, paused: true), now: 0.5))
    var sent = 0
    for second in 1...20 {
      XCTAssertEqual(scheduler.interval(), 1, "second \(second)")
      let grown = film(.ready, buffered: Int64(second) * 1000, paused: true)
      if scheduler.offer(grown, now: 0.5 + Double(second)) { sent += 1 }
    }
    XCTAssertEqual(sent, 20)

    let full = film(.ready, buffered: 20_000, paused: true)
    for second in 21...30 { XCTAssertFalse(scheduler.offer(full, now: 0.5 + Double(second))) }
    XCTAssertNil(scheduler.interval(), "nothing runs at rest")

    // An engine that says more by itself wakes it.
    XCTAssertTrue(scheduler.offer(film(.ready, buffered: 26_000, paused: true), now: 100))
    XCTAssertEqual(scheduler.interval(), 1)
    XCTAssertTrue(scheduler.offer(film(.ready, buffered: 26_000), now: 101))
    XCTAssertEqual(scheduler.interval(), 1)
  }

  /// On a slow line a segment takes seconds to arrive, and only then does the buffer grow.
  func testABufferThatGrowsInLumpsIsNotTakenForAFullOne() {
    var scheduler = SnapshotScheduler()
    _ = scheduler.offer(film(.ready, paused: true), now: 0)
    for second in 1...40 {
      _ = scheduler.offer(film(.ready, buffered: Int64(second / 4) * 6000, paused: true), now: Double(second))
      XCTAssertEqual(scheduler.interval(), 1, "second \(second)")
    }
  }

  func testNothingRunsWhereNothingPlays() {
    var scheduler = SnapshotScheduler()
    XCTAssertNil(scheduler.interval(), "nothing is open yet")
    for state in [SkyPlaybackState.idle, .ended, .failed] {
      _ = scheduler.offer(film(state), now: 0)
      XCTAssertNil(scheduler.interval(), "\(state)")
    }
  }

  /// `RecoveryPolicy` tries every ten seconds then, and says when. Four looks a second would go on for a whole night.
  func testInAPauseTheWaitForTheNextTryNeedsNoTimer() {
    for state in [SkyPlaybackState.opening, .buffering] {
      var scheduler = SnapshotScheduler()
      _ = scheduler.offer(film(state, paused: true), now: 0)
      XCTAssertNil(scheduler.interval(whileTryWaits: true), "\(state)")
      XCTAssertEqual(scheduler.interval(whileTryWaits: false), 0.25, "\(state): a seek or a load is on its way")
    }
  }

  /// Every limit is counted on this timer.
  func testWhileSomebodyWaitsTheTimerAlwaysRuns() {
    for state in [SkyPlaybackState.opening, .buffering] {
      for (paused, waits) in [(false, false), (false, true), (true, false)] {
        var scheduler = SnapshotScheduler()
        for second in 0...200 {
          _ = scheduler.offer(film(state, paused: paused), now: Double(second))
          XCTAssertEqual(scheduler.interval(whileTryWaits: waits), 0.25, "\(state) \(paused) \(waits) \(second)")
        }
      }
    }
  }

  func testAfterAnHourAwayTheNextOneGoesOut() {
    var scheduler = SnapshotScheduler()
    _ = scheduler.offer(film(.ready, at: 1000), now: 10)
    XCTAssertTrue(scheduler.offer(film(.ready, at: 1250), now: 3610))
    XCTAssertFalse(scheduler.offer(film(.ready, at: 1500), now: 3610.25), "it doesn't make up for the hour")
  }
}
