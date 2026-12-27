import XCTest

@testable import SkyPlayerCore

final class SilentLineTests: XCTestCase {
  /// How long a film has stood when the server is asked, where its line had been silent for `before` seconds by then.
  private func asked(after before: Double, isJump: Bool = false) -> Double? {
    var line = SilentLine()
    return stride(from: 0.0, to: 30, by: 0.25).first {
      line.look(silentFor: before + $0, isStanding: true, isJump: isJump, now: 100 + $0)
    }
  }

  func testAFilmThatHasPlayedItAllUpDoesntWaitLong() {
    XCTAssertEqual(asked(after: 12), 0.5)
    XCTAssertEqual(asked(after: 1), 3)
  }

  /// All was loaded before the jump, so the silence was no sign.
  func testAJumpGivesTheServerItsTime() {
    XCTAssertEqual(asked(after: 60, isJump: true), 6)
    XCTAssertEqual(asked(after: 0, isJump: true), 6)
  }

  func testWhatPlaysOrStillGetsSomethingIsLeftAlone() {
    var line = SilentLine()
    for now in stride(from: 0.0, to: 60, by: 0.25) {
      XCTAssertFalse(line.look(silentFor: now, isStanding: false, isJump: false, now: now))
      XCTAssertFalse(line.look(silentFor: 1, isStanding: true, isJump: false, now: now))
    }
  }

  private func mayGoOn(
    after refusal: FailureMapper.Finding?, isOurs: Bool = true, isJump: Bool = false, standsFor stands: Double = 0.5
  ) -> Bool {
    var line = SilentLine()
    _ = line.look(silentFor: 20, isStanding: true, isJump: isJump, now: 100)
    return line.mayGoOn(after: refusal, isOurs: isOurs, isJump: isJump, now: 100 + stands)
  }

  /// A server that takes one line at a time refuses the question for the engine's own silent one. It is there.
  func testAQuestionThatIsTurnedAwayMeansTheSilentLineItself() {
    XCTAssertTrue(mayGoOn(after: nil))
    XCTAssertTrue(mayGoOn(after: nil, isOurs: false))
    for status in [429, 503, 509] {
      XCTAssertTrue(mayGoOn(after: FailureMapper.http(status)), "\(status)")
      // It has refused the engine too, and has nothing more to give to another line.
      XCTAssertFalse(mayGoOn(after: FailureMapper.http(status), isOurs: false), "\(status)")
    }
    for refusal in [401, 404, 410, 500, 502].map(FailureMapper.http) + [FailureMapper.lostConnection] {
      XCTAssertFalse(mayGoOn(after: refusal), refusal.failure.message)
    }
  }

  /// It may only be slow, and its answer would be lost with the line.
  func testBehindAJumpSuchAServerHasLonger() {
    XCTAssertFalse(mayGoOn(after: FailureMapper.http(503), isJump: true, standsFor: 6))
    XCTAssertTrue(mayGoOn(after: FailureMapper.http(503), isJump: true, standsFor: 10))
    XCTAssertTrue(mayGoOn(after: nil, isJump: true, standsFor: 6))
  }

  /// A link that has run out lets nobody in any more, and the film may still come on the line that it has.
  func testWithA403TheLineHasLongerToo() {
    XCTAssertFalse(mayGoOn(after: FailureMapper.http(403), standsFor: 6))
    XCTAssertTrue(mayGoOn(after: FailureMapper.http(403), standsFor: 10))
    XCTAssertFalse(mayGoOn(after: FailureMapper.http(403), isOurs: false, standsFor: 10))
  }

  /// The network may come back.
  func testItIsAskedAgainEveryFewSeconds() {
    var line = SilentLine()
    let times = stride(from: 0.0, to: 12, by: 0.25).filter {
      line.look(silentFor: 20 + $0, isStanding: true, isJump: false, now: $0)
    }
    XCTAssertEqual(times, [0.5, 4.5, 8.5])
  }
}
