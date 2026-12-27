import XCTest

@testable import SkyPlayerCore

final class MadeUpRangesTests: XCTestCase {
  func testItIsOverWhereTheSeekWentOnceTheServerIsFoundOut() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    XCTAssertNil(ranges.look(shown: 48), "these are from before the seek")
    XCTAssertNil(ranges.look(shown: 48))
    ranges.isFoundOut()
    XCTAssertEqual(ranges.look(shown: 48), 500)
  }

  func testFoundOutBeforeTheSeekHasArrived() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    ranges.isFoundOut()
    XCTAssertNil(ranges.look(shown: 48), "a picture may still be on its way")
    XCTAssertEqual(ranges.look(shown: 48), 500)
  }

  func testPicturesFromThereArePlayedToTheirEnd() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    XCTAssertNil(ranges.look(shown: 48))
    ranges.isFoundOut()
    XCTAssertNil(ranges.look(shown: 60))
    XCTAssertNil(ranges.goal)
    XCTAssertNil(ranges.look(shown: 60), "the engine says itself when they are over")
  }

  func testAFilmThatIsWatchedFromItsStartEndsByItself() {
    var ranges = MadeUpRanges()
    ranges.isFoundOut()
    XCTAssertNil(ranges.look(shown: 48))
    XCTAssertNil(ranges.look(shown: 48))
  }

  func testALoadThatBeginsFurtherIn() {
    var ranges = MadeUpRanges(at: 500)
    XCTAssertNil(ranges.look(shown: 0))
    ranges.isFoundOut()
    XCTAssertEqual(ranges.look(shown: 0), 500)
  }

  func testALayerThatDoesNotSay() {
    var ranges = MadeUpRanges(at: 500)
    XCTAssertNil(ranges.look(shown: nil))
    ranges.isFoundOut()
    XCTAssertEqual(ranges.look(shown: nil), 500, "it has shown none so far")
  }

  func testALayerThatSaysItLate() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    ranges.isFoundOut()
    XCTAssertNil(ranges.look(shown: nil))
    XCTAssertNil(ranges.look(shown: 48), "they may be from before the seek")
    XCTAssertEqual(ranges.look(shown: 48), 500)
    ranges.seeks(to: 300)
    XCTAssertNil(ranges.look(shown: nil))
    XCTAssertNil(ranges.look(shown: 5))
    XCTAssertNil(ranges.look(shown: 12), "or from there: then more come")
    XCTAssertNil(ranges.goal)
  }

  func testALayerThatCountsAnew() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    ranges.isFoundOut()
    XCTAssertNil(ranges.look(shown: 48))
    XCTAssertNil(ranges.look(shown: 4))
    XCTAssertNil(ranges.look(shown: 9))
    XCTAssertNil(ranges.goal)
  }

  func testTheLastSeekCounts() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    XCTAssertNil(ranges.look(shown: 48))
    ranges.seeks(to: 300)
    ranges.isFoundOut()
    XCTAssertNil(ranges.look(shown: 52), "it counts anew from there")
    XCTAssertEqual(ranges.look(shown: 52), 300)
  }

  func testAnHonestServerMayTakeItsTime() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    for _ in 0..<100 { XCTAssertNil(ranges.look(shown: 48)) }
    XCTAssertEqual(ranges.goal, 500)
  }

  func testTheServerIsAskedOnceWhereSomethingPlaysWithoutAPicture() {
    var ranges = MadeUpRanges()
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 0), "from its start every server sends the right bytes")
    ranges.seeks(to: 500)
    ranges.asks(compares: false)
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 1))
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 2.9))
    XCTAssertTrue(ranges.isToBeAsked(isFed: true, now: 3))
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 4), "it is being asked")
    ranges.seeks(to: 300)
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 5))
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 60), "it has said that they are right")
  }

  func testNobodyAsksASlowServer() {
    var ranges = MadeUpRanges(at: 500)
    ranges.asks(compares: false)
    for now in 0..<60 { XCTAssertFalse(ranges.isToBeAsked(isFed: false, now: Double(now))) }
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 60))
    XCTAssertFalse(ranges.isToBeAsked(isFed: false, now: 61))
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 62), "two seconds in a row")
    XCTAssertTrue(ranges.isToBeAsked(isFed: true, now: 64))
  }

  func testNobodyAsksWhereThePictureIsThere() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 500)
    ranges.asks(compares: false)
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 0))
    _ = ranges.look(shown: 48)
    _ = ranges.look(shown: 50)
    XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: 10))
  }

  /// A film whose index lies at its end: the engine comes back from there to what it has.
  func testNobodyAsksWhereTheEngineHasCompared() {
    var ranges = MadeUpRanges()
    ranges.asks(compares: false)
    ranges.asks(compares: true)
    ranges.seeks(to: 500)
    ranges.asks(compares: false)
    for now in 0..<60 { XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: Double(now))) }
  }

  func testNobodyAsksWhileTheFirstRequestGoesOn() {
    var ranges = MadeUpRanges()
    ranges.seeks(to: 20)
    for now in 0..<60 { XCTAssertFalse(ranges.isToBeAsked(isFed: true, now: Double(now))) }
  }

  /// `piece`: the server sends each part from the last full piece of so many bytes on.
  private func areMadeUp(piece: Int = 1, size: Int64? = 1 << 20, film: Data? = nil) async -> Bool? {
    var state: UInt64 = 7
    let film =
      film
      ?? Data(
        (0..<1 << 20).map { _ in
          state = state &* 6_364_136_223_846_793_005 &+ 1
          return UInt8(truncatingIfNeeded: state >> 33)
        })
    return await MadeUpRanges.areMadeUp(size: size) { from, most in
      let begin = Int(from) / piece * piece
      return begin < film.count ? Data(film[begin..<min(begin + most, film.count)]) : nil
    }
  }

  /// AVPlayer's route never says how many pictures it has shown, and a film may play on for hours. What the engine says of
  /// its server then doesn't take it back to where it began.
  func testWhatPlaysOnIsNotTakenBackToWhereItBegan() {
    var watch = MadeUpRanges(at: 600)
    watch.plays(at: 640)
    XCTAssertEqual(watch.goal, 600)
    watch.plays(at: 661)
    XCTAssertNil(watch.goal)
    watch.seeks(to: 900)
    XCTAssertEqual(watch.goal, 900)
    watch.isCleared()
    XCTAssertNil(watch.goal)
  }

  func testAServerThatSendsWhatItIsAskedFor() async {
    let isMadeUp = await areMadeUp()
    XCTAssertEqual(isMadeUp, false)
  }

  func testAServerThatSendsWholePiecesOnly() async {
    for piece in [2, 188, 1024, 4096, 1 << 16, 1 << 20] {
      let isMadeUp = await areMadeUp(piece: piece)
      XCTAssertEqual(isMadeUp, true, "\(piece)")
    }
  }

  func testWhereNothingCanBeSaid() async {
    let isWithoutAnAnswer = await areMadeUp(piece: 1 << 20, size: nil)
    XCTAssertNil(isWithoutAnAnswer, "the film ends before the place")
    let isShort = await areMadeUp(piece: 1 << 20, size: 9000)
    XCTAssertNil(isShort, "it is too short to ask")
    let isEmpty = await areMadeUp(piece: 1 << 20, film: Data(count: 1 << 20))
    XCTAssertNil(isEmpty, "all of it is the same")
  }

  /// Asked through the network. `answer`: from which byte on, and with which status.
  private func areMadeUp(_ answer: @escaping @Sendable (_ from: Int) -> (status: Int, begin: Int)) async throws -> Bool?
  {
    let film = Data((0..<1 << 16).map { UInt8(truncatingIfNeeded: $0 &* 31 ^ $0 >> 8) })
    let server = try await TestServer { request in
      let range = request.headers["range"]?.dropFirst("bytes=".count).split(separator: "-").compactMap { Int($0) } ?? []
      guard range.count == 2 else { return [.answer(400)] }
      let (status, begin) = answer(range[0])
      let end = status == 206 ? begin + range[1] - range[0] + 1 : film.count
      return [.answer(status, body: film[begin..<end])]
    }
    defer { server.stop() }
    return await MadeUpRanges.areMadeUp(by: server.url("/film"), headers: [:], size: Int64(film.count))
  }

  func testWhatServersAnswer() async throws {
    let isHonest = try await areMadeUp { (206, $0) }
    XCTAssertEqual(isHonest, false)
    let isShifted = try await areMadeUp { (206, $0 / 16384 * 16384) }
    XCTAssertEqual(isShifted, true)
    // It says so itself, and the film plays from its beginning.
    let knowsNoRanges = try await areMadeUp { _ in (200, 0) }
    XCTAssertNil(knowsNoRanges, "it sends the whole film each time")
    for status in [403, 416, 429, 503] {
      let refuses = try await areMadeUp { _ in (status, 0) }
      XCTAssertNil(refuses, "\(status)")
    }
  }

  /// As version 7.85.0 writes them.
  func testTheLine() {
    let rest =
      "gen=4 the 206 for bytes=52428800- carries other bytes than the 4096 B already held there; this origin "
      + "fabricates ranges, only byte 0 is addressable. Failing reads; the host should load it with "
      + "LoadOptions.sequentialOrigin (AE#958)"
    XCTAssertTrue(MadeUpRanges.isNamed(in: "[AVIOReader] pump \(rest)"))
    XCTAssertFalse(MadeUpRanges.isNamed(in: "[AVIOReader] extract \(rest)"), "it reads for the seek bar's pictures")
    XCTAssertFalse(MadeUpRanges.isNamed(in: "[AVIOReader] pump gen=4 reconnect at 52428800"))
    let begins = "conn start gen=3 offset=360448"
    let held = "open-ended reader=9A9D75F9 slot_ms=0 held"
    XCTAssertEqual(MadeUpRanges.compares(in: "[AVIOReader] pump \(begins) check=4096B \(held)"), true)
    XCTAssertEqual(MadeUpRanges.compares(in: "[AVIOReader] pump \(begins) \(held)"), false)
    XCTAssertNil(MadeUpRanges.compares(in: "[AVIOReader] pump conn start gen=1 offset=0 \(held)"))
    XCTAssertNil(MadeUpRanges.compares(in: "[AVIOReader] extract \(begins) \(held)"))
    XCTAssertNil(MadeUpRanges.compares(in: "[AVIOReader] pump gen=3 first data after 2ms"))
  }
}
