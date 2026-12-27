import XCTest

@testable import SkyPlayerCore

final class PipClockTests: XCTestCase {
  private func at(_ seconds: Double, of length: Int64 = 600, isPaused: Bool = false, isLive: Bool = false)
    -> SkySnapshot
  {
    SkySnapshot(
      paused: isPaused, positionMs: Int64(seconds * 1000), playing: !isPaused, durationMs: length * 1000, isLive: isLive
    )
  }

  func testTheFilmBeginsWhereTheClockSaysItsPlace() {
    var clock = PipClock()
    XCTAssertTrue(clock.take(at(100), clock: 5000))
    XCTAssertEqual(clock.film?.start, 4900)
    XCTAssertEqual(clock.film?.length, 600)
    XCTAssertFalse(clock.isPaused)
  }

  func testWhilePlaybackKeepsStepNothingIsSaid() {
    var clock = PipClock()
    _ = clock.take(at(100), clock: 5000)
    for second in 1...60 { XCTAssertFalse(clock.take(at(100.1 + Double(second)), clock: 5000 + Double(second))) }
    XCTAssertEqual(clock.film?.start, 4900)
  }

  func testASeekAStallAndASpeedAreSaid() {
    var clock = PipClock()
    _ = clock.take(at(100), clock: 5000)
    XCTAssertTrue(clock.take(at(300), clock: 5001))
    XCTAssertEqual(clock.film?.start, 4701)
    XCTAssertTrue(clock.take(at(300), clock: 5002), "it stood for a second")
    XCTAssertTrue(clock.take(at(302), clock: 5003), "at twice the speed")
    XCTAssertEqual(clock.film?.start, 4701)
  }

  /// Its clock runs on, and it holds what it was told last.
  func testInAPauseOnlyASeekIsSaid() {
    var clock = PipClock()
    _ = clock.take(at(100), clock: 5000)
    XCTAssertTrue(clock.take(at(101, isPaused: true), clock: 5001))
    XCTAssertTrue(clock.isPaused)
    XCTAssertFalse(clock.take(at(101, isPaused: true), clock: 5060))
    XCTAssertTrue(clock.take(at(131, isPaused: true), clock: 5061))
    XCTAssertEqual(clock.film?.start, 4930)
    XCTAssertTrue(clock.take(at(131), clock: 5100), "it plays on")
    XCTAssertEqual(clock.film?.start, 4969)
  }

  func testALengthThatComesLaterOrChanges() {
    var clock = PipClock()
    XCTAssertTrue(clock.take(at(0, of: 0), clock: 5000), "it isn't paused")
    XCTAssertNil(clock.film)
    XCTAssertFalse(clock.take(at(1, of: 0), clock: 5001))
    XCTAssertTrue(clock.take(at(2), clock: 5002))
    XCTAssertTrue(clock.take(at(3, of: 610), clock: 5003))
    XCTAssertEqual(clock.film?.length, 610)
  }

  func testAChannelAndALayerWithoutAClockHaveNoBar() {
    var clock = PipClock()
    _ = clock.take(at(5), clock: 5000)
    XCTAssertTrue(clock.take(at(5, isLive: true), clock: 5000))
    XCTAssertNil(clock.film)
    XCTAssertFalse(clock.take(at(6, isLive: true), clock: 5001))
    XCTAssertFalse(clock.take(at(6), clock: nil))
    XCTAssertNil(clock.film)
  }

  func testAPlaceOutsideTheFilmIsAtItsEdge() {
    var clock = PipClock()
    _ = clock.take(at(601), clock: 5000)
    XCTAssertEqual(clock.film?.start, 4400)
  }
}
