import XCTest

@testable import SkyPlayerCore

final class RunningClockTests: XCTestCase {
  func testItCountsTheSecondsBetweenItsTicks() {
    var clock = RunningClock()
    for tick in 0...12 { clock.tick(100 + Double(tick) * 0.25) }
    XCTAssertEqual(clock.seconds, 3, accuracy: 0.001)
  }

  func testOneTickCountsForTwoSecondsAtMost() {
    var clock = RunningClock()
    clock.tick(100)
    XCTAssertFalse(clock.tick(104.5))
    XCTAssertEqual(clock.seconds, 2, accuracy: 0.001)
  }

  func testAfterAnHourAwayTheCountStartsAgain() {
    var clock = RunningClock()
    for tick in 0...59 { clock.tick(Double(tick)) }
    XCTAssertEqual(clock.seconds, 59, accuracy: 0.001)

    XCTAssertTrue(clock.tick(59 + 3600), "the caller has to hear that the app was away")
    XCTAssertEqual(clock.seconds, 0)
    XCTAssertFalse(clock.tick(59 + 3601))
    XCTAssertEqual(clock.seconds, 1, accuracy: 0.001)
  }

  /// Else an app that stutters for good would never give up on a dead stream.
  func testAnAppThatStuttersStillReachesItsLimits() {
    var clock = RunningClock()
    for tick in 0...30 { clock.tick(Double(tick) * 4) }
    XCTAssertEqual(clock.seconds, 60, accuracy: 0.001)
  }

  func testARestIsNotCountedAndWhatWasCountedStays() {
    var clock = RunningClock()
    clock.tick(0)
    clock.tick(1)
    clock.rest()
    clock.tick(2)
    clock.tick(3)
    XCTAssertEqual(clock.seconds, 2, accuracy: 0.001)

    clock.restart(at: 4)
    XCTAssertEqual(clock.seconds, 0)
    clock.tick(4.5)
    XCTAssertEqual(clock.seconds, 0.5, accuracy: 0.001)
  }

  func testATimeThatRunsBackwardsCountsForNothing() {
    var clock = RunningClock()
    clock.tick(10)
    clock.tick(9)
    clock.tick(9.5)
    XCTAssertEqual(clock.seconds, 0.5, accuracy: 0.001)
  }
}
