import XCTest

@testable import SkyPlayerCore

final class LiveProofTests: XCTestCase {
  /// Looks four times a second from `from` on, for `seconds`. `end`: where the stream ends by then. The answer: when it
  /// was called live for the first time.
  private func watch(
    _ proof: inout LiveProof, from: Double = 0, for seconds: Double, segment: Double? = nil, _ end: (Double) -> Double?
  ) -> Double? {
    for now in stride(from: from, through: from + seconds, by: 0.25) {
      proof.look(at: end(now).map { LiveProof.Doubt(end: $0, segment: segment) }, now: now)
      if proof.isLive { return now }
    }
    return nil
  }

  func testAChannelIsFoundOutByItsPace() throws {
    for segment in [2.0, 4, 6, 10] {
      for before in [0.0, 1, 5] {
        var proof = LiveProof()
        let found = watch(&proof, for: 130, segment: segment) {
          30 + (($0 + before) / segment).rounded(.down) * segment
        }
        XCTAssertLessThanOrEqual(try XCTUnwrap(found, "\(segment)"), max(60, 10 * segment) + 2 * segment, "\(segment)")
        XCTAssertNil(proof.length)
      }
    }
  }

  func testAKnownFilmIsNoneByItsPaceButOneThatIsCertain() {
    for segment in [2.0, 6] {
      var film = LiveProof(isKnownFilm: true)
      XCTAssertNil(watch(&film, for: 900, segment: segment) { 30 + ($0 / segment).rounded(.down) * segment })
      XCTAssertNil(film.length)
      // Its maker is done.
      XCTAssertNil(watch(&film, from: 900.25, for: 60, segment: segment) { _ in 930 })
      XCTAssertEqual(film.length, 930)
      film.isCertain()
      XCTAssertTrue(film.isLive)
    }
  }

  /// A playlist of segments that are shorter than it says, by an answer now and then: one more is there, or two.
  func testAChannelIsFoundOutWhereItsSegmentsAreShorterThanItSays() throws {
    for (segment, target) in [(4.0, 6.0), (5, 6), (4, 10), (8, 10), (9, 12), (5.76, 6)] {
      for before in [0.0, 1, 3.5] {
        var (proof, playlist) = (LiveProof(), Playlist(segment: segment, target: target, before: before))
        let found = watch(&proof, for: 240, segment: target) { playlist.end(at: $0) }
        XCTAssertNotNil(found, "\(segment) of \(target)")
      }
    }
  }

  /// One segment for each answer, and only at times two: at first it looks like a channel.
  func testAFilmThatIsMadeALittleFasterThanItPlaysIsNone() {
    for pace in [0.8, 1.2, 1.3, 1.5, 2] {
      for (segment, target) in [(6.0, 6.0), (4, 6), (2, 2), (10, 10)] {
        for before in [0.0, 1, 3.5] {
          var (proof, playlist) = (LiveProof(), Playlist(segment: segment, target: target, before: before, pace: pace))
          XCTAssertNil(
            watch(&proof, for: 600, segment: target) { playlist.end(at: $0) }, "\(segment) of \(target), \(pace)")
        }
      }
    }
  }

  /// A server begins with what it has of the last seconds.
  func testAChannelInOnePieceIsFoundOutBehindItsFirstRush() throws {
    var proof = LiveProof()
    let found = watch(&proof, for: 90) { $0 < 1 ? $0 * 12 : 12 + $0 }
    XCTAssertEqual(try XCTUnwrap(found), 62, accuracy: 1)
  }

  func testAFilmThatComesAsFastAsItCanIsNone() {
    for pace in [0.0, 0.3, 0.8, 1.2, 3, 20] {
      var proof = LiveProof()
      XCTAssertNil(watch(&proof, for: 600) { 10 + $0 * pace }, "\(pace)")
      XCTAssertNil(proof.length, "nobody lists it")
    }
  }

  /// Parts of six seconds, and three of them in the time of one.
  func testAFilmThatIsStillBeingMadeIsNone() {
    var proof = LiveProof()
    XCTAssertNil(watch(&proof, for: 300, segment: 6) { 60 + ($0 / 2).rounded(.down) * 6 })
    XCTAssertNil(proof.length)
    XCTAssertNil(watch(&proof, from: 300.25, for: 20, segment: 6) { _ in 960 })
    XCTAssertEqual(proof.length, 960, "it is made")
  }

  func testAPlaylistThatStandsStillIsAFilms() {
    var proof = LiveProof()
    XCTAssertNil(watch(&proof, for: 17, segment: 6) { _ in 90 })
    XCTAssertNil(proof.length, "the next segment may be late")
    XCTAssertNil(watch(&proof, from: 17.25, for: 1, segment: 6) { _ in 90 })
    XCTAssertEqual(proof.length, 90)
    // Its encoder was only away.
    XCTAssertNotNil(watch(&proof, from: 20, for: 90, segment: 6) { 96 + (($0 - 20) / 6).rounded(.down) * 6 })
    XCTAssertNil(proof.length)
  }

  /// In a pause nobody reads the playlist, and an engine's reader stands when it has enough.
  func testWhatNobodySeesCountsForNothing() {
    var proof = LiveProof()
    XCTAssertNil(watch(&proof, for: 50, segment: 2) { 30 + ($0 / 2).rounded(.down) * 2 })
    XCTAssertNil(watch(&proof, from: 50.25, for: 60) { _ in nil })
    XCTAssertNil(proof.length)
    XCTAssertNil(watch(&proof, from: 111, for: 50, segment: 2) { 141 + (($0 - 111) / 2).rounded(.down) * 2 })
  }

  /// A film has scenes that need much and scenes that need little, so over a line that is a little faster than it, it
  /// keeps pace with the time for half a minute here and there.
  func testAnUnevenFilmOverALineThatIsHardlyFasterIsNone() {
    for (quiet, loud) in [(1.6, 0.9), (2.5, 1.0), (3, 0.7)] {
      var (proof, end) = (LiveProof(), 5.0)
      let found = watch(&proof, for: 900) {
        end += 0.25 * (Int($0 / 45) % 2 == 0 ? quiet : loud)
        return end
      }
      XCTAssertNil(found, "\(quiet) and \(loud)")
    }
  }

  /// It is ahead of the time by more than any channel has to give, and from there on it waits for its viewer, for as
  /// long as the film goes.
  func testWhatHasRunAheadIsNoChannel() {
    for (ahead, segment) in [(30.0, 0.0), (120, 0), (120, 6), (180, 6)] {
      var proof = LiveProof()
      let end = { (now: Double) in
        let end = 10 + min(now * 2.5, now + ahead)
        return segment > 0 ? (end / segment).rounded(.down) * segment : end
      }
      XCTAssertNil(watch(&proof, for: 900, segment: segment > 0 ? segment : nil, end), "\(ahead), \(segment)")
      // Another load finds only the part that keeps pace.
      proof.loadBegan()
      XCTAssertNil(watch(&proof, from: 901, for: 900, segment: segment > 0 ? segment : nil, end))
    }
  }

  /// Its server has kept what came meanwhile, and sends all of it at once, or in a rush.
  func testAChannelBehindAGapIsStillOne() {
    for (gap, rush) in [(40.0, 1.0), (40, 5), (90, 10)] {
      var proof = LiveProof()
      let found = watch(&proof, for: 600) { now in
        now < 30 ? now : now < 30 + gap ? 30 : min(30 + (now - 30 - gap) * (gap / rush + 1), now)
      }
      XCTAssertNotNil(found, "\(gap), \(rush)")
    }
  }

  /// Each load has a clock of its own, and may find more there, or less.
  func testAnotherLoadIsNoStep() {
    var proof = LiveProof()
    for load in 0..<8 {
      let from = Double(load) * 41
      XCTAssertNil(watch(&proof, from: from, for: 40, segment: 6) { _ in 90 + from })
      XCTAssertEqual(proof.length, 90 + from)
      proof.loadBegan()
      XCTAssertEqual(proof.length, 90 + from, "it is what it was")
    }
    // The other engine reads it from the viewer's place on.
    XCTAssertNil(watch(&proof, from: 400, for: 20) { min(200 + $0 - 400, 215) })
    XCTAssertEqual(proof.length, 377)
  }

  func testWhatIsKnownIsKnown() {
    var proof = LiveProof(isLive: true)
    proof.look(at: nil, now: 0)
    XCTAssertTrue(proof.isLive)
    proof = LiveProof()
    proof.isCertain()
    XCTAssertTrue(proof.isLive)
  }
}

/// As a player sees it that asks again a target duration after an answer with news, and half of one after one without.
private struct Playlist {
  let segment: Double
  let target: Double
  let before: Double
  var pace = 1.0
  private var known = 0.0
  private var next = 0.0

  init(segment: Double, target: Double, before: Double, pace: Double = 1) {
    (self.segment, self.target, self.before, self.pace) = (segment, target, before, pace)
  }

  mutating func end(at now: Double) -> Double {
    guard now >= next else { return known }
    let end = 60 + ((now * pace + before) / segment).rounded(.down) * segment
    next = now + (end > known ? target : target / 2)
    known = end
    return end
  }
}

/// What Dart hears of it.
@MainActor
final class LiveWhenSureTests: XCTestCase {
  /// Six seconds are a segment, and `made` of them are listed.
  private func lists(_ made: Int, on engine: ScriptedBackend) {
    engine.window = 0...Double(made * 6 - 18)
    engine.doubt = LiveProof.Doubt(end: Double(made * 6), segment: 6, isListed: true)
  }

  /// `isKnown`: the engine has no doubt from its first word on, as with a playlist that has moved on.
  private func open(_ rig: PlayerRig, hint: Bool? = nil, isKnown: Bool = false) -> DarwinPlayer {
    let player = rig.player()
    rig.aether.route = .aetherBypass
    rig.aether.isLive = true
    lists(8, on: rig.aether)
    if isKnown { rig.aether.doubt = nil }
    var request = SkyOpenRequest.hls()
    request.source.isLiveHint = hint
    rig.open(player, request)
    rig.aether.comeUp(at: 30)
    return player
  }

  func testAChannelIsCalledLiveOnceThatIsSure() throws {
    let rig = PlayerRig()
    let player = open(rig)
    rig.run(3)
    player.seekToLiveEdge()
    XCTAssertEqual(rig.aether.seeks.count, 0, "whether it has one, nobody knows yet")
    for made in 9..<22 {
      rig.run(6)
      lists(made, on: rig.aether)
      rig.aether.goOn()
    }
    let all = rig.outbox.snapshots()
    let first = try XCTUnwrap(all.firstIndex(where: \.isLive))
    for it in all[..<first] {
      XCTAssertEqual([it.durationMs, it.liveOffsetMs], [0, nil])
      XCTAssertFalse(it.atLiveEdge)
      XCTAssertEqual(it.isSeekable, it.seekableEndMs != nil)
    }
    // From the same moment, or the bar would jump twice.
    XCTAssertTrue(all[first...].allSatisfy { $0.isLive && $0.isSeekable && $0.seekableEndMs != nil })
    XCTAssertGreaterThan(all[first].positionMs, 40_000)
  }

  /// By the app's steps and by the system's, and both stay in what there is.
  func testAFilmInTheMakingGoesBackAndForward() {
    let rig = PlayerRig()
    let player = open(rig)
    lists(20, on: rig.aether)
    rig.run(2)
    let now = rig.outbox.last
    XCTAssertEqual([now.durationMs, now.seekableStartMs, now.seekableEndMs], [0, 0, 102_000])
    XCTAssertTrue(now.isSeekable && !now.isLive)
    player.seek(toMs: 10_000, keyframe: false, seekId: 1)
    rig.aether.land()
    player.seek(toMs: 3_600_000, keyframe: false, seekId: 2)
    XCTAssertEqual(rig.aether.seeks.map(\.place), [10_000, 102_000])
    XCTAssertEqual(rig.outbox.last.positionMs, 102_000)
    rig.aether.land()
    rig.run(2)
    XCTAssertGreaterThan(rig.outbox.last.positionMs, 102_000)
    player.seek(toMs: 113_000, keyframe: false, seekId: 3)
    rig.run(1)
    XCTAssertEqual(rig.aether.seeks.count, 2, "that would lead back")
    XCTAssertEqual(rig.outbox.lastSeekId, 3, "Dart would show its target for good")
    rig.aether.press(.skip(seconds: -10))
    XCTAssertEqual(rig.aether.seeks.count, 3)
    XCTAssertEqual(rig.outbox.last.positionMs, 94_500, accuracy: 1_500)
    rig.aether.land()
    rig.aether.press(.seek(toMs: 3_600_000))
    XCTAssertEqual(rig.aether.seeks.last?.place, 102_000)
    XCTAssertTrue(rig.outbox.snapshots().allSatisfy { !$0.isLive && $0.durationMs == 0 })
  }

  /// The other engine has no window, only what it holds. A channel there can't be gone back in.
  func testWhatAnEngineHoldsIsEnoughToGoBackIn() {
    let rig = PlayerRig()
    let player = open(rig)
    (rig.aether.window, rig.aether.held) = (nil, 10...70)
    rig.aether.doubt = LiveProof.Doubt(end: 73, isListed: false)
    rig.run(2)
    let now = rig.outbox.last
    XCTAssertEqual([now.durationMs, now.seekableStartMs, now.seekableEndMs], [0, 10_000, 70_000])
    XCTAssertTrue(now.isSeekable && !now.isLive)
    player.seek(toMs: 0, keyframe: false, seekId: 1)
    rig.aether.land()
    player.seek(toMs: 90_000, keyframe: false, seekId: 2)
    rig.aether.land()
    XCTAssertEqual(rig.aether.seeks.map(\.place), [10_000, 70_000])
    rig.aether.doubt = nil
    rig.run(2)
    XCTAssertTrue(rig.outbox.last.isLive)
    XCTAssertFalse(rig.outbox.last.isSeekable)
    XCTAssertNil(rig.outbox.last.seekableEndMs)
  }

  func testAFilmWithoutItsLastLineIsNeverLive() {
    let rig = PlayerRig()
    let player = open(rig)
    rig.run(16)
    XCTAssertEqual(rig.outbox.last.durationMs, 0, "the next segment may be late")
    rig.run(4)
    rig.aether.goOn()
    XCTAssertEqual(rig.outbox.last.durationMs, 48_000)
    XCTAssertTrue(rig.outbox.last.isSeekable)
    player.seek(toMs: 10_000, keyframe: false, seekId: 1)
    XCTAssertEqual(rig.aether.seeks.map(\.place), [10_000])
    rig.aether.land()
    rig.run(10)
    XCTAssertTrue(rig.outbox.snapshots().allSatisfy { !$0.isLive && ($0.seekableEndMs == nil) == ($0.durationMs > 0 || !$0.isSeekable) })
  }

  /// Nobody says that nothing comes any more, and the next episode waits for a word: so the engine asks its server.
  func testSuchAFilmHasAnEnd() {
    let rig = PlayerRig()
    _ = open(rig)
    rig.run(17.5)
    rig.aether.stall()
    rig.run(0.25)
    XCTAssertFalse(rig.aether.looks.contains(where: \.isAtItsListsEnd), "the next segment may be late")
    rig.run(1)
    XCTAssertEqual(rig.aether.looks.last?.isAtItsListsEnd, true)
    XCTAssertEqual(rig.aether.looks.last?.duration, 48)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.aether.end()
    XCTAssertEqual(rig.outbox.last.state, .ended)
    XCTAssertEqual(rig.outbox.last.durationMs, 48_000)
    XCTAssertFalse(rig.outbox.last.isLive)
    XCTAssertEqual(rig.aether.loads.count, 1)
  }

  /// The last hundredth of a long film counts as its end, and there AVPlayer stands for a moment behind a skip back. The
  /// server would say that nothing more comes, and the film would be over.
  func testWhoSkipsBackFromThereIsNotAtTheEnd() {
    let rig = PlayerRig()
    _ = open(rig)
    lists(450, on: rig.aether)
    rig.aether.jump(to: 2681)
    rig.run(17.5)
    rig.aether.stall()
    rig.run(2)
    XCTAssertEqual(rig.aether.looks.last?.isAtItsListsEnd, true)
    rig.aether.jump(to: 2688)
    rig.run(1)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    XCTAssertEqual(rig.aether.looks.last?.isAtItsListsEnd, false)
  }

  /// Nobody asks the server about it there. So it is loaded again, as anywhere else in the film.
  func testAFilmThatStandsCloseToItsEndIsLoadedAgain() {
    let rig = PlayerRig()
    _ = open(rig)
    lists(450, on: rig.aether)
    rig.aether.jump(to: 2681)
    rig.run(17.5)
    rig.aether.stall()
    rig.aether.jump(to: 2695)
    rig.run(12)
    XCTAssertEqual(rig.aether.loads.count, 1)
    rig.run(6)
    XCTAssertEqual(rig.aether.loads.count, 2)
  }

  /// Segments of ten seconds, and opened right before the end: only after half a minute it is known for the end.
  func testWhileItWaitsThereNobodyLoadsItAnew() {
    let rig = PlayerRig()
    _ = open(rig)
    rig.aether.doubt?.segment = 10
    rig.run(16)
    rig.aether.stall()
    rig.run(12)
    XCTAssertEqual(rig.outbox.last.durationMs, 0)
    rig.run(4)
    XCTAssertEqual(rig.aether.looks.last?.isAtItsListsEnd, true)
    XCTAssertEqual(rig.aether.loads.count, 1)
    // It was a gap.
    lists(9, on: rig.aether)
    rig.aether.goOn()
    XCTAssertEqual(rig.outbox.last.durationMs, 0)
    rig.run(1)
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.aether.looks.last?.isAtItsListsEnd, false)
  }

  /// mpv says no more than how far it has read. Where it stands there, nothing comes.
  func testWhereNobodyFindsItOutASilenceCounts() {
    let rig = PlayerRig()
    _ = open(rig)
    rig.aether.doubt = LiveProof.Doubt(end: 40, isListed: true)
    rig.run(10)
    rig.aether.stall()
    rig.run(17)
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertEqual(Double(rig.aether.loads.last?.request.startMs ?? 0) / 1000, 40, accuracy: 0.5)
  }

  /// Nobody can read a playlist then.
  func testWithoutANetworkNothingIsItsEnd() {
    let rig = PlayerRig()
    _ = open(rig)
    rig.clock.hasNetwork = false
    rig.run(16.5)
    rig.aether.stall()
    rig.run(12)
    XCTAssertFalse(rig.aether.looks.contains(where: \.isAtItsListsEnd))
    XCTAssertNotEqual(rig.outbox.last.state, .ended)
  }

  /// At the live edge the viewer would lose the film.
  func testSuchAFilmKeepsItsPlace() {
    // Before anybody knows its length, and after that.
    for seconds in [5.0, 20] {
      let rig = PlayerRig()
      _ = open(rig)
      lists(100, on: rig.aether)
      rig.run(seconds)
      rig.aether.fail(FailureMapper.lostConnection)
      rig.run(2)
      XCTAssertEqual(rig.aether.loads.count, 2)
      // The last look at it is a second old at most.
      let start = Double(rig.aether.loads.last?.request.startMs ?? 0) / 1000
      XCTAssertEqual(start, 29.5 + seconds, accuracy: 0.5)
      XCTAssertEqual(Double(rig.outbox.last.positionMs) / 1000, start, accuracy: 0.01)
      rig.aether.comeUp(at: start)
      rig.run(1)
      XCTAssertEqual(rig.aether.seeks.count, 0)
      XCTAssertEqual(rig.outbox.last.durationMs, seconds > 18 ? 600_000 : 0)
    }
  }

  /// The newest segment isn't up yet, and nobody knows whether this is a channel.
  func testARefusedSegmentHasThreeTries() {
    let rig = PlayerRig()
    _ = open(rig)
    rig.run(5)
    for tries in 1...3 {
      rig.aether.fail(FailureMapper.http(404))
      rig.run(3)
      XCTAssertEqual(rig.aether.loads.count, tries + 1)
      XCTAssertNotEqual(rig.outbox.last.state, .failed)
      // It has its list again, and stands before that segment.
      rig.aether.comeUp()
      rig.aether.stall()
    }
    rig.aether.goOn()
    rig.run(3)
    XCTAssertEqual(rig.outbox.last.state, .ready)
  }

  /// The other engine begins it near its end where nobody says a place.
  func testTheOtherEngineHearsOfTheBeginning() {
    for (hint, start) in [(Bool?.none, Int64?.some(0)), (true, nil)] {
      let rig = PlayerRig()
      let player = rig.player()
      var request = SkyOpenRequest.hls()
      request.source.isLiveHint = hint
      rig.aether.isLive = hint == true
      rig.open(player, request)
      XCTAssertNil(rig.aether.loads.last?.request.startMs)
      if hint == true { rig.aether.comeUp(at: 0) }
      rig.aether.fail(FailureMapper.notForAVPlayer)
      rig.run(1)
      XCTAssertEqual(rig.mpv.loads.count, 1)
      XCTAssertEqual(rig.mpv.loads.last?.request.startMs, start)
    }
  }

  func testAStallLeadsToNoEdge() {
    let rig = PlayerRig()
    _ = open(rig)
    lists(100, on: rig.aether)
    rig.run(20)
    XCTAssertEqual(rig.outbox.last.durationMs, 600_000)
    rig.aether.stall()
    rig.run(14)
    XCTAssertEqual(rig.aether.loads.count, 1, "a slow server has as much time as in any film")
    rig.run(4)
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertEqual(rig.aether.seeks.count, 0)
    XCTAssertEqual(Double(rig.aether.loads.last?.request.startMs ?? 0) / 1000, 50, accuracy: 0.5)
  }

  /// Its places are the same in every load. The time between two loads is no step of a channel.
  func testManyNewLoadsMakeNoChannel() {
    let rig = PlayerRig()
    _ = open(rig)
    lists(100, on: rig.aether)
    for _ in 0..<12 {
      rig.run(16)
      rig.aether.fail(FailureMapper.lostConnection)
      rig.run(2)
      rig.aether.comeUp()
    }
    XCTAssertEqual(rig.outbox.last.durationMs, 0, "no load was long enough to know it")
    rig.run(20)
    XCTAssertTrue(rig.outbox.snapshots().allSatisfy { !$0.isLive })
    XCTAssertEqual(rig.outbox.last.durationMs, 600_000)
    XCTAssertGreaterThan(rig.outbox.last.positionMs, 200_000)
  }

  /// A channel has no places that anybody could come back to.
  func testAChannelComesBackAtItsEdge() {
    let rig = PlayerRig()
    _ = open(rig, isKnown: true)
    rig.run(20)
    rig.aether.fail(FailureMapper.lostConnection)
    rig.run(2)
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertNil(rig.aether.loads.last?.request.startMs)
    lists(12, on: rig.aether)
    rig.aether.comeUp(at: 52)
    rig.run(1)
    XCTAssertTrue(rig.outbox.last.isLive)
    XCTAssertEqual(rig.outbox.last.positionMs, 53_000, accuracy: 1000)
  }

  /// It began where a film does. As soon as its playlist has let go of its first segments that is far from where a
  /// channel plays.
  func testAChannelThatHasMovedOnGoesToItsEdgeOnce() {
    let rig = PlayerRig()
    _ = open(rig)
    rig.run(5)
    XCTAssertFalse(rig.outbox.snapshots().contains(where: \.isLive))
    isFoundOut(rig)
    rig.run(1)
    XCTAssertEqual(rig.aether.seeks.map(\.place), [nil])
    rig.aether.land()
    rig.run(30)
    XCTAssertTrue(rig.outbox.last.isLive)
    XCTAssertEqual(rig.aether.seeks.count, 1)
    XCTAssertEqual(rig.aether.loads.count, 1)
  }

  /// Nobody takes the viewer away from what they look at, or are on their way to.
  func testItStaysWhereTheViewerHasStoppedIt() {
    for isPaused in [true, false] {
      let rig = PlayerRig()
      let player = open(rig)
      rig.run(20)
      if isPaused { player.pause() } else { player.seek(toMs: 10_000, keyframe: false, seekId: 1) }
      let seeks = rig.aether.seeks.count
      isFoundOut(rig)
      rig.run(1)
      rig.aether.land()
      rig.run(5)
      XCTAssertEqual(rig.aether.seeks.count, seeks, isPaused ? "in a pause" : "on its way")
      XCTAssertTrue(rig.outbox.last.isLive)
      // Nor later, when it plays again.
      player.play()
      rig.run(5)
      XCTAssertEqual(rig.aether.seeks.count, seeks)
    }
  }

  /// Nobody has paused it while the app is away, or for a call.
  func testItLeavesForItsEdgeAfterACallAndAtTheReturn() {
    for isCall in [true, false] {
      let rig = PlayerRig(platform: .iOS)
      _ = open(rig)
      rig.run(5)
      if isCall { rig.registry.hear(.callBegins) } else { rig.registry.appIsAway() }
      isFoundOut(rig)
      rig.run(1)
      XCTAssertEqual(rig.aether.seeks.count, 0, "\(isCall)")
      if isCall { rig.registry.hear(.callEnds(mayPlay: true)) } else { rig.registry.appIsBack() }
      rig.run(1)
      XCTAssertEqual(rig.aether.seeks.map(\.place), [nil], "\(isCall)")
    }
  }

  /// The engine knows it, and the stream has let go of the place where it began.
  private func isFoundOut(_ rig: PlayerRig) {
    (rig.aether.doubt, rig.aether.isFarFromItsEdge) = (nil, true)
    rig.aether.goOn()
  }

  /// It was found out before its first picture, or by its pace alone.
  func testItLeavesForItsEdgeHoweverItWasFoundOut() {
    let early = PlayerRig()
    early.aether.isFarFromItsEdge = true
    _ = open(early, isKnown: true)
    early.run(1)
    XCTAssertEqual(early.aether.seeks.map(\.place), [nil])

    let late = PlayerRig()
    _ = open(late)
    late.aether.isFarFromItsEdge = true
    for made in 8..<30 {
      lists(made, on: late.aether)
      late.run(6)
      let isLive = late.outbox.last.isLive
      XCTAssertEqual(late.aether.seeks.map(\.place), isLive ? [nil] : [], "\(made)")
      if isLive { return }
    }
    XCTFail("nobody has found it out")
  }

  /// A channel that nothing has moved from its place, and one that is where it should be, stay there.
  func testItStaysWhereItIsAtItsEdge() {
    for isThere in [true, false] {
      let rig = PlayerRig()
      _ = open(rig)
      rig.run(5)
      (rig.aether.doubt, rig.aether.isFarFromItsEdge) = (nil, isThere)
      if isThere {
        var timeline = LiveTimeline()
        timeline.see(time: 35, window: 0...36, now: rig.clock.now)
        rig.aether.timeline = timeline
      }
      rig.aether.goOn()
      rig.run(1)
      XCTAssertTrue(rig.outbox.last.isLive)
      if isThere { XCTAssertTrue(rig.outbox.last.atLiveEdge) }
      XCTAssertEqual(rig.aether.seeks.count, 0, "\(isThere)")
    }
  }

  /// In a pause AVPlayer reads no playlist: it stands, whatever the channel does.
  func testAPauseSaysNothing() {
    let rig = PlayerRig()
    let player = open(rig)
    player.pause()
    rig.run(120)
    XCTAssertEqual(rig.outbox.last.durationMs, 0)
    player.play()
    rig.run(10)
    XCTAssertEqual(rig.outbox.last.durationMs, 0)
  }

  func testWhereTheAppOrTheEngineKnowsItItIsSaidAtOnce() {
    for (hint, isKnown) in [(true, false), (nil, true)] {
      let rig = PlayerRig()
      _ = open(rig, hint: hint, isKnown: isKnown)
      XCTAssertEqual(rig.outbox.last.state, .ready)
      XCTAssertTrue(rig.outbox.last.isLive)
    }
  }

  /// It is opened again behind a cut, on another clock, and is what it was.
  func testWhatWasSureStaysSo() {
    let rig = PlayerRig()
    _ = open(rig)
    rig.aether.doubt = nil
    rig.aether.goOn()
    lists(8, on: rig.aether)
    rig.outbox.forget()
    rig.aether.fail(FailureMapper.lostConnection)
    rig.run(2)
    rig.aether.comeUp(at: 30)
    rig.run(5)
    XCTAssertTrue(rig.outbox.snapshots().allSatisfy(\.isLive))
  }

  /// A pack of files would only make noise on the other engine too.
  func testWhereThereIsNoFilmNobodyElseTries() {
    for (finding, loads) in [(FailureMapper.noFilm, 0), (FailureMapper.noLength, 1)] {
      let rig = PlayerRig()
      let player = rig.player()
      rig.open(player, .film())
      rig.aether.fail(finding)
      rig.run(1)
      XCTAssertEqual(rig.mpv.loads.count, loads, finding.failure.message)
      XCTAssertEqual(rig.outbox.last.state, loads == 0 ? .failed : .opening, finding.failure.message)
    }
  }
}
