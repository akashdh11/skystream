import XCTest

@testable import SkyPlayerCore

final class BeginningWatchTests: XCTestCase {
  func testOnlyAPlaceFurtherInIsMissed() {
    XCTAssertEqual([nil, 0, 1, 1.1, 600].map(BeginningWatch.isMissed), [false, false, false, true, true])
  }

  func testAFilmThatBeginsAtItsBeginningShowsAtOnce() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: false, isPlaying: true, isSeeking: false, rate: 1, now: 10))
    XCTAssertFalse(watch.isThere)
    XCTAssertFalse(watch.look(at: 0.02, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.1))
    XCTAssertTrue(watch.isThere)
  }

  func testWhatBeginsFurtherOnIsSentBack() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: false, isPlaying: true, isSeeking: false, rate: 1, now: 10))
    XCTAssertTrue(watch.look(at: 4.01, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.05))
    XCTAssertFalse(watch.isThere)
    XCTAssertFalse(
      watch.look(at: 4.1, isOpen: true, isPlaying: true, isSeeking: true, rate: 1, now: 10.1),
      "it is on its way")
    watch.returned()
    XCTAssertFalse(watch.look(at: 0.03, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.2))
    XCTAssertTrue(watch.isThere)
  }

  /// The engine says no while it holds nothing of the film.
  func testItIsAskedAgainWhereTheEngineSaysNo() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: false, isPlaying: true, isSeeking: false, rate: 1, now: 10))
    XCTAssertTrue(watch.look(at: 4, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.05))
    watch.returned()
    XCTAssertFalse(
      watch.look(at: 4.02, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.07),
      "not without a rest")
    XCTAssertTrue(watch.look(at: 4.1, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.16))
    XCTAssertFalse(watch.isThere)
  }

  func testTheEnginesOwnWayBackIsWaitedFor() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: false, isPlaying: true, isSeeking: false, rate: 1, now: 10))
    XCTAssertFalse(watch.look(at: 112, isOpen: true, isPlaying: true, isSeeking: true, rate: 1, now: 10.8))
    XCTAssertFalse(watch.isThere)
    XCTAssertFalse(watch.look(at: 0, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.9))
    XCTAssertTrue(watch.isThere)
  }

  func testAFilmThatHasPlayedSinceTheLastLookIsThere() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: false, isPlaying: true, isSeeking: false, rate: 2, now: 10))
    XCTAssertFalse(watch.look(at: 7, isOpen: true, isPlaying: true, isSeeking: false, rate: 2, now: 13.5))
    XCTAssertTrue(watch.isThere)
  }

  /// Better a film without its beginning than none.
  func testItGivesUp() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: false, isPlaying: true, isSeeking: false, rate: 1, now: 10))
    var asked = 0
    for step in 0...60 where !watch.isThere {
      let now = 10.1 + Double(step) / 10
      if watch.look(at: 40 + now, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: now) { asked += 1 }
      watch.returned()
    }
    XCTAssertTrue(watch.isThere)
    XCTAssertGreaterThan(asked, 20)
  }

  func testAPausedFilmGoesBackToo() {
    var watch = BeginningWatch()
    XCTAssertTrue(watch.look(at: 30, isOpen: true, isPlaying: false, isSeeking: false, rate: 1, now: 10))
    XCTAssertFalse(watch.isThere)
  }

  /// Once it is there, it is the viewer's.
  func testItLooksOnlyOnce() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10))
    XCTAssertTrue(watch.isThere)
    XCTAssertFalse(watch.look(at: 400, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10.1))
    XCTAssertTrue(watch.isThere)
  }

  /// Until it plays, AVPlayer may say 0:00 and begin elsewhere.
  func testAFilmThatStandsIsBelievedOnlyOnceItPlays() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: true, isPlaying: false, isSeeking: false, rate: 1, now: 10))
    XCTAssertTrue(watch.isThere, "its picture shows")
    watch.starts(now: 3600)
    XCTAssertTrue(watch.look(at: 44, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 3600.2))
    XCTAssertFalse(watch.isThere)
    watch.returned()
    XCTAssertFalse(watch.look(at: 0.1, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 3600.4))
    XCTAssertTrue(watch.isThere)
    XCTAssertFalse(watch.look(at: 44, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 3600.5))
    XCTAssertTrue(watch.isThere)
  }

  /// The time in a pause is none in which it was tried.
  func testAFilmThatWasBroughtBackInAPauseIsStillWatched() {
    var watch = BeginningWatch()
    XCTAssertTrue(watch.look(at: 44, isOpen: true, isPlaying: false, isSeeking: false, rate: 1, now: 10))
    watch.returned()
    XCTAssertFalse(watch.look(at: 0, isOpen: true, isPlaying: false, isSeeking: false, rate: 1, now: 10.2))
    XCTAssertTrue(watch.isThere)
    watch.starts(now: 60)
    XCTAssertTrue(watch.look(at: 44, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 60.1))
    XCTAssertFalse(watch.isThere)
  }

  /// A place far on is none that it has played to.
  func testAFilmThatHasStoodForLongGoesBackToo() {
    var watch = BeginningWatch()
    XCTAssertFalse(watch.look(at: 0, isOpen: true, isPlaying: false, isSeeking: false, rate: 1, now: 10))
    XCTAssertTrue(watch.look(at: 44, isOpen: true, isPlaying: false, isSeeking: false, rate: 1, now: 100))
    XCTAssertFalse(watch.isThere)
  }

  func testASeekThatHangsIsNotWaitedForForGood() {
    var watch = BeginningWatch()
    XCTAssertTrue(watch.look(at: 44, isOpen: true, isPlaying: true, isSeeking: false, rate: 1, now: 10))
    XCTAssertFalse(watch.look(at: 44, isOpen: true, isPlaying: true, isSeeking: true, rate: 1, now: 14.9))
    XCTAssertFalse(watch.isThere)
    XCTAssertFalse(watch.look(at: 44, isOpen: true, isPlaying: true, isSeeking: true, rate: 1, now: 15.1))
    XCTAssertTrue(watch.isThere)
  }
}
