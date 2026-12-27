import XCTest

@testable import SkyPlayerCore

final class EndlessFileTests: XCTestCase {
  /// How the engine gets a stream: `sent` seconds of it by a time, on a clock that began at `origin`. It keeps a minute.
  private struct Server {
    var origin = 0.0
    var sent: (Double) -> Double
    /// How often the server was asked again by then.
    var answers: (Double) -> Int = { _ in 0 }
  }

  /// Looks four times a second from `first` on: before that the engine has nothing. The answer: when it was found to be
  /// a film.
  private func watch(_ server: Server, first: Double = 1.5, for seconds: Double = 600) -> Double? {
    // It was asked before, for other films.
    var file = EndlessFile(answers: 7, now: 100)
    for now in stride(from: first, through: seconds, by: 0.25) {
      let sent = server.sent(now)
      let window = server.origin + max(0, sent - 60)...server.origin + sent
      if file.isAFilm(window: window, answers: 7 + server.answers(now), now: 100 + now) { return now }
    }
    return nil
  }

  private func film(_ length: Double, speed: Double, origin: Double = 0) -> Server {
    Server(origin: origin, sent: { $0 * speed }, answers: { Int($0 * speed / length) })
  }

  func testAFilmComesFasterThanItPlays() throws {
    for origin in [0.0, 1.4, 95_000] {
      for (speed, limit) in [(12.0, 5.0), (3, 24), (2, 47), (1.5, 92)] {
        let found = try XCTUnwrap(watch(film(7200, speed: speed, origin: origin)), "\(speed)")
        XCTAssertLessThan(found, limit, "\(speed) from \(origin)")
      }
    }
  }

  /// The engine asks for it again before anybody has looked, and then again and again.
  func testAShortFilmComesOverAndOver() throws {
    XCTAssertLessThan(try XCTUnwrap(watch(film(60, speed: 250))), 3)
  }

  /// What its server has kept comes at once, and from there on it plays as fast as it comes.
  func testAChannelIsNone() {
    for kept in [0.0, 12, 30, 40] {
      XCTAssertNil(watch(Server(origin: 97.4, sent: { kept + $0 })), "\(kept)")
      // Its engine was slow to open it.
      XCTAssertNil(watch(Server(origin: 97.4, sent: { kept + $0 }), first: 15), "\(kept)")
    }
  }

  /// Its server ends each answer after a while, and begins each with what it has kept: once more, by its clock.
  func testAChannelWhoseLineBreaksIsNone() {
    for (kept, every) in [(12.0, 30.0), (30, 10), (30, 3), (40, 0.5)] {
      let server = Server(sent: { kept * (1 + ($0 / every).rounded(.down)) + $0 }, answers: { Int($0 / every) })
      XCTAssertNil(watch(server), "\(kept) every \(every)")
    }
  }

  /// Whoever has seen minutes of it isn't sent back to its start for that.
  func testNobodyLearnsItLate() {
    XCTAssertNil(watch(film(7200, speed: 1.2)))
    XCTAssertNil(watch(Server(sent: { $0 < 130 ? $0 : 3 * $0 })))
  }

  func testWithoutAWindowNobodyKnows() {
    var file = EndlessFile(answers: 0, now: 0)
    XCTAssertFalse(file.isAFilm(window: nil, answers: 0, now: 1))
    XCTAssertFalse(file.isAFilm(window: 0...4, answers: 0, now: 2))
    XCTAssertTrue(file.isAFilm(window: 40...100, answers: 0, now: 3))
  }
}
