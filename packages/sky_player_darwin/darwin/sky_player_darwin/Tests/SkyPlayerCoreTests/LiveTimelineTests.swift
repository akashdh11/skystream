import XCTest

@testable import SkyPlayerCore

final class LiveTimelineTests: XCTestCase {
  func testTheFirstItemsClockIsTheOpens() {
    var timeline = LiveTimeline()
    timeline.see(time: 42, window: 0...60, now: 0)
    XCTAssertEqual(timeline.position(of: 42), 42)
    XCTAssertEqual(timeline.itemTime(of: 42), 42)
  }

  func testTheProgramDateCarriesThePositionOver() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...110, date: 1_800_000_000, now: 0)
    timeline.itemChanged()
    // Fifteen seconds of the stream later, on a clock that starts at 8.
    timeline.see(time: 8, window: 0...18, date: 1_800_000_015, now: 14)
    XCTAssertEqual(timeline.position(of: 8), 115, accuracy: 0.001)
    XCTAssertEqual(timeline.position(of: 20), 127, accuracy: 0.001)
    XCTAssertEqual(timeline.itemTime(of: 115), 8, accuracy: 0.001)
  }

  /// A stream that stood still begins again before the place where it stopped. The shell seeks forward to that place.
  func testWithDatesAStreamThatStoodStillIsNotTakenForNew() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...100, date: 1_800_000_000, now: 0)
    timeline.itemChanged()
    timeline.see(time: 0, window: 0...18, date: 1_800_000_000 - 18, now: 7)
    XCTAssertEqual(timeline.position(of: 0), 82, accuracy: 0.001)
    XCTAssertEqual(timeline.itemTime(of: 100), 18, accuracy: 0.001)
  }

  /// Its encoder has stood for half a minute, and then two parts came. The playlist's numbers say so.
  func testNorIsOneWithoutDatesWhereSomebodyHasCounted() {
    var line = LiveTimeline()
    line.see(time: 42, window: 24...42, now: 0)
    line.playsOn(time: 60, now: 18)
    line.itemChanged(edge: 54)
    line.see(time: 18, window: 0...18, now: 50)
    XCTAssertEqual(line.lastPosition, 54, "it leads back to what has been seen, and somebody goes on from there")
    XCTAssertEqual(line.itemTime(of: 60), 24)
    // It counts for one item only.
    line.itemChanged()
    line.see(time: 18, window: 0...18, now: 60)
    XCTAssertEqual(line.lastPosition, 64)
  }

  func testWithoutDatesTheEdgeMovesOnByTheTimeThatPassed() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...112, now: 50)
    timeline.itemChanged()
    // Twenty seconds later the edge is at 132, and this item starts ten seconds before it.
    timeline.see(time: 5, window: 0...15, now: 70)
    XCTAssertEqual(timeline.position(of: 5), 122, accuracy: 0.001)
    XCTAssertEqual(timeline.position(of: 15), 132, accuracy: 0.001)
  }

  func testWithoutAnEdgeThePositionMovesOnByIt() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, now: 50)
    timeline.itemChanged()
    timeline.see(time: 0, now: 62)
    XCTAssertEqual(timeline.position(of: 0), 112, accuracy: 0.001)
  }

  /// Without dates it is an estimate, and playlists grow by whole segments. It must not say that time ran back.
  func testAnEstimateNeverGoesBack() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...104, now: 0)
    timeline.itemChanged()
    timeline.see(time: 0, window: 0...18, now: 2)
    XCTAssertEqual(timeline.position(of: 0), 100, accuracy: 0.001)
  }

  /// Here an hour is an hour: the stream went on while the app was stopped.
  func testAnHourAwayIsPartOfTheStream() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...110, now: 0)
    timeline.itemChanged()
    timeline.see(time: 0, window: 0...10, now: 3600)
    XCTAssertEqual(timeline.position(of: 0), 3700, accuracy: 0.001)
  }

  /// An encoder that starts again may date its stream from 1970.
  func testDatesOfAnotherClockAreNotBelieved() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...110, date: 1_800_000_000, now: 0)
    timeline.itemChanged()
    timeline.see(time: 0, window: 0...10, date: 12, now: 20)
    XCTAssertEqual(timeline.position(of: 0), 120, accuracy: 0.001)
  }

  func testADateOnOneSideOnlyIsNoHelp() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...110, date: 1_800_000_000, now: 0)
    timeline.itemChanged()
    timeline.see(time: 0, window: 0...10, now: 20)
    XCTAssertEqual(timeline.position(of: 0), 120, accuracy: 0.001)
  }

  func testTheOffsetCarriesOverMoreThanOneItem() {
    var timeline = LiveTimeline()
    timeline.see(time: 30, window: 0...40, now: 0)
    for item in 1...5 {
      timeline.itemChanged()
      timeline.see(time: 2, window: 0...12, now: Double(item) * 10)
      XCTAssertEqual(timeline.position(of: 2), 30 + 10 * Double(item), accuracy: 0.001)
    }
  }

  func testUntilTheNewItemHasSpokenTheOldOffsetHolds() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 0...110, now: 0)
    timeline.itemChanged()
    XCTAssertEqual(timeline.position(of: 100), 100)
  }

  /// AVPlayer says 0 until it goes to the live edge. On a busy device one look falls there and the next one behind it.
  func testAnItemThatHasntBegunSaysNothing() {
    var timeline = LiveTimeline()
    timeline.see(time: 0, isLoaded: false, now: 0)
    timeline.itemChanged()
    XCTAssertFalse(timeline.isNew, "nobody has seen anything yet")
    timeline.see(time: 36, window: 0...39, now: 1)
    XCTAssertEqual(timeline.position(of: 36), 36)
    XCTAssertEqual(timeline.window, 0...39)
    timeline.see(time: 42, window: 6...45, now: 7)
    XCTAssertEqual(timeline.window, 6...45, "it moves on")
  }

  func testAnItemThatHasntBegunDoesntSetTheClock() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 64...103, now: 0)
    timeline.itemChanged()
    timeline.see(time: 0, isLoaded: false, now: 1)
    timeline.see(time: 0, window: 0...39, isLoaded: false, now: 2)
    XCTAssertTrue(timeline.isNew)
    XCTAssertEqual(timeline.lastPosition, 100)
    timeline.see(time: 36, window: 0...39, now: 3)
    XCTAssertEqual(timeline.position(of: 36), 103, accuracy: 0.001)
  }

  /// A short stream begins at 0.
  func testAnItemMayBeginAtZero() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 100...100, now: 0)
    timeline.itemChanged()
    timeline.see(time: 0, window: 0...0, now: 12)
    XCTAssertFalse(timeline.isNew)
    XCTAssertEqual(timeline.position(of: 0), 112, accuracy: 0.001)
  }

  /// Behind an outage AVPlayer may play on at a time that it has shown before. The picture is a newer one.
  func testAClockThatStartsOverDoesntLeadBack() {
    var timeline = LiveTimeline()
    timeline.see(time: 6, window: 0...9, date: 1_800_000_006, now: 0)
    timeline.see(time: 29.9, window: 0...9, date: 1_800_000_029.9, now: 24)
    XCTAssertFalse(timeline.hasGoneBack(to: 29.5), "a clock that is read a little late")
    XCTAssertTrue(timeline.hasGoneBack(to: 6))
    timeline.startsOver()
    XCTAssertEqual(timeline.lastPosition, 29.9)
    // The dates are still those of the old clock.
    timeline.see(time: 6, window: 0...9, date: 1_800_000_006, now: 24.5)
    XCTAssertEqual(timeline.position(of: 6), 30.5, accuracy: 0.001)
    XCTAssertFalse(timeline.hasGoneBack(to: 6.5))
  }

  func testASeekBackIsNoNewClock() {
    var timeline = LiveTimeline()
    XCTAssertFalse(timeline.hasGoneBack(to: 0), "nothing has played")
    timeline.see(time: 100, window: 40...103, now: 0)
    timeline.goesElsewhere(to: 62)
    XCTAssertFalse(timeline.hasGoneBack(to: 62))
    XCTAssertTrue(timeline.hasGoneBack(to: 56), "AVPlayer lands where it was sent")
    timeline.see(time: 62, window: 40...103, now: 1)
    XCTAssertFalse(timeline.hasGoneBack(to: 62))
    XCTAssertTrue(timeline.hasGoneBack(to: 45))
    timeline.itemChanged()
    XCTAssertFalse(timeline.hasGoneBack(to: 45), "the new one's clock is anywhere")
  }

  /// AVPlayer may refuse to go ahead, and nobody says so.
  func testASeekAheadThatStaysWhereItWasIsNoNewClock() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 10...130, now: 0)
    timeline.goesElsewhere(to: 130)
    XCTAssertFalse(timeline.hasGoneBack(to: 100))
    timeline.see(time: 100, window: 10...130, now: 12)
    XCTAssertEqual(timeline.lastPosition, 100)
    XCTAssertFalse(timeline.hasGoneBack(to: 101))
  }

  /// The skip back in the window of the system's picture in picture: it goes to AVPlayer, and nobody else hears of it. A
  /// clock starts over only where AVPlayer has played all that it had.
  func testASeekThatNobodyToldOfIsNoNewClock() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 10...130, loaded: 118, now: 0)
    XCTAssertFalse(timeline.hasGoneBack(to: 90.5))
    timeline.see(time: 90.5, window: 10...130, loaded: 118, now: 0.7)
    XCTAssertEqual(timeline.lastPosition, 90.5)
    for tenth in 1...270 { timeline.goesOn(to: 90.5 + Double(tenth) / 10, now: 0.7 + Double(tenth) / 10) }
    XCTAssertTrue(timeline.hasGoneBack(to: 112), "it has half a second left")
    timeline.playsOn(time: 117.5, loaded: 136, now: 28)
    XCTAssertFalse(timeline.hasGoneBack(to: 107.5))
  }

  /// The same skip right at the end of what is loaded, where a clock starts over too. Only AVPlayer can say which it was.
  func testASkipAtTheEndOfWhatIsLoadedIsNoNewClock() {
    var timeline = LiveTimeline()
    timeline.see(time: 46.6, window: 0...48, loaded: 47.9, now: 0)
    XCTAssertTrue(timeline.hasGoneBack(to: 36.6), "nobody has said anything")
    timeline.isSoughtByOthers()
    XCTAssertFalse(timeline.hasGoneBack(to: 36.6))
    timeline.see(time: 36.6, window: 0...48, loaded: 47.9, now: 0.5)
    XCTAssertEqual(timeline.lastPosition, 36.6)
    timeline.playsOn(time: 47.5, loaded: 47.9, now: 11.4)
    XCTAssertTrue(timeline.hasGoneBack(to: 30), "the next step back is a clock's again")
  }

  /// The player's own seeks are heard there as well.
  func testWhatAVPlayerSaysOfOurOwnSeekChangesNothing() {
    var timeline = LiveTimeline()
    timeline.see(time: 47, window: 0...48, loaded: 47.9, now: 0)
    timeline.goesElsewhere(to: 40)
    timeline.isSoughtByOthers()
    XCTAssertTrue(timeline.hasGoneBack(to: 12))
    XCTAssertFalse(timeline.hasGoneBack(to: 40))
  }

  /// Also where the window has nothing more to say.
  func testASeekThatHasLandedIsOver() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 10...130, loaded: 118, now: 0)
    timeline.goesElsewhere(to: 60)
    timeline.playsOn(time: 60, loaded: 80, now: 1)
    timeline.goesOn(to: 60.5, now: 1.5)
    XCTAssertEqual(timeline.lastPosition, 60.5)
    XCTAssertFalse(timeline.hasGoneBack(to: 50))
  }

  /// AVPlayer takes its time for an answer, and the picture goes on until it comes.
  func testAnAnswerThatComesLateIsNoNewClock() {
    var timeline = LiveTimeline()
    timeline.see(time: 100, window: 10...130, now: 0)
    for tenth in 1...185 { timeline.goesOn(to: 100 + Double(tenth) / 10, now: Double(tenth) / 10) }
    let asked = timeline.lastPosition
    for tenth in 186...200 { timeline.goesOn(to: 100 + Double(tenth) / 10, now: Double(tenth) / 10) }
    XCTAssertFalse(timeline.hasGoneBack(to: 118.5, since: asked))
    XCTAssertTrue(timeline.hasGoneBack(to: 112, since: asked))
    timeline.see(time: 118.5, window: 10...130, now: 20)
    XCTAssertEqual(timeline.position(of: 120), 120)
    XCTAssertEqual(timeline.isAtTheEdge(120, now: 20), false)
  }

  /// A look comes a second behind the last one at times, and the picture has gone on by then.
  func testWhereItWasBetweenTwoLooksCountsWhenTheClockStartsOver() {
    var timeline = LiveTimeline()
    timeline.see(time: 35, window: 24...33, now: 0)
    timeline.goesOn(to: 35.8, now: 0.8)
    XCTAssertEqual(timeline.lastPosition, 35.8, accuracy: 0.001)
    timeline.goesOn(to: 30, now: 0.9)
    XCTAssertEqual(timeline.lastPosition, 35.8, accuracy: 0.001, "that is another clock")
    timeline.goesOn(to: 60, now: 0.9)
    XCTAssertEqual(timeline.lastPosition, 35.8, accuracy: 0.001, "and so may that be")
    XCTAssertTrue(timeline.hasGoneBack(to: 30))
    timeline.goesElsewhere(to: 36)
    timeline.goesOn(to: 36, now: 1)
    XCTAssertEqual(timeline.lastPosition, 35.8, accuracy: 0.001, "it isn't there before it says so")
    timeline.itemChanged()
    timeline.goesOn(to: 36, now: 1)
    XCTAssertEqual(timeline.lastPosition, 35.8, accuracy: 0.001)
  }

  /// Behind segments that a server has refused for a while the way to the live edge may end on another clock.
  func testTheWayToTheEdgeMayEndOnAnotherClock() {
    var timeline = LiveTimeline()
    timeline.see(time: 35.8, window: 24...33, now: 0)
    timeline.goesElsewhere(to: 33)
    XCTAssertFalse(timeline.hasGoneBack(to: 33), "as it was told")
    XCTAssertTrue(timeline.hasGoneBack(to: 27), "one segment back")
    XCTAssertTrue(timeline.hasGoneBack(to: 6))
    timeline.startsOver()
    timeline.see(time: 6, window: 0...9, now: 1)
    XCTAssertEqual(timeline.position(of: 6), 35.8, accuracy: 0.001)
  }

  // MARK: the window

  func testTheWindowIsOnTheOpensClock() {
    var timeline = LiveTimeline()
    XCTAssertNil(timeline.window)
    XCTAssertNil(timeline.offsetFromTheEdge(of: 20, now: 0))
    timeline.see(time: 20, window: 6...30, now: 0)
    XCTAssertEqual(timeline.window, 6...30)
    XCTAssertEqual(timeline.offsetFromTheEdge(of: 20, now: 0), 10)
    XCTAssertEqual(timeline.offsetFromTheEdge(of: 33, now: 0), 0, "it plays a little behind the window's end")
    timeline.itemChanged()
    timeline.see(time: 8, window: 0...8, now: 10)
    XCTAssertEqual(timeline.window, 32...40)
    timeline.see(time: 8, now: 11)
    XCTAssertNil(timeline.window, "this one has none")
  }

  /// The contract: both of its ends grow. A guess is a segment short at times, and a server may list an old one again.
  func testTheWindowOnlyMovesOn() {
    var timeline = LiveTimeline()
    timeline.see(time: 20, window: 12...30, now: 0)
    for said in [6.0...30, 12...24, 0...6] {
      timeline.see(time: 21, window: said, now: 1)
      XCTAssertEqual(timeline.window, 12...30, "\(said)")
    }
    timeline.see(time: 24, window: 18...36, now: 6)
    XCTAssertEqual(timeline.window, 18...36)
  }

  func testAPlaceOutsideTheWindowIsTheNearestOneInside() {
    var timeline = LiveTimeline()
    timeline.see(time: 20, window: 10...30, now: 0)
    timeline.itemChanged()
    // This item's 0 is the open's 20.
    timeline.see(time: 10, window: 0...20, now: 10)
    let rows: [(Double, Double)] = [(25, 5), (0, 0), (20, 0), (40, 20), (45, 20)]
    for (position, time) in rows { XCTAssertEqual(timeline.itemTime(of: position), time, "\(position)") }
  }

  /// An encoder has stood for so long that the channel was loaded again: its window ends behind what everybody has seen.
  func testAPlaceThatHasBeenSeenIsStillThereAfterANewLoad() {
    var timeline = LiveTimeline()
    timeline.see(time: 9, window: 0...9, date: 109, now: 0)
    timeline.see(time: 30, window: 0...9, date: 130, now: 21)
    timeline.itemChanged()
    // This item's 0 is the open's 6.
    timeline.see(time: 3, window: 0...3, date: 109, now: 32)
    XCTAssertEqual(timeline.window, 6...9)
    XCTAssertEqual(timeline.itemTime(of: 30), 24, accuracy: 0.001)
    XCTAssertEqual(timeline.itemTime(of: 3600), 24, accuracy: 0.001, "and no further")
    timeline.see(time: 24, window: 34...40, date: 130, now: 60)
    XCTAssertEqual(timeline.itemTime(of: 3600), 40, accuracy: 0.001)
  }

  func testItSaysWhenItWaitsForANewItemsWord() {
    var timeline = LiveTimeline()
    timeline.itemChanged()
    XCTAssertFalse(timeline.isNew, "the first item's clock is the open's")
    timeline.see(time: 20, now: 0)
    timeline.itemChanged()
    XCTAssertTrue(timeline.isNew)
    XCTAssertEqual(timeline.lastPosition, 20)
    timeline.see(time: 3, now: 10)
    XCTAssertFalse(timeline.isNew)
    XCTAssertEqual(timeline.lastPosition, 30)
  }

  /// Ten seconds are the longest step between two segments. What comes on top is time in which nobody asked.
  func testInAPauseTheStreamGoesOnWithoutAnyWord() {
    var timeline = LiveTimeline()
    for second in 0...50 { timeline.see(time: 28, window: 0...30, now: Double(second)) }
    XCTAssertEqual(timeline.offsetFromTheEdge(of: 28, now: 10), 2)
    XCTAssertEqual(timeline.offsetFromTheEdge(of: 28, now: 50), 42)
    timeline.see(time: 28, window: 45...75, now: 51)
    XCTAssertEqual(timeline.offsetFromTheEdge(of: 28, now: 51), 47)
    XCTAssertEqual(timeline.window, 45...75, "only what the playlist says")
  }

  /// An encoder starts again: the item plays its old buffer out for nine seconds, on a clock that nobody else has.
  func testWhileAnOldBufferPlaysOutItsPlaceIsKept() {
    for dates in [true, false] {
      var timeline = LiveTimeline()
      timeline.see(time: 27, window: 6...15, date: dates ? 1027 : nil, now: 20)
      timeline.playsOn(time: 36, date: dates ? 1036 : nil, now: 29)
      XCTAssertEqual(timeline.lastPosition, 36)
      XCTAssertEqual(timeline.window, 6...15)
      timeline.itemChanged()
      XCTAssertEqual(timeline.lastPosition, 36)
      timeline.playsOn(time: 255, date: nil, now: 30)
      XCTAssertEqual(timeline.lastPosition, 36, "on that clock nobody knows yet where it is")
      timeline.see(time: 255, window: 246...255, date: dates ? 1037 : nil, now: 30)
      XCTAssertEqual(timeline.lastPosition, dates ? 37 : 36)
    }
  }

  /// A playlist that was refused for 20 s: AVPlayer took segment 9 for segment 6. At the edge it plays what it had left
  /// out, and dates it as if it were older than all of it.
  func testBehindAJumpTheDatesAreNotBelieved() {
    var timeline = LiveTimeline()
    timeline.see(time: 9, window: 0...9, date: 1009, now: 0)
    timeline.see(time: 15, window: 6...15, date: 1015, now: 6)
    timeline.playsOn(time: 41.8, date: 1060, now: 43)
    timeline.jumps(from: 41.9, now: 43.1)
    XCTAssertTrue(timeline.isNew)
    XCTAssertEqual(timeline.lastPosition, 41.9, accuracy: 0.001)
    timeline.see(time: 21.2, window: 12...21, date: 1015.7, now: 43.5)
    XCTAssertEqual(timeline.lastPosition, 52.7, accuracy: 0.001, "the edge was at 15, 37.5 s ago")
    XCTAssertEqual(timeline.window?.upperBound ?? 0, 52.5, accuracy: 0.001)
    // The next item has nothing to go by but the clock.
    timeline.see(time: 27.2, window: 18...27, date: 1022, now: 49.5)
    timeline.itemChanged()
    timeline.see(time: 3, window: 0...3, date: 1070, now: 60)
    XCTAssertEqual(timeline.lastPosition, 58.5 + 10.5, accuracy: 0.001)
  }

  func testItSaysWhenAPictureThatStandsIsNoLongerLive() throws {
    var timeline = LiveTimeline()
    XCTAssertNil(timeline.leavesTheEdge(at: 0, now: 0), "nobody knows the edge yet")
    XCTAssertNil(timeline.isAtTheEdge(0, now: 0))
    timeline.see(time: 20, window: 0...20, now: 0)
    for place in [23.0, 20, 14, 10] {
      let wait = try XCTUnwrap(timeline.leavesTheEdge(at: place, now: 4), "\(place)")
      XCTAssertEqual(timeline.isAtTheEdge(place, now: 4 + wait - 0.1), true, "\(place)")
      XCTAssertEqual(timeline.isAtTheEdge(place, now: 4 + wait), false, "\(place)")
    }
    XCTAssertNil(timeline.leavesTheEdge(at: 9, now: 4), "it isn't any more")
  }

  /// The edge a new item is compared with is the one of now, however long no playlist has come.
  func testTheEdgeGoesOnWhileNoPlaylistComes() {
    var timeline = LiveTimeline()
    for second in 0...40 { timeline.see(time: 20, window: 0...20, now: Double(second)) }
    timeline.itemChanged()
    timeline.see(time: 6, window: 0...6, now: 40)
    XCTAssertEqual(timeline.lastPosition, 60)
  }
}
