import XCTest

@testable import SkyPlayerCore

final class TrustWatchTests: XCTestCase {
  /// The end of the file, say: the engine reads that by a request of its own.
  private let little: Int64 = 65536

  private func lost(isCut: Bool) -> Double {
    var watch = TrustWatch()
    var now = 0.0
    while now < 60, !watch.look(fetched: little, isCut: isCut, silentFor: now, isStanding: true, now: now) {
      now += 0.25
    }
    return now
  }

  func testAServerThatHangsUpIsAskedTheOtherWaySoon() { XCTAssertEqual(lost(isCut: true), 1.5) }

  func testAServerThatSaysNothingGetsAsLongAsWithTheFirstBytes() {
    XCTAssertEqual(lost(isCut: false), TrustWatch.silence)
  }

  /// A line that is lost later has nothing to do with it.
  func testOnceMoreHasComeItIsProven() {
    var watch = TrustWatch()
    XCTAssertFalse(watch.look(fetched: 2 << 20, isCut: false, silentFor: 0, isStanding: false, now: 0))
    for now in stride(from: 60.0, to: 90, by: 1) {
      XCTAssertFalse(watch.look(fetched: 2 << 20, isCut: true, silentFor: now, isStanding: true, now: now))
    }
  }

  func testWhileNobodyWaitsNothingIsOpenedAnew() {
    var watch = TrustWatch()
    XCTAssertFalse(watch.look(fetched: little, isCut: true, silentFor: 60, isStanding: false, now: 60))
    XCTAssertFalse(watch.look(fetched: little, isCut: true, silentFor: 0, isStanding: true, now: 61))
    XCTAssertFalse(watch.look(fetched: little, isCut: false, silentFor: 0, isStanding: true, now: 62))
    XCTAssertFalse(watch.look(fetched: little, isCut: true, silentFor: 0, isStanding: true, now: 63))
    XCTAssertTrue(watch.look(fetched: little, isCut: true, silentFor: 0, isStanding: true, now: 64.5))
  }

  /// All of it was in the first bytes, and has been there for minutes.
  func testAJumpInAShortFilmOpensNothing() {
    var watch = TrustWatch()
    for now in stride(from: 100.0, to: 130, by: 0.25) {
      let isJumping = now.truncatingRemainder(dividingBy: 5) < 1.5
      XCTAssertFalse(watch.look(fetched: 0, isCut: false, silentFor: now, isStanding: isJumping, now: now))
    }
  }
}
