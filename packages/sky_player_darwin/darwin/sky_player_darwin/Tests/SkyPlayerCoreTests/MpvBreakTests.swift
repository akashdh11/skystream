import XCTest

@testable import SkyPlayerCore

final class MpvLineTests: XCTestCase {
  /// Word for word from a run of mpv with FFmpeg's own network code, but for the last eight, which are from its source
  /// or from a run with curl.
  private let table: [(String, String, String, MpvLine.Meaning?)] = [
    ("ffmpeg", "warn", "http: Will reconnect at 507904 in 0 second(s), error=Connection reset by peer.", .readsOn),
    ("ffmpeg", "warn", "http: Will reconnect at 507904 in 1 second(s), error=Input/output error.", .readsOn),
    ("ffmpeg", "warn", "http: Will reconnect at 507904 in 0 second(s).", .trouble),
    ("ffmpeg", "warn", "http: Will retry at 0 in 0 second(s).", .trouble),
    ("ffmpeg", "error", "tcp: Connection to tcp://127.0.0.1:52096 failed: Connection refused", .trouble),
    ("ffmpeg", "error", "http: Error reading HTTP response: End of file", .trouble),
    ("ffmpeg", "error", "http: Stream ends prematurely at 507904, should be 3143905", .cutOff),
    ("ffmpeg/demuxer", "error", "mov,mp4,m4a,3gp,3g2,mj2: stream 0, offset 0x7fac9: partial file", .incomplete),
    ("ffmpeg/demuxer", "warn", "dash: Packet corrupt (stream = 0, dts = 1702500).", .incomplete),
    ("ffmpeg/demuxer", "warn", "dash: Failed to open fragment of playlist", .leftOut),
    ("ffmpeg/demuxer", "warn", "hls: Failed to open segment 5 of playlist 4", nil),
    ("vd", "warn", "Error while decoding frame (hardware decoding)!", .undecoded),
    ("vd", "warn", "Error while decoding frame!", .undecoded),
    ("ad", "error", "Error decoding audio.", .undecoded),
    ("vd", "error", "Failed to initialize a decoder for codec 'evc'.", .noDecoder),
    ("ffmpeg", "warn", "https: HTTP error 403 Forbidden", .status(403)),
    ("ffmpeg", "error", "http: Failed to reconnect at 507904.", .cutOff),
    ("ffmpeg", "error", "tcp: Failed to resolve hostname film.example: nodename nor servname provided", .trouble),
    ("ffmpeg/demuxer", "error", "dash: Failed to open an initialization section", .leftOut),
    ("ffmpeg/demuxer", "warn", "hls: Failed to open an initialization section in playlist 0", .leftOut),
    ("ffmpeg/demuxer", "warn", "hls: Segment 5 of playlist 4 failed too many times, skipping", .leftOut),
    ("ffmpeg/demuxer", "warn", "hls: Failed to reload playlist 0", .leftOut),
    ("ffmpeg/demuxer", "warn", "hls: Failed to open segment of playlist 2", .beside),
    ("ffmpeg/demuxer", "warn", "dash: No subtitles in segment 41", .beside),
  ]

  func testEachLineMeansWhatItsReaderDid() {
    for (prefix, level, text, meaning) in table {
      XCTAssertEqual(MpvLine.meaning(prefix: prefix, level: level, text: text), meaning, text)
      XCTAssertEqual(MpvLine.meaning(prefix: prefix, level: level, text: text + "\n"), meaning, "as mpv hands it over")
    }
  }

  func testTheSameWordsFromElsewhereMeanNothing() {
    for (prefix, level, text, meaning) in table where meaning != nil {
      XCTAssertNil(MpvLine.meaning(prefix: "cplayer", level: level, text: text), text)
      XCTAssertNil(MpvLine.meaning(prefix: prefix, level: "v", text: text), text)
      XCTAssertNil(MpvLine.meaning(prefix: prefix, level: level, text: "http: about: " + text), text)
    }
    for text in [
      "", ": ", "http", "http: HTTP error", "http: HTTP error soon", "http: HTTP error 99999999999999999999",
    ] { XCTAssertNil(MpvLine.meaning(prefix: "ffmpeg", level: "warn", text: text), text) }
  }
}

final class MpvBreakTests: XCTestCase {
  private let lost = FailureMapper.lostConnection
  private let gone = FailureMapper.http(404)
  private let expired = FailureMapper.http(403)

  private let reset = "http: Will reconnect at 507904 in 0 second(s), error=Connection reset by peer."
  private let failed = "http: Will reconnect at 507904 in 1 second(s), error=Input/output error."
  private let refused = "tcp: Connection to tcp://127.0.0.1:52096 failed: Connection refused"
  private let cut = "http: Stream ends prematurely at 507904, should be 3143905"
  private let partial = "mov,mp4,m4a,3gp,3g2,mj2: stream 0, offset 0x7fac9: partial file"
  private let leftOut = "dash: Failed to open fragment of playlist"

  private func reading(
    _ position: Double, buffered: Double, paused: Bool = false, seeking: Bool = false, waiting: Bool = false,
    ready: Bool = true, bytes: Int64 = 0, idle: Bool = false, rate: Double = 1
  ) -> SkyReading {
    let plays = !paused && !seeking && !waiting
    return SkyReading(
      shown: SkySnapshot(
        state: seeking || waiting ? .buffering : .ready, paused: paused, positionMs: Int64((position * 1000).rounded()),
        playing: plays, rate: rate, durationMs: 600_000, bufferedMs: Int64((buffered * 1000).rounded()),
        isSeekable: true),
      hasBeenReady: ready, pictureIsUp: ready, isSeeking: seeking, bytes: bytes, readerIsIdle: idle)
  }

  private func say(_ breaks: inout MpvBreak, _ texts: String..., bufferEnd: Double, now: Double) {
    for text in texts {
      let who = ["http", "tcp", "https"].contains(String(text.prefix { $0 != ":" })) ? "ffmpeg" : "ffmpeg/demuxer"
      breaks.line(prefix: who, level: "warn", text: text + "\n", bufferEnd: bufferEnd, now: now)
    }
  }

  /// Plays to the end of the buffer and stands there for a while, four looks a second, until something is said.
  private func play(
    _ breaks: inout MpvBreak, from position: Double, buffered: Double, since start: Double, thenStands: Double = 3,
    idle: Bool = false
  ) -> (step: MpvBreak.Step, position: Double, now: Double) {
    var place = position
    var now = start
    while now <= start + buffered - position + thenStands {
      let look = reading(place, buffered: buffered, waiting: place >= buffered, idle: idle)
      let step = breaks.look(at: look, now: now)
      if step != .nothing { return (step, place, now) }
      place = min(place + 0.25, buffered)
      now += 0.25
    }
    return (.nothing, place, now)
  }

  // MARK: a server that goes away

  /// The lines of a real outage of ten seconds, at their times.
  func testTheBufferPlaysUpToTheBreakAndNoFurther() {
    var breaks = MpvBreak()
    XCTAssertEqual(breaks.look(at: reading(8, buffered: 18.79), now: 4), .nothing)
    say(&breaks, reset, refused, bufferEnd: 18.79, now: 4.28)
    say(&breaks, cut, failed, bufferEnd: 18.79, now: 5.29)
    say(&breaks, cut, "dash: Packet corrupt (stream = 0, dts = 1702500).", partial, refused, bufferEnd: 18.79, now: 7.3)
    for second in 0..<6 { say(&breaks, leftOut, bufferEnd: 18.92, now: 8.3 + Double(second)) }
    // Then the server is back, and mpv reads on behind the hole.
    let end = play(&breaks, from: 12, buffered: 40, since: 14)
    guard case .over(let at, let why) = end.step else { return XCTFail("\(end)") }
    XCTAssertEqual(why, lost)
    XCTAssertEqual(at, 18, accuracy: 0.8, "the place, or a moment before it")
    XCTAssertLessThanOrEqual(end.position, 18.92)
  }

  func testAReaderThatGetsItsConnectionBackHasLostNothing() {
    var breaks = MpvBreak()
    say(&breaks, reset, refused, bufferEnd: 18, now: 0)
    say(&breaks, cut, failed, bufferEnd: 18, now: 1)
    XCTAssertEqual(play(&breaks, from: 10, buffered: 40, since: 2, idle: true).step, .nothing)
  }

  /// `Stream ends prematurely` is final only if no `Will reconnect … error=` follows it.
  func testACutThatIsPickedUpAgainIsNoLoss() {
    var breaks = MpvBreak()
    say(&breaks, cut, bufferEnd: 18, now: 0)
    XCTAssertEqual(breaks.look(at: reading(17.9, buffered: 18), now: 0.01), .nothing, "the next line is on its way")
    say(&breaks, failed, bufferEnd: 18, now: 0.02)
    XCTAssertEqual(play(&breaks, from: 17.9, buffered: 18, since: 0.25, thenStands: 9).step, .nothing)
    say(&breaks, cut, bufferEnd: 18, now: 9.5)
    XCTAssertEqual(play(&breaks, from: 18, buffered: 18, since: 9.6).step, .over(at: 18, why: lost))
  }

  /// On HLS nothing else is said: the reader goes on with the next segment.
  func testAFinalCutBehindWhichReadingWentOnIsALoss() {
    var breaks = MpvBreak()
    say(&breaks, reset, cut, bufferEnd: 18, now: 0)
    guard case .over(_, let why) = play(&breaks, from: 10, buffered: 40, since: 0.1).step else { return XCTFail() }
    XCTAssertEqual(why, lost)
  }

  /// The lines of a real playlist one of whose segments is gone, at their times. The packets are broken because of it.
  func testASegmentThatHlsHasNoMoreIsPassedOver() {
    var breaks = MpvBreak()
    for attempt in 0..<30 {
      say(
        &breaks, "http: HTTP error 404 Not Found", "hls: Failed to open segment 3 of playlist 0",
        bufferEnd: 16.71, now: 5 + Double(attempt) / 8)
    }
    say(&breaks, "hls: Segment 3 of playlist 0 failed too many times, skipping", bufferEnd: 16.71, now: 9)
    say(
      &breaks, "mpegts: Packet corrupt (stream = 0, dts = 1742250).",
      "hls: Packet corrupt (stream = 0, dts = 1738500).", bufferEnd: 16.71, now: 9.1)
    XCTAssertEqual(breaks.look(at: reading(8.5, buffered: 24), now: 9.5), .nothing)
    var place = 8.5
    var now = 9.5
    var step = MpvBreak.Step.nothing
    while step == .nothing, now < 25 {
      (place, now) = (min(place + 0.25, 16.7), now + 0.25)
      step = breaks.look(at: reading(place, buffered: 24, waiting: place == 16.7), now: now)
    }
    guard case .skip(let target) = step else { return XCTFail("\(step) at \(place)") }
    XCTAssertEqual(target, 17.21, accuracy: 0.01)
  }

  /// `Error when loading first fragment` stands behind the line that has said why.
  func testWhatMpvSaysOnceMoreOfALossIsNoOtherOne() {
    var breaks = MpvBreak()
    for _ in 0..<9 { say(&breaks, "http: HTTP error 403 Forbidden", leftOut, bufferEnd: 18, now: 0) }
    say(&breaks, "dash: Error when loading first fragment of playlist", bufferEnd: 18, now: 0)
    let end = play(&breaks, from: 17, buffered: 18, since: 0, idle: true)
    guard case .over(_, let why) = end.step else { return XCTFail("\(end)") }
    XCTAssertEqual(why, FailureMapper.http(403))

    // But a connection that is lost as well may come back.
    breaks = MpvBreak()
    say(&breaks, "http: HTTP error 403 Forbidden", leftOut, refused, leftOut, bufferEnd: 18, now: 0)
    guard case .over(_, let other) = play(&breaks, from: 17, buffered: 18, since: 0, idle: true).step else {
      return XCTFail("no end")
    }
    XCTAssertEqual(other, lost)
  }

  /// All the rest was refused within a tenth of a second, and what was on its way still came: so it looked like a hole.
  func testAFilmWhoseRestWasRefusedHasNotEnded() {
    var breaks = MpvBreak()
    for _ in 0..<9 { say(&breaks, "http: HTTP error 403 Forbidden", leftOut, bufferEnd: 60, now: 1) }
    XCTAssertEqual(play(&breaks, from: 58, buffered: 65, since: 58, thenStands: 0).step, .nothing)
    breaks.ended(now: 66)
    let look = reading(65, buffered: 65)
    XCTAssertEqual(breaks.look(at: look, now: 66.25), .over(at: 65, why: FailureMapper.http(403)))
  }

  /// A channel loads anew at its edge, and until its picture is there the old place shows. That is nothing that came.
  func testAPlaceFromBeforeTheLoadIsNoProgress() {
    var breaks = MpvBreak(isDash: true)
    breaks.loadBegan()
    say(&breaks, "http: HTTP error 404 Not Found", bufferEnd: 0, now: 0)
    let held = reading(11.86, buffered: 11.86, waiting: true, ready: false)
    XCTAssertEqual(breaks.look(at: held, now: 0.01), .nothing)
    breaks.ended(error: -13, now: 0.02)
    XCTAssertEqual(breaks.look(at: held, now: 0.25), .failed(FailureMapper.http(404)))
  }

  /// `partial file` and `Packet corrupt` also come at the healthy start of an HLS stream.
  func testAnIncompletePacketCountsOnlyBehindTrouble() {
    var breaks = MpvBreak()
    say(&breaks, "hls: Packet corrupt (stream = 1, dts = 279600).", partial, bufferEnd: 18, now: 0)
    XCTAssertEqual(play(&breaks, from: 17, buffered: 18, since: 0, thenStands: 9).step, .nothing)

    breaks = MpvBreak()
    say(&breaks, reset, partial, bufferEnd: 18, now: 0)
    XCTAssertEqual(play(&breaks, from: 17.75, buffered: 18, since: 0).step, .over(at: 17.75, why: lost))
  }

  /// A film whose sound ends before its picture stands before the place, and so does mpv while it waits for a few
  /// seconds in hand that never come.
  func testAPictureThatStandsBeforeThePlaceIsAtIt() {
    var breaks = MpvBreak()
    say(&breaks, refused, leftOut, bufferEnd: 18, now: 0)
    XCTAssertEqual(play(&breaks, from: 13, buffered: 13, since: 0.25).step, .over(at: 13, why: lost))

    breaks = MpvBreak()
    say(&breaks, refused, leftOut, bufferEnd: 90, now: 0)
    XCTAssertEqual(play(&breaks, from: 13, buffered: 13, since: 0.25).step, .nothing, "it waits for something else")
  }

  func testAPauseIsNoStandstill() {
    var breaks = MpvBreak()
    say(&breaks, refused, leftOut, bufferEnd: 18, now: 0)
    for tick in 0...400 {
      XCTAssertEqual(breaks.look(at: reading(12, buffered: 18, paused: true), now: Double(tick) / 4), .nothing)
    }
  }

  func testAtDoubleSpeedThePlaceIsNotRunOver() {
    var breaks = MpvBreak()
    say(&breaks, refused, leftOut, bufferEnd: 18, now: 0)
    // One look a second, as in steady play.
    XCTAssertEqual(breaks.look(at: reading(14.1, buffered: 40, rate: 2), now: 1), .nothing)
    XCTAssertEqual(breaks.look(at: reading(16.1, buffered: 40, rate: 2), now: 2), .over(at: 16.1, why: lost))
  }

  // MARK: mpv's false end

  /// Without a server the reader passes over all the rest of the film at once, and mpv takes that for the end.
  func testMpvsEndBehindABreakIsNone() {
    var breaks = MpvBreak()
    say(&breaks, reset, refused, cut, bufferEnd: 18.8, now: 0)
    for _ in 0..<145 { say(&breaks, refused, leftOut, bufferEnd: 18.8, now: 0) }
    breaks.ended(now: 9)
    XCTAssertEqual(breaks.trusted(600), 18.8, "and its clock says the length")
    XCTAssertEqual(breaks.look(at: reading(18.8, buffered: 18.8, waiting: true), now: 9.25), .over(at: 18.8, why: lost))
  }

  /// mpv hands over its events before its lines, whichever came first.
  func testAnEndThatComesBeforeItsLinesWaitsForThem() {
    var breaks = MpvBreak()
    breaks.ended(now: 9)
    XCTAssertEqual(breaks.look(at: reading(18.8, buffered: 18.8, waiting: true), now: 9.01), .nothing)
    say(&breaks, refused, leftOut, bufferEnd: 18.8, now: 9.02)
    XCTAssertEqual(breaks.look(at: reading(18.8, buffered: 18.8, waiting: true), now: 9.25), .over(at: 18.8, why: lost))
  }

  func testAnEndWithoutTroubleIsLeftToTheVerdict() {
    var breaks = MpvBreak()
    breaks.ended(now: 9)
    XCTAssertEqual(breaks.look(at: reading(599.8, buffered: 600), now: 9.25), .over(at: 599.8, why: nil))
    XCTAssertEqual(breaks.look(at: reading(599.8, buffered: 600), now: 9.5), .nothing, "it says so once")
  }

  /// Trouble that hasn't been got over is enough. The rest of the lines may have been too many for mpv to keep.
  func testAnEndRightBehindTroubleIsNone() {
    var breaks = MpvBreak()
    say(&breaks, reset, bufferEnd: 18, now: 0)
    breaks.ended(now: 8)
    XCTAssertEqual(breaks.look(at: reading(18, buffered: 18), now: 8.25), .over(at: 18, why: lost))
  }

  func testAnEndByAnErrorSaysWhatWentWrongBefore() {
    let rows: [(String, [String], Int, FailureMapper.Finding)] = [
      ("the manifest was refused", ["https: HTTP error 403 Forbidden"], -13, expired),
      ("every segment was refused", ["https: HTTP error 404 Not Found", leftOut], -17, gone),
      ("no server", [refused], -13, lost),
      ("no server, but another error", [refused], -17, lost),
      ("no film", [], -17, FailureMapper.mpv(-17)),
    ]
    for (name, lines, error, finding) in rows {
      var breaks = MpvBreak()
      for text in lines { say(&breaks, text, bufferEnd: 0, now: 0) }
      breaks.ended(error: error, now: 0)
      let opening = reading(0, buffered: 0, waiting: true, ready: false)
      XCTAssertEqual(breaks.look(at: opening, now: 0.25), .failed(finding), name)
    }

    var breaks = MpvBreak(isLocal: true)
    breaks.ended(error: -13, now: 0)
    let opening = reading(0, buffered: 0, waiting: true, ready: false)
    XCTAssertEqual(breaks.look(at: opening, now: 0.25), .failed(FailureMapper.mpv(-13, isLocal: true)))
  }

  /// Its clock says the length before anybody knows why, and perhaps in words that nobody knows yet.
  func testNoPictureIsWhereNothingWasLoaded() {
    var breaks = MpvBreak()
    XCTAssertEqual(breaks.trusted(100), 100, "a film may start anywhere")
    _ = breaks.look(at: reading(18.5, buffered: 18.8), now: 0)
    XCTAssertEqual(breaks.trusted(600), 18.5)
    XCTAssertEqual(breaks.trusted(20), 20, "some more may have come since")
    breaks.seek(to: 300)
    XCTAssertEqual(breaks.trusted(300.2), 300.2)
    XCTAssertEqual(breaks.trusted(600), 300, "a seek that found nothing")
    breaks.ended(now: 0.1)
    XCTAssertEqual(breaks.trusted(600), 300)
    XCTAssertEqual(breaks.look(at: reading(300, buffered: 300), now: 0.4), .over(at: 300, why: nil))
    breaks.loadBegan()
    XCTAssertEqual(breaks.trusted(450), 450, "a new load, a new place")
  }

  /// A film that has only its first half, opened in the second: mpv is at the length a moment later.
  func testAFilmThatHasNothingWhereItBeginsStandsThere() {
    var breaks = MpvBreak()
    breaks.loadBegan(at: 300)
    XCTAssertEqual(breaks.trusted(600, hasBuffer: false), 300)
    XCTAssertEqual(breaks.trusted(300.4, hasBuffer: false), 300.4)
    XCTAssertEqual(breaks.trusted(36_000), 36_000, "a channel begins where it likes, and has something there")
    breaks.seek(to: 400)
    XCTAssertEqual(breaks.trusted(600, hasBuffer: false), 400)
    breaks.loadBegan(at: 0)
    XCTAssertEqual(breaks.trusted(600, hasBuffer: false), 0)
  }

  /// Then the keeper lets the buffer end where the picture is, and the picture may go on.
  func testAPlaceIsAlsoBelievedWhereMpvDoesNotKnowItsBuffer() {
    var breaks = MpvBreak()
    var keeper = SnapshotKeeper(startMs: nil)
    keeper.loadIsThrough()
    for now in stride(from: 0.0, through: 60, by: 0.25) {
      let position = breaks.trusted(now)
      XCTAssertEqual(position, now)
      let shown = keeper.show(
        SkySnapshot(state: .ready, positionMs: Int64(position * 1000), playing: true, durationMs: 600_000))
      _ = breaks.look(at: SkyReading(shown: shown, hasBeenReady: true, pictureIsUp: true), now: now)
    }
  }

  // MARK: refused fragments

  func testAFragmentThatIsMissingIsPlayedOver() {
    var breaks = MpvBreak()
    say(&breaks, "https: HTTP error 404 Not Found", leftOut, bufferEnd: 18, now: 0)
    XCTAssertEqual(play(&breaks, from: 10, buffered: 40, since: 0.25, idle: true).step, .nothing)
  }

  /// The buffer has grown between the two lines about it.
  func testAFragmentThatIsRefusedInTwoBreathsIsPlayedOverToo() {
    var breaks = MpvBreak()
    _ = breaks.look(at: reading(10, buffered: 18), now: 0)
    say(&breaks, "http: HTTP error 404 Not Found", bufferEnd: 18, now: 0.1)
    say(&breaks, leftOut, bufferEnd: 20.5, now: 0.1)
    XCTAssertEqual(play(&breaks, from: 10.25, buffered: 40, since: 0.25, idle: true).step, .nothing)
  }

  /// On DASH the picture stands before such a hole for as long as it is.
  func testMpvIsPushedOverAHoleItStandsBeforeAndOnlyOnce() {
    var breaks = MpvBreak()
    say(&breaks, "https: HTTP error 404 Not Found", leftOut, bufferEnd: 18, now: 0)
    var steps: [MpvBreak.Step] = []
    for tick in 0...40 {
      let place = min(10 + Double(tick) / 4, 17.9)
      let step = breaks.look(at: reading(place, buffered: 60), now: Double(tick) / 4)
      if step != .nothing { steps.append(step) }
    }
    XCTAssertEqual(steps, [.skip(to: 18.5)])
  }

  /// The next fragment may take a while on a slow line.
  func testARefusalWaitsForWhatComesBehindIt() {
    var breaks = MpvBreak()
    say(&breaks, "https: HTTP error 404 Not Found", leftOut, bufferEnd: 18, now: 0)
    for tick in 0...40 {
      let look = reading(18, buffered: 18, waiting: true, bytes: Int64(tick) * 1000)
      XCTAssertEqual(breaks.look(at: look, now: Double(tick) / 4), .nothing)
    }
    let came = reading(18, buffered: 22, waiting: true, bytes: 41_000)
    XCTAssertEqual(breaks.look(at: came, now: 10.25), .skip(to: 18.5), "it came: only the one fragment is missing")
  }

  /// Not even on a line so slow that nothing of the next one has come yet.
  func testOneRefusalAtAnEmptyBufferDoesNotEndTheFilm() {
    for ready in [false, true] {
      var breaks = MpvBreak()
      say(&breaks, "https: HTTP error 404 Not Found", leftOut, bufferEnd: 18, now: 0)
      for tick in 0...40 {
        let look = reading(18, buffered: 18, waiting: true, ready: ready)
        XCTAssertEqual(breaks.look(at: look, now: Double(tick) / 4), .nothing)
      }
      let came = reading(18, buffered: 22, waiting: true, ready: ready)
      XCTAssertEqual(breaks.look(at: came, now: 10.25), .skip(to: 18.5))
    }
  }

  func testARefusalBehindWhichNothingComesIsTheEndOfTheStream() {
    let rows = [("403 Forbidden", expired), ("410 Gone", FailureMapper.http(410)), ("404 Not Found", gone)]
    for (status, finding) in rows {
      // The reader has gone through all the rest at once and is done.
      var breaks = MpvBreak()
      for _ in 0..<145 { say(&breaks, "https: HTTP error \(status)", leftOut, bufferEnd: 18, now: 0) }
      let end = play(&breaks, from: 10, buffered: 18, since: 0, idle: true)
      XCTAssertEqual(end.step, .over(at: end.position, why: finding), status)
      XCTAssertGreaterThanOrEqual(end.position, 17)
    }
  }

  /// A server that takes a while for each answer would be asked for every fragment of the film first.
  func testRefusalsThatStillComeAfterTwoSecondsAreEnough() {
    for ready in [false, true] {
      var breaks = MpvBreak()
      var end: Double?
      for tick in 0...40 where end == nil {
        let now = Double(tick) / 4
        say(&breaks, "https: HTTP error 403 Forbidden", leftOut, bufferEnd: 0, now: now)
        let step = breaks.look(at: reading(0, buffered: 0, waiting: true, ready: ready), now: now)
        if step != .nothing {
          XCTAssertEqual(step, .over(at: 0, why: expired))
          end = now
        }
      }
      XCTAssertEqual(end, 2)
    }
  }

  func testAtOnePlaceALostConnectionOutweighsARefusal() {
    for texts in [
      ["https: HTTP error 404 Not Found", leftOut, refused, leftOut],
      [refused, leftOut, "https: HTTP error 404 Not Found", leftOut],
    ] {
      var breaks = MpvBreak()
      for text in texts { say(&breaks, text, bufferEnd: 18, now: 0) }
      guard case .over(_, let why) = play(&breaks, from: 10, buffered: 40, since: 0.25).step else { return XCTFail() }
      XCTAssertEqual(why, lost)
    }
  }

  func testAMissingSubtitleIsNoBreak() {
    var breaks = MpvBreak()
    say(&breaks, "https: HTTP error 404 Not Found", "hls: Failed to open segment of playlist 2", bufferEnd: 18, now: 0)
    XCTAssertEqual(play(&breaks, from: 17, buffered: 18, since: 0.25, thenStands: 9).step, .nothing)
    breaks.ended(now: 20)
    XCTAssertEqual(breaks.look(at: reading(18, buffered: 18), now: 20.25), .over(at: 18, why: nil))
  }

  // MARK: silence

  /// About a connection that has died mpv says nothing at all, and waits for ever.
  func testFifteenSecondsOfSilenceMarkAPlaceToo() {
    var breaks = MpvBreak()
    let end = play(&breaks, from: 0, buffered: 40, since: 0)
    XCTAssertEqual(end.step, .over(at: end.position, why: FailureMapper.silence(15)))
    XCTAssertEqual(end.position, 39, accuracy: 0.3, "the buffer plays on first")

    breaks = MpvBreak()
    let dry = play(&breaks, from: 5, buffered: 5, since: 0, thenStands: 20)
    XCTAssertEqual(dry.now, 15)
  }

  func testAfterSilenceTheNextByteMakesItGood() {
    var breaks = MpvBreak()
    for tick in 0...80 {
      XCTAssertEqual(breaks.look(at: reading(Double(tick) / 4, buffered: 40), now: Double(tick) / 4), .nothing)
    }
    for tick in 81...140 {
      XCTAssertEqual(breaks.look(at: reading(Double(tick) / 4, buffered: 60), now: Double(tick) / 4), .nothing)
    }
  }

  func testAReaderThatHasEnoughIsNotSilent() {
    var breaks = MpvBreak()
    for tick in 0...400 {
      let look = reading(20, buffered: 50, paused: true, idle: true)
      XCTAssertEqual(breaks.look(at: look, now: Double(tick) / 4), .nothing)
    }
    XCTAssertEqual(play(&breaks, from: 599, buffered: 600, since: 101, idle: true).step, .nothing, "it has it all")
  }

  /// A slow host may take its time for the first answer. `RecoveryPolicy` has a limit for that. But a load that was
  /// under way when iOS stopped the app waits on a dead connection.
  func testBeforeTheFirstPictureSilenceIsABreakOnlyAfterTheAppWasAway() {
    let opening = reading(0, buffered: 0, waiting: true, ready: false)
    var breaks = MpvBreak()
    for tick in 0...400 { XCTAssertEqual(breaks.look(at: opening, now: Double(tick) / 4), .nothing) }

    breaks = MpvBreak()
    XCTAssertEqual(breaks.look(at: opening, now: 1), .nothing)
    for tick in 0..<60 { XCTAssertEqual(breaks.look(at: opening, now: 3600 + Double(tick) / 4), .nothing) }
    XCTAssertEqual(breaks.look(at: opening, now: 3615), .over(at: 0, why: FailureMapper.silence(15)))
  }

  func testATorrentMayBeSilentForThreeMinutes() {
    var breaks = MpvBreak(isTorrent: true)
    XCTAssertEqual(play(&breaks, from: 5, buffered: 5, since: 0, thenStands: 300).now, 180)
  }

  // MARK: seeks

  func testASeekBehindABreakMovesIt() {
    var breaks = MpvBreak()
    say(&breaks, reset, refused, cut, refused, leftOut, bufferEnd: 18, now: 0)
    XCTAssertEqual(breaks.look(at: reading(10, buffered: 18), now: 0.25), .nothing)
    breaks.seek(to: 300)
    // The reader passes over the rest once more, and mpv says it is at the end.
    XCTAssertEqual(breaks.trusted(600), 300)
    breaks.ended(now: 0.3)
    XCTAssertEqual(
      breaks.look(at: reading(300, buffered: 300, seeking: true), now: 0.6), .over(at: 300, why: lost))
  }

  /// mpv needs a moment for a seek, and until then its lines tell the old buffer's end.
  func testWhatIsStillSaidOfTheOldPlaceDoesNotBringItBack() {
    var breaks = MpvBreak()
    _ = breaks.look(at: reading(100, buffered: 110), now: 0)
    breaks.seek(to: 300)
    say(&breaks, refused, leftOut, bufferEnd: 110, now: 0.1)
    XCTAssertEqual(breaks.trusted(300.2), 300.2)
    XCTAssertEqual(breaks.look(at: reading(300, buffered: 300), now: 0.25), .over(at: 300, why: lost))

    breaks = MpvBreak()
    _ = breaks.look(at: reading(100, buffered: 110), now: 0)
    say(&breaks, reset, cut, bufferEnd: 110, now: 0.1)
    breaks.seek(to: 300)
    XCTAssertEqual(breaks.look(at: reading(300, buffered: 302), now: 0.75), .nothing, "it reads on there")
    XCTAssertEqual(breaks.trusted(300.25), 300.25)
    XCTAssertEqual(breaks.look(at: reading(300.25, buffered: 310), now: 1), .nothing)
  }

  /// The player looks a moment after the first picture, and the viewer may be faster.
  func testWhatIsStillSaidOfTheOldPlaceCountsForNothingBeforeTheFirstLookEither() {
    for why in [leftOut, cut] {
      var breaks = MpvBreak()
      breaks.loadBegan(at: 0)
      breaks.seek(to: 54)
      say(&breaks, "http: HTTP error 404 Not Found", why, bufferEnd: 2, now: 0.1)
      XCTAssertEqual(breaks.trusted(54.1), 54.1, why)
      let end = play(&breaks, from: 54.25, buffered: 60, since: 0.25)
      XCTAssertGreaterThan(end.position, 58, why)
    }
  }

  /// A seek inside the buffer leaves the reader where it is.
  func testGoingBackDoesNotForgetWhatWasCutOff() {
    var breaks = MpvBreak()
    _ = breaks.look(at: reading(100, buffered: 110), now: 0)
    say(&breaks, reset, cut, bufferEnd: 110, now: 0.1)
    breaks.seek(to: 90)
    let end = play(&breaks, from: 90, buffered: 114, since: 0.75)
    XCTAssertEqual(end.step, .over(at: end.position, why: lost))
    XCTAssertEqual(end.position, 109.5, accuracy: 0.5)
  }

  /// The file was over before mpv had read the seek, whichever of the two is heard first. That end isn't where the
  /// viewer is, and only a new load gets there.
  func testASeekThatCrossesTheEndIsALoss() {
    for endIsHeardFirst in [true, false] {
      var breaks = MpvBreak()
      _ = breaks.look(at: reading(599.6, buffered: 600), now: 0)
      if endIsHeardFirst { breaks.ended(now: 0.1) }
      breaks.seek(to: 412)
      if !endIsHeardFirst { breaks.ended(now: 0.1) }
      let waits = reading(412, buffered: 412, seeking: true)
      XCTAssertEqual(breaks.look(at: waits, now: 0.35), .over(at: 412, why: lost), "\(endIsHeardFirst)")

      breaks.loadBegan()
      XCTAssertEqual(breaks.look(at: waits, now: 0.4), .nothing)
      breaks.ended(now: 1)
      XCTAssertEqual(breaks.look(at: waits, now: 1.25), .over(at: 412, why: nil), "there is really nothing there")
    }
  }

  func testAnEndBehindASeekThatHasLandedIsLeftToTheVerdict() {
    var breaks = MpvBreak()
    breaks.seek(to: 580)
    _ = breaks.look(at: reading(580, buffered: 580, seeking: true), now: 0)
    breaks.ended(now: 0.1)
    XCTAssertEqual(breaks.look(at: reading(580, buffered: 580), now: 0.35), .over(at: 580, why: nil))
  }

  /// The server of an MP4 has sent other bytes than those it was asked for. mpv reads them all, and says nothing.
  private func lost(begins: Double, seeks: Double? = nil) -> MpvBreak {
    var breaks = MpvBreak()
    breaks.loadBegan(at: begins)
    breaks.hears(clock: begins, length: 600)
    _ = breaks.look(at: reading(begins, buffered: 600), now: 0)
    if let seeks {
      breaks.seek(to: seeks)
      breaks.hears(clock: seeks, length: 600)
      _ = breaks.look(at: reading(seeks, buffered: 600), now: 0.5)
    }
    return breaks
  }

  /// Else the next episode would begin. Nor may the end be seen: the next mirror opens at the place that was shown last.
  func testAnEndThatNobodyCanHavePlayedToIsNone() {
    for seeks in [nil, 300.0] {
      // At the highest speed it gets there from 300 in 75 s.
      for (seconds, isEnd) in [(0, false), (60, false), (76, true), (300, true)] {
        var breaks = lost(begins: seeks == nil ? 300 : 10, seeks: seeks)
        var place = 300.0
        for second in 0..<seconds {
          place += 0.01
          breaks.hears(clock: place, length: 600)
          _ = breaks.look(at: reading(place, buffered: 600), now: Double(second) + 1)
        }
        breaks.hears(clock: 599.9, length: 600)
        let shown = breaks.trusted(599.9)
        XCTAssertEqual(shown, isEnd ? 599.9 : place, accuracy: 0.001, "\(seconds) s")
        breaks.ended(now: Double(seconds) + 1)
        XCTAssertEqual(
          breaks.look(at: reading(shown, buffered: 600), now: Double(seconds) + 1.25),
          .over(at: shown, why: isEnd ? nil : FailureMapper.unplayedEnd), "\(seconds) s")
      }
    }
    XCTAssertEqual(
      EndVerdict.judge(reading(599.9, buffered: 600), at: 550, why: FailureMapper.unplayedEnd),
      .broken(FailureMapper.unplayedEnd), "also in the last tenth")
    XCTAssertEqual(FailureMapper.unplayedEnd.cause, .lasting)
  }

  func testAFilmThatStandsAtAnEndItHasNotPlayedToIsLost() {
    for (begins, isLost) in [(300.0, true), (596, false)] {
      var breaks = lost(begins: begins)
      var steps: [MpvBreak.Step] = []
      // It is still reading.
      for now in stride(from: 1.0, to: 100, by: 0.5) {
        steps.append(breaks.look(at: reading(begins, buffered: 600, bytes: Int64(now * 1000)), now: now))
      }
      XCTAssertEqual(steps.filter { $0 != .nothing }, [])
      for now in stride(from: 100.0, to: 106, by: 0.5) {
        breaks.hears(clock: 600, length: 600)
        let shown = breaks.trusted(600)
        XCTAssertEqual(shown, isLost ? 300 : 600)
        steps.append(breaks.look(at: reading(shown, buffered: 600, bytes: Int64(now * 1000)), now: now))
      }
      steps.removeAll { $0 == .nothing }
      XCTAssertEqual(steps, isLost ? [.over(at: 300, why: FailureMapper.unplayedEnd)] : [])
    }
  }

  /// On its way it may show a place or two that it never played.
  func testAPlaceOnTheWayToSuchAnEndIsForgotten() {
    var breaks = lost(begins: 500)
    breaks.hears(clock: 561.5, length: 600)
    _ = breaks.look(at: reading(561.5, buffered: 600), now: 0.25)
    breaks.hears(clock: 600, length: 600)
    XCTAssertEqual(breaks.trusted(600), 501)
  }

  func testAFilmThatPassesAHoleAndPlaysToItsEndHasEnded() {
    var breaks = lost(begins: 10)
    for second in 0...70 {
      let place = 530 + Double(second)
      breaks.hears(clock: place, length: 600)
      XCTAssertEqual(breaks.trusted(place), place)
      XCTAssertEqual(breaks.look(at: reading(place, buffered: 600, idle: true), now: Double(second) + 1), .nothing)
    }
    breaks.ended(now: 72)
    XCTAssertEqual(breaks.look(at: reading(600, buffered: 600, idle: true), now: 72.25), .over(at: 600, why: nil))
  }

  func testWhoeverSkipsIntoTheLastSecondsIsAtTheEnd() {
    var breaks = lost(begins: 10, seeks: 595)
    breaks.hears(clock: 600, length: 600)
    XCTAssertEqual(breaks.trusted(600), 600)
    breaks.ended(now: 1)
    XCTAssertEqual(breaks.look(at: reading(600, buffered: 600), now: 1.25), .over(at: 600, why: nil))
  }

  func testWhoeverGoesBackAtTheEndIsStillThereIfMpvTakesNoSeek() {
    var breaks = lost(begins: 599, seeks: 20)
    breaks.hears(clock: 599.96, length: 600)
    XCTAssertEqual(breaks.trusted(599.96), 599.96)
  }

  func testAFileThatFailsSaysWhyAlsoBehindASeek() {
    var breaks = MpvBreak()
    breaks.ended(error: -13, now: 0)
    breaks.seek(to: 412)
    XCTAssertEqual(
      breaks.look(at: reading(412, buffered: 412, seeking: true), now: 0.25), .failed(FailureMapper.mpv(-13)))
  }

  func testASeekBeforeABreakLeavesItWhereItIs() {
    var breaks = MpvBreak()
    say(&breaks, refused, leftOut, bufferEnd: 18, now: 0)
    breaks.seek(to: 3)
    XCTAssertEqual(breaks.trusted(3), 3)
    let end = play(&breaks, from: 3, buffered: 18, since: 0.25)
    XCTAssertEqual(end.step, .over(at: end.position, why: lost))
    XCTAssertGreaterThanOrEqual(end.position, 17)
  }

  /// The reader begins again at an earlier place, and there the server is away as well.
  func testTheFirstPlaceCounts() {
    var breaks = MpvBreak()
    say(&breaks, refused, leftOut, bufferEnd: 90, now: 0)
    breaks.seek(to: 20)
    say(&breaks, "https: HTTP error 403 Forbidden", leftOut, bufferEnd: 20, now: 0.3)
    XCTAssertEqual(play(&breaks, from: 20, buffered: 20, since: 0.5, idle: true).step, .over(at: 20, why: expired))
  }

  func testTroubleThatASeekLeavesBehindIsForgottenWhenItReadsOn() {
    var breaks = MpvBreak()
    say(&breaks, reset, refused, bufferEnd: 18, now: 0)
    breaks.seek(to: 300)
    XCTAssertEqual(play(&breaks, from: 300, buffered: 340, since: 0.5, idle: true).step, .nothing)
    breaks.ended(now: 100)
    XCTAssertEqual(breaks.look(at: reading(340, buffered: 340), now: 100.25), .over(at: 340, why: nil))
  }

  // MARK: the key and the decoder

  func testAWrongKeyShowsInTheFirstSecondsAsDecodingErrors() {
    func start(_ breaks: MpvBreak, errors: Int, played: Double = 0) -> MpvBreak.Step {
      var breaks = breaks
      var now = 0.0
      while now < played {
        XCTAssertEqual(breaks.look(at: reading(now, buffered: 40), now: now), .nothing)
        now += 0.25
      }
      for count in 0..<errors {
        let (who, text) = count % 3 == 0 ? ("vd", "Error while decoding frame!") : ("ad", "Error decoding audio.")
        breaks.line(prefix: who, level: "error", text: text, bufferEnd: 40, now: now)
      }
      return breaks.look(at: reading(now, buffered: 40), now: now + 0.1)
    }
    let wrong = MpvBreak.Step.failed(FailureMapper.wrongKey)
    XCTAssertEqual(start(MpvBreak(hasKeys: true), errors: 51), wrong)
    XCTAssertEqual(start(MpvBreak(isDash: true), errors: 51), wrong, "nobody brought the one it needs")
    XCTAssertEqual(start(MpvBreak(hasKeys: true), errors: 50), .nothing)
    XCTAssertEqual(start(MpvBreak(), errors: 500), .nothing, "without a need for keys it is a damaged file")
    XCTAssertEqual(start(MpvBreak(hasKeys: true), errors: 500, played: 4), .nothing, "a key that fits goes on fitting")
  }

  func testMpvFindsNothingToPlayWhereItHasNoDecoder() {
    for who in ["vd", "ad"] {
      var breaks = MpvBreak()
      breaks.line(
        prefix: who, level: "error", text: "Failed to initialize a decoder for codec 'evc'.", bufferEnd: 0, now: 0)
      XCTAssertEqual(breaks.look(at: reading(0, buffered: 0, ready: false), now: 0.1), .nothing, "another may play")
      breaks.ended(error: -16, now: 0.1)
      let step = breaks.look(at: reading(0, buffered: 0, ready: false), now: 0.4)
      XCTAssertEqual(step, .failed(FailureMapper.mpv(-16, missesDecoder: true)))
    }
  }

  // MARK: what stays, and what doesn't

  func testANewLoadForgetsEverything() {
    var breaks = MpvBreak(hasKeys: true)
    say(&breaks, "https: HTTP error 404 Not Found", refused, leftOut, bufferEnd: 18, now: 0)
    breaks.ended(now: 0)
    breaks.loadBegan()
    XCTAssertEqual(breaks, MpvBreak(hasKeys: true))
  }

  func testNoAddressIsKept() {
    var breaks = MpvBreak()
    say(&breaks, "tcp: Connection to tcp://film.example/?private failed: Connection refused", bufferEnd: 1, now: 0)
    say(&breaks, "https: HTTP error 403 film.example private", leftOut, bufferEnd: 1, now: 0)
    let kept = String(reflecting: breaks)
    XCTAssertTrue(kept.contains("HTTP 403"), kept)
    for part in ["film", "example", "private"] { XCTAssertFalse(kept.contains(part), kept) }
  }

  func testAnHourAwayIsNoSilence() {
    var breaks = MpvBreak()
    let still = reading(5, buffered: 5, waiting: true)
    for tick in 0...59 { XCTAssertEqual(breaks.look(at: still, now: Double(tick) / 4), .nothing) }
    XCTAssertEqual(breaks.look(at: still, now: 3600), .nothing)
    XCTAssertEqual(play(&breaks, from: 5, buffered: 5, since: 3600.25, thenStands: 20).now, 3615)
  }
}
