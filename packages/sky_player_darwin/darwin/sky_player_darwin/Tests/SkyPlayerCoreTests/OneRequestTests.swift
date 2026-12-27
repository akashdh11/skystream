import XCTest

@testable import SkyPlayerCore

final class OneRequestTests: XCTestCase {
  private let film = URL(string: "https://media.test/film.mkv")!

  private func source(_ address: String = "https://media.test/film.mkv", _ edit: (inout SkySource) -> Void = { _ in })
    -> SkySource
  {
    var source = SkySource(url: URL(string: address)!, mediaType: .progressive)
    edit(&source)
    return source
  }

  func testAFilmInOneFileIsAskedForOnce() {
    let way = OneRequest()
    XCTAssertTrue(way.suits(source(), hasProxy: false, now: 0))
    XCTAssertTrue(way.suits(source("http://127.0.0.1:4711/film"), hasProxy: false, now: 0), "the app's own server")
    XCTAssertTrue(way.suits(source { $0.isLiveHint = false }, hasProxy: false, now: 0))
  }

  func testWhatIsNoFilmInOneFileIsNot() {
    let way = OneRequest()
    XCTAssertFalse(way.suits(source { $0.isLiveHint = true }, hasProxy: false, now: 0), "a channel")
    XCTAssertFalse(way.suits(source { $0.mediaType = .hls }, hasProxy: false, now: 0))
    XCTAssertFalse(way.suits(source("https://media.test/film.m3u8"), hasProxy: false, now: 0))
    XCTAssertFalse(
      way.suits(source { $0.kind = .torrent }, hasProxy: false, now: 0), "TorrServer reads by the places asked for")
    XCTAssertFalse(way.suits(source("file:///films/film.mkv") { $0.kind = .local }, hasProxy: false, now: 0))
  }

  /// The engine's own request goes past them, or drops them.
  func testNeitherAProxyNorANameIsLeftOut() {
    let way = OneRequest()
    XCTAssertFalse(way.suits(source(), hasProxy: true, now: 0))
    XCTAssertEqual(way.way(for: source(), hasProxy: true, now: 0), .relayed)
    XCTAssertEqual(way.way(for: source(), hasProxy: true, isBegun: true, now: 0), .relayed, "it fetches all itself")
    XCTAssertTrue(
      way.suits(source("http://127.0.0.1:4711/film"), hasProxy: true, now: 0), "no proxy lies before this device")
    XCTAssertFalse(way.suits(source("https://name:word@media.test/film.mkv"), hasProxy: false, now: 0))
  }

  /// The relay leads to one address, and a playlist's names to others.
  func testAPlaylistUnderAFilmsNameNeverGoesThroughTheRelay() {
    var way = OneRequest()
    way.isPlaylist(film)
    let finding = FailureMapper.lostConnection
    XCTAssertTrue(way.failed(on: film, .relayed, finding, after: 20, now: 0), "it is worth a try without the relay")
    XCTAssertEqual(way.way(for: source(), hasProxy: true, now: 0), OneRequest.Way())
    XCTAssertFalse(way.failed(on: film, OneRequest.Way(), finding, after: 1, now: 0), "once")
    XCTAssertEqual(
      way.way(for: source("https://media.test/other.mkv"), hasProxy: true, now: 0), .relayed,
      "it says nothing about the server")
  }

  func testAServerThatCantIsAskedTheOtherWayFromThenOn() {
    var way = OneRequest()
    XCTAssertTrue(way.failed(on: film, .once, FailureMapper.lostConnection, after: 1, now: 0))
    XCTAssertFalse(way.suits(source(), hasProxy: false, now: 0))
    XCTAssertFalse(way.suits(source("https://MEDIA.test:443/another.mkv"), hasProxy: false, now: 0), "the same server")
    XCTAssertTrue(way.suits(source("https://other.test/film.mkv"), hasProxy: false, now: 0))
  }

  /// Behind the app's own server stand many others.
  func testOnThisDeviceItIsAboutTheFilm() {
    var way = OneRequest()
    way.isUnfit(for: URL(string: "http://127.0.0.1:4711/one")!, now: 0)
    XCTAssertFalse(way.suits(source("http://127.0.0.1:4711/one"), hasProxy: false, now: 0))
    XCTAssertTrue(way.suits(source("http://127.0.0.1:4711/two"), hasProxy: false, now: 0))
  }

  /// It was the link, or the server is away, and nothing is known about the way.
  func testWhereBothWaysFailTheServerIsNotBlamed() {
    var way = OneRequest()
    XCTAssertTrue(way.failed(on: film, .once, FailureMapper.http(403), after: 1, now: 0))
    XCTAssertFalse(way.failed(on: film, .inParts, FailureMapper.http(403), after: 1, now: 0), "and there it ends")
    XCTAssertTrue(way.suits(source(), hasProxy: false, now: 0))
  }

  /// It may only have been away, or the line was.
  func testAfterAWhileItIsAskedOnceAgain() {
    var way = OneRequest()
    way.isUnfit(for: film, now: 100)
    XCTAssertFalse(way.suits(source(), hasProxy: false, now: 690))
    XCTAssertTrue(way.suits(source(), hasProxy: false, now: 710))
  }

  /// The next episode, fetched while the last one played: nobody hears what the server says behind that.
  func testAFilmThatIsBegunIsAskedOnceWhereThatHasWorked() {
    var way = OneRequest()
    let next = source("https://media.test/next.mkv")
    XCTAssertFalse(way.suits(next, hasProxy: false, isBegun: true, now: 0))
    way.isFit(for: film)
    XCTAssertTrue(way.suits(next, hasProxy: false, isBegun: true, now: 0))
    way.isUnfit(for: film, now: 0)
    XCTAssertFalse(way.suits(next, hasProxy: false, isBegun: true, now: 700))
  }

  /// The app's own server speaks for many others, and only the film tells which.
  func testAFilmThatIsBegunIsAskedOnceOfThisDeviceUntilNothingComesOfIt() {
    var way = OneRequest()
    let next = source("http://127.0.0.1:4711/next")
    XCTAssertTrue(way.suits(next, hasProxy: false, isBegun: true, now: 0))
    way.beginsAnew(next.url, after: 5 << 20, now: 60)
    XCTAssertTrue(way.suits(next, hasProxy: false, now: 60), "it had taken it well")
    way.beginsAnew(next.url, after: 100_000, now: 60)
    XCTAssertFalse(way.suits(next, hasProxy: false, now: 60))
    XCTAssertTrue(way.suits(source("http://127.0.0.1:4711/other"), hasProxy: false, isBegun: true, now: 60))
    XCTAssertTrue(way.suits(next, hasProxy: false, now: 700))
  }

  func testAServerWhoseLinesFallSilentGoesThroughTheRelayForAnHour() {
    var way = OneRequest()
    way.isSilent(film, now: 0)
    XCTAssertEqual(way.way(for: source("https://media.test/next.mkv"), hasProxy: false, now: 3000), .relayed)
    XCTAssertEqual(way.way(for: source("https://other.test/film.mkv"), hasProxy: false, now: 0), .once)
    XCTAssertEqual(way.way(for: source { $0.mediaType = .hls }, hasProxy: false, now: 0), .inParts)
    XCTAssertEqual(way.way(for: source(), hasProxy: false, now: 3700), .once)
    way.isSilent(film, now: 3700)
    way.isUnfit(for: film, now: 3700)
    XCTAssertEqual(
      way.way(for: source(), hasProxy: false, now: 3700), OneRequest.Way(isRelayed: true), "in parts, but through it")
    let ours = source("http://127.0.0.1:4711/one")
    way.isSilent(ours.url, now: 0)
    XCTAssertEqual(way.way(for: ours, hasProxy: false, now: 0), .once, "the app's own server drops such a line itself")
  }

  /// Nobody hears from the relay why it reaches nobody.
  func testAServerThatTheRelayCantReachIsAskedDirectly() {
    var way = OneRequest()
    way.isSilent(film, now: 0)
    XCTAssertTrue(way.failed(on: film, OneRequest.Way(isRelayed: true), FailureMapper.lostConnection, after: 9, now: 9))
    XCTAssertEqual(way.way(for: source(), hasProxy: false, now: 9), .once)
  }

  /// The first film goes in parts, as before. The next one is asked for once, with HTTP/2.
  func testAServerThatSpeaksHttp2AloneIsAskedOnceThroughTheRelay() {
    var way = OneRequest()
    way.isUnfit(for: film, isRefusal: true, now: 0)
    XCTAssertEqual(way.way(for: source(), hasProxy: false, now: 1), .inParts)
    way.takesParts(film)
    XCTAssertEqual(way.way(for: source(), hasProxy: false, now: 1), .relayed)
    // It was for something else that it said no.
    way.isUnfit(for: film, isRefusal: true, isRelayed: true, now: 2)
    XCTAssertEqual(way.way(for: source(), hasProxy: false, now: 3), .inParts)
    way.takesParts(film)
    XCTAssertEqual(way.way(for: source(), hasProxy: false, now: 3), .inParts, "and it isn't tried with each film")
  }

  func testAServerThatSaidNothingIsNotTakenForOne() {
    var way = OneRequest()
    way.isUnfit(for: film, now: 0)
    way.takesParts(film)
    XCTAssertEqual(way.way(for: source(), hasProxy: false, now: 1), .inParts)
    let plain = source("http://media.test/film.mkv")
    way.isUnfit(for: plain.url, isRefusal: true, now: 0)
    way.takesParts(plain.url)
    XCTAssertEqual(way.way(for: plain, hasProxy: false, now: 1), .inParts, "HTTP/2 comes with TLS alone")
  }

  func testAServerWhoseRangesAreRightIsAskedAboutThemOnce() {
    var way = OneRequest()
    XCTAssertFalse(way.isKnownToBeHonest(film))
    way.isHonest(film)
    XCTAssertTrue(way.isKnownToBeHonest(URL(string: "https://media.test/another.mkv")!))
    XCTAssertFalse(way.isKnownToBeHonest(URL(string: "https://other.test/film.mkv")!))
  }

  /// The engine's own words, of version 7.85.0.
  func testTheFirstAnswerTellsWhetherAServerCan() {
    func line(_ result: String, _ status: Int, phase: String = "first-data") -> String {
      "[SourceOpen] reader=6FBAC17C phase=\(phase) gen=1 result=\(result) elapsed_ms=11 budget=8.0s status=\(status) size=33"
    }
    XCTAssertEqual(OneRequest.answer(in: line("data", 200)), .wholeFilm)
    XCTAssertEqual(OneRequest.answer(in: line("timeout", 0)), .nothing)
    XCTAssertEqual(OneRequest.answer(in: line("data", 206)), .taken)
    XCTAssertEqual(OneRequest.answer(in: line("ended", 403)), .refused)
    XCTAssertNil(OneRequest.answer(in: line("ended", 0)), "the engine asks once more")
    XCTAssertNil(OneRequest.answer(in: line("ended", 404)), "it hasn't got the film")
    XCTAssertNil(OneRequest.answer(in: line("cancelled", 200)))
    XCTAssertNil(OneRequest.answer(in: line("data", 200, phase: "data-retry")))
    XCTAssertNil(OneRequest.answer(in: "[AVIOReader] pump phase=first-data result=timeout status=200 "))
  }

  /// It is asked for in the same moment as the beginning. A server that is slow is slow with both.
  func testTheEndOfAFilmTellsThatAServerAnswers() {
    XCTAssertTrue(
      OneRequest.isTheEnd(in: "[AVIOReader] source tail prefetch installed 262144B at 812646400 after 214ms"))
    for line in [
      "[AVIOReader] source tail prefetch installed 262144B at 812646400 from the source byte store",
      "[AVIOReader] source seekhead tail prefetch installed 1048576B at 811860992 after 330ms",
      "[AVIOReader] source tail prefetch rejected after 214ms: status 403",
      "[AVIOReader] source tail prefetch issued bytes=-262144",
    ] {
      XCTAssertFalse(OneRequest.isTheEnd(in: line), line)
    }
  }

  /// Then the engine knows what to do, and nobody may take the film away from it.
  func testAnyWordOfAServerEndsTheSilence() {
    for line in [
      "[SourceOpen] reader=6FBAC17C phase=first-data gen=1 result=data elapsed_ms=11 budget=9.0s status=206 size=9",
      "[SourceOpen] reader=6FBAC17C phase=first-data gen=1 result=ended elapsed_ms=90 budget=9.0s status=429 size=-1",
      "[SourceOpen] reader=6FBAC17C phase=first-data gen=1 result=ended elapsed_ms=90 budget=9.0s status=0 size=-1",
      "[SourceOpen] reader=6FBAC17C phase=data-retry gen=2 result=data elapsed_ms=11 budget=25.0s status=206 size=9",
    ] {
      XCTAssertTrue(OneRequest.isAWord(in: line), line)
    }
    for line in [
      // Of the reader before, which has been closed.
      "[SourceOpen] reader=6FBAC17C phase=first-data gen=1 result=cancelled elapsed_ms=90 budget=9.0s status=0 size=-1",
      "[SourceOpen] reader=6FBAC17C phase=data-retry reason=no-response budget=25.0s",
      "[AVIOReader] pump phase=first-data result=data status=200 ",
    ] {
      XCTAssertFalse(OneRequest.isAWord(in: line), line)
    }
  }

  func testTheSameLineTellsHowLargeTheFilmIs() {
    let line =
      "[SourceOpen] reader=6FBAC17C phase=first-data gen=1 result=data elapsed_ms=11 budget=8.0s status=206 size="
    XCTAssertEqual(OneRequest.size(in: line + "3328107691"), 3_328_107_691)
    XCTAssertNil(OneRequest.size(in: line + "-1"))
    XCTAssertNil(OneRequest.size(in: "[SourceOpen] reader=6FBAC17C phase=first-data"))
  }

  func testARefusalMayBeForTheWayOfAsking() {
    for status in [400, 403, 426, 505] {
      var way = OneRequest()
      XCTAssertTrue(way.failed(on: film, .once, FailureMapper.http(status), after: 1, now: 0), "\(status)")
    }
  }

  /// Such a request offers a server HTTP/1.1 alone, and one that wants more ends the handshake.
  func testABrokenHandshakeMayBeForTheWayOfAsking() {
    var way = OneRequest()
    let finding = FailureMapper.aether(kind: "sourceCertificateRejected", domain: NSURLErrorDomain, code: -1200)
    XCTAssertTrue(way.failed(on: film, .once, finding, after: 1, now: 0))
  }

  /// Another try would only take the viewer's time.
  func testWhatWouldBeTheSameTheOtherWayIsNotTriedAgain() {
    let same = [
      FailureMapper.http(404), FailureMapper.http(410), FailureMapper.http(401), FailureMapper.http(429),
      FailureMapper.http(503), FailureMapper.noFilm,
    ]
    for finding in same {
      var way = OneRequest()
      XCTAssertFalse(way.failed(on: film, .once, finding, after: 1, now: 0), finding.failure.message)
      XCTAssertTrue(way.suits(source(), hasProxy: false, now: 0), finding.failure.message)
    }
  }

  /// The viewer has waited for long already.
  func testAfterALongSilenceTheNextTryGoesTheOtherWay() {
    var way = OneRequest()
    XCTAssertFalse(way.failed(on: film, .once, FailureMapper.lostConnection, after: 15, now: 0))
    XCTAssertFalse(way.suits(source(), hasProxy: false, now: 0))
  }
}

extension OneRequest.Way {
  fileprivate static let once = OneRequest.Way(isOnce: true)
  fileprivate static let inParts = OneRequest.Way()
  fileprivate static let relayed = OneRequest.Way(isOnce: true, isRelayed: true)
}

extension OneRequest {
  /// Once, and by the engine's own reader.
  fileprivate func suits(_ source: SkySource, hasProxy: Bool, isBegun: Bool = false, now: Double) -> Bool {
    way(for: source, hasProxy: hasProxy, isBegun: isBegun, now: now) == .once
  }
}
