import XCTest

@testable import SkyPlayerCore

/// The numbers are what AVPlayer said on macOS 27 of a playlist with five segments of six seconds.
final class ChannelWindowTests: XCTestCase {
  func testAHealthyWindowIsTheItems() {
    var window = ChannelWindow()
    window.see(0...9, loaded: 29.9, now: 0)
    XCTAssertEqual(window.window, 0...9)
    XCTAssertEqual(window.edge, 9)
    // In steps of a segment, and now and then of two.
    for (said, now) in [(6.0...15.0, 5.0), (12...21, 11), (24...33, 20), (24...33, 40), (42...51, 41)] {
      window.see(said, loaded: said.upperBound + 21, now: now)
      XCTAssertEqual(window.window, said)
      XCTAssertFalse(window.isOver)
      XCTAssertFalse(
        window.isPlayedOut(at: said.upperBound + 21), "what is loaded has come to its end, as in any stall")
    }
  }

  /// It grows as fast as somebody makes it, and AVPlayer plays on.
  func testAFilmInTheMakingHasOneClock() {
    var window = ChannelWindow()
    window.see(0...9, loaded: 20, mayBeFilm: true, now: 0)
    for (end, now) in [(69.0, 6.0), (129, 12), (130, 30)] {
      window.see(0...end, loaded: 30, time: end + 17, holdBack: 18, mayBeFilm: true, now: now)
      XCTAssertEqual(window.window, 0...end)
      XCTAssertFalse(window.isOver)
    }
    // It has turned out to be a channel.
    window.see(0...190, loaded: 60, now: 36)
    XCTAssertTrue(window.isOver)
  }

  /// Nobody has called it a channel yet. No film's window leaves all behind that it has shown, faster than time passes.
  func testAWindowThatIsSomewhereElseIsNoFilms() {
    var window = ChannelWindow()
    window.see(0...30, loaded: 47.9, mayBeFilm: true, now: 0)
    XCTAssertTrue(window.isWhole)
    // In between AVPlayer has a single point.
    window.see(54...54, loaded: 24, mayBeFilm: true, now: 6)
    XCTAssertFalse(window.isNoFilm || window.isWhole)
    window.see(240...246, loaded: 24, mayBeFilm: true, now: 9)
    XCTAssertTrue(window.isNoFilm)
    XCTAssertTrue(window.isOver)
    XCTAssertEqual(window.window, 0...30, "the old one")
    XCTAssertEqual(window.edge, 246)
    XCTAssertFalse(window.isPlayedOut(at: 47.3))
    XCTAssertTrue(window.isPlayedOut(at: 47.5), "the picture stands there, and the clock runs on")

    // Under the same numbers it says something else for a moment, right behind the old one.
    var same = ChannelWindow()
    same.see(0...36, loaded: 53.9, mayBeFilm: true, now: 0)
    same.see(36...72, loaded: 53.9, mayBeFilm: true, now: 6)
    XCTAssertTrue(same.isNoFilm && same.isPlayedOut(at: 53.5))
  }

  /// Its server may still be making it, and has begun anew: only its playlist can say more.
  func testAKnownFilmIsOnlyInDoubtThere() {
    var window = ChannelWindow()
    window.see(0...36, loaded: 53.9, mayBeFilm: true, isKnownFilm: true, now: 0)
    window.see(36...72, loaded: 53.9, mayBeFilm: true, isKnownFilm: true, now: 6)
    XCTAssertTrue(window.isInDoubt)
    XCTAssertFalse(window.isNoFilm || window.isOver)
    XCTAssertEqual(window.window, 0...36)
  }

  /// A film loses nothing of its beginning. It may be made fast, or its server may have been silent for a while.
  func testAFilmsWindowMayGrowInOneStep() {
    var window = ChannelWindow()
    for (said, now) in [(0.0...0.0, 0.0), (60...60, 2), (0...300, 3), (310...310, 5), (0...900, 6)] {
      window.see(said, loaded: 20, mayBeFilm: true, now: now)
      XCTAssertFalse(window.isNoFilm || window.isInDoubt || window.isOver, "\(said)")
    }
    XCTAssertEqual(window.window, 0...900)
    // Behind a long pause AVPlayer may find the stream again by another clock.
    window.wakes()
    window.see(1200...1300, loaded: 20, mayBeFilm: true, now: 10)
    XCTAssertFalse(window.isNoFilm)
    XCTAssertTrue(window.isInDoubt)
  }

  /// Its encoder has started anew, or a cache has sent an older copy of its playlist: only the server can tell.
  func testAWindowThatEndsEarlierIsAskedAbout() {
    func inDoubt() -> ChannelWindow {
      var window = ChannelWindow()
      window.see(0...36, loaded: 53.9, mayBeFilm: true, now: 0)
      window.see(0...30, loaded: 53.9, mayBeFilm: true, now: 6)
      XCTAssertFalse(window.isInDoubt, "one part less is nothing")
      window.see(0...6, loaded: 23.9, mayBeFilm: true, now: 12)
      XCTAssertTrue(window.isInDoubt)
      XCTAssertEqual(window.window, 0...30, "until somebody knows")
      XCTAssertFalse(window.isNoFilm || window.isOver || window.isWhole)
      return window
    }
    var film = inDoubt()
    film.isAFilm()
    film.see(0...12, loaded: 30, mayBeFilm: true, now: 14)
    XCTAssertFalse(film.isInDoubt || film.isOver)
    XCTAssertEqual(film.window, 0...12)
    film.see(0...48, loaded: 66, mayBeFilm: true, now: 20)
    XCTAssertFalse(film.isOver)

    var channel = inDoubt()
    // By the time that it is known the new one may have come close to the old.
    channel.see(0...24, loaded: 42, now: 14)
    XCTAssertTrue(channel.isOver)
    XCTAssertTrue(channel.isPlayedOut(at: 53.5))
    XCTAssertFalse(channel.isPlayedOut(at: 53.3), "all that it had loaded before plays")
    XCTAssertEqual(channel.edge, 24)

    var again = inDoubt()
    again.see(0...42, loaded: 53.9, mayBeFilm: true, now: 14)
    XCTAssertFalse(again.isInDoubt, "it was an older copy")
    XCTAssertEqual(again.window, 0...42)
  }

  /// Four minutes later in one step, and the picture freezes at 35.9.
  func testAnEncoderWithANewClockIsPlayedOutWhereTheOldBufferEnds() {
    for next in [240.0...243.0, 0.0...3.0] {
      var window = ChannelWindow()
      window.see(12...21, loaded: 35.92, now: 0)
      // In between AVPlayer has a single point.
      window.see(36...36, loaded: 25, now: 6)
      XCTAssertNil(window.edge)
      XCTAssertFalse(window.isOver)
      window.see(next, loaded: 26, now: 9)
      XCTAssertTrue(window.isOver)
      XCTAssertEqual(window.window, 12...21, "the old one")
      XCTAssertEqual(window.edge, next.upperBound, "going live leads to the new one")
      XCTAssertFalse(window.isPlayedOut(at: 35.3))
      XCTAssertTrue(window.isPlayedOut(at: 35.5))
      window.see(next.lowerBound + 6...next.upperBound + 12, loaded: 32, now: 15)
      XCTAssertTrue(window.isOver)
      XCTAssertEqual(window.edge, next.upperBound + 12)
      XCTAssertTrue(window.isPlayedOut(at: 48), "it stays so until the next item, or until somebody has gone there")
    }
  }

  /// The server refused its playlist for 20 s. Then segment 9 came right behind segment 5, and nothing was left to play.
  func testAtTheVeryEndOfTheStreamItGoesBackToTheEdge() {
    var window = ChannelWindow()
    window.see(6...15, loaded: 35.9, time: 14, holdBack: 21, now: 8)
    window.see(6...15, loaded: 35.9, time: 35.8, holdBack: 21, now: 30)
    XCTAssertFalse(window.isOver, "it has only waited for a playlist, and what comes may bring its reserve back")
    window.see(12...21, loaded: 41.9, time: 35.9, holdBack: 21, now: 37)
    XCTAssertTrue(window.isOver)
    XCTAssertFalse(window.isPlayedOut(at: 41))
    XCTAssertTrue(window.isPlayedOut(at: 41.5))
    XCTAssertEqual(window.edge, 21)
  }

  /// Its encoder has stood for 20 s, and it has played all there was. Going to the edge would show the last three parts
  /// once more, and it has its reserve again as soon as it plays.
  func testAPictureThatStandsMayGetItsReserveYet() {
    var window = ChannelWindow()
    window.see(24...42, loaded: 59.9, time: 59.8, holdBack: 18, isWaiting: true, now: 0)
    window.see(30...48, loaded: 65.9, time: 59.8, holdBack: 18, isWaiting: true, now: 24)
    window.see(36...54, loaded: 71.9, time: 60, holdBack: 18, now: 30)
    window.see(42...60, loaded: 77.9, time: 66, holdBack: 18, now: 36)
    XCTAssertFalse(window.isOver)
  }

  /// It asks for the playlist every seven seconds, and the last one brought nothing new.
  func testAHealthyChannelKeepsItsReserve() {
    var window = ChannelWindow()
    window.see(0...9, loaded: 29.9, time: 9, holdBack: 21, now: 0)
    window.see(0...9, loaded: 29.9, time: 16, holdBack: 21, now: 7)
    window.see(6...15, loaded: 35.9, time: 22.5, holdBack: 21, now: 13.5)
    XCTAssertFalse(window.isOver)
    // After a pause it plays far behind the window.
    window.see(66...75, loaded: 40, time: 23, holdBack: 21, now: 73)
    XCTAssertFalse(window.isOver)
  }

  func testAPlaylistThatComesLateIsNoNewClock() {
    var window = ChannelWindow()
    window.see(0...30, loaded: 40, now: 0)
    window.see(0...30, loaded: 40, now: 50)
    window.see(60...90, loaded: 100, now: 60)
    XCTAssertFalse(window.isOver)
    // And an hour away is an hour of the stream.
    window.see(3660...3690, loaded: 3700, now: 3660)
    XCTAssertFalse(window.isOver)
  }

  func testAPointThatWasNeverMoreCounts() {
    var window = ChannelWindow()
    for start in stride(from: 0.0, to: 60, by: 6) {
      window.see(start...start, loaded: start + 12, now: start)
      XCTAssertEqual(window.window, start...start)
      XCTAssertEqual(window.edge, start)
    }
    XCTAssertFalse(window.isOver)
  }

  /// A server that said nothing for 40 s. The playlist comes again, AVPlayer loads all of it, and waits for ever.
  func testWithoutItsWindowNothingLeadsToTheEdge() {
    var window = ChannelWindow()
    window.see(18...27, loaded: 47.3, now: 0)
    for said in [nil, 47.3...47.3, 53.3...53.3] {
      window.see(said, loaded: 47.3, now: 40)
      XCTAssertNil(window.edge)
      XCTAssertEqual(window.window, 18...27, "the bar stays as it was")
      XCTAssertFalse(window.isPlayedOut(at: 47.3), "it may come back by itself")
    }
    window.see(48...57, loaded: 77, now: 41)
    XCTAssertEqual(window.edge, 57)
    XCTAssertEqual(window.window, 48...57)
  }

  /// After four minutes of a pause AVPlayer has let go of the stream. It goes on somewhere, on yet another clock.
  func testAnItemThatWakesWithoutItsWindowIsOver() {
    for said in [nil, 337.5...337.5] {
      var window = ChannelWindow()
      window.see(6...15, loaded: 35.9, now: 0)
      window.wakes()
      window.see(said, loaded: 12.3, now: 330)
      XCTAssertTrue(window.isPlayedOut(at: 12.3), "\(String(describing: said))")
      XCTAssertNil(window.edge)
    }
    var window = ChannelWindow()
    window.see(6...15, loaded: 35.9, now: 0)
    window.wakes()
    window.see(54...63, loaded: 12.3, now: 50)
    XCTAssertFalse(window.isOver, "with it, it plays on from what it has")
    window.see(nil, loaded: 14, now: 52)
    XCTAssertFalse(window.isOver, "it is awake by now")
  }
}
