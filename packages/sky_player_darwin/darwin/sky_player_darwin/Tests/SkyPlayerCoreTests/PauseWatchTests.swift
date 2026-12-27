import XCTest

@testable import SkyPlayerCore

final class PauseWatchTests: XCTestCase {
  private var watch = PauseWatch()

  private func look(
    _ wantsPlay: Bool, _ enginePlays: Bool, at place: Double = 100, of length: Double = 600, _ now: Double
  ) -> PauseWatch.Finding {
    watch.look(wantsPlay: wantsPlay, enginePlays: enginePlays, place: place, length: length, now: now)
  }

  func testAsWantedIsNothing() {
    XCTAssertEqual(look(true, true, 0), .nothing)
    XCTAssertEqual(look(false, false, 1), .nothing)
  }

  /// AVPlayer's word about the call before comes late, and says the opposite for a moment.
  func testALateWordIsNobodysWish() {
    XCTAssertEqual(look(false, true, 0), .askAgain)
    XCTAssertEqual(look(false, false, 0.1), .nothing)
    XCTAssertEqual(look(false, true, 0.3), .askAgain)
    XCTAssertEqual(look(false, true, 0.4), .askAgain)
  }

  func testSomebodyElseHasPaused() {
    XCTAssertEqual(look(true, false, 0), .askAgain)
    XCTAssertEqual(look(true, false, PauseWatch.patience), .somebodyElse)
  }

  func testSomebodyElsePlaysOn() {
    XCTAssertEqual(look(false, true, 0), .askAgain)
    XCTAssertEqual(look(false, true, PauseWatch.patience), .somebodyElse)
  }

  /// The engine parks a film that was dragged to its last picture, and never says `ended`.
  func testAFilmThatShallPlayAtItsLastPictureIsOver() {
    XCTAssertEqual(look(true, false, at: 599.6, 0), .atTheEnd)
    XCTAssertEqual(look(true, false, at: 600.2, 0), .atTheEnd)
    XCTAssertEqual(look(false, false, at: 600, 0), .nothing)
    XCTAssertEqual(look(true, true, at: 599.9, 0), .nothing)
  }

  func testWithoutALengthThereIsNoEnd() {
    XCTAssertFalse(PauseWatch.isAtTheEnd(0, of: 0))
    XCTAssertEqual(look(true, false, at: 5, of: 0, 0), .askAgain)
  }
}
