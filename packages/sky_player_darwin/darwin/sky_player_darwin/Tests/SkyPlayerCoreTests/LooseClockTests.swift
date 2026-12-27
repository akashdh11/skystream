import XCTest

@testable import SkyPlayerCore

final class LooseClockTests: XCTestCase {
  func testItWaitsWhereASeekHasLanded() {
    var clock = LooseClock()
    clock.seeks(to: 421)
    clock.landed(at: 419.8)
    XCTAssertEqual(clock.waitsAt, 419.8, "a seek to a key frame")
    XCTAssertNil(clock.look(at: 419.8, isFed: false, isStalled: false))
    XCTAssertEqual(clock.waitsAt, 419.8)
    XCTAssertNil(clock.look(at: 419.9, isFed: true, isStalled: false))
    XCTAssertNil(clock.waitsAt)
  }

  func testWhatItHasRunOverComesAgain() {
    var clock = LooseClock()
    clock.seeks(to: 420)
    clock.landed(at: 420)
    for time in [420.0, 421, 424, 432] {
      XCTAssertNil(clock.look(at: time, isFed: false, isStalled: time > 420))
      XCTAssertEqual(clock.waitsAt, 420)
    }
    XCTAssertEqual(clock.look(at: 433.3, isFed: true, isStalled: false), 420)
    XCTAssertEqual(clock.waitsAt, 420, "until it is there")
    XCTAssertNil(clock.look(at: 433.4, isFed: true, isStalled: false), "it is on its way")
    clock.landed(at: 420)
    XCTAssertNil(clock.look(at: 420, isFed: false, isStalled: false))
    XCTAssertNil(clock.look(at: 420.2, isFed: true, isStalled: false))
    XCTAssertNil(clock.waitsAt)
  }

  func testAServerThatGoesAwayInTheMiddle() {
    var clock = LooseClock()
    XCTAssertNil(clock.look(at: 20, isFed: true, isStalled: true), "it plays on from what it has")
    XCTAssertNil(clock.waitsAt)
    XCTAssertNil(clock.look(at: 79.6, isFed: false, isStalled: true))
    XCTAssertEqual(clock.waitsAt, 79.6)
    XCTAssertNil(clock.look(at: 88, isFed: false, isStalled: true))
    XCTAssertEqual(clock.look(at: 89, isFed: true, isStalled: false), 79.6)
  }

  /// The engine says that its server is back a moment before anything has come from there.
  func testALongOutageIsNoReasonToGiveUp() {
    var clock = LooseClock()
    clock.seeks(to: 420)
    clock.landed(at: 420)
    for time in stride(from: 420.0, through: 457.8, by: 0.5) {
      XCTAssertNil(clock.look(at: time, isFed: false, isStalled: true))
    }
    XCTAssertNil(clock.look(at: 457.9, isFed: false, isStalled: false))
    XCTAssertEqual(clock.waitsAt, 420)
    XCTAssertEqual(clock.look(at: 458, isFed: true, isStalled: false), 420)
  }

  func testASecondIsNotWorthASeek() {
    var clock = LooseClock()
    clock.seeks(to: 420)
    clock.landed(at: 420)
    XCTAssertNil(clock.look(at: 420.9, isFed: true, isStalled: false))
    XCTAssertNil(clock.waitsAt)
  }

  /// A film whose picture ends before its sound never looks as if it had anything.
  func testNothingMissingWhereNobodyIsAway() {
    var clock = LooseClock()
    XCTAssertNil(clock.look(at: 50, isFed: false, isStalled: false))
    XCTAssertNil(clock.waitsAt)
    clock.seeks(to: 60)
    clock.landed(at: 60)
    XCTAssertNil(clock.look(at: 79, isFed: false, isStalled: false))
    XCTAssertEqual(clock.waitsAt, 60)
    XCTAssertNil(clock.look(at: 81, isFed: false, isStalled: false))
    XCTAssertNil(clock.waitsAt)
  }

  /// It keeps the line open and sends nothing, and the engine calls that a stall only after many seconds.
  func testAServerThatSaysNothingIsAwayToo() {
    XCTAssertTrue(LooseClock.isUnheard(isFed: false, silentFor: 2.5, left: 170))
    XCTAssertFalse(LooseClock.isUnheard(isFed: true, silentFor: 60, left: 170), "it plays from what it has")
    XCTAssertFalse(LooseClock.isUnheard(isFed: false, silentFor: 1, left: 170), "it may be slow")
    // The engine reads a minute ahead: it may have all of the film by then, and only its picture ends early.
    XCTAssertFalse(LooseClock.isUnheard(isFed: false, silentFor: 10, left: 65))
    XCTAssertFalse(LooseClock.isUnheard(isFed: false, silentFor: 60, left: 170), "all of a small film has been there")
    XCTAssertFalse(LooseClock.isUnheard(isFed: false, silentFor: 60, left: -1), "nobody knows how long it is")
  }

  func testAServerThatIsTooSlowEachTimeIsNotAskedForEver() {
    var clock = LooseClock()
    clock.seeks(to: 420)
    clock.landed(at: 420)
    for _ in 0..<2 {
      XCTAssertNil(clock.look(at: 424, isFed: false, isStalled: false))
      XCTAssertEqual(clock.look(at: 425, isFed: true, isStalled: false), 420)
      clock.landed(at: 420)
    }
    XCTAssertNil(clock.look(at: 425, isFed: true, isStalled: false))
    XCTAssertNil(clock.waitsAt)
    clock.seeks(to: 500)
    clock.landed(at: 500)
    XCTAssertEqual(clock.look(at: 505, isFed: true, isStalled: false), 500, "another seek counts anew")
  }
}
