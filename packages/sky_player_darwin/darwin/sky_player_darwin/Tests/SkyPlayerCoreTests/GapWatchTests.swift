import XCTest

@testable import SkyPlayerCore

/// The numbers are AVPlayer's own, from a film whose fifth part, 24 to 30 s, the server refuses (macOS 27.3).
final class GapWatchTests: XCTestCase {
  /// Looks four times a second, and tells what the watch said, and when. AVPlayer says that it has stalled at `stalls`.
  private func said(
    by watch: inout GapWatch, from start: Double = 0, to end: Double, wantsPlay: Bool = true, stalls: [Double] = [],
    _ item: (Double) -> (time: Double, loaded: Double)
  ) -> [String] {
    var said: [String] = []
    for now in stride(from: start, through: end, by: 0.25) {
      let (time, loaded) = item(now)
      if stalls.contains(now) { watch.stalls(at: now - 0.1) }
      let step = watch.look(time: time, loaded: loaded, wantsPlay: wantsPlay, now: now)
      if step != .nothing { said.append("\(step) at \(now)") }
    }
    return said
  }

  func testAFilmThatPlaysOnIsNotAskedAbout() {
    var watch = GapWatch()
    XCTAssertEqual(said(by: &watch, to: 60) { (12 + $0, 78 + $0) }, [])
    // Not even one whose line is just fast enough.
    watch = GapWatch()
    XCTAssertEqual(said(by: &watch, to: 60) { (12 + $0, 12.3 + $0) }, [])
  }

  func testItStandsAtTheEndOfWhatIsLoaded() {
    var watch = GapWatch()
    let steps = said(by: &watch, to: 15) { (min(12 + $0, 23.83), 23.98) }
    // It arrives after 12 s, and is asked about again as long as it stands.
    XCTAssertEqual(steps, ["stands at 14.0"])
    XCTAssertEqual(watch.edgeSince, 0)
  }

  /// AVPlayer has asked for all that it needs by then, and nothing of it is there.
  /// One quality lacks a place, and another is slow to come: the server hears the whole question only now and then.
  func testAServerIsNotAskedForAllQualitiesAgainAndAgain() {
    var watch = GapWatch()
    let asked = stride(from: 0, through: 20, by: 0.5).filter { watch.mayAskForAll(at: $0) }
    XCTAssertEqual(asked, [0, 8, 16])
    watch = GapWatch()
    XCTAssertTrue(watch.mayAskForAll(at: 20.5), "another place")
  }

  func testAFilmThatOpensWithNothingIsAskedAboutSoon() {
    var watch = GapWatch()
    var said: [Double] = []
    for now in stride(from: 0, through: 1.5, by: 0.25) {
      let step = watch.look(time: 60, loaded: 60, wantsPlay: true, isOpening: true, now: now)
      if step == .stands { said.append(now) }
    }
    XCTAssertEqual(said, [0.5, 1.0, 1.5])
    // What has come, and waits for a text, keeps its time.
    watch = GapWatch()
    var waits: [Double] = []
    for now in stride(from: 0, through: 4, by: 0.25) {
      if watch.look(time: 60, loaded: 72, wantsPlay: true, isOpening: true, now: now) == .waits { waits.append(now) }
    }
    XCTAssertEqual(waits, [2, 4])
  }

  func testMoreHasComeMeanwhile() {
    var watch = GapWatch()
    // A slow line: a part each five seconds, and each has five to play. It only stands for a moment.
    let steps = said(by: &watch, from: 5, to: 60) { now in
      let loaded = 5 * (now / 5).rounded(.down)
      return (min(now - 4, loaded), loaded)
    }
    XCTAssertEqual(steps, [])
    XCTAssertEqual(watch.edgeSince, 60)
  }

  func testAPauseIsNoGap() {
    for loaded in [23.98, 60] {
      var watch = GapWatch()
      XCTAssertEqual(said(by: &watch, to: 20, wantsPlay: false) { _ in (23.83, loaded) }, [])
      XCTAssertEqual(watch.movedAt, 20)
    }
  }

  /// A film that is opened with a text whose parts are all missing: more and more of the picture comes, and nothing of it
  /// is played.
  func testItHasMoreAndWaitsForSomethingElse() {
    var watch = GapWatch()
    let steps = said(by: &watch, to: 5) { now in (12, now < 0.5 ? 12 : now < 1 ? 23.9 : 23.9 + 6 * now) }
    XCTAssertEqual(steps, ["waits at 2.0", "waits at 4.0"])
    XCTAssertEqual(watch.movedAt, 0)
    // It plays by now, and stands once more later.
    XCTAssertEqual(said(by: &watch, from: 5.25, to: 10) { (7 + $0, 120) }, [])
    XCTAssertEqual(said(by: &watch, from: 10.25, to: 12.5) { _ in (17, 120) }, ["waits at 12.0"])
    XCTAssertEqual(watch.movedAt, 10)
  }

  func testItGoesBackAndPlaysTheSamePartAgain() {
    var watch = GapWatch()
    // Eighteen to twenty-four, and from the beginning. What is loaded is only the start of it for a moment then.
    let steps = said(by: &watch, to: 19, stalls: [6, 12, 18]) { now in
      now < 6 ? (18 + now, 23.98) : (18 + (now - 6).truncatingRemainder(dividingBy: 6), now < 6.5 ? 18.5 : 23.98)
    }
    XCTAssertEqual(
      steps,
      [
        "goesBack(from: 23.98, times: 1) at 6.0", "goesBack(from: 23.98, times: 2) at 12.0",
        "goesBack(from: 23.98, times: 3) at 18.0",
      ])
  }

  func testItsLastWordIsAboutThePlaceThatItCameFrom() {
    var watch = GapWatch()
    XCTAssertNil(watch.gap(behind: 0))
    _ = said(by: &watch, to: 5.75) { (18 + $0, 23.98) }
    // It has just gone back, and nobody has looked since.
    XCTAssertEqual(watch.gap(behind: 18), 23.98)
    // It stands there, so its own place is as good.
    XCTAssertNil(watch.gap(behind: 23.9))
    // Later it plays the old part, and is still not beyond.
    _ = said(by: &watch, from: 6, to: 9, stalls: [6]) { (12 + $0, 23.98) }
    XCTAssertEqual(watch.gap(behind: 21), 23.98)
    // It has got more after all.
    _ = said(by: &watch, from: 9.25, to: 9.25) { (12 + $0, 40) }
    XCTAssertNil(watch.gap(behind: 21.25))
    // In the middle of what it has, a film that fails does so where it is.
    XCTAssertNil(watch.gap(behind: 10))
  }

  func testSomebodyElseHasSoughtBack() {
    // From a TV's remote control, say: not from the end of what is loaded.
    var watch = GapWatch()
    XCTAssertEqual(said(by: &watch, to: 20) { (($0 < 10 ? 20 : 5) + $0, 60) }, [])
    // Or from there, in the last seconds of the film. Nothing had stalled.
    watch = GapWatch()
    XCTAssertEqual(said(by: &watch, to: 8) { (($0 < 5 ? 54 : 44) + $0, 60) }, [])
    // It had, but that was long ago.
    watch = GapWatch()
    XCTAssertEqual(said(by: &watch, to: 8, stalls: [1]) { (($0 < 5 ? 54 : 44) + $0, 60) }, [])
  }

  func testAFastFilmIsFartherFromItsEndAtTheLastLook() {
    for (rate, isSeen) in [(2.0, true), (1, false)] {
      var watch = GapWatch()
      _ = watch.look(time: 20.5, loaded: 23.98, wantsPlay: true, rate: rate, now: 0)
      watch.stalls(at: 0.9)
      let step = watch.look(time: 18.2, loaded: 23.98, wantsPlay: true, rate: rate, now: 1)
      XCTAssertEqual(step, isSeen ? .goesBack(from: 23.98, times: 1) : .nothing)
      XCTAssertEqual(watch.gap(behind: 18.2), isSeen ? 23.98 : nil)
    }
  }

  /// It goes back to the beginning of its last part just before it gives up, and the bar would jump there for a moment.
  func testItsPlaceIsHeldForAMomentWhenItGoesBack() {
    var watch = GapWatch()
    _ = watch.look(time: 23.2, loaded: 24, wantsPlay: true, now: 100)
    XCTAssertNil(watch.held(at: 23.6, now: 100.4))
    XCTAssertEqual(watch.held(at: 18, now: 100.7), 24)
    _ = watch.look(time: 18.2, loaded: 24, wantsPlay: true, now: 100.9)
    XCTAssertEqual(watch.held(at: 18.4, now: 101.1), 24)
    // Its server is slow to say no, and it does play the part again.
    XCTAssertNil(watch.held(at: 18.6, now: 101.2))
    XCTAssertNil(watch.held(at: 21, now: 103.6))
    XCTAssertNil(watch.held(at: 23.8, now: 106.4))
    XCTAssertEqual(watch.held(at: 18, now: 106.6), 24, "and so each time")
    XCTAssertNil(watch.held(at: 18.5, now: 107.1))
  }

  func testNoOtherStepBackIsHeld() {
    var watch = GapWatch()
    XCTAssertNil(watch.held(at: 23.8, now: 99))
    XCTAssertNil(watch.held(at: 13.8, now: 100), "nobody knows what is loaded")
    _ = watch.look(time: 15, loaded: 48, wantsPlay: true, now: 101)
    XCTAssertNil(watch.held(at: 15.4, now: 101.4))
    XCTAssertNil(watch.held(at: 5.4, now: 101.5), "it had more to play")
    _ = watch.look(time: 47, loaded: 48, wantsPlay: true, now: 143)
    XCTAssertNil(watch.held(at: 47.1, now: 143.1))
    XCTAssertNil(watch.held(at: 46.9, now: 143.2), "a clock that is read a little late")
  }

  /// At double speed the last snapshot is farther from the end.
  func testAFastFilmsPlaceIsHeldToo() {
    var watch = GapWatch()
    _ = watch.look(time: 21, loaded: 24, wantsPlay: true, rate: 2, now: 100)
    XCTAssertNil(watch.held(at: 21.2, now: 100.1))
    XCTAssertEqual(watch.held(at: 18, now: 101.4), 24)
  }

  func testAPlaceBehindTheGapCountsAnew() {
    var watch = GapWatch()
    _ = said(by: &watch, to: 6.5) { now in (now < 6 ? 18 + now : 12 + now, 23.98) }
    XCTAssertEqual(said(by: &watch, from: 6.75, to: 17) { now in (12 + now, 40) }, [])
    XCTAssertEqual(watch.look(time: 39.9, loaded: 40, wantsPlay: true, now: 17.25), .nothing)
    watch.stalls(at: 17.4)
    XCTAssertEqual(watch.look(time: 34, loaded: 40, wantsPlay: true, now: 17.5), .goesBack(from: 40, times: 1))
  }

  // MARK: what the log says

  /// So many seconds after the film was loaded up to here.
  private func line(
    _ seconds: Double, _ address: String? = "https://a.example/v/seg004.ts?token=1", code: Int = -12938,
    _ comment: String? = "HTTP 404: File Not Found"
  ) -> ItemLogLine {
    ItemLogLine(date: loaded + seconds, address: address, code: code, comment: comment)
  }
  private let loaded = Date(timeIntervalSince1970: 1000)

  private func status(_ lines: ItemLogLine..., twice: Bool = false) -> Int? {
    ItemLogLine.refusal(in: lines, since: loaded, twice: twice)?.failure.httpStatus
  }

  /// As AVPlayer writes it (macOS 27.3): what it asks for again carries no address.
  func testAPartThatItLeavesOutOrHasFromAnotherQualityIsAskedForOnce() {
    let (large, small) = ("https://a.example/v1080/seg004.ts", "https://a.example/v720/seg004.ts")
    XCTAssertNil(status(line(1, large), twice: true))
    XCTAssertNil(status(line(1, large), line(1.1, small), twice: true))
    XCTAssertNil(status(line(1, large), line(1.1, small), line(1.1, nil), twice: true))
    XCTAssertEqual(status(line(1, large), line(1.1, small), line(1.1, nil), line(2.1, nil), twice: true), 404)
    XCTAssertEqual(
      status(line(1, nil), line(2, nil), line(4, nil, code: -12660, "HTTP 403: Forbidden"), twice: true), 403)
    // The first one was made good: more has come since.
    XCTAssertNil(status(line(-1, nil), line(1, nil), twice: true))
  }

  func testTheLastNoCounts() {
    XCTAssertEqual(status(line(1), line(3)), 404)
    XCTAssertEqual(status(line(1), line(3, code: -12660, "HTTP 403: Forbidden")), 403)
    XCTAssertEqual(status(line(1, code: -12660, nil)), 403)
    XCTAssertNil(status())
  }

  func testWhatWasRefusedBeforeMoreCameIsAboutAnotherQuality() {
    XCTAssertNil(status(line(-9), line(-2)))
    XCTAssertNil(
      ItemLogLine.refusal(
        in: [ItemLogLine(date: nil, address: nil, code: -12938, comment: nil)], since: loaded, twice: false))
  }

  func testAServerInTroubleHasNotSaidNo() {
    XCTAssertNil(
      status(line(1, code: -12889, "No response for media file in 10 s"), line(2, code: 503, "HTTP 503: Busy")))
    // It has, and only then it fell silent.
    XCTAssertEqual(status(line(1), line(2, code: 503, "HTTP 503: Busy")), 404)
  }

  func testItHasAskedInVain() {
    let busy = line(1, nil, code: -16849, "HTTP 503: Service Unavailable")
    XCTAssertTrue(ItemLogLine.areInVain([busy, line(2, nil)], since: loaded))
    XCTAssertFalse(ItemLogLine.areInVain([busy], since: loaded))
    XCTAssertFalse(ItemLogLine.areInVain([line(-1), busy], since: loaded))
    XCTAssertFalse(ItemLogLine.areInVain([busy, line(2, nil, code: -12889, "No response")], since: loaded))
  }

  func testOnlyWhatIsPlayedHoldsAFilmUp() {
    for address in ["https://a.example/v/4.m4s", "https://a.example/key", "", nil] {
      XCTAssertEqual(status(line(1, address)), 404, address ?? "-")
    }
    for address in [
      "https://a.example/s/4.vtt?token=1", "https://a.example/s/4.WebVTT", "https://a.example/v/720.m3u8",
    ] {
      XCTAssertNil(status(line(1, address)), address)
    }
    XCTAssertEqual(status(line(1), line(2, "https://a.example/s/4.vtt")), 404)
  }

  func testALinePrintsNoAddress() {
    var dumped = ""
    dump(line(1), to: &dumped)
    XCTAssertFalse("\(line(1)) \(String(reflecting: line(1))) \(dumped)".contains("token"))
  }
}
