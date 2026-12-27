import XCTest

@testable import SkyPlayerCore

/// What `DarwinPlayer` does when something breaks. `RecoveryStoriesTests` has the long stories, with engines that behave
/// like the real ones; here it is told word by word what happens.
@MainActor
final class PlayerOutageTests: XCTestCase {
  private let lost = FailureMapper.lostConnection
  private let noDecoder = FailureMapper.aether(kind: "softwarePipelineFailed")
  private let english = SkyTrack(type: .audio, id: "a:1", label: "English", language: "eng", selected: true)
  private let hindi = SkyTrack(type: .audio, id: "a:2", label: "Hindi", language: "hin")

  /// A film that has played for a hundred seconds, and Dart knows it: once an engine has failed, nobody asks it where
  /// it was.
  private func film(_ rig: PlayerRig) -> DarwinPlayer {
    let player = rig.player()
    rig.aether.route = .aetherLoopback
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.run(100)
    rig.aether.goOn()
    rig.outbox.forget()
    rig.aether.forget()
    return player
  }

  /// A channel on AVPlayer's own route, at 90 s of a window of 100.
  private func channel(_ rig: PlayerRig) -> DarwinPlayer {
    let player = rig.player()
    rig.aether.route = .aetherBypass
    rig.aether.isLive = true
    rig.aether.window = 0...100
    rig.open(player, .hls())
    rig.aether.comeUp(at: 90)
    rig.outbox.forget()
    rig.aether.forget()
    return player
  }

  private func goAway(_ engine: ScriptedBackend) {
    engine.atLoad = { [unowned engine, lost] in engine.fail(lost) }
  }

  // MARK: a part that is missing

  func testAFilmFailsWhereItsPartIsMissing() {
    for (status, kind) in [(404, SkyFailureKind.network), (410, .expired)] {
      let rig = PlayerRig()
      _ = film(rig)
      // AVPlayer has gone back by a part, and is still at it.
      rig.aether.fail(FailureMapper.http(status), at: 106)
      XCTAssertEqual(rig.outbox.last.state, .failed, "\(status)")
      XCTAssertEqual(rig.outbox.last.positionMs, 106_000, "\(status)")
      XCTAssertEqual(rig.outbox.failures().map(\.kind), [kind], "\(status)")
      XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [false], "\(status)")
      XCTAssertEqual(rig.outbox.failures().map(\.httpStatus), [status], "\(status)")
      XCTAssertEqual(rig.mpv.loads.count, 0, "\(status)")
      XCTAssertEqual(rig.aether.loads.count, 1, "\(status): the app opens it anew, not the engine")
      rig.check()
    }
  }

  func testAFilmWhoseLastPartIsMissingIsOver() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.fail(FailureMapper.http(404), at: rig.aether.length - 10)
    XCTAssertEqual(rig.outbox.last.state, .ended)
    XCTAssertEqual(rig.outbox.failures(), [])
    rig.check()
  }

  // MARK: a server that sends a film only from its start

  func testAFilmThatOnlyComesFromItsStartIsGivenUpWhereItBreaksOff() {
    let rig = PlayerRig()
    rig.aether.comesFromItsStart = true
    _ = film(rig)
    rig.aether.atLoad = { [unowned engine = rig.aether] in engine.fail(FailureMapper.wholeFileOnly) }
    rig.aether.fail(lost)
    XCTAssertEqual(rig.outbox.failures(), [FailureMapper.wholeFileOnly.failure])
    XCTAssertEqual(rig.outbox.last.state, .failed)
    XCTAssertEqual(rig.outbox.last.positionMs, 100_000)
    XCTAssertEqual(rig.aether.loads.map(\.request.startMs), [nil, 100_000])
    rig.check()
  }

  /// It has sent parts of the film before. Half awake it doesn't, and it may come round.
  func testAServerThatIsHalfAwakeGetsItsMinute() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.atLoad = { [unowned engine = rig.aether] in engine.fail(FailureMapper.wholeFileOnly) }
    rig.aether.fail(lost)
    rig.run(20)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.network], "the port calls the other word a last one")
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.aether.atLoad = {}
    rig.run(6)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.aether.loads.last?.request.startMs, 100_000)
    rig.run(20)
    rig.aether.goOn()

    rig.aether.atLoad = { [unowned engine = rig.aether] in engine.fail(FailureMapper.wholeFileOnly) }
    rig.aether.fail(lost)
    rig.run(61)
    XCTAssertEqual(rig.outbox.failures().last, FailureMapper.wholeFileOnly.failure, "and in the end it is said")
    XCTAssertEqual(rig.outbox.last.state, .failed)
    rig.check()
  }

  /// mpv finds out behind each first picture that an endless file is a channel, and may lose it before that.
  func testAChannelInOneFileIsNeverAskedForAPlace() {
    let rig = PlayerRig()
    rig.aether.route = .aetherSoftware
    rig.open(rig.player(), .film("channel.ts"))
    rig.aether.comeUp(at: 90)
    rig.aether.isLive = true
    rig.aether.goOn()
    rig.aether.atLoad = { [unowned engine = rig.aether] in engine.isLive = false }
    rig.aether.fail(lost)
    rig.aether.comeUp(at: 3)
    rig.aether.fail(lost)
    rig.run(3)
    XCTAssertGreaterThan(rig.aether.loads.count, 2)
    XCTAssertEqual(rig.aether.loads.compactMap(\.request.startMs), [])
  }

  // MARK: the other engine

  func testTheOtherEngineGoesOnAtTheSamePlaceWithAllThatWasChosen() {
    let rig = PlayerRig()
    rig.aether.tracks = [english, hindi]
    let player = film(rig)
    player.selectTrack(.audio, id: "a:2")
    player.change {
      $0.rate = 1.5
      $0.volume = 0.5
    }
    rig.run(10)
    rig.aether.goOn()
    rig.outbox.forget()
    rig.aether.fail(noDecoder)
    XCTAssertEqual(rig.outbox.story, ["buffering", "can mpv", "failed decoder, still trying"])
    XCTAssertEqual(rig.outbox.last.route, .mpv)
    XCTAssertEqual(rig.mpv.loads.count, 1)
    XCTAssertEqual(rig.mpv.loads.last?.request.startMs, 115_000)
    XCTAssertEqual(rig.mpv.loads.last?.picks.audio, .track(hindi))
    XCTAssertEqual(rig.mpv.loads.last?.settings.rate, 1.5)
    XCTAssertEqual(rig.mpv.loads.last?.settings.volume, 0.5)
    XCTAssertEqual([rig.aether.loads.last?.hasPlayed, rig.mpv.loads.last?.hasPlayed], [false, true])
    rig.mpv.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 115_000)
    rig.check()
    XCTAssertEqual(rig.outbox.failures().count, 1)
  }

  func testAPausedFilmStaysPausedOnTheOtherEngineAndNobodyIsTold() {
    let rig = PlayerRig()
    let player = film(rig)
    player.pause()
    rig.aether.fail(noDecoder)
    XCTAssertEqual(rig.mpv.loads.last?.request.autoPlay, false)
    rig.mpv.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertTrue(rig.outbox.last.paused)
    XCTAssertEqual(rig.outbox.failures(), [], "nobody waits")
    rig.check()
  }

  func testWhatBothEnginesRefuseFailsOnce() {
    let rig = PlayerRig()
    rig.open(rig.player(), .film())
    rig.aether.fail(noDecoder)
    XCTAssertEqual(rig.outbox.last.state, .opening)
    rig.mpv.fail(FailureMapper.mpv(-17))
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true, false])
    XCTAssertEqual(rig.outbox.failures().last?.kind, .source)
    XCTAssertEqual(rig.outbox.last.state, .failed)
    XCTAssertEqual([rig.aether.loads.count, rig.mpv.loads.count], [1, 1])
    rig.check()
  }

  func testAFileThatWasTypedAsDashGoesBack() {
    let rig = PlayerRig()
    rig.open(rig.player(), .dash(start: 5000))
    rig.mpv.fail(FailureMapper.mpv(-17))
    XCTAssertEqual(rig.aether.loads.last?.request.startMs, 5000)
    rig.aether.route = .aetherLoopback
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.route, .aetherLoopback)
    XCTAssertEqual(rig.outbox.last.positionMs, 5000)
    rig.check()
  }

  func testTheOtherEngineHasItsOwnTimeForAFirstPicture() {
    let rig = PlayerRig()
    rig.open(rig.player(), .film())
    rig.run(25)
    rig.aether.fail(noDecoder)
    rig.run(28)
    XCTAssertEqual(rig.outbox.last.state, .opening, "it has had 28 s, and the other one 25")
    rig.mpv.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    rig.check()
  }

  func testAnotherEngineThatGetsBytesAndShowsNothingIsEndedWithinTheMinute() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.fail(noDecoder)
    rig.mpv.know()
    for second in 1...70 {
      rig.mpv.bytes += 100_000
      rig.run(1)
      if second == 58 { XCTAssertEqual(rig.outbox.last.state, .buffering) }
    }
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true, false])
    rig.check()
  }

  func testTheOtherEngineGetsWhatIsLeftOfTheMinute() {
    let rig = PlayerRig()
    _ = film(rig)
    goAway(rig.aether)
    rig.aether.fail(lost)
    rig.run(40)
    rig.aether.atLoad = nil
    rig.run(5)
    rig.aether.fail(noDecoder)
    rig.run(10)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.run(8)
    XCTAssertEqual(rig.outbox.last.state, .failed, "a minute and three seconds after it stood still")
    rig.check()
  }

  func testAnEngineThatFailsInTheSameBreathIsOneFailure() {
    let rig = PlayerRig()
    rig.mpv.atLoad = { [unowned rig] in rig.mpv.fail(FailureMapper.mpv(-17)) }
    rig.open(rig.player(), .film())
    rig.aether.fail(noDecoder)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [false], "nobody needs to hear that it tries again")
    XCTAssertEqual(rig.outbox.last.state, .failed)
    rig.check()
  }

  func testAFullDiskMovesAFilmInTheMiddle() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.fail(FailureMapper.aether(kind: "storageExhausted"))
    XCTAssertEqual(rig.mpv.loads.last?.request.startMs, 100_000)
    rig.mpv.comeUp()
    rig.check()
  }

  func testWithoutTheOtherEngineTheFailureStands() {
    let rig = PlayerRig()
    rig.mpv.isMissing = true
    rig.open(rig.player(), .film())
    rig.aether.fail(noDecoder)
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.decoder])
    XCTAssertEqual(rig.outbox.last.state, .failed)
    rig.check()
  }

  // MARK: sound without a picture

  /// The engine has a stream and plays it, and shows nothing.
  private func soundWithoutAPicture(
    _ rig: PlayerRig, start: Int64? = nil, _ change: (ScriptedBackend) -> Void = { _ in }
  ) -> DarwinPlayer {
    let player = rig.player()
    player.change { $0.backgroundPlayback = true }
    rig.aether.route = .aetherBypass
    change(rig.aether)
    rig.open(player, .hls(start: start))
    rig.aether.know()
    rig.aether.playsWithoutAPicture()
    return player
  }

  func testAFilmWithoutAPictureGoesToTheOtherEngine() {
    let rig = PlayerRig()
    _ = soundWithoutAPicture(rig, start: 5000)
    rig.run(11)
    XCTAssertEqual(rig.mpv.loads.count, 0)
    rig.run(3)
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.decoder])
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    XCTAssertEqual(rig.mpv.loads.map(\.request.startMs), [5000], "nobody has seen anything of it yet")
    XCTAssertEqual(rig.aether.phase, .idle, "its sound is gone")
    rig.mpv.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    rig.check()
  }

  /// The engine has loaded it once more, and its picture doesn't come back.
  func testAPictureThatIsLostInTheMiddleGoesOnOnTheOtherEngine() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.beginOwnLoad(at: 100)
    rig.aether.know()
    rig.aether.playsWithoutAPicture()
    rig.aether.stand(at: 100)
    rig.run(14)
    XCTAssertEqual(rig.mpv.loads.map(\.request.startMs), [100_000])
    rig.mpv.comeUp()
    rig.check()
  }

  func testWithoutTheOtherEngineAMissingPictureEndsTheFilm() {
    let rig = PlayerRig()
    rig.mpv.isMissing = true
    _ = soundWithoutAPicture(rig)
    rig.run(14)
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.decoder])
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [false])
    XCTAssertEqual(rig.outbox.last.state, .failed)
    XCTAssertNotEqual(rig.aether.phase, .playing, "its sound is gone")
    rig.check()
  }

  func testAPictureThatNobodyCouldSeeIsNotMissed() {
    let cases: [(name: String, act: (PlayerRig, DarwinPlayer) -> Void)] = [
      ("away", { rig, _ in rig.registry.appIsAway() }), ("no window", { rig, _ in rig.aether.hasWindow = false }),
      ("sound alone", { rig, _ in rig.aether.needsPicture = false }), ("a pause", { _, player in player.pause() }),
      ("it buffers", { rig, _ in rig.aether.stall() }),
      ("a seek", { _, player in player.seek(toMs: 9000, keyframe: false, seekId: 1) }),
    ]
    for (name, act) in cases {
      let rig = PlayerRig(platform: .iOS)
      let player = soundWithoutAPicture(rig)
      rig.run(5)
      act(rig, player)
      // Nothing else ends it either: something comes all the time.
      for _ in 0..<40 {
        rig.aether.bytes += 1
        rig.run(1)
      }
      XCTAssertEqual(rig.outbox.failures(), [], name)
      XCTAssertEqual(rig.mpv.loads.count, 0, name)
    }
  }

  // MARK: a server that is gone

  func testAMirrorThatIsDeadAtTheOpenGetsOneMoreTry() {
    let rig = PlayerRig()
    goAway(rig.aether)
    rig.open(rig.player(), .film(start: 5000))
    XCTAssertEqual(rig.aether.loads.count, 1)
    rig.run(1.1)
    XCTAssertEqual(rig.aether.loads.map(\.request.startMs), [5000, 5000])
    XCTAssertEqual(rig.outbox.states(), [.opening, .failed])
    XCTAssertEqual(rig.outbox.failures(), [lost.failure])
    rig.check()
  }

  func testTwentySecondsWithoutAServerAreToldOnceAndTheFilmGoesOnWhereItWas() {
    let rig = PlayerRig()
    _ = film(rig)
    goAway(rig.aether)
    rig.aether.fail(lost)
    rig.run(20)
    XCTAssertEqual(rig.outbox.states(), [.buffering])
    XCTAssertEqual(rig.outbox.story.prefix(2), ["buffering", "failed network, still trying"])
    XCTAssertEqual(rig.outbox.last.positionMs, 100_000)
    XCTAssertTrue((9...11).contains(rig.aether.loads.count - 1), "\(rig.aether.loads.count - 1) tries")
    rig.aether.atLoad = nil
    rig.run(5)
    XCTAssertEqual(rig.aether.loads.last?.request.startMs, 100_000)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    rig.check()
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
  }

  func testAServerThatStaysAwayIsGivenUpWithinTheMinute() {
    let rig = PlayerRig()
    _ = film(rig)
    goAway(rig.aether)
    rig.aether.fail(lost)
    rig.run(58)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.aether.forget()
    rig.run(4)
    XCTAssertEqual(rig.outbox.story.suffix(2), ["failed", "failed network"])
    XCTAssertEqual(rig.outbox.last.positionMs, 100_000)
    XCTAssertEqual(rig.outbox.last.durationMs, 600_000)
    XCTAssertEqual(rig.aether.asked.last, "pause")
    rig.check()
    XCTAssertEqual(rig.aether.asked.last, "stop")
    XCTAssertEqual(rig.clock.alarms, 0)
  }

  func testAPauseDuringAnOutageHasNoEndAndPlayTriesAtOnce() {
    let rig = PlayerRig()
    let player = film(rig)
    goAway(rig.aether)
    player.pause()
    rig.aether.fail(lost)
    rig.run(700)
    XCTAssertEqual(rig.outbox.failures(), [])
    XCTAssertEqual(rig.clock.alarms, 0, "after ten minutes nobody waits for anything")
    let loads = rig.aether.loads.count
    rig.run(3600)
    XCTAssertEqual(rig.aether.loads.count, loads)
    rig.aether.atLoad = nil
    player.play()
    XCTAssertEqual(rig.aether.loads.count, loads + 1)
    XCTAssertEqual(rig.aether.loads.last?.request.autoPlay, true)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 100_000)
    rig.check()
  }

  /// The picture at the new place, although nobody plays. After ten minutes no try is planned any more.
  func testASeekInAPauseBringsItsPictureOnceTheServerIsBack() {
    for wait in [15.0, 700] {
      let rig = PlayerRig()
      let player = film(rig)
      goAway(rig.aether)
      player.pause()
      rig.aether.fail(lost)
      rig.run(wait)
      rig.aether.atLoad = nil
      let loads = rig.aether.loads.count
      player.seek(toMs: 300_000, keyframe: false, seekId: 1)
      XCTAssertEqual(rig.aether.loads.count, loads + 1, "after \(wait) s")
      XCTAssertEqual(rig.aether.loads.last?.request.startMs, 300_000)
      XCTAssertEqual(rig.aether.loads.last?.request.autoPlay, false)
      rig.aether.comeUp()
      XCTAssertEqual(rig.outbox.last.state, .ready)
      XCTAssertEqual(rig.outbox.last.positionMs, 300_000)
      XCTAssertEqual(rig.outbox.failures(), [])
      rig.check()
    }
  }

  func testWhoeverPlaysOnIsNotLeftToThePausesSlowTimer() {
    let rig = PlayerRig()
    let player = film(rig)
    goAway(rig.aether)
    player.pause()
    rig.aether.fail(lost)
    rig.run(1)
    rig.aether.atLoad = nil
    player.play()
    let looks = rig.aether.looks.count
    rig.run(2)
    XCTAssertEqual(rig.aether.looks.count - looks, 8, "four a second, and the next try had been ten seconds away")
    rig.aether.comeUp()
    rig.check()
  }

  func testPlayOnTheLockScreenDuringAnOutageCountsLikeOurs() {
    let rig = PlayerRig()
    let player = film(rig)
    goAway(rig.aether)
    player.pause()
    rig.aether.fail(lost)
    rig.run(700)
    let loads = rig.aether.loads.count
    rig.aether.atLoad = nil
    rig.aether.say { $0.backend(rig.aether, didPress: .play) }
    XCTAssertEqual(rig.aether.loads.count, loads + 1)
    XCTAssertEqual(rig.aether.loads.last?.request.autoPlay, true)
    rig.aether.comeUp()
    rig.check()
  }

  /// A call, headphones that are pulled out, or the lock screen. Nobody may hear the next load.
  private func pause(_ engine: ScriptedBackend, onTheLockScreen: Bool) {
    if onTheLockScreen { engine.press(.pause) } else { engine.isPausedByTheSystem() }
  }

  func testAPauseFromElsewhereCountsWhileTheEngineBreaksDown() {
    for onTheLockScreen in [true, false] {
      let rig = PlayerRig()
      _ = film(rig)
      rig.aether.breakDown()
      pause(rig.aether, onTheLockScreen: onTheLockScreen)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.aether.fail(lost)
      rig.run(11)
      XCTAssertEqual(rig.aether.loads.map(\.request.autoPlay), [true, false], "\(onTheLockScreen)")
      rig.aether.comeUp()
      XCTAssertTrue(rig.outbox.last.paused)
      rig.check()
    }
  }

  func testAPauseFromElsewhereCountsBetweenTwoTries() {
    for onTheLockScreen in [true, false] {
      let rig = PlayerRig()
      _ = film(rig)
      goAway(rig.aether)
      rig.aether.fail(lost)
      rig.run(0.5)
      pause(rig.aether, onTheLockScreen: onTheLockScreen)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.aether.atLoad = nil
      rig.run(11)
      XCTAssertEqual(rig.aether.loads.last?.request.autoPlay, false, "\(onTheLockScreen)")
      rig.aether.comeUp()
      rig.check()
    }
  }

  func testAPauseFromElsewhereCountsWhileTheEnginesChange() {
    for onTheLockScreen in [true, false] {
      let rig = PlayerRig()
      _ = film(rig)
      rig.aether.stopsAtOnce = false
      rig.aether.fail(noDecoder)
      pause(rig.aether, onTheLockScreen: onTheLockScreen)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.aether.press(.next)
      rig.aether.isDone()
      XCTAssertEqual(rig.mpv.loads.map(\.request.autoPlay), [false], "\(onTheLockScreen)")
      rig.mpv.comeUp()
      XCTAssertTrue(rig.outbox.last.paused)
      XCTAssertEqual(rig.outbox.story.contains("remote next"), true, "its buttons work until then")
      rig.aether.say { _ in XCTFail("nobody listens to it any more") }
      rig.check()
    }
  }

  /// It was given up for its silence, and finds its server again before the next try is due.
  func testAnEngineThatComesBackBetweenTwoTriesIsNotHeard() {
    for isPaused in [true, false] {
      let rig = PlayerRig()
      let player = rig.player()
      rig.open(player, .dash())
      rig.mpv.comeUp()
      rig.run(100)
      rig.mpv.stall()
      rig.run(30.5)
      XCTAssertEqual(rig.mpv.loads.count, 2, "it was silent twice, and the third one is due in half a second")
      if isPaused { player.pause() }
      rig.mpv.comeUp()
      XCTAssertEqual(rig.mpv.phase, .paused, "paused by the viewer: \(isPaused)")
      rig.mpv.press(.play)
      XCTAssertNotEqual(rig.mpv.phase, .playing, "the next try is what they want")
      rig.run(12)
      XCTAssertEqual(rig.mpv.loads.last?.request.autoPlay, true)
      rig.mpv.comeUp()
      XCTAssertEqual(rig.outbox.last.state, .ready)
      rig.check()
    }
  }

  func testAPausedTorrentWithoutItsServerCostsNothing() {
    let rig = PlayerRig()
    goAway(rig.aether)
    let player = rig.player()
    rig.open(player, .film(kind: .torrent))
    player.pause()
    rig.run(700)
    XCTAssertEqual(rig.outbox.last.state, .opening)
    let rings = rig.clock.rings
    rig.run(3600)
    XCTAssertEqual(rig.clock.rings, rings)
    rig.aether.atLoad = nil
    player.play()
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    rig.check()
  }

  func testWithoutANetworkNobodyGivesUp() {
    let rig = PlayerRig()
    _ = film(rig)
    goAway(rig.aether)
    rig.clock.hasNetwork = false
    rig.aether.fail(lost)
    rig.run(300)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.clock.hasNetwork = true
    rig.aether.atLoad = nil
    let loads = rig.aether.loads.count
    rig.run(2)
    XCTAssertEqual(rig.aether.loads.count, loads + 1)
    rig.aether.comeUp()
    rig.check()
  }

  /// Flight mode is what downloads are for.
  func testAFilmOnThisDeviceNeedsNoNetworkForItsLastWord() {
    let rig = PlayerRig()
    rig.clock.hasNetwork = false
    rig.aether.route = .aetherLoopback
    rig.open(rig.player(), .film(kind: .local))
    rig.aether.comeUp()
    rig.run(100)
    rig.aether.goOn()
    goAway(rig.aether)
    rig.aether.fail(lost)
    rig.run(62)
    XCTAssertEqual(rig.outbox.last.state, .failed)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true, false])
    rig.check()
  }

  /// Wi-Fi that comes and goes: the server answers, and the connection is gone again before the file is open.
  func testATryThatBreaksOffWhileItOpensIsNotTheLastOne() {
    let rig = PlayerRig()
    _ = film(rig)
    let broken = FailureMapper.aether(kind: "sourceOpenFailed", domain: "AetherEngine.DemuxerError", code: 0)
    rig.aether.atLoad = { [unowned rig] in rig.aether.fail(broken) }
    rig.aether.fail(lost)
    rig.run(20)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    XCTAssertEqual(rig.mpv.loads.count, 0, "the file is fine")
    rig.aether.atLoad = nil
    rig.run(5)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    rig.check()
  }

  func testAFilmThatComesBackForAMomentIsToldAgain() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.fail(lost)
    rig.aether.comeUp()
    rig.run(3)
    goAway(rig.aether)
    rig.aether.stall()
    rig.aether.fail(lost)
    rig.run(3)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true, true], "the app has taken its notice away")
    XCTAssertEqual(rig.outbox.last.positionMs, 103_000)
    rig.aether.atLoad = nil
    rig.run(5)
    rig.aether.comeUp()
    rig.run(3)
    rig.aether.stall()
    rig.run(2.5)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true, true, true], "also where the engine only waits")
    rig.aether.goOn()
    rig.check()
  }

  func testASeekDuringAnOutageIsWhereTheNextLoadBegins() {
    let rig = PlayerRig()
    let player = film(rig)
    goAway(rig.aether)
    rig.aether.fail(lost)
    rig.run(3)
    player.seek(toMs: 300_000, keyframe: false, seekId: 1)
    XCTAssertEqual(rig.outbox.last.positionMs, 300_000)
    XCTAssertEqual(rig.outbox.lastSeekId, 1)
    rig.aether.atLoad = nil
    rig.run(5)
    XCTAssertEqual(rig.aether.loads.last?.request.startMs, 300_000)
    XCTAssertEqual(rig.aether.seeks.count, 0)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 300_000)
    rig.check()
  }

  func testTheEnginesOwnTriesAreToldOnceAndItGoesOnByItself() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.stall()
    rig.aether.fail(lost.whileTheEngineTries)
    rig.aether.fail(lost.whileTheEngineTries)
    rig.run(20)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    XCTAssertEqual(rig.aether.loads.count, 1)
    rig.aether.goOn()
    rig.check()
    XCTAssertEqual(rig.outbox.failures().count, 1)
  }

  func testASecondWordAboutALoadThatHasFailedChangesNothing() {
    let rig = PlayerRig()
    _ = film(rig)
    goAway(rig.aether)
    rig.aether.fail(lost)
    rig.run(0.5)
    let loads = rig.aether.loads.count
    rig.aether.fail(FailureMapper.http(403))
    rig.aether.end()
    XCTAssertEqual(rig.aether.loads.count, loads)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.aether.atLoad = nil
    rig.run(5)
    rig.aether.comeUp()
    rig.check()
  }

  func testALinkThatRunsOutInTheMiddleFailsAtOnce() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.fail(FailureMapper.http(410))
    XCTAssertEqual(rig.outbox.story, ["failed", "failed expired"])
    rig.check()
  }

  // MARK: a server that shuts its door for a while

  /// The link may have run out as well: the app hears of it at once, and looks for a new one.
  func testAServerThatLetsNobodyInIsAskedForOneByteUntilItDoes() {
    let rig = PlayerRig()
    _ = film(rig)
    let begin = rig.clock.now
    rig.clock.refusal = FailureMapper.http(403)
    rig.aether.fail(FailureMapper.http(403), at: 106)
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.expired])
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    rig.run(12)
    XCTAssertEqual(rig.clock.knocks.map { ($0 - begin).rounded() }, [0, 5, 10])
    XCTAssertEqual(rig.aether.loads.count, 1, "no load comes to anything there")
    rig.clock.refusal = nil
    rig.run(4)
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertEqual(rig.aether.loads.last?.request.startMs, 106_000)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.failures().count, 1)
    rig.check()
  }

  func testAfterAMinuteItIsLeft() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.clock.refusal = FailureMapper.http(403)
    rig.aether.fail(FailureMapper.http(403))
    rig.run(59)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.run(2)
    XCTAssertEqual(rig.outbox.last.state, .failed)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true, false])
    XCTAssertEqual(rig.clock.knocks.count, 7)
    XCTAssertEqual(rig.aether.loads.count, 2, "the last try goes without the question: the engine may be let in")
    rig.check()
  }

  /// What the engine has loaded would sound on, and once more behind the answer.
  func testWhileTheServerIsAskedTheFilmStandsAndMayBePaused() {
    for sleeps in [false, true] {
      let rig = PlayerRig(platform: .macOS)
      let player = film(rig)
      rig.aether.forget()
      rig.aether.fail(FailureMapper.http(403), at: 106)
      XCTAssertEqual(rig.clock.knocks.count, 1)
      XCTAssertEqual(rig.aether.asked, ["pause"])
      if sleeps { rig.registry.deviceSleeps() } else { player.pause() }
      rig.run(20)
      XCTAssertEqual(rig.aether.loads.last?.request.autoPlay, false)
      rig.aether.comeUp()
      rig.run(5)
      XCTAssertTrue(rig.outbox.last.paused)
      XCTAssertFalse(rig.aether.wantsPlay)
      XCTAssertEqual(rig.outbox.last.positionMs, 106_000)
      rig.check()
    }
  }

  /// "We are back soon", as a page: the engine tries it, and the film has its minute.
  func testAPageOfAServerInTroubleEndsNothing() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.clock.refusal = FailureMapper.pageInstead
    rig.aether.fail(FailureMapper.http(503))
    rig.run(3)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    XCTAssertEqual(rig.aether.loads.count, 2)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    rig.check()
  }

  func testWhatTheServerSaysNextCounts() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.clock.refusal = FailureMapper.http(503)
    rig.clock.refusal?.retryAfter = 20
    let begin = rig.clock.now
    rig.aether.fail(FailureMapper.http(503))
    rig.run(22)
    XCTAssertEqual(rig.clock.knocks.map { ($0 - begin).rounded() }, [1, 21])
    rig.clock.refusal = FailureMapper.http(404)
    rig.run(20)
    XCTAssertEqual(rig.outbox.last.state, .failed, "it is gone")
    XCTAssertEqual(rig.outbox.failures().last?.httpStatus, 404)
    XCTAssertEqual(rig.aether.loads.count, 1)
    rig.check()
  }

  func testAPlaylistSaysNothingOfItsPartsSoItIsLoaded() {
    let rig = PlayerRig()
    rig.aether.route = .aetherBypass
    rig.open(rig.player(), .hls())
    rig.aether.comeUp()
    rig.run(20)
    rig.aether.fail(FailureMapper.http(403))
    rig.run(1)
    XCTAssertEqual(rig.clock.knocks, [])
    XCTAssertEqual(rig.aether.loads.count, 2)
    rig.aether.comeUp()
    rig.check()
  }

  func testAnAnswerForAFilmThatIsClosedIsNobodys() {
    for opens in [false, true] {
      let rig = PlayerRig()
      let player = film(rig)
      rig.aether.fail(FailureMapper.http(403))
      rig.run(0.05)
      XCTAssertEqual(rig.clock.knocks.count, 1)
      if opens { rig.open(player, .film("mirror.mkv")) } else { player.stop() }
      rig.run(1)
      XCTAssertEqual(rig.aether.loads.count, opens ? 2 : 1)
      if opens { rig.aether.comeUp() }
      rig.check()
    }
  }

  func testInAPauseNobodyAsksAndAtPlayItIsAskedAtOnce() {
    let rig = PlayerRig()
    let player = film(rig)
    player.pause()
    rig.aether.fail(FailureMapper.http(403))
    rig.run(300)
    XCTAssertEqual(rig.clock.knocks, [])
    XCTAssertEqual(rig.outbox.failures(), [])
    player.play()
    rig.run(0.5)
    XCTAssertEqual(rig.clock.knocks.count, 1)
    XCTAssertEqual(rig.aether.loads.count, 2)
    rig.aether.comeUp()
    rig.check()
  }

  func testASourceThatSaysNothingAtAllIsLeftAfterHalfAMinute() {
    let rig = PlayerRig()
    rig.open(rig.player(), .film())
    rig.run(29)
    XCTAssertEqual(rig.outbox.last.state, .opening)
    rig.run(2)
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.network])
    rig.check()
  }

  func testAnEngineThatNeverLetsGoDoesNotHoldTheNextSourceForEver() {
    let rig = PlayerRig()
    let player = film(rig)
    rig.aether.stopsAtOnce = false
    rig.open(player, .dash())
    rig.run(31)
    XCTAssertEqual(rig.outbox.last.state, .failed)
    rig.aether.isDone()
    XCTAssertEqual(rig.mpv.loads.count, 0)
    rig.check()
  }

  func testAFileThatWasOnItsWayWhenTheFilmBrokeOffIsHandedOverAgain() {
    let rig = PlayerRig()
    let player = film(rig)
    var answers: [Bool] = []
    player.addSubtitle(SkySubtitle(url: URL(string: "https://films.example/sub.srt")!)) { answers.append($0) }
    rig.aether.fail(lost)
    rig.aether.answerFiles(false)
    XCTAssertEqual(answers, [], "it was the old load's")
    rig.aether.forget()
    rig.aether.comeUp()
    XCTAssertEqual(rig.aether.asked, ["add sub.srt"])
    rig.aether.answerFiles(true)
    XCTAssertEqual(answers, [true])
    rig.check()
  }

  // MARK: an end that is none

  func testAFileThatIsCutOffFailsAndIsNotLoadedAgain() {
    let rig = PlayerRig()
    _ = film(rig)
    rig.aether.end()
    XCTAssertEqual(rig.outbox.story, ["failed", "failed source"])
    XCTAssertEqual(rig.aether.loads.count, 1)
    XCTAssertEqual(rig.mpv.loads.count, 0)
    rig.check()
  }

  func testABreakThatLooksLikeAnEndIsLoadedAgainWhereThePictureStood() {
    let rig = PlayerRig()
    rig.open(rig.player(), .dash())
    rig.mpv.comeUp()
    rig.run(100)
    rig.mpv.goOn()
    rig.mpv.end(at: 130, why: lost)
    XCTAssertEqual(rig.mpv.loads.map(\.request.startMs), [nil, 100_000])
    rig.mpv.comeUp()
    XCTAssertEqual(rig.outbox.states(), [.opening, .ready, .buffering, .ready])
    rig.check()
  }

  func testWhoeverGoesBackAtTheVeryEndSeesTheFilmGoOn() {
    let rig = PlayerRig()
    let player = film(rig)
    rig.aether.show(at: 599)
    player.seek(toMs: 200_000, keyframe: false, seekId: 1)
    rig.aether.end()
    XCTAssertEqual(rig.aether.loads.map(\.request.startMs), [nil, 200_000])
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    XCTAssertEqual(rig.outbox.last.positionMs, 200_000)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.failures(), [])

    player.seek(toMs: 300_000, keyframe: false, seekId: 2)
    rig.aether.end()
    rig.aether.know()
    rig.aether.end()
    XCTAssertEqual(rig.aether.loads.count, 3, "it has no more than that, and once was enough to see it")
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.source])
    rig.check()
  }

  /// Near the end it would count as the end again, and the next episode would come.
  func testWhoeverGoesBackALittleAtTheVeryEndSeesTheFilmGoOn() {
    let rig = PlayerRig()
    let player = film(rig)
    rig.aether.show(at: 599)
    player.seek(toMs: 560_000, keyframe: false, seekId: 1)
    rig.aether.end()
    XCTAssertEqual(rig.aether.loads.map(\.request.startMs), [nil, 560_000])
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 560_000)
    rig.aether.playToTheEnd()
    XCTAssertEqual(rig.outbox.last.state, .ended)

    rig.open(player, .film())
    rig.aether.comeUp(at: 590)
    player.seek(toMs: 597_000, keyframe: false, seekId: 2)
    rig.aether.end()
    XCTAssertEqual(rig.outbox.last.state, .ended, "who goes to the end gets it")
    XCTAssertEqual(rig.aether.loads.count, 3)
    rig.check()
  }

  /// It is common, and it has to bring the next episode.
  func testAFilmWhoseServerHasNotTheLastFragmentEnds() {
    for (place, isOver) in [(590.0, true), (560, false)] {
      let gone = FailureMapper.http(404)
      let rig = PlayerRig()
      rig.open(rig.player(), .dash())
      rig.mpv.comeUp()
      rig.mpv.show(at: place)
      rig.mpv.atLoad = { [unowned rig] in
        rig.mpv.comeUp()
        rig.mpv.end(at: place, why: gone)
      }
      rig.mpv.end(at: place, why: gone)
      rig.run(10)
      XCTAssertEqual(rig.mpv.loads.count, 4, "it was asked for three times more")
      XCTAssertEqual(rig.outbox.last.state, isOver ? .ended : .failed)
      XCTAssertEqual(rig.outbox.last.positionMs, Int64(place * 1000))
      XCTAssertEqual(rig.outbox.failures().filter { !$0.recoverable }.map(\.httpStatus), isOver ? [] : [404])
      rig.check()
    }
    // AVPlayer has asked again by itself.
    for (status, isOver) in [(404, true), (410, false)] {
      let rig = PlayerRig()
      rig.aether.route = .aetherBypass
      rig.open(rig.player(), .hls())
      rig.aether.comeUp()
      rig.aether.show(at: 590)
      rig.aether.fail(FailureMapper.http(status))
      XCTAssertEqual(rig.outbox.last.state, isOver ? .ended : .failed, "a link that has run out needs a new one")
      rig.check()
      XCTAssertEqual(rig.clock.alarms, 0)
    }
  }

  // MARK: a channel

  func testAChannelThatStandsStillJumpsToItsEdgeAndIsThenLoadedAgain() {
    let rig = PlayerRig()
    _ = channel(rig)
    rig.run(5)
    rig.aether.stall()
    rig.run(7)
    XCTAssertEqual(rig.aether.asked, ["seek to the edge"])
    XCTAssertEqual(rig.outbox.last.positionMs, 95_000)
    rig.run(7)
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertNil(rig.aether.loads[1].request.startMs, "at the edge")
    rig.aether.window = 10...114
    rig.aether.comeUp(at: 98)
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 98_000)
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    rig.check()
  }

  /// AVPlayer says that it plays, and shows the last picture of an encoder that has begun anew.
  func testAChannelThatHasPlayedOutGoesToItsEdgeAtOnce() {
    let rig = PlayerRig()
    _ = channel(rig)
    rig.run(5)
    rig.aether.isPlayedOut = true
    rig.run(1)
    XCTAssertEqual(rig.aether.asked, ["seek to the edge"])
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.aether.isPlayedOut = false
    rig.aether.land()
    rig.run(5)
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.aether.asked, ["seek to the edge"])

    // The edge has brought nothing.
    rig.aether.isPlayedOut = true
    rig.run(1)
    rig.aether.land()
    rig.run(1)
    XCTAssertEqual(rig.aether.asked, ["seek to the edge", "seek to the edge", "load"])
    XCTAssertEqual(rig.outbox.failures().map(\.recoverable), [true])
    rig.check()
  }

  func testAChannelThatBeginsBehindItsPlaceShowsNothingTwice() {
    // The second one's playlist doesn't grow any more, and the picture stood at its very end.
    for window in [10.0...105.0, 10.0...88.0] {
      let rig = PlayerRig()
      _ = channel(rig)
      rig.run(5)
      rig.aether.goOn()
      rig.aether.fail(lost)
      XCTAssertEqual(rig.aether.loads.count, 2)
      rig.aether.forget()
      rig.aether.window = window
      rig.aether.comeUp(at: 82)
      XCTAssertEqual(rig.aether.asked, ["seek 95000"])
      XCTAssertEqual(rig.outbox.last.state, .buffering)
      XCTAssertEqual(rig.outbox.last.positionMs, 95_000)
      rig.aether.land()
      XCTAssertEqual(rig.outbox.last.state, .ready)
      rig.check()
    }
  }

  /// Nobody has seen the place that its first load stood at.
  func testAChannelThatBreaksBeforeItsPictureBeginsWhereverItComesUp() {
    let rig = PlayerRig()
    rig.aether.route = .aetherBypass
    rig.aether.isLive = true
    rig.aether.window = 0...100
    rig.open(rig.player(), .hls())
    rig.aether.know()
    rig.aether.stand(at: 90)
    rig.run(1)
    rig.aether.fail(lost)
    rig.run(1.5)
    XCTAssertEqual(rig.aether.loads.count, 2)
    rig.aether.forget()
    rig.aether.comeUp(at: 84)
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 84_000)
    XCTAssertEqual(rig.aether.asked, [])
    rig.check()
  }

  /// AVPlayer loads a last segment and asks for nothing more. The channel goes on all the same.
  func testAPausedChannelStopsBeingLiveAndNothingElseRuns() {
    for behind in [0.0, 3, 9.9] {
      let rig = PlayerRig()
      let player = channel(rig)
      rig.aether.show(at: 100 - behind)
      var timeline = LiveTimeline()
      timeline.see(time: 100 - behind, window: 0...100, now: rig.clock.now)
      rig.aether.timeline = timeline
      let start = rig.clock.now
      player.pause()
      XCTAssertTrue(rig.outbox.last.atLiveEdge)
      rig.run(8)
      XCTAssertEqual(rig.clock.alarms, 1, "only that it isn't live any more is still to come")
      let rings = rig.clock.rings
      rig.run(600)
      XCTAssertEqual(rig.clock.rings, rings + 1)
      XCTAssertEqual(rig.clock.alarms, 0)
      XCTAssertFalse(rig.outbox.last.atLiveEdge)
      XCTAssertEqual(rig.outbox.entries.last?.at ?? 0, start + 20 - behind, accuracy: 0.2)
      rig.check()
    }
  }

  /// The other engine counts by a clock of its own.
  func testAChannelThatMovesIsNotSentToAPlaceOnTheOldClock() {
    let rig = PlayerRig()
    let player = channel(rig)
    rig.aether.window = 4960...5060
    rig.aether.show(at: 5050)
    rig.run(20)
    player.seek(toMs: 5_000_000, keyframe: false, seekId: 1)
    rig.aether.fail(noDecoder)
    XCTAssertEqual(rig.mpv.loads.count, 1)
    XCTAssertNil(rig.mpv.loads.last?.request.startMs)
    XCTAssertEqual(rig.outbox.lastSeekId, 1)
    rig.mpv.isLive = true
    rig.mpv.window = 0...10
    rig.mpv.comeUp(at: 3)
    XCTAssertEqual(rig.mpv.asked, ["load"], "and no seek")
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 3000)

    // Three breaks, with ten minutes in between: each has its own minute.
    for _ in 0..<3 {
      for _ in 0..<60 {
        rig.run(10)
        rig.mpv.window = 0...(rig.mpv.position + 7)
      }
      let place = rig.mpv.position
      rig.outbox.forget()
      rig.mpv.stall()
      rig.run(25)
      XCTAssertEqual(rig.outbox.last.state, .buffering)
      rig.mpv.window = 0...(place + 7)
      rig.mpv.comeUp(at: place)
      XCTAssertEqual(rig.outbox.last.state, .ready)
    }
    rig.check()
  }

  func testAChannelThatSoughtBackIsSentThereAgainAfterALoad() {
    let rig = PlayerRig()
    let player = channel(rig)
    player.seek(toMs: 40_000, keyframe: false, seekId: 1)
    rig.aether.fail(lost)
    XCTAssertNil(rig.aether.loads.last?.request.startMs)
    XCTAssertEqual(rig.outbox.last.positionMs, 40_000)
    rig.aether.forget()
    rig.aether.comeUp(at: 90)
    XCTAssertEqual(rig.aether.asked, ["seek 40000"])
    rig.aether.land()
    XCTAssertEqual(rig.outbox.last.positionMs, 40_000)
    rig.check()
  }

  /// The edge is at 100 s all the time. Before its picture an engine's clock says anything, and its offset goes with it.
  func testTheOffsetIsTheTargetsUntilTheSeekHasLanded() {
    let rig = PlayerRig()
    let player = channel(rig)
    var timeline = LiveTimeline()
    timeline.see(time: 90, window: 0...100, now: rig.clock.now)
    rig.aether.timeline = timeline
    player.seek(toMs: 80_000, keyframe: false, seekId: 1)
    XCTAssertEqual(rig.outbox.last.liveOffsetMs, 20_000)
    player.seek(toMs: 40_000, keyframe: false, seekId: 2)
    XCTAssertEqual(rig.outbox.last.liveOffsetMs, 60_000)
    XCTAssertFalse(rig.outbox.last.atLiveEdge)

    rig.aether.fail(lost)
    XCTAssertEqual(rig.outbox.last.liveOffsetMs, 60_000, "in the load")
    rig.aether.know()
    rig.aether.stand(at: 3)
    XCTAssertEqual(rig.outbox.last.liveOffsetMs, 60_000, "before its picture")
    rig.aether.show(at: 90)
    XCTAssertEqual(rig.outbox.last.liveOffsetMs, 60_000, "on its way")
    for shown in rig.outbox.snapshots() where shown.positionMs == 40_000 {
      XCTAssertEqual(shown.liveOffsetMs, 60_000)
    }
    rig.aether.land()
    XCTAssertEqual(rig.outbox.last.positionMs, 40_000)
    XCTAssertEqual(rig.outbox.last.liveOffsetMs, 60_000)
    rig.check()
  }

  func testAJumpToTheLiveEdgeInAPauseIsTriedAtOnce() {
    for wait in [15.0, 700] {
      let rig = PlayerRig()
      let player = channel(rig)
      player.seek(toMs: 40_000, keyframe: false, seekId: 1)
      rig.aether.land()
      goAway(rig.aether)
      player.pause()
      rig.aether.fail(lost)
      rig.run(wait)
      rig.aether.atLoad = nil
      let loads = rig.aether.loads.count
      player.seekToLiveEdge()
      XCTAssertEqual(rig.aether.loads.count, loads + 1, "after \(wait) s")
      rig.aether.forget()
      rig.aether.comeUp(at: 90)
      XCTAssertEqual(rig.aether.asked, [], "a load begins there by itself")
      XCTAssertEqual(rig.outbox.last.state, .ready)
      XCTAssertEqual(rig.outbox.last.positionMs, 90_000)
      XCTAssertEqual(rig.outbox.failures(), [])
      rig.check()
    }
  }

  func testTheEnginesOwnVerdictGoesBeforeTheWatch() {
    let rig = PlayerRig()
    _ = channel(rig)
    rig.aether.stall()
    let begin = rig.clock.now
    let locked = FailureMapper.Finding(failure: SkyFailure(kind: .drm, message: "No key"), cause: .lasting)
    rig.aether.atLook = { [unowned rig] in
      if rig.clock.now >= begin + 5.9 { rig.aether.fail(locked) }
    }
    rig.run(7)
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.drm])
    XCTAssertEqual(rig.aether.asked, ["no pip", "pause"], "no jump, no load")
    rig.check()
  }

  // MARK: after a failure

  func testTheNextMirrorTakesTheEngineAsItIs() {
    let rig = PlayerRig()
    let player = film(rig)
    rig.aether.say { $0.backend(rig.aether, didChangePip: true) }
    rig.aether.fail(FailureMapper.http(404))
    rig.run(3)
    rig.open(player, .film("mirror.mkv"))
    rig.run(20)
    XCTAssertEqual(rig.aether.asked, ["pause", "load"], "a stop would have closed picture in picture")
    rig.aether.comeUp()
    rig.check()
  }

  /// The engine is still there for the next mirror, and so are its buttons.
  func testPlayOnTheLockScreenBringsNothingBack() {
    let rig = PlayerRig()
    let player = film(rig)
    rig.aether.fail(FailureMapper.http(404))
    rig.aether.show(at: 100)
    rig.outbox.forget()
    rig.aether.press(.play)
    XCTAssertEqual(rig.aether.phase, .paused)
    XCTAssertEqual(rig.outbox.story, ["remote play"], "the app may open the next one")
    rig.open(player, .film("mirror.mkv"))
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertTrue(rig.outbox.last.playing)
    rig.check()
  }

  func testAMirrorForTheOtherEngineWaitsForOneStop() {
    let rig = PlayerRig()
    let player = film(rig)
    rig.aether.stopsAtOnce = false
    rig.aether.fail(FailureMapper.http(404))
    rig.open(player, .dash())
    XCTAssertEqual(rig.aether.asked, ["no pip", "pause", "stop for the next", "attach nothing"])
    rig.run(0.5)
    rig.aether.isDone()
    XCTAssertEqual(rig.mpv.loads.count, 1)
    rig.mpv.comeUp()
    rig.run(20)
    XCTAssertEqual(rig.aether.asked.count, 4)
    rig.check()
  }

  /// The app gives a host that has played half a minute before it goes to the next one. Behind the Home screen nothing
  /// plays without the window.
  func testInTheSmallWindowTheNextMirrorHasMoreTime() {
    for comes in [false, true] {
      let rig = PlayerRig()
      let player = film(rig)
      rig.aether.say { $0.backend(rig.aether, didChangePip: true) }
      rig.aether.fail(FailureMapper.http(404))
      rig.run(35)
      XCTAssertEqual(rig.aether.asked, ["pause"])
      if comes { rig.open(player, .film("mirror.mkv")) }
      rig.run(10)
      XCTAssertEqual(rig.aether.asked, ["pause", comes ? "load" : "stop"])
      if comes { rig.aether.comeUp() }
      rig.check()
    }
  }

  func testAWindowThatClosesBehindAFailureTakesTheTimeWithIt() {
    for (closes, after) in [(5.0, 6.0), (20, 0)] {
      let rig = PlayerRig()
      _ = film(rig)
      rig.aether.say { $0.backend(rig.aether, didChangePip: true) }
      rig.aether.fail(FailureMapper.http(404))
      rig.run(closes)
      XCTAssertEqual(rig.aether.asked, ["pause"])
      rig.aether.say { $0.backend(rig.aether, didChangePip: false) }
      rig.run(after)
      XCTAssertEqual(rig.aether.asked, ["pause", "stop"])
      rig.run(40)
      XCTAssertEqual(rig.aether.asked.count, 2)
      rig.check()
    }
  }

  func testIfNobodyComesNothingRunsOn() {
    for stops in [false, true] {
      let rig = PlayerRig()
      let player = film(rig)
      rig.aether.fail(FailureMapper.http(404))
      if stops {
        player.stop()
        XCTAssertEqual(rig.outbox.last.state, .idle)
      }
      rig.run(11)
      XCTAssertEqual(rig.aether.asked, ["no pip", "pause", "stop"], "stopped by the app: \(stops)")
      XCTAssertEqual(rig.clock.alarms, 0)
      rig.check()
    }
  }
}
