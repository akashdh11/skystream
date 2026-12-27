import XCTest

@testable import SkyPlayerCore

/// The app leaves the screen and comes back.
@MainActor
final class AwayTests: XCTestCase {
  /// Each engine once, with a film that plays.
  private func onEach(
    _ platform: SkyPlatform = .iOS, _ story: (PlayerRig, DarwinPlayer, ScriptedBackend) -> Void
  ) {
    for request in [SkyOpenRequest.film(), .dash()] {
      let rig = PlayerRig(platform: platform)
      let player = rig.player()
      rig.open(player, request)
      let engine = rig.aether.phase == .idle ? rig.mpv : rig.aether
      engine.comeUp()
      rig.run(10)
      engine.forget()
      rig.outbox.forget()
      story(rig, player, engine)
      rig.check()
    }
  }

  // MARK: the app's setting is off

  func testItIsPausedAsTheAppGoesAndPlaysOnAtItsReturn() {
    onEach { rig, _, engine in
      rig.clock.mayBeStopped = { false }
      rig.registry.appIsAway()
      XCTAssertEqual(engine.asked, ["pause", "out of sight"])
      XCTAssertTrue(rig.outbox.last.paused)
      rig.run(599)
      XCTAssertEqual(rig.clock.alarms, 0, "nothing runs while nobody looks")
      rig.registry.appIsBack()
      XCTAssertEqual(engine.asked, ["pause", "out of sight", "in sight", "play"])
      XCTAssertTrue(rig.outbox.last.playing)
      XCTAssertEqual(rig.outbox.last.positionMs, 10_000)
    }
  }

  /// Nothing sounds by itself the next morning.
  func testAfterMoreThanTenMinutesItWaitsForAPress() {
    onEach { rig, player, engine in
      rig.registry.appIsAway()
      rig.run(601)
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      XCTAssertEqual(rig.outbox.last.positionMs, 10_000)
      player.play()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  /// Who has pressed play on the lock screen and then opens the app wants to see it.
  func testTheTenMinutesCountFromTheLastPress() {
    onEach { rig, _, engine in
      rig.registry.appIsAway()
      rig.run(3600)
      engine.press(.play)
      rig.run(30)
      rig.registry.appIsBack()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testWhatStoodStillBeforeStandsStillAtTheReturn() {
    onEach { rig, player, engine in
      player.pause()
      rig.registry.appIsAway()
      rig.registry.appIsBack()
      XCTAssertFalse(engine.asked.contains("play"))
      XCTAssertTrue(rig.outbox.last.paused)
    }
  }

  /// What the port promises, and `player` has asked for.
  func testWhatIsOpenedMeanwhileWaitsForTheReturn() {
    for request in [SkyOpenRequest.film(), .dash()] {
      for comesUpAway in [true, false] {
        let rig = PlayerRig(platform: .iOS)
        let player = rig.player()
        rig.registry.appIsAway()
        rig.open(player, request)
        let engine = rig.aether.loads.isEmpty ? rig.mpv : rig.aether
        XCTAssertEqual(engine.loads.map(\.request.autoPlay), [false], "it loads, and makes no sound")
        XCTAssertTrue(rig.outbox.last.paused)
        if comesUpAway {
          // No engine says that a picture is there while there is no screen for it.
          engine.know()
          rig.run(20)
          XCTAssertTrue(rig.outbox.last.paused)
        }
        rig.registry.appIsBack()
        XCTAssertTrue(engine.wantsPlay)
        XCTAssertFalse(rig.outbox.last.paused)
        if comesUpAway { engine.show() } else { engine.comeUp() }
        XCTAssertTrue(rig.outbox.last.playing)
        rig.check()
      }
    }
  }

  func testWhatIsOpenedForAPauseStaysInIt() {
    let rig = PlayerRig(platform: .iOS)
    let player = rig.player()
    rig.registry.appIsAway()
    rig.open(player, .film(autoPlay: false))
    rig.registry.appIsBack()
    rig.aether.comeUp()
    XCTAssertTrue(rig.outbox.last.paused)
    XCTAssertFalse(rig.aether.wantsPlay)
    rig.check()
  }

  func testAPlayWaitsAndAPauseTakesItBack() {
    onEach { rig, player, engine in
      player.pause()
      rig.registry.appIsAway()
      player.play()
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.registry.appIsBack()
      XCTAssertTrue(rig.outbox.last.playing, "it was told to")

      rig.registry.appIsAway()
      player.pause()
      rig.registry.appIsBack()
      XCTAssertFalse(rig.outbox.last.playing, "it was told not to")
      player.play()
    }
  }

  /// The engine obeys the lock screen before anybody hears of it.
  func testAPressOnTheLockScreenWaitsToo() {
    onEach { rig, _, engine in
      rig.registry.appIsAway()
      engine.press(.pause)
      engine.press(.play)
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      engine.press(.pause)
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay, "the last press counts")
      engine.press(.play)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  // MARK: somebody calls

  func testACallThatEndsWhileTheAppIsAwayPlaysAtTheReturn() {
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      engine.forget()
      rig.registry.appIsAway()
      XCTAssertEqual(engine.asked, ["pause", "out of sight"], "or the call's end would play on behind the lock screen")
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertFalse(engine.wantsPlay)
      engine.playsOnByItself()
      XCTAssertFalse(engine.wantsPlay, "an engine that does it all the same is told again")
      rig.registry.appIsBack()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testACallWhileTheAppIsAwayChangesNothing() {
    onEach { rig, _, engine in
      rig.registry.appIsAway()
      rig.registry.hear(.callBegins)
      rig.registry.appIsBack()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testAPauseDuringACallHoldsAfterIt() {
    onEach { rig, player, engine in
      rig.registry.hear(.callBegins)
      player.pause()
      rig.registry.appIsAway()
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay)
    }
  }

  /// It would go on out of the loudspeaker.
  func testPulledHeadphonesKeepItQuiet() {
    onEach { rig, _, engine in
      rig.registry.hear(.headphonesGone)
      rig.registry.appIsAway()
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay, "pulled before")
    }
    onEach { rig, _, engine in
      rig.registry.appIsAway()
      rig.registry.hear(.headphonesGone)
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay, "pulled meanwhile")
    }
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      rig.registry.hear(.headphonesGone)
      rig.registry.appIsAway()
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay, "pulled during a call")
    }
  }

  // MARK: where nothing pauses

  func testWithTheSettingOnItPlaysOn() {
    onEach { rig, player, engine in
      player.change { $0.backgroundPlayback = true }
      engine.forget()
      rig.registry.appIsAway()
      rig.run(10)
      XCTAssertGreaterThan(rig.outbox.last.positionMs, 18_000)
      XCTAssertTrue(rig.outbox.last.playing)
      rig.registry.appIsBack()
      XCTAssertEqual(engine.asked, ["out of sight", "in sight"])
    }
  }

  func testTheSettingCountsAlsoWhileTheAppIsAway() {
    onEach { rig, player, engine in
      rig.registry.appIsAway()
      player.change { $0.backgroundPlayback = true }
      XCTAssertEqual(
        engine.asked, ["pause", "out of sight", "apply", "play"], "the engine knows the setting before it plays")
      XCTAssertTrue(rig.outbox.last.playing)
      player.change { $0.backgroundPlayback = false }
      XCTAssertFalse(engine.wantsPlay)
      rig.registry.appIsBack()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testAPictureElsewhereIsOnTheScreen() {
    for isTv in [false, true] {
      onEach { rig, _, engine in
        engine.shows(on: isTv, true)
        rig.registry.appIsAway()
        rig.run(5)
        XCTAssertTrue(rig.outbox.last.playing)
        engine.shows(on: isTv, false)
        XCTAssertTrue(rig.outbox.last.paused, "its window was closed")
        rig.registry.appIsBack()
        XCTAssertTrue(rig.outbox.last.playing)
        XCTAssertEqual(engine.asked, ["pause", "out of sight", "in sight", "play"])
      }
    }
  }

  func testTheNextFilmPlaysInTheSameWindow() {
    onEach { rig, player, engine in
      engine.shows(on: false, true)
      rig.registry.appIsAway()
      rig.open(player, engine === rig.mpv ? .dash() : .film("next"))
      engine.comeUp()
      XCTAssertTrue(rig.outbox.last.playing)
      XCTAssertFalse(rig.outbox.events().contains(.pip(false)))
    }
  }

  func testAnEngineThatMayNotOpenOneIsNotAsked() {
    let rig = PlayerRig(platform: .macOS)
    let player = rig.player()
    rig.open(player, .dash())
    rig.mpv.comeUp()
    var answers: [Bool] = []
    player.enterPictureInPicture { answers.append($0) }
    XCTAssertEqual(answers, [false])
    XCTAssertEqual(rig.mpv.pipAnswers.count, 0)
    rig.registry.facts.mpvPipOnMac = true
    player.enterPictureInPicture { answers.append($0) }
    XCTAssertEqual(rig.mpv.pipAnswers.count, 1)
  }

  func testAWindowGoesWithItsFilm() {
    onEach { rig, player, engine in
      engine.shows(on: false, true)
      rig.registry.appIsAway()
      rig.outbox.forget()
      player.stop()
      XCTAssertEqual(rig.outbox.story.filter { $0.hasPrefix("pip") }, ["pip false"])
      engine.shows(on: false, false)
      XCTAssertEqual(rig.outbox.story.filter { $0.hasPrefix("pip") }, ["pip false"], "once is enough")
      rig.open(player, .film("next"))
      XCTAssertTrue(rig.outbox.last.paused, "nobody would see it")
    }
  }

  func testAWindowGoesWithItsEngineAndItsPlayer() {
    let rig = PlayerRig(platform: .iOS)
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.aether.shows(on: false, true)
    rig.registry.appIsAway()
    rig.open(player, .dash())
    rig.mpv.comeUp()
    XCTAssertTrue(rig.outbox.events().contains(.pip(false)))
    XCTAssertTrue(rig.outbox.last.paused, "the other engine has no window")
    rig.registry.appIsBack()
    XCTAssertTrue(rig.outbox.last.playing)

    rig.mpv.shows(on: true, true)
    rig.registry.dispose(player.id)
    rig.registry.appIsAway()
    XCTAssertTrue(rig.registry.isOutOfSight)
  }

  // MARK: subtitles

  /// What Flutter draws is neither in the window nor on the TV, and the engine draws them there.
  func testLinesAreNotForTheAppWhileThePictureIsElsewhere() {
    let one = SkyCue(id: 1, start: 1, end: 200, spans: [SkyCueSpan("One")])
    let two = SkyCue(id: 2, start: 5, end: 200, spans: [SkyCueSpan("Two")])
    for isTv in [false, true] {
      onEach { rig, _, engine in
        engine.say { $0.backend(engine, didShowCues: [one], second: []) }
        engine.shows(on: isTv, true)
        engine.say { $0.backend(engine, didShowCues: [two], second: [one]) }
        engine.shows(on: isTv, false)
        XCTAssertEqual(
          rig.outbox.events().filter { if case .pip = $0 { false } else { true } },
          [.cues([one], second: []), .cues([], second: []), .cues([two], second: [one])])
      }
    }
  }

  /// The system may start the window only after it has told the app that it is away.
  func testAWindowThatComesLatePlaysOn() {
    onEach { rig, _, engine in
      rig.registry.appIsAway()
      engine.shows(on: false, true)
      XCTAssertEqual(engine.asked, ["pause", "out of sight", "in sight", "play"])
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testAnEngineMadeMeanwhileKnowsThatNobodyLooks() {
    let rig = PlayerRig(platform: .iOS)
    let player = rig.player()
    rig.registry.appIsAway()
    rig.open(player, .dash())
    XCTAssertEqual(rig.mpv.asked.first, "out of sight")
    rig.registry.appIsBack()
    XCTAssertFalse(rig.mpv.isOutOfSight)
    rig.mpv.comeUp()
    rig.check()
  }

  func testOnAMacNothingPauses() {
    onEach(.macOS) { rig, _, engine in
      rig.registry.appIsAway()
      rig.run(5)
      XCTAssertTrue(rig.outbox.last.playing)
      XCTAssertEqual(engine.asked, [])
    }
  }

  func testAMacThatFallsAsleepPausesItsFilmForGood() {
    onEach(.macOS) { rig, player, engine in
      rig.registry.deviceSleeps()
      XCTAssertEqual(engine.asked, ["pause"])
      XCTAssertTrue(rig.outbox.last.paused)
      rig.clock.sleep(20)
      rig.run(5)
      XCTAssertEqual(engine.asked, ["pause"], "awake again")
      XCTAssertEqual(rig.outbox.last.positionMs, 10_000)
      player.play()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testAMacThatFallsAsleepWhileAFilmOpensOrIsLostStartsNothing() {
    for isLost in [false, true] {
      let rig = PlayerRig(platform: .macOS)
      rig.open(rig.player(), .film())
      if isLost {
        rig.aether.comeUp()
        rig.run(10)
        rig.aether.fail(FailureMapper.lostConnection)
      }
      rig.registry.deviceSleeps()
      rig.clock.sleep(3600)
      rig.run(1)
      rig.aether.comeUp()
      XCTAssertFalse(rig.aether.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.check()
    }
  }

  /// macOS slows down an app that is covered and silent, and its lines with it: a film that loads, one without sound.
  func testAMacIsToldForAsLongAsAFilmShouldPlay() {
    onEach(.macOS) { rig, player, engine in
      XCTAssertTrue(rig.clock.staysAwake)
      engine.stall()
      XCTAssertTrue(rig.clock.staysAwake)
      player.pause()
      XCTAssertFalse(rig.clock.staysAwake, "nobody waits")
      player.play()
      engine.goOn()
      XCTAssertTrue(rig.clock.staysAwake)
      engine.playToTheEnd()
      XCTAssertFalse(rig.clock.staysAwake)
      rig.open(player, .film())
      XCTAssertTrue(rig.clock.staysAwake, "it loads")
      engine.comeUp()
      player.stop()
      XCTAssertFalse(rig.clock.staysAwake)
    }
  }

  // MARK: what is asked of the engine and the system meanwhile

  func testSoundAloneIsReadyWhileTheAppIsAway() {
    let rig = PlayerRig(platform: .iOS)
    let player = rig.player()
    player.change { $0.backgroundPlayback = true }
    rig.registry.appIsAway()
    rig.open(player, .film())
    rig.aether.know()
    rig.aether.playsWithoutAPicture()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertTrue(rig.outbox.last.playing)
    rig.registry.appIsBack()
    XCTAssertEqual(rig.outbox.last.state, .buffering, "now somebody looks, and there is no picture yet")
    rig.aether.show()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    rig.check()
  }

  func testAFailureMeanwhileIsMendedAtTheReturn() {
    onEach { rig, _, engine in
      rig.registry.appIsAway()
      engine.atLoad = { [unowned engine] in engine.fail(FailureMapper.lostConnection) }
      engine.fail(FailureMapper.lostConnection)
      rig.run(30)
      XCTAssertEqual(rig.outbox.failures().filter { !$0.recoverable }.count, 0)
      // The system has stopped the app: its timers too.
      rig.clock.sleep(500)
      engine.atLoad = nil
      let before = engine.loads.count
      rig.registry.appIsBack()
      XCTAssertEqual(engine.loads.count, before + 1, "at once")
      XCTAssertEqual(engine.loads.last?.request.autoPlay, true)
      engine.comeUp()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testWithTheSettingOnSilenceAsksTheSystemForTime() {
    onEach { rig, player, engine in
      player.change { $0.backgroundPlayback = true }
      rig.registry.appIsAway()
      XCTAssertFalse(rig.clock.staysAwake, "it is heard, and that is enough")
      engine.fail(FailureMapper.lostConnection)
      XCTAssertTrue(rig.clock.staysAwake)
      engine.comeUp()
      XCTAssertFalse(rig.clock.staysAwake)
      engine.stall()
      XCTAssertTrue(rig.clock.staysAwake)
      player.pause()
      XCTAssertFalse(rig.clock.staysAwake, "nobody waits")
      player.play()
      engine.goOn()
      engine.playToTheEnd()
      XCTAssertTrue(rig.clock.staysAwake, "the app looks for the next film")
      rig.open(player, .film())
      XCTAssertTrue(rig.clock.staysAwake)
      rig.registry.appIsBack()
      XCTAssertFalse(rig.clock.staysAwake)
      engine.comeUp()
    }
  }

  func testNothingAsksForTimeOnceItIsStoppedOrGone() {
    for ends in ["stop", "dispose", "the setting"] {
      let rig = PlayerRig(platform: .iOS)
      let player = rig.player()
      player.change { $0.backgroundPlayback = true }
      rig.registry.appIsAway()
      rig.open(player, .film())
      XCTAssertTrue(rig.clock.staysAwake)
      switch ends {
      case "stop": player.stop()
      case "dispose": rig.registry.dispose(player.id)
      default: player.change { $0.backgroundPlayback = false }
      }
      XCTAssertFalse(rig.clock.staysAwake, ends)
    }
  }

  func testTheNextPlayerWaitsAsTheOneBeforeIt() {
    let rig = PlayerRig(platform: .iOS)
    let (first, second) = (rig.player(), rig.player())
    rig.open(first, .film())
    rig.aether.comeUp()
    rig.registry.appIsAway()
    rig.open(second, .film("other.mkv"))
    XCTAssertEqual(rig.aether.loads.last?.request.autoPlay, false)
    rig.registry.appIsBack()
    rig.aether.comeUp()
    XCTAssertTrue(rig.outbox.snapshots(of: second).last?.playing == true)
    XCTAssertEqual(rig.outbox.snapshots(of: first).last?.state, .idle)
    rig.check()
  }
}
