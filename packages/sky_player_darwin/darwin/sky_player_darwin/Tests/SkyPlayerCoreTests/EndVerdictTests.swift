import XCTest

@testable import SkyPlayerCore

final class EndVerdictTests: XCTestCase {
  private func reading(at position: Double, of duration: Double, live: Bool = false, ready: Bool = true) -> SkyReading {
    SkyReading(
      shown: SkySnapshot(
        state: .ready, positionMs: Int64(position * 1000), playing: true, durationMs: Int64(duration * 1000),
        isLive: live),
      hasBeenReady: ready, pictureIsUp: ready)
  }

  private func kind(_ verdict: EndVerdict) -> String {
    switch verdict {
    case .ended: "ended"
    case .broken(let finding): "broken \(finding.failure.kind.rawValue)"
    case .failed(let finding): "failed \(finding.failure.kind.rawValue)"
    }
  }

  func testAnEndIsOneOnlyWhereNothingOfTheFilmIsMissing() {
    let rows: [(String, Double, Double, String)] = [
      ("a whole film", 7200, 7200, "ended"),
      ("a length that promises three seconds too many", 597, 600, "ended"),
      ("a short clip, 5 s missing", 15, 20, "ended"),
      ("a short clip, more missing", 14.9, 20, "failed source"),
      ("a film cut off in its credits, a tenth missing", 6480, 7200, "ended"),
      ("a film cut off before them", 6479, 7200, "failed source"),
      ("a length nobody knows", 300, 0, "ended"),
      ("a clock that ran past the length", 7201, 7200, "ended"),
    ]
    for (name, position, duration, expected) in rows {
      XCTAssertEqual(kind(EndVerdict.judge(reading(at: position, of: duration))), expected, name)
    }
  }

  func testWhatShowedNothingHasNotEnded() {
    XCTAssertEqual(kind(EndVerdict.judge(reading(at: 600, of: 600, ready: false))), "failed source")
    XCTAssertEqual(kind(EndVerdict.judge(reading(at: 0, of: 0, ready: false))), "failed source")
    XCTAssertEqual(kind(EndVerdict.judge(reading(at: 0, of: 0, live: true, ready: false))), "failed source")
    XCTAssertEqual(
      kind(EndVerdict.judge(reading(at: 0, of: 0, ready: false), why: FailureMapper.http(403))), "broken expired",
      "what went wrong before it says more")
  }

  func testAChannelWhoseServerHungUpHasNotEnded() {
    let channel = reading(at: 300, of: 0, live: true)
    XCTAssertEqual(kind(EndVerdict.judge(channel)), "broken network")
    XCTAssertEqual(kind(EndVerdict.judge(channel, isLiveHint: true)), "broken network")
    XCTAssertEqual(kind(EndVerdict.judge(channel, isLiveHint: false)), "ended")
    XCTAssertEqual(
      kind(EndVerdict.judge(channel, hasPlaylist: true)), "ended", "a playlist says by itself that it is over")
  }

  func testBehindABreakOnlyTheLastFiveSecondsMayBeMissing() {
    let lost = FailureMapper.lostConnection
    let rows: [(String, Double, Double, FailureMapper.Finding, String)] = [
      ("a break in the middle", 18.8, 600, lost, "broken network"),
      ("a link that ran out in the credits", 6500, 7200, FailureMapper.http(403), "broken expired"),
      ("a last fragment that isn't there", 596, 600, FailureMapper.http(404), "ended"),
      ("a break with no length known", 300, 0, lost, "broken network"),
    ]
    for (name, position, duration, why, expected) in rows {
      XCTAssertEqual(kind(EndVerdict.judge(reading(at: position, of: duration), why: why)), expected, name)
    }
  }

  /// Servers forget the last fragment often enough. The next episode has to come, and not another mirror.
  func testWhereTheServerHasOnlyTheTailMissingTheFilmIsOver() {
    let rows: [(String, Double, Double, Bool)] = [
      ("a fragment of 10 s", 1430, 1440, true), ("three of them", 1410, 1440, true), ("four", 1400, 1440, false),
      ("a clip that has lost a tenth", 90, 100, true), ("more than that", 89, 100, false),
      ("a length nobody knows", 300, 0, false),
    ]
    for (name, position, duration, isTail) in rows {
      XCTAssertEqual(EndVerdict.onlyTheTailIsMissing(reading(at: position, of: duration)), isTail, name)
      XCTAssertEqual(EndVerdict.onlyTheTailIsMissing(reading(at: 0, of: duration), at: position), isTail, name)
    }
    XCTAssertFalse(EndVerdict.onlyTheTailIsMissing(reading(at: 600, of: 600, ready: false)), "nobody has seen it")
  }

  /// mpv says "the end" at the end, while the break was long before it.
  func testThePlaceOfTheBreakCountsNotWhereTheClockStands() {
    XCTAssertEqual(
      kind(EndVerdict.judge(reading(at: 600, of: 600), at: 18.8, why: FailureMapper.lostConnection)), "broken network")
  }
}
