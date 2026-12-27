import XCTest

@testable import SkyPlayerCore

final class StandstillWatchTests: XCTestCase {
  /// Looks four times a second and tells what the watch said, and when.
  private func said(
    by watch: inout StandstillWatch, from start: Double = 0, to end: Double, _ reading: (Double) -> SkyReading
  ) -> [String] {
    var said: [String] = []
    var now = start
    while now <= end {
      let step = watch.look(at: reading(now), now: now)
      if step != .nothing { said.append("\(step) at \(now)") }
      now += 0.25
    }
    return said
  }

  private func film(
    at position: Double = 100, buffered: Double = 100, bytes: Int64 = 0, playing: Bool = false, paused: Bool = false,
    seeking: Bool = false, ready: Bool = true, picture: Bool = true, route: SkyRoute? = nil
  ) -> SkyReading {
    SkyReading(
      shown: SkySnapshot(
        state: playing ? .ready : .buffering, paused: paused, positionMs: Int64(position * 1000), playing: playing,
        durationMs: 7_200_000, bufferedMs: Int64(buffered * 1000), isSeekable: true, route: route),
      hasBeenReady: ready, pictureIsUp: picture, isSeeking: seeking, bytes: bytes)
  }

  private func channel(
    at position: Double = 100, buffered: Double = 100, window: ClosedRange<Double>? = 40...100, bytes: Int64 = 0,
    playing: Bool = false, paused: Bool = false, seeking: Bool = false, segment: Double? = 4, picture: Bool = true,
    playedOut: Bool = false, route: SkyRoute? = nil
  ) -> SkyReading {
    SkyReading(
      shown: SkySnapshot(
        state: playing ? .ready : .buffering, paused: paused, positionMs: Int64(position * 1000), playing: playing,
        bufferedMs: Int64(buffered * 1000), isSeekable: window != nil, isLive: true, route: route,
        seekableStartMs: window.map { Int64($0.lowerBound * 1000) },
        seekableEndMs: window.map { Int64($0.upperBound * 1000) }),
      hasBeenReady: true, pictureIsUp: picture, isSeeking: seeking, bytes: bytes, targetDuration: segment,
      isPlayedOut: playedOut)
  }

  // MARK: on demand

  func testAFilmThatStandsStillIsLoadedAgainAfterFifteenSeconds() {
    var watch = StandstillWatch()
    XCTAssertEqual(said(by: &watch, to: 31) { _ in film() }, ["reload at 15.0", "reload at 30.0"])
  }

  func testWhileAnythingMovesNothingIsWrong() {
    let lives: [(String, (Double) -> SkyReading)] = [
      ("it plays", { self.film(at: 100 + $0, playing: true) }),
      ("the buffer grows", { self.film(buffered: 100 + $0 / 10) }),
      ("a slow line, a few bytes now and then", { self.film(bytes: Int64($0 / 14)) }),
      ("the viewer looks for a place", { self.film(at: Double(Int($0 / 10)) * 60, seeking: true) }),
    ]
    for (name, reading) in lives {
      var watch = StandstillWatch()
      XCTAssertEqual(said(by: &watch, to: 300, reading), [], name)
    }
  }

  /// The count begins with the last sign of life, not with the first look at the standstill.
  func testTheLastByteStartsTheCountAnew() {
    var watch = StandstillWatch()
    XCTAssertEqual(said(by: &watch, to: 30) { film(bytes: $0 < 10 ? 0 : 1) }, ["reload at 25.0"])
  }

  /// mpv counts what it holds, so its number falls when old data goes. That is no life.
  func testANumberOfBytesThatFallsIsNoLife() {
    var watch = StandstillWatch()
    XCTAssertEqual(said(by: &watch, to: 16) { film(bytes: 1_000_000 - Int64($0 * 100)) }, ["reload at 15.0"])
  }

  func testInAPauseNobodyWaits() {
    var watch = StandstillWatch()
    XCTAssertEqual(said(by: &watch, to: 100) { film(paused: $0 >= 14) }, [])
    XCTAssertEqual(
      said(by: &watch, from: 100.25, to: 116) { _ in film() }, ["reload at 115.0"], "and then from the beginning")
  }

  /// While its server is asked nobody can bring a picture.
  func testTheTimeOfANewLoadBeginsWhenTheEngineHasIt() {
    var watch = StandstillWatch()
    watch.restart()
    let load = { (now: Double) in
      var reading = self.film(picture: false, route: .aetherBypass)
      reading.isAsking = now < 14
      return reading
    }
    XCTAssertEqual(said(by: &watch, to: 29, load), ["reload at 28.75"])
  }

  func testASeekInAPauseIsWaitedFor() {
    var watch = StandstillWatch()
    XCTAssertEqual(said(by: &watch, to: 16) { _ in film(paused: true, seeking: true) }, ["reload at 15.0"])
  }

  func testBeforeTheFirstReadyItKeepsQuiet() {
    var watch = StandstillWatch()
    XCTAssertEqual(said(by: &watch, to: 100) { _ in film(ready: false) }, [], "RecoveryPolicy has a limit for that")
  }

  func testAnHourAwayDoesNotCountNorTheFirstTickAfterIt() {
    for before in [0.0, 14.75] {
      var watch = StandstillWatch()
      XCTAssertEqual(said(by: &watch, to: before) { _ in film() }, [])
      XCTAssertEqual(
        said(by: &watch, from: before + 3600, to: before + 3616) { _ in film() }, ["reload at \(before + 3615)"])
    }
  }

  /// AVPlayer tells of a segment only once it has all of it. What had come of it would be lost with a new load, and that
  /// one would have the same line.
  func testOnAVPlayersRouteASegmentMayTakeItsTime() {
    for (segment, expected) in [(2.0, 15.0), (4, 15), (6, 18), (10, 30), (60, 30)] {
      var watch = StandstillWatch()
      let slow: (Double) -> SkyReading = {
        // It has played out what it had after a segment came at 1 s.
        self.film(buffered: $0 < 1 ? 100 - segment : 100, route: .aetherBypass)
      }
      XCTAssertEqual(said(by: &watch, to: 1 + expected, slow), ["reload at \(1 + expected)"], "\(segment)")
      // And the new load has to bring a whole one.
      watch.restart()
      XCTAssertEqual(
        said(by: &watch, from: 50, to: 50 + expected) { _ in film(picture: false, route: .aetherBypass) },
        ["reload at \(50 + expected)"], "\(segment)")
    }
  }

  // MARK: live

  func testAChannelThatStandsStillGoesToTheEdgeAndThenIsLoadedAgain() {
    var watch = StandstillWatch()
    // The edge moves on, the picture doesn't, and the jump brings nothing either.
    XCTAssertEqual(
      said(by: &watch, to: 12) { channel(at: 90, buffered: 90, window: (40 + $0)...(100 + $0)) },
      ["jumpToEdge at 6.0", "reload at 12.0"])
  }

  func testAtTheEdgeAJumpWouldBringNothing() {
    var watch = StandstillWatch()
    XCTAssertEqual(said(by: &watch, to: 7) { _ in channel(at: 99.5) }, ["reload at 6.0"])
  }

  func testLongSegmentsGetMoreTime() {
    for (segment, expected) in [(2.0, 6.0), (4, 6), (6, 9), (10, 15)] {
      var watch = StandstillWatch()
      XCTAssertEqual(
        said(by: &watch, to: expected) { _ in channel(segment: segment) }, ["reload at \(expected)"], "\(segment)")
    }
  }

  /// Before the jump and behind it: there a new segment has to come as well. It is loaded again within a minute at last.
  func testOnAVPlayersRouteAChannelsSegmentMayTakeItsTime() {
    for (segment, limit) in [(2.0, 6.0), (4, 8), (6, 12), (12, 15)] {
      var watch = StandstillWatch()
      XCTAssertEqual(
        said(by: &watch, to: 2 * limit) {
          channel(at: 90, buffered: 90, window: (40 + $0)...(100 + $0), segment: segment, route: .aetherBypass)
        }, ["jumpToEdge at \(limit)", "reload at \(2 * limit)"], "\(segment)")
      let load = max(15, min(3 * segment, 30))
      watch.restart()
      XCTAssertEqual(
        said(by: &watch, from: 70, to: 70 + load) { _ in
          channel(at: 60, buffered: 60, segment: segment, picture: false, route: .aetherBypass)
        }, ["reload at \(70 + load)"], "\(segment)")
    }
  }

  /// Behind a gap new segments go on arriving, so on a live stream they only double the time.
  func testAGapInAChannelIsJumpedOverThoughSegmentsArrive() {
    var watch = StandstillWatch()
    let reading: (Double) -> SkyReading = {
      self.channel(at: 90, buffered: 90, window: (40 + $0)...(100 + $0), bytes: Int64($0) * 100_000)
    }
    XCTAssertEqual(said(by: &watch, to: 24, reading), ["jumpToEdge at 12.0", "reload at 24.0"])
  }

  /// Not even for segments that go on arriving: they are behind the gap.
  func testBehindTheWindowThereIsNothingToWaitFor() {
    var watch = StandstillWatch()
    XCTAssertEqual(
      said(by: &watch, to: 3) { channel(at: 30, buffered: 35, window: 40...100, bytes: Int64($0 * 1000)) },
      ["jumpToEdge at 2.0"])
  }

  /// The last thing in the buffer is still in the window, so nothing of the stream is missing.
  func testAJustOverrunPositionPlaysOnFromItsBuffer() {
    var watch = StandstillWatch()
    XCTAssertEqual(
      said(by: &watch, to: 20) {
        channel(at: 38 + $0, buffered: 60 + $0, window: (40 + $0)...(100 + $0), playing: true)
      }, [])
  }

  /// AVPlayer has kept what came since: it plays on for as long as one likes, far behind a window that moves with it.
  func testAfterAPauseLongerThanTheWindowItPlaysOnFromWhatItHas() {
    let window: (Double) -> ClosedRange<Double> = { (40 + $0)...(100 + $0) }
    for hasIt in [true, false] {
      var watch = StandstillWatch()
      XCTAssertEqual(
        said(by: &watch, to: 400) { channel(at: 90, buffered: 98, window: window($0), paused: true) }, [])
      XCTAssertEqual(
        said(by: &watch, from: 400.25, to: 403) {
          let place = hasIt ? $0 - 310 : 90
          return channel(at: place, buffered: place, window: window($0), playing: hasIt)
        }, hasIt ? [] : ["jumpToEdge at 402.0"])
    }
  }

  /// The clock of an encoder that has started again: the time runs on, and the picture is frozen.
  func testAtTheEndOfAnOldClockItGoesToTheEdgeAtOnce() {
    var watch = StandstillWatch()
    let frozen: (Double) -> SkyReading = { self.channel(at: 90 + $0, playing: true, playedOut: $0 >= 5) }
    XCTAssertEqual(said(by: &watch, to: 5, frozen), ["jumpToEdge at 5.0"])
    XCTAssertEqual(
      said(by: &watch, from: 5.25, to: 6) { channel(at: 90 + $0, seeking: true, playedOut: true) }, [], "on its way")
    // It didn't get there, or there is nothing.
    XCTAssertEqual(said(by: &watch, from: 6.25, to: 6.25, frozen), ["reload at 6.25"])
    watch.restart()
    XCTAssertEqual(said(by: &watch, from: 7, to: 7, frozen), ["jumpToEdge at 7.0"])
    XCTAssertEqual(
      said(by: &watch, from: 7.25, to: 8) { channel(at: 90, paused: true, playedOut: $0 > 0) }, [], "nobody waits")
  }

  /// mpv can't seek in a live manifest, and says so by having no window.
  func testWithoutAWindowItOnlyLoadsAgain() {
    var watch = StandstillWatch()
    XCTAssertEqual(
      said(by: &watch, to: 12) { _ in channel(window: nil, segment: nil) }, ["reload at 6.0", "reload at 12.0"])
  }

  /// Else a picture that never comes would be jumped after for ever, a few seconds at a time.
  func testAJumpThatLandsOnAStandstillIsNotRepeated() {
    var watch = StandstillWatch()
    XCTAssertEqual(
      said(by: &watch, to: 40) { now in
        // Each jump lands for one look, and there it stands again.
        let place = now < 6.25 ? 90 : 106.0
        return channel(at: place, buffered: place, window: (40 + now)...(100 + now), playing: now == 6.25)
      }.prefix(2), ["jumpToEdge at 6.0", "reload at 12.25"])
  }

  func testOnceItPlaysAgainItMayJumpAgain() {
    var watch = StandstillWatch()
    let window: (Double) -> ClosedRange<Double> = { (40 + $0)...(100 + $0) }
    XCTAssertEqual(
      said(by: &watch, to: 40) { now in
        switch now {
        case ..<6.25: channel(at: 90, buffered: 90, window: window(now))
        case ..<20: channel(at: 100 + now, buffered: 110 + now, window: window(now), playing: true)
        default: channel(at: 115, buffered: 115, window: window(now))
        }
      }.prefix(2), ["jumpToEdge at 6.0", "jumpToEdge at 26.0"])
  }

  /// What is shown until its picture is up is the window from before it, so there is no edge to jump to. And six
  /// seconds are too few for the start of a channel on a slow line: it would be loaded for ever and never seen.
  func testANewLoadGetsFifteenSecondsToShowItsPicture() {
    var watch = StandstillWatch()
    XCTAssertEqual(
      said(by: &watch, to: 16) { _ in channel(at: 60, buffered: 60, picture: false) }, ["reload at 15.0"])
    watch.restart()
    XCTAssertEqual(
      said(by: &watch, from: 20, to: 51) { channel(at: 60, buffered: 60, bytes: Int64($0), picture: false) },
      ["reload at 50.0"])
  }

  func testATorrentMayStandStillForThreeMinutes() {
    var watch = StandstillWatch(isTorrent: true)
    XCTAssertEqual(said(by: &watch, to: 181) { _ in film() }, ["reload at 180.0"])
  }
}
