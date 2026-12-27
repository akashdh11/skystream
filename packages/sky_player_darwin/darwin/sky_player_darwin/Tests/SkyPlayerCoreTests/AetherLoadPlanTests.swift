import XCTest

@testable import SkyPlayerCore

final class AetherLoadPlanTests: XCTestCase {
  private func load(_ edit: (inout SkyLoad) -> Void = { _ in }) -> SkyLoad {
    let budget = SkyBudget(
      maxBytes: 64 << 20, minBufferMs: 15_000, maxBufferMs: 60_000, startBufferMs: 1_000, afterRebufferMs: 3_000,
      backBufferMs: 60_000, diskCacheBytes: 512 << 20)
    let source = SkySource(url: URL(string: "https://media.test/film.mkv")!, mediaType: .progressive)
    var load = SkyLoad(request: SkyOpenRequest(source: source, budget: budget))
    edit(&load)
    return load
  }

  func testAFilmGetsItsPlaceItsHeadersAndItsBuffers() {
    let plan = AetherLoadPlan(
      load {
        $0.request.startMs = 90_500
        $0.request.source.headers = ["Referer": "https://site.test/"]
        $0.request.preferences.audioLanguages = ["hi", "en"]
      }, on: .iOS)
    XCTAssertEqual(plan.start, 90.5)
    XCTAssertEqual(plan.headers, ["Referer": "https://site.test/"])
    XCTAssertEqual(plan.audioLanguages, ["hi", "en"])
    XCTAssertEqual(plan.buffers.forwardBufferSegments, 15)
    XCTAssertTrue(plan.buffers.vodStartsPromptly)
    XCTAssertEqual(plan.buffers.sessionCacheByteBudget, (64 + 512) << 20, "what plays next, and what has played")
  }

  /// With a `Range` of the source's own every seek would get the bytes of another place.
  func testOfTheHeadersOnlyThoseGoOutThatNoPlayerSaysItself() {
    let headers = ["Range": "bytes=0-", "Host": "other.test", "X-Bad": "a\r\nB: c", "Referer": "https://site.test/"]
    XCTAssertEqual(
      AetherLoadPlan(load { $0.request.source.headers = headers }, on: .iOS).headers, ["Referer": "https://site.test/"])
  }

  /// Nil reads the file's head and goes on from there, a place asks for a second connection.
  func testTheBeginningIsNoPlace() {
    XCTAssertNil(AetherLoadPlan(load(), on: .iOS).start)
    XCTAssertNil(AetherLoadPlan(load { $0.request.startMs = 0 }, on: .iOS).start)
  }

  func testPicturesForTheSeekBarCostNothingWhenTheyAreOff() {
    XCTAssertFalse(AetherLoadPlan(load(), on: .iOS).makesSeekPreviews)
    XCTAssertTrue(AetherLoadPlan(load { $0.settings.options.seekPreviews = true }, on: .iOS).makesSeekPreviews)
  }

  /// They are tens of megabytes, and only styled subtitles need them.
  func testFontsAreReadOnlyWhenSomethingIsDrawnWithThem() {
    XCTAssertTrue(AetherLoadPlan(load(), on: .iOS).readsFonts)
    XCTAssertFalse(AetherLoadPlan(load { $0.request.preferences.subtitles = .off }, on: .iOS).readsFonts)
    XCTAssertFalse(AetherLoadPlan(load { $0.settings.assRendering = .appStyle }, on: .iOS).readsFonts)
    XCTAssertFalse(AetherLoadPlan(load { $0.picks.text = .off }, on: .iOS).readsFonts)
    let track = SkyPicks.Pick.track(SkyTrack(type: .text, id: "3"))
    XCTAssertTrue(
      AetherLoadPlan(
        load {
          $0.request.preferences.subtitles = .off
          $0.picks.text = track
        }, on: .iOS
      ).readsFonts)
  }

  /// The torrent server answers once others have sent something.
  func testATorrentMayTakeItsTime() {
    XCTAssertNil(AetherLoadPlan(load(), on: .iOS).firstByteSeconds)
    XCTAssertEqual(AetherLoadPlan(load { $0.request.source.kind = .torrent }, on: .iOS).firstByteSeconds, 60)
  }
}
