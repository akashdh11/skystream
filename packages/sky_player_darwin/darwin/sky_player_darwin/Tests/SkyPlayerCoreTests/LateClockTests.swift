import XCTest

@testable import SkyPlayerCore

final class LateClockTests: XCTestCase {
  /// Of many a Matroska file, in seconds.
  private let firstPicture = 0.02

  func testAFilmThatPlaysIsOpenedAnewAtOnce() {
    var clock = LateClock()
    XCTAssertEqual(clock.step(time: 27.7, place: 27.7), .openAnew)
    XCTAssertEqual(clock.step(time: 0, place: 0), .openAnew)
    XCTAssertEqual(clock.step(time: 26.9, place: 27.7), .openAnew, "it may begin a little before its place")
    XCTAssertEqual(clock.step(time: 30, place: 27.7), .openAnew, "it is ahead")
  }

  func testBehindAnOpeningTheFilmIsSoughtOnceAndAwaited() {
    var clock = LateClock()
    XCTAssertEqual(clock.step(time: firstPicture, place: 27.7), .seek)
    XCTAssertEqual(clock.step(time: firstPicture, place: 27.7), .wait)
    XCTAssertEqual(clock.step(time: firstPicture, place: 27.7), .wait)
    XCTAssertEqual(clock.step(time: 27.7, place: 27.7), .openAnew)
    XCTAssertEqual(clock.step(time: firstPicture, place: 27.7), .seek, "behind the next opening it is late again")
  }

  func testAClockThatSaysNothingYetIsLateToo() {
    var clock = LateClock()
    XCTAssertEqual(clock.step(time: 0, place: 99), .seek)
  }
}
