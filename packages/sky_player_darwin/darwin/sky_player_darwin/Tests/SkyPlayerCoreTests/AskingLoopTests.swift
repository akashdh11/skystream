import XCTest

@testable import SkyPlayerCore

final class AskingLoopTests: XCTestCase {
  private var loop = AskingLoop()

  private func asks(for place: Int64, by reader: String = "D38D7B60", at now: Double) -> Bool {
    loop.hear(.asks(place: place, reader: reader), now: now)
  }

  func testItReadsTheEnginesLines() {
    let start = "[AVIOReader] pump conn start gen=9645 offset=2008407539"
    let there = AskingLoop.Line.asks(place: 2_008_407_539, reader: "D38D7B60")
    XCTAssertEqual(AskingLoop.Line(start + " check=4096B open-ended reader=D38D7B60 slot_ms=0 held"), there)
    XCTAssertEqual(AskingLoop.Line(start + " len=32MB reader=D38D7B60 slot_ms=0"), there)
    let pump = "[AVIOReader] pump "
    for line in [
      "conn ended at offset 700 status=503, reconnecting (streak=2 retryAfter=0.0s)",
      "stall at offset 700, reconnecting",
      "replacing a faulted connection at offset 700 with 512KB of read-ahead left (streak=1 status=0, next attempt in 0.5s)",
    ] {
      XCTAssertEqual(AskingLoop.Line(pump + line), .waits, line)
    }
    for line in [
      "gen=3 first data after 5ms", "window high water: 16MB ahead; ending the connection", "conn start gen=3",
      "conn start gen=3 offset=x reader=D38D7B60",
    ] {
      XCTAssertNil(AskingLoop.Line(pump + line), line)
    }
    // The pictures on the seek bar have a reader of their own.
    XCTAssertNil(
      AskingLoop.Line("[AVIOReader] source conn start gen=2 offset=700 open-ended reader=C5C5667E slot_ms=0"))
  }

  func testAReaderThatAsksForOnePlaceOverAndOverIsNoticedOnce() {
    for now in [0.0, 0.002, 0.004, 0.006] { XCTAssertFalse(asks(for: 700, at: now)) }
    XCTAssertTrue(asks(for: 700, at: 0.008))
    for now in [0.010, 0.012, 9, 60] { XCTAssertFalse(asks(for: 700, at: now)) }
  }

  func testAServerFarAwayTakesLongerToBeNoticed() {
    for now in [0.0, 1.5, 3, 4.5] { XCTAssertFalse(asks(for: 700, at: now)) }
    XCTAssertTrue(asks(for: 700, at: 6))
  }

  func testWhoeverGetsOnIsFine() {
    for step in 0..<200 { XCTAssertFalse(asks(for: 700 + Int64(step) * 4096, at: Double(step) / 100)) }
  }

  func testAReaderThatWaitsBetweenItsTriesIsFine() {
    // As long as its waits really are. The first new line it opens at once.
    for now in [0.0, 0.1, 1.2, 3.3, 7.4, 15.5, 23.6, 31.7, 39.8] {
      XCTAssertFalse(asks(for: 700, at: now))
      XCTAssertFalse(loop.hear(.waits, now: now))
    }
  }

  /// With some of the film in hand it says each time that it waits, and the 4 KB let it forget that.
  func testAReaderThatOnlySaysThatItWaitsIsNoticedOnce() {
    for step in 0..<7 {
      XCTAssertFalse(asks(for: 700, at: Double(step) / 2))
      XCTAssertFalse(loop.hear(.waits, now: Double(step) / 2))
    }
    XCTAssertTrue(asks(for: 700, at: 3.5))
    XCTAssertFalse(asks(for: 700, at: 4))
  }

  func testANewReaderBeginsAnew() {
    for reader in ["A", "B", "C", "D", "E", "F"] { XCTAssertFalse(asks(for: 700, by: reader, at: 0)) }
  }

  func testAPlaceThatTheViewerGoesBackToIsFine() {
    for step in 0..<20 { XCTAssertFalse(asks(for: 700, at: Double(step) * 5)) }
  }

  /// It goes on for good where it is, so mpv takes the film, also in its middle.
  func testMpvTakesTheFilm() {
    var budget = FallbackBudget()
    let film = SkySource(url: URL(string: "https://films.example/a.mkv")!, mediaType: .progressive)
    let finding = FailureMapper.endlessAsking
    XCTAssertFalse(finding.failure.message.isEmpty)
    XCTAssertEqual(
      budget.take(
        after: finding.failure, of: film, on: .aetherSoftware, hasBeenReady: true,
        onlyAetherMinds: finding.cause == .onlyAether), .mpv(.fallback))
  }
}
