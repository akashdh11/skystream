import XCTest

@testable import SkyPlayerCore

final class HlsLoadPlanTests: XCTestCase {
  private let budget = SkyBudget(
    maxBytes: 64 << 20, minBufferMs: 15_000, maxBufferMs: 60_000, startBufferMs: 1_000, afterRebufferMs: 3_000,
    backBufferMs: 60_000, diskCacheBytes: 0)
  private let elsewhere = URL(string: "https://cdn.test/once/film.m3u8")!

  private func source(
    _ address: String = "https://media.test/film.m3u8", headers: [String: String] = [:], isLive: Bool? = false
  ) -> SkySource {
    SkySource(url: URL(string: address)!, mediaType: .hls, headers: headers, isLiveHint: isLive)
  }

  private func answer(
    _ isPlaylist: Bool? = true, isLive: Bool = false, headers: [String: String] = [:]
  ) -> HlsProbe.Answer {
    HlsProbe.Answer(isPlaylist: isPlaylist, isLive: isLive, url: elsewhere, headers: headers)
  }

  private func planned(_ source: SkySource, _ answer: HlsProbe.Answer? = nil) throws -> HlsLoadPlan {
    try XCTUnwrap(HlsLoadPlan(source, budget: budget, answer: answer))
  }

  func testAFilmGoesToAVPlayerAtOnce() throws {
    let film = source(headers: ["Referer": "https://site.test/", "Range": "bytes=0-"])
    XCTAssertFalse(HlsLoadPlan.needsALook(film), "each request costs the viewer time")
    let plan = try planned(film)
    XCTAssertEqual(plan.url, film.url)
    XCTAssertEqual(plan.headers, ["Referer": "https://site.test/"])
    XCTAssertTrue(plan.goesToAVPlayer)
    XCTAssertFalse(plan.isLive)
    XCTAssertEqual(plan.buffers.preferredForwardBufferSeconds, 60)
  }

  func testSomebodyLooksOnlyWhereNobodyHasSaidWhetherItIsLive() {
    XCTAssertTrue(HlsLoadPlan.needsALook(source(isLive: nil)))
    XCTAssertFalse(HlsLoadPlan.needsALook(source(isLive: true)))
    XCTAssertTrue(
      HlsLoadPlan.needsALook(
        SkySource(url: URL(string: "https://media.test/A.M3U8")!, mediaType: .progressive)), "by its name")
    XCTAssertFalse(
      HlsLoadPlan.needsALook(SkySource(url: URL(string: "https://media.test/film.mkv")!, mediaType: .progressive)))
    XCTAssertFalse(HlsLoadPlan.needsALook(source("file:///films/film.m3u8", isLive: nil)))
  }

  /// AVPlayer keeps its old item until there is a new one, and a new one that can't be reached closes the small window.
  func testWhatHasPlayedIsAskedForBeforeItIsOpenedAgain() {
    XCTAssertTrue(HlsLoadPlan.needsALook(source(isLive: true), isAgain: true))
    XCTAssertTrue(HlsLoadPlan.needsALook(source(), isAgain: true))
    let file = SkySource(url: URL(string: "https://media.test/film.mkv")!, mediaType: .progressive)
    XCTAssertFalse(HlsLoadPlan.needsALook(file, isAgain: true))
    XCTAssertFalse(HlsLoadPlan.needsALook(source("file:///films/film.m3u8"), isAgain: true))
  }

  /// The window goes with any film that is exchanged for one that AVPlayer can't have, also for another one's.
  func testWithTheWindowOutEachAddressIsAskedForFirst() throws {
    let channel = source(isLive: true)
    let guarded = source(headers: ["Authorization": "made-up"], isLive: true)
    XCTAssertTrue(HlsLoadPlan.needsALook(channel, isOutside: true))
    XCTAssertTrue(HlsLoadPlan.needsALook(source(), isOutside: true))
    let file = SkySource(url: URL(string: "https://media.test/film.mkv")!, mediaType: .progressive)
    XCTAssertFalse(HlsLoadPlan.needsALook(file, isOutside: true))
    XCTAssertFalse(HlsLoadPlan.needsALook(source("file:///films/film.m3u8"), isOutside: true))

    func verdict(_ source: SkySource, _ answer: HlsProbe.Answer?, isAgain: Bool = false) -> HlsLoadPlan.Verdict {
      HlsLoadPlan.verdict(on: source, budget: budget, answer: answer, isAgain: isAgain, isOutside: true)
    }
    for finding in [403, 404, 410, 503].map({ FailureMapper.http($0) }) + [FailureMapper.lostConnection] {
      var none = answer(nil)
      none.failure = finding
      for source in [channel, guarded] {
        XCTAssertEqual(verdict(source, none), .refused(finding, isAway: false), "the engine has another film")
        XCTAssertEqual(verdict(source, none, isAgain: true), .refused(finding, isAway: true))
      }
    }
    let anyway = HlsLoadPlan.Verdict.plan(try planned(channel))
    XCTAssertEqual(verdict(channel, answer(isLive: true)), anyway)
    XCTAssertEqual(verdict(channel, nil), anyway)
    XCTAssertEqual(verdict(channel, answer(false)), anyway, "AVPlayer says what is wrong with it")
    var half = answer(isLive: true)
    half.failure = FailureMapper.http(403)
    XCTAssertEqual(verdict(channel, half), anyway, "it may have another variant, or a cookie for them")
  }

  func testAServerThatDoesNotAnswerIsAskedOnceMore() {
    var away = answer(nil)
    for finding in [FailureMapper.url(NSURLErrorCannotConnectToHost), FailureMapper.http(503)] {
      away.failure = finding
      XCTAssertEqual(HlsLoadPlan.isAway(away), finding)
    }
    // It may answer AVPlayer in another way than us.
    away.failure = FailureMapper.http(403)
    XCTAssertNil(HlsLoadPlan.isAway(away))
    XCTAssertNil(HlsLoadPlan.isAway(answer()))
    XCTAssertNil(HlsLoadPlan.isAway(answer(false)))
    XCTAssertNil(HlsLoadPlan.isAway(nil))
  }

  func testWhatTheLookBeforeALoadComesTo() throws {
    let headers = ["Authorization": "made-up"]
    var away = answer(nil, headers: headers)
    away.failure = FailureMapper.http(503)
    var refused = away
    refused.failure = FailureMapper.http(404)
    var halfAway = answer(isLive: true)
    halfAway.failure = FailureMapper.http(503)
    let channel = source(isLive: true)
    let unknown = source(isLive: nil)
    let guarded = source(headers: headers, isLive: true)
    let file = SkySource(url: URL(string: "https://media.test/play")!, mediaType: .progressive, headers: headers)
    func verdict(_ source: SkySource, _ answer: HlsProbe.Answer?, isAgain: Bool) -> HlsLoadPlan.Verdict {
      HlsLoadPlan.verdict(on: source, budget: budget, answer: answer, isAgain: isAgain)
    }
    let anyway = HlsLoadPlan.Verdict.plan(try planned(channel))

    XCTAssertEqual(verdict(channel, nil, isAgain: false), anyway)
    XCTAssertEqual(verdict(channel, answer(isLive: true), isAgain: true), anyway)
    XCTAssertEqual(verdict(channel, answer(false), isAgain: true), anyway, "an empty playlist is no reason to change")
    XCTAssertEqual(verdict(channel, refused, isAgain: true), anyway, "AVPlayer hears it itself")
    for (name, source) in [("channel", channel), ("unknown", unknown), ("Authorization", guarded), ("file", file)] {
      XCTAssertEqual(verdict(source, away, isAgain: true), .refused(FailureMapper.http(503), isAway: true), name)
    }
    XCTAssertEqual(verdict(channel, halfAway, isAgain: true), .refused(FailureMapper.http(503), isAway: true))
    XCTAssertEqual(verdict(unknown, halfAway, isAgain: false), .plan(try planned(unknown, halfAway)))
    XCTAssertEqual(verdict(unknown, away, isAgain: false), .plan(try planned(unknown, away)))

    for isAgain in [false, true] {
      XCTAssertEqual(verdict(file, answer(false), isAgain: isAgain), .somethingElse)
      XCTAssertEqual(verdict(file, refused, isAgain: isAgain), .refused(FailureMapper.http(404), isAway: false))
      XCTAssertEqual(verdict(guarded, nil, isAgain: isAgain), .refused(FailureMapper.lostConnection, isAway: false))
    }
    XCTAssertEqual(verdict(guarded, away, isAgain: false), .refused(FailureMapper.http(503), isAway: false))
  }

  /// A server that refuses us for a while gets one question at each try then, and not five.
  func testARefusalCountsWhereTheSameQuestionWasAnsweredBefore() throws {
    let film = source(isLive: nil)
    func verdict(_ answer: HlsProbe.Answer?, isAgain: Bool = true, wasLetIn: Bool = true) -> HlsLoadPlan.Verdict {
      HlsLoadPlan.verdict(on: film, budget: budget, answer: answer, isAgain: isAgain, wasLetIn: wasLetIn)
    }
    for status in [401, 403, 404, 410] {
      var none = answer(nil)
      none.failure = FailureMapper.http(status)
      XCTAssertEqual(verdict(none), .refused(FailureMapper.http(status), isAway: true))
      XCTAssertEqual(verdict(none, wasLetIn: false), .plan(try planned(film, none)), "it may answer AVPlayer")
      XCTAssertEqual(verdict(none, isAgain: false), .plan(try planned(film, none)))
    }
    var half = answer()
    half.failure = FailureMapper.http(403)
    XCTAssertEqual(verdict(half), .plan(try planned(film, half)), "the address itself is there")
  }

  func testTheAnswerCountsWhereNobodyHasSaidIt() throws {
    XCTAssertTrue(try planned(source(isLive: nil), answer(isLive: true)).isLive)
    XCTAssertFalse(try planned(source(isLive: nil), answer()).isLive)
    XCTAssertFalse(try planned(source(isLive: nil)).isLive)
    XCTAssertFalse(try planned(source(isLive: false), answer(isLive: true)).isLive)
    let channel = try planned(source(isLive: nil), answer(isLive: true))
    XCTAssertEqual(channel.buffers, BypassBufferPlan(budget, isLive: true))
  }

  /// AVPlayer drops it at the redirect by itself, and sends it again with all that is relative to where it came to.
  func testAuthorizationStaysWithTheServerItIsFor() throws {
    let headers = ["authorization": "made-up", "Cookie": "a=1"]
    let film = source(headers: headers)
    XCTAssertTrue(HlsLoadPlan.needsALook(film), "only a look says where the redirects lead")
    let file = SkySource(url: URL(string: "https://media.test/play")!, mediaType: .progressive, headers: headers)
    XCTAssertTrue(HlsLoadPlan.needsALook(file), "it may be a playlist all the same")

    let hopped = try planned(film, answer(headers: ["Cookie": "a=1"]))
    XCTAssertEqual(hopped.url, elsewhere)
    XCTAssertEqual(hopped.headers, ["Cookie": "a=1"])

    let stayed = try planned(film, answer(headers: headers))
    XCTAssertEqual(stayed.url, film.url)
    XCTAssertEqual(stayed.headers, headers)

    // Nobody has seen where the first server leads, and AVPlayer would take the secret along.
    XCTAssertNil(HlsLoadPlan(film, budget: budget, answer: nil))
    XCTAssertNil(HlsLoadPlan(film, budget: budget, answer: answer(nil, headers: headers)))
    let channel = source(headers: ["authorization": "made-up"], isLive: true)
    XCTAssertNil(HlsLoadPlan(channel, budget: budget, answer: answer(nil, headers: headers)), "a channel too")
  }

  /// The address behind it can be good for one time only, and somebody has just used it.
  func testARedirectAloneChangesNothing() throws {
    let film = source(headers: ["Cookie": "a=1"], isLive: nil)
    let plan = try planned(film, answer(headers: ["Cookie": "a=1"]))
    XCTAssertEqual(plan.url, film.url)
  }

  func testWhatIsNoPlaylistIsForTheEngine() throws {
    XCTAssertFalse(try planned(source(isLive: nil), answer(false)).goesToAVPlayer)
    XCTAssertTrue(
      try planned(source(isLive: nil), answer(nil)).goesToAVPlayer, "nobody could read it")
  }

  func testAfterAWrongTypeTheEngineReadsItItself() throws {
    let film = try planned(source(isLive: true))
    for code in [-11828, -11829, -11850] {
      let other = try XCTUnwrap(film.otherWay(afterDomain: "AVFoundationErrorDomain", code: code, budget: budget))
      XCTAssertFalse(other.goesToAVPlayer)
      XCTAssertEqual(other.url, film.url)
      XCTAssertTrue(other.isLive)
      XCTAssertNil(
        other.otherWay(afterDomain: "AVFoundationErrorDomain", code: code, budget: budget), "there are two ways")
    }
    XCTAssertNil(film.otherWay(afterDomain: "AVFoundationErrorDomain", code: -11819, budget: budget))
    XCTAssertNil(film.otherWay(afterDomain: "NSURLErrorDomain", code: -11828, budget: budget))
    XCTAssertNil(film.otherWay(afterDomain: nil, code: nil, budget: budget))
  }

  func testNothingItPrintsHoldsAnAddressOrAHeader() throws {
    let plan = try planned(source(headers: ["Authorization": "made-up"]), answer())
    var dumped = ""
    dump(plan, to: &dumped)
    for text in ["\(plan)", String(reflecting: plan), dumped] {
      XCTAssertFalse(text.contains("test") || text.contains("made-up"), text)
    }
  }
}
