import XCTest

@testable import SkyPlayerCore

final class SnapshotKeeperTests: XCTestCase {
  /// What AetherEngine says at the start of every load, a reload too.
  private let nothingKnown = SkySnapshot(state: .buffering, route: .aetherLoopback)

  private let film = SkySnapshot(
    state: .ready, positionMs: 1_800_000, playing: true, durationMs: 7_200_000, bufferedMs: 1_830_000,
    isSeekable: true, route: .aetherLoopback, videoWidth: 1920, videoHeight: 800, bufferedFromMs: 1_790_000)

  private let channel = SkySnapshot(
    state: .ready, positionMs: 95_000, playing: true, bufferedMs: 101_000, isSeekable: true, isLive: true,
    atLiveEdge: true, route: .aetherBypass, seekableStartMs: 40_000, seekableEndMs: 100_000, liveOffsetMs: 5000)

  private func playing(_ snapshot: SkySnapshot) -> SnapshotKeeper {
    var keeper = SnapshotKeeper(startMs: nil)
    keeper.loadIsThrough()
    XCTAssertEqual(keeper.show(snapshot), snapshot, "in quiet times it changes nothing")
    return keeper
  }

  func testAReloadKeepsLengthPlaceAndSeeks() {
    var keeper = playing(film)
    keeper.loadBegan()
    let shown = keeper.show(nothingKnown)

    var expected = film
    expected.state = .buffering
    expected.playing = false
    expected.bufferedMs = 1_800_000
    expected.bufferedFromMs = nil
    XCTAssertEqual(shown, expected)
    XCTAssertTrue(keeper.isLoading, "the shell has to hold the tracks back")

    keeper.loadIsThrough()
    XCTAssertFalse(keeper.isLoading)
    var after = film
    after.positionMs = 1_801_000
    XCTAssertEqual(keeper.show(after), after)
  }

  /// Between a failure and the next try the engine has nothing either.
  func testWhatAFailedEngineForgetsIsKeptToo() {
    var keeper = playing(film)
    keeper.loadBegan()
    let waits = keeper.show(SkySnapshot(state: .buffering))
    keeper.loadBegan()
    let shown = keeper.show(SkySnapshot(state: .buffering))
    XCTAssertEqual(shown, waits)
    XCTAssertEqual(shown.positionMs, 1_800_000)
    XCTAssertEqual(shown.durationMs, 7_200_000)
    XCTAssertTrue(shown.isSeekable)
  }

  func testAReloadOfALiveStreamKeepsItsWindow() {
    var keeper = playing(channel)
    keeper.loadBegan()
    let shown = keeper.show(nothingKnown)
    XCTAssertTrue(shown.isLive)
    XCTAssertTrue(shown.isSeekable)
    XCTAssertEqual(shown.seekableStartMs, 40_000)
    XCTAssertEqual(shown.seekableEndMs, 100_000)
    XCTAssertEqual(shown.positionMs, 95_000, "where the edge is isn't known before it is there")
  }

  func testASeekShowsItsTargetAStillClockAndBuffering() {
    var keeper = playing(film)
    keeper.seekTaken(toMs: 3_000_000)
    var shown = keeper.show(film)
    XCTAssertEqual(shown.positionMs, 3_000_000)
    XCTAssertEqual(shown.state, .buffering)
    XCTAssertFalse(shown.playing)
    XCTAssertTrue(keeper.isSeeking)

    keeper.seekTaken(toMs: 60_000)
    XCTAssertEqual(keeper.show(film).positionMs, 60_000, "the last one counts")

    keeper.seekLanded()
    var landed = film
    (landed.positionMs, landed.bufferedFromMs) = (60_000, 55_000)
    shown = keeper.show(landed)
    XCTAssertEqual(shown, landed)
    XCTAssertFalse(keeper.isSeeking)
  }

  /// It is about the place that the engine is at, and says nothing of any other one.
  func testWhereTheLoadedPieceBeginsIsOnlySaidOfAPlaceInIt() {
    var keeper = playing(film)
    keeper.seekTaken(toMs: 3_000_000)
    XCTAssertNil(keeper.show(film).bufferedFromMs)
    keeper.seekLanded()
    var landed = film
    landed.positionMs = 1_000_000
    XCTAssertNil(keeper.show(landed).bufferedFromMs, "still that of the place before")
    XCTAssertEqual(keeper.show(film).bufferedFromMs, 1_790_000)
    XCTAssertNil(keeper.show(film, hasClock: false).bufferedFromMs)
    var over = film
    over.state = .ended
    XCTAssertNil(keeper.show(over).bufferedFromMs)
  }

  func testAReloadInTheMiddleOfASeekGoesOnShowingItsTarget() {
    var keeper = playing(film)
    keeper.seekTaken(toMs: 3_000_000)
    keeper.loadBegan()
    XCTAssertEqual(keeper.show(nothingKnown).positionMs, 3_000_000)
    XCTAssertTrue(keeper.show(nothingKnown).isSeekable, "Dart would forget the seek")
    XCTAssertEqual(keeper.show(nothingKnown).durationMs, 7_200_000)

    keeper.loadIsThrough()
    var elsewhere = film
    elsewhere.positionMs = 1_800_000
    XCTAssertEqual(keeper.show(elsewhere).positionMs, 3_000_000, "the load went to the old place, the seek is next")
    keeper.seekLanded()
    elsewhere.positionMs = 3_000_000
    XCTAssertEqual(keeper.show(elsewhere).positionMs, 3_000_000)
  }

  /// mpv says both in one breath when its server is gone: the seek has landed, and the film is over.
  func testASeekThatLandsAndLosesTheFilmAtOnceKeepsItsTarget() {
    var keeper = playing(film)
    keeper.seekTaken(toMs: 3_000_000)
    keeper.seekLanded()
    keeper.loadBegan()
    XCTAssertEqual(keeper.placeMs, 3_000_000)
    XCTAssertEqual(keeper.show(nothingKnown).positionMs, 3_000_000, "nobody had seen it there yet")
  }

  /// The same with a load: the file is open, and its first segment is refused.
  func testALoadThatIsThroughAndLostAtOnceKeepsItsStart() {
    var keeper = SnapshotKeeper(startMs: 420_000)
    keeper.loadIsThrough()
    keeper.loadBegan()
    XCTAssertEqual(keeper.placeMs, 420_000)
    XCTAssertEqual(keeper.show(SkySnapshot(state: .opening)).positionMs, 420_000)
  }

  /// Every load asks for it, whatever has happened before.
  func testThePlaceIsWhereTheViewerIsOrWantsToBe() {
    var keeper = SnapshotKeeper(startMs: 420_000)
    XCTAssertEqual(keeper.placeMs, 420_000, "before anything is loaded")
    keeper.loadIsThrough()
    _ = keeper.show(film)
    XCTAssertEqual(keeper.placeMs, 1_800_000, "in play")
    keeper.loadBegan()
    _ = keeper.show(nothingKnown)
    XCTAssertEqual(keeper.placeMs, 1_800_000, "in a load")
    keeper.seekTaken(toMs: 60_000)
    XCTAssertEqual(keeper.placeMs, 60_000, "with a seek that waits for the load")
    keeper.loadIsThrough()
    _ = keeper.show(film)
    XCTAssertEqual(keeper.placeMs, 60_000, "until it has landed")

    keeper = playing(channel)
    keeper.seekTaken(toMs: nil)
    XCTAssertEqual(keeper.placeMs, 95_000, "nobody knows yet where the live edge is")
  }

  /// The bar shows the reckoned place. A load that follows begins behind the last picture that was seen.
  func testNoLoadBeginsBehindAReckonedPlace() {
    var keeper = playing(film)
    var word = film
    word.positionMs += 1500
    XCTAssertEqual(keeper.show(word, aheadMs: 1500), word)
    XCTAssertEqual(keeper.placeMs, film.positionMs)
    keeper.seekTaken(toMs: 60_000)
    XCTAssertEqual(keeper.show(word, aheadMs: 1500).positionMs, 60_000)
    keeper.seekLanded()
    XCTAssertEqual(keeper.show(word, hasClock: false, aheadMs: 1500).positionMs, 60_000)
    XCTAssertEqual(keeper.placeMs, 60_000, "no picture, no clock")
  }

  /// The contract: its target shows only once it is there.
  func testASeekToTheLiveEdgeShowsNoTarget() {
    var keeper = playing(channel)
    keeper.seekTaken(toMs: nil)
    var moved = channel
    moved.positionMs = 99_000
    let shown = keeper.show(moved)
    XCTAssertEqual(shown.positionMs, 95_000)
    XCTAssertEqual(shown.state, .buffering)
    XCTAssertFalse(shown.playing)
    keeper.seekLanded()
    XCTAssertEqual(keeper.show(moved).positionMs, 99_000)
  }

  /// Live is at 100 s. The contract: during a seek the distance to it is the target's as well.
  private func assert(
    _ shown: SkySnapshot, isAt place: Int64, behind offset: Int64?, isLive: Bool, _ note: String = "",
    line: UInt = #line
  ) {
    XCTAssertEqual(shown.positionMs, place, note, line: line)
    XCTAssertEqual(shown.liveOffsetMs, offset, note, line: line)
    XCTAssertEqual(shown.atLiveEdge, isLive, note, line: line)
  }

  func testASeekInAChannelLeavesTheEdgeWhereItIs() {
    for (target, offset, isLive) in [(90_000, 10_000, true), (89_999, 10_001, false), (60_000, 40_000, false)] {
      var keeper = playing(channel)
      keeper.seekTaken(toMs: Int64(target))
      assert(keeper.show(channel), isAt: Int64(target), behind: Int64(offset), isLive: isLive)
      assert(keeper.show(channel), isAt: Int64(target), behind: Int64(offset), isLive: isLive, "and it stays there")
    }
    var keeper = playing(channel)
    keeper.seekTaken(toMs: 130_000)
    assert(keeper.show(channel), isAt: 130_000, behind: 0, isLive: true, "nothing is ahead of live")
    keeper.loadBegan()
    keeper.seekTaken(toMs: 60_000)
    assert(keeper.show(nothingKnown), isAt: 60_000, behind: 40_000, isLive: false, "nor is the edge at 130 s now")
  }

  func testASecondStepBackCountsFromTheSameEdge() {
    var keeper = playing(channel)
    keeper.seekTaken(toMs: 85_000)
    assert(keeper.show(channel), isAt: 85_000, behind: 15_000, isLive: false)
    keeper.seekTaken(toMs: 75_000)
    assert(keeper.show(channel), isAt: 75_000, behind: 25_000, isLive: false)

    // The engine's clock is there before it says that it has landed, and the channel has gone on by 2 s.
    var there = channel
    (there.positionMs, there.liveOffsetMs, there.atLiveEdge) = (75_000, 27_000, false)
    assert(keeper.show(there), isAt: 75_000, behind: 27_000, isLive: false)
    keeper.seekTaken(toMs: 95_000)
    assert(keeper.show(there), isAt: 95_000, behind: 7000, isLive: true)
    keeper.seekLanded()
    XCTAssertEqual(keeper.show(there), there)
  }

  /// The engine has forgotten its window, so the last one known counts, and the place that belongs to it.
  func testALoadInTheMiddleOfASeekMovesTheOffsetOnce() {
    var keeper = playing(channel)
    keeper.seekTaken(toMs: 85_000)
    _ = keeper.show(channel)
    keeper.loadBegan()
    assert(keeper.show(nothingKnown), isAt: 85_000, behind: 15_000, isLive: false)
    keeper.seekTaken(toMs: 75_000)
    assert(keeper.show(nothingKnown), isAt: 75_000, behind: 25_000, isLive: false)
    keeper.loadBegan()
    assert(keeper.show(nothingKnown), isAt: 75_000, behind: 25_000, isLive: false, "whatever comes in between")
    keeper.loadIsThrough()
    assert(keeper.show(channel), isAt: 75_000, behind: 25_000, isLive: false, "it hasn't landed yet")
  }

  /// In one breath again: nobody has seen it there.
  func testASeekThatLandsAndLosesTheChannelKeepsItsOffset() {
    var keeper = playing(channel)
    keeper.seekTaken(toMs: 60_000)
    keeper.seekLanded()
    keeper.loadBegan()
    assert(keeper.show(nothingKnown), isAt: 60_000, behind: 40_000, isLive: false)
  }

  func testWithoutAnOffsetOrATargetNothingMoves() {
    var unknown = channel
    unknown.liveOffsetMs = nil
    var keeper = playing(unknown)
    keeper.seekTaken(toMs: 60_000)
    assert(keeper.show(unknown), isAt: 60_000, behind: nil, isLive: true)

    keeper = playing(channel)
    keeper.seekTaken(toMs: nil)
    assert(keeper.show(channel), isAt: 95_000, behind: 5000, isLive: true)
    var there = channel
    (there.positionMs, there.liveOffsetMs) = (99_000, 1000)
    assert(keeper.show(there), isAt: 95_000, behind: 5000, isLive: true, "a pair: the target isn't shown yet")
  }

  /// Live is at 100 s the whole time, so whatever happens, place and offset make up those 100 s.
  func testPlaceAndOffsetAlwaysBelongTogether() {
    for number: UInt64 in 0..<500 {
      var dice = RandomStoriesTests.Dice(state: number)
      var keeper = playing(channel)
      var told: [String] = []
      for _ in 0..<30 {
        switch Int.random(in: 0...5, using: &dice) {
        case 0:
          let target = Int64.random(in: 0...130_000, using: &dice)
          keeper.seekTaken(toMs: target)
          told.append("seek \(target)")
        case 1:
          keeper.seekTaken(toMs: nil)
          told.append("seek to the edge")
        case 2:
          keeper.seekLanded()
          told.append("landed")
        case 3:
          keeper.loadBegan()
          told.append("load")
        case 4:
          keeper.loadIsThrough()
          told.append("through")
        default: break
        }
        var said = channel
        said.positionMs = .random(in: 40_000...100_000, using: &dice)
        said.liveOffsetMs = 100_000 - said.positionMs
        said.atLiveEdge = said.positionMs >= 90_000
        if keeper.isLoading, .random(using: &dice) { said = nothingKnown }
        told.append("\(said.isSeekable ? "at \(said.positionMs)" : "nothing")")
        let shown = keeper.show(said)
        let right = max(100_000 - shown.positionMs, 0)
        guard shown.liveOffsetMs == right, shown.atLiveEdge == (right <= 10_000) else {
          return XCTFail("\(number): \(shown.positionMs) and \(shown.liveOffsetMs ?? -1) after \(told)")
        }
      }
    }
  }

  /// The other engine has a clock of its own: nobody knows how far behind its zero is.
  func testAnotherClockHasNoOffsetYet() {
    var keeper = playing(channel)
    keeper.loadBegan(atMs: 0)
    XCTAssertNil(keeper.show(nothingKnown).liveOffsetMs)
  }

  func testWhileASourceOpensItsStartIsThePosition() {
    var keeper = SnapshotKeeper(startMs: 420_000)
    let shown = keeper.show(SkySnapshot(state: .opening))
    XCTAssertEqual(shown, SkySnapshot(state: .opening, positionMs: 420_000, bufferedMs: 420_000))

    keeper.seekTaken(toMs: 600_000)
    let sought = keeper.show(SkySnapshot(state: .opening))
    XCTAssertEqual(sought.positionMs, 600_000)
    XCTAssertEqual(sought.state, .opening, "it has shown nothing yet")
  }

  /// What the engine finds out early in a first load is no secret.
  func testAFirstLoadShowsALengthAsSoonAsItIsKnown() {
    var keeper = SnapshotKeeper(startMs: nil)
    XCTAssertEqual(keeper.show(SkySnapshot(state: .opening, durationMs: 5000)).durationMs, 5000)
  }

  func testANewOpenKnowsNothingOfTheOldSource() {
    var keeper = playing(film)
    keeper.seekTaken(toMs: 3_000_000)
    keeper = SnapshotKeeper(startMs: nil)
    XCTAssertEqual(keeper.show(SkySnapshot(state: .opening)), SkySnapshot(state: .opening))
    XCTAssertFalse(keeper.isSeeking)
  }

  func testAFailureInTheMiddleOfAReloadKeepsPlaceAndLength() {
    var keeper = playing(film)
    keeper.loadBegan()
    let failed = keeper.show(SkySnapshot(state: .failed))
    XCTAssertEqual(failed.state, .failed)
    XCTAssertEqual(failed.positionMs, 1_800_000, "the next mirror goes on from here")
    XCTAssertEqual(failed.durationMs, 7_200_000)
    XCTAssertFalse(failed.isSeekable)
    XCTAssertFalse(failed.playing)
  }

  func testAnEndCanNotBeSoughtFrom() {
    var keeper = playing(film)
    var last = film
    last.positionMs = 7_199_500
    _ = keeper.show(last)
    let ended = keeper.show(SkySnapshot(state: .ended, playing: true, isSeekable: true))
    XCTAssertEqual(ended.state, .ended)
    XCTAssertEqual(ended.positionMs, 7_199_500, "mpv has no clock left by then")
    XCTAssertEqual(ended.durationMs, 7_200_000)
    XCTAssertFalse(ended.isSeekable)
    XCTAssertFalse(ended.playing)
  }

  /// An end is final here, so a seek that crossed it never lands.
  func testAnEndOrAFailureIsNotHiddenByASeekThatWaits() {
    for state in [SkyPlaybackState.ended, .failed] {
      var keeper = playing(film)
      keeper.seekTaken(toMs: 60_000)
      let shown = keeper.show(SkySnapshot(state: state))
      XCTAssertEqual(shown.state, state)
      XCTAssertFalse(shown.isSeekable)
    }
  }

  func testTheClockRunsOnlyWhileItIsReady() {
    var keeper = playing(film)
    for state in SkyPlaybackState.allCases where state != .idle {
      var snapshot = film
      snapshot.state = state
      XCTAssertEqual(keeper.show(snapshot).playing, state == .ready, "\(state)")
    }
  }
}
