import XCTest

@testable import SkyPlayerCore

/// Somebody calls, headphones are pulled out, or the system takes the sound. What becomes of the film doesn't depend on
/// the engine, nor on what that one is at.
@MainActor
final class CallTests: XCTestCase {
  /// Each engine once, with a film that plays.
  private func onEach(_ story: (PlayerRig, DarwinPlayer, ScriptedBackend) -> Void) {
    for request in [SkyOpenRequest.film(), .dash()] {
      let rig = PlayerRig(platform: .iOS)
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

  func testACallPausesItAndItsEndPlaysOn() {
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      XCTAssertEqual(engine.asked, ["pause"])
      XCTAssertTrue(rig.outbox.last.paused)
      rig.clock.givesSoundAtOnce = false
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertEqual(engine.asked, ["pause"], "the sound isn't ours yet")
      XCTAssertFalse(rig.outbox.last.paused, "and the viewer sees that it is about to play")
      rig.clock.givesSound()
      XCTAssertEqual(engine.asked, ["pause", "play"])
      XCTAssertTrue(rig.outbox.last.playing)
      XCTAssertEqual(rig.clock.soundsAsked, 1)
    }
  }

  func testAPauseDuringACallHoldsBehindIt() {
    onEach { rig, player, engine in
      rig.registry.hear(.callBegins)
      player.pause()
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
    }
  }

  func testWhoeverPressesWhileTheSoundComesBackWins() {
    onEach { rig, player, engine in
      rig.registry.hear(.callBegins)
      rig.clock.givesSoundAtOnce = false
      rig.registry.hear(.callEnds(mayPlay: true))
      engine.press(.pause)
      rig.clock.givesSound()
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)

      engine.press(.play)
      engine.press(.pause)
      engine.press(.play)
      rig.clock.givesSound()
      XCTAssertTrue(rig.outbox.last.playing)
      engine.forget()
      player.stop()
      rig.clock.givesSound()
      XCTAssertFalse(engine.asked.contains("play"))
    }
  }

  func testWhatStoodStillStandsStillAfterTheCall() {
    onEach { rig, player, engine in
      player.pause()
      rig.registry.hear(.callBegins)
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertEqual(rig.clock.soundsAsked, 0)
    }
  }

  func testWithoutTheSystemsLeaveItStaysPausedForGood() {
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      rig.registry.hear(.callEnds(mayPlay: false))
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
    }
  }

  func testPulledHeadphonesPauseItAlsoDuringACall() {
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      rig.registry.hear(.headphonesGone)
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertFalse(engine.wantsPlay)
    }
  }

  // MARK: the sound is asked for

  /// The call has taken it, and nobody gives it back. An engine would play in silence, or stand.
  func testAPlayAfterACallAsksForTheSoundFirst() {
    onEach { rig, player, engine in
      rig.registry.hear(.callBegins)
      rig.registry.hear(.callEnds(mayPlay: false))
      player.play()
      XCTAssertEqual(rig.clock.soundsAsked, 1)
      XCTAssertTrue(rig.outbox.last.playing)
      player.pause()
      player.play()
      XCTAssertEqual(rig.clock.soundsAsked, 1, "it is ours now")
      XCTAssertTrue(engine.wantsPlay)
    }
  }

  /// The ordinary call: the viewer answers, and the app goes away with it.
  func testTheReturnFromACallAsksForTheSoundFirst() {
    for isTold in [true, false] {
      onEach { rig, _, _ in
        rig.registry.hear(.callBegins)
        rig.registry.appIsAway()
        rig.clock.sleep(60)
        // The system doesn't promise it.
        if isTold { rig.registry.hear(.callEnds(mayPlay: true)) }
        rig.registry.appIsBack()
        XCTAssertEqual(rig.clock.soundsAsked, 1)
        XCTAssertTrue(rig.outbox.last.playing)
      }
    }
  }

  /// The system switches the sound of an app that sleeps off, and tells nobody.
  func testTheReturnFromALongAbsenceAsksForTheSoundToo() {
    onEach { rig, _, _ in
      rig.registry.appIsAway()
      rig.clock.sleep(600)
      rig.registry.appIsBack()
      XCTAssertEqual(rig.clock.soundsAsked, 1)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testAReturnDuringTheCallWaitsForItsEnd() {
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      rig.registry.appIsAway()
      rig.clock.refusesSound = true
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.clock.refusesSound = false
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testAPlayDuringTheCallWaitsForItsEnd() {
    onEach { rig, player, engine in
      player.pause()
      rig.registry.hear(.callBegins)
      rig.clock.refusesSound = true
      player.play()
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.clock.refusesSound = false
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  // MARK: a call that is on already

  /// The next episode, the next mirror, another player. The system would let it play into the call, and says a word about
  /// its end only to those whose sound it has taken.
  func testAFilmThatIsOpenedDuringACallWaitsForItsEnd() {
    for isInterrupted in [true, false] {
      onEach { rig, player, engine in
        if isInterrupted { rig.registry.hear(.callBegins) }
        rig.clock.isInCall = true
        let next = isInterrupted ? player : rig.player()
        rig.open(next, engine === rig.mpv ? .dash() : .film())
        XCTAssertEqual(engine.loads.last?.request.autoPlay, false)
        engine.comeUp()
        XCTAssertFalse(engine.wantsPlay)
        XCTAssertTrue(rig.outbox.last.paused)
        rig.clock.isInCall = false
        rig.registry.hear(.lineIsFree)
        XCTAssertTrue(engine.wantsPlay)
        XCTAssertTrue(rig.outbox.last.playing)
      }
    }
  }

  /// It has no sound yet that the system could take.
  func testACallThatBeginsWhileItOpensIsHeardOfToo() {
    for request in [SkyOpenRequest.film(), .dash()] {
      let rig = PlayerRig(platform: .iOS)
      rig.open(rig.player(), request)
      let engine = rig.aether.phase == .idle ? rig.mpv : rig.aether
      rig.clock.isInCall = true
      rig.registry.hear(.lineIsBusy)
      engine.comeUp()
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.clock.isInCall = false
      rig.registry.hear(.lineIsFree)
      XCTAssertTrue(rig.outbox.last.playing)
      rig.check()
    }
  }

  /// Both tell of the same call, in no certain order.
  func testTheSystemsWordBesideTheCallsChangesNothing() {
    for words in [[SkySoundWord.lineIsBusy, .callBegins], [.callBegins, .lineIsBusy]] {
      onEach { rig, _, engine in
        rig.clock.isInCall = true
        for word in words { rig.registry.hear(word) }
        XCTAssertFalse(engine.wantsPlay)
        rig.clock.isInCall = false
        rig.registry.hear(.lineIsFree)
        XCTAssertTrue(rig.outbox.last.playing, "the end of the other one isn't promised")
      }
    }
  }

  func testAPlayBetweenTwoTriesOfACallIsHeard() {
    onEach { rig, player, engine in
      engine.atLoad = { engine.fail(FailureMapper.lostConnection) }
      engine.fail(FailureMapper.lostConnection)
      rig.clock.isInCall = true
      rig.registry.hear(.lineIsBusy)
      player.play()
      XCTAssertFalse(rig.outbox.last.paused)
      engine.atLoad = nil
      rig.run(30)
      engine.comeUp()
      XCTAssertTrue(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  /// Behind the app each question needs time, and so does the end of the call itself.
  func testBehindTheAppTheSoundThatIsRefusedIsAskedForInTime() {
    onEach { rig, player, engine in
      player.change { $0.backgroundPlayback = true }
      rig.registry.appIsAway()
      rig.registry.hear(.callBegins)
      rig.clock.refusesSound = true
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertTrue(rig.clock.staysAwake)
      rig.clock.refusesSound = false
      rig.run(1)
      XCTAssertTrue(rig.outbox.last.playing)

      rig.clock.isInCall = true
      rig.registry.hear(.lineIsBusy)
      rig.registry.hear(.callBegins)
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.clock.staysAwake, "the line may be free in a moment")
      rig.run(1.5)
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertFalse(rig.clock.staysAwake, "it was an alarm")
    }
  }

  func testAnAlarmThatEndsDuringTheCallLetsNothingPlayIntoIt() {
    for words in [[SkySoundWord.lineIsBusy], [.lineIsBusy, .callBegins], [.callBegins, .lineIsBusy, .callBegins]] {
      onEach { rig, _, engine in
        rig.clock.isInCall = true
        for word in words { rig.registry.hear(word) }
        rig.registry.hear(.callEnds(mayPlay: true))
        XCTAssertFalse(engine.wantsPlay)
        rig.clock.isInCall = false
        rig.registry.hear(.lineIsFree)
        XCTAssertTrue(rig.outbox.last.playing)
      }
    }
  }

  func testAReturnDuringTheCallPlaysNothingIntoIt() {
    onEach { rig, _, engine in
      rig.clock.isInCall = true
      rig.registry.hear(.callBegins)
      rig.registry.appIsAway()
      rig.registry.appIsBack()
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.clock.isInCall = false
      rig.registry.hear(.lineIsFree)
      XCTAssertTrue(rig.outbox.last.playing)
      let asked = rig.clock.soundsAsked
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertEqual(rig.clock.soundsAsked, asked, "the system's word comes behind it, and changes nothing")
    }
  }

  func testATryDuringTheCallPlaysNothingIntoIt() {
    onEach { rig, _, engine in
      engine.atLoad = { engine.fail(FailureMapper.lostConnection) }
      engine.fail(FailureMapper.lostConnection)
      rig.clock.isInCall = true
      rig.registry.hear(.callBegins)
      rig.registry.appIsAway()
      rig.registry.appIsBack()
      engine.atLoad = nil
      rig.run(30)
      XCTAssertEqual(engine.loads.last?.request.autoPlay, false)
      engine.comeUp()
      XCTAssertFalse(engine.wantsPlay)
      rig.clock.isInCall = false
      rig.registry.hear(.lineIsFree)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  /// They know that somebody is on the line. The next film plays too, until the next call.
  func testWhoeverPressesPlayDuringTheCallHearsTheFilm() {
    onEach { rig, player, engine in
      let film = engine === rig.mpv ? SkyOpenRequest.dash() : .film()
      rig.clock.isInCall = true
      rig.registry.hear(.callBegins)
      player.play()
      XCTAssertTrue(rig.outbox.last.playing)
      rig.registry.appIsAway()
      rig.registry.appIsBack()
      XCTAssertTrue(rig.outbox.last.playing)
      rig.open(player, film)
      engine.comeUp()
      XCTAssertTrue(rig.outbox.last.playing)
      rig.clock.isInCall = false
      rig.registry.hear(.lineIsFree)
      XCTAssertTrue(rig.outbox.last.playing)

      for isInterrupted in [true, false] {
        rig.clock.isInCall = true
        if isInterrupted { rig.registry.hear(.callBegins) }
        rig.open(player, film)
        engine.comeUp()
        XCTAssertFalse(engine.wantsPlay, "another call")
        player.play()
        XCTAssertTrue(rig.outbox.last.playing)
        rig.clock.isInCall = false
        rig.registry.hear(.lineIsFree)
      }
    }
  }

  /// AVPlayer's own button in picture-in-picture plays before anybody asks.
  func testTheWindowsOwnButtonAsksForTheSoundToo() {
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      rig.clock.refusesSound = true
      rig.clock.isInCall = true
      engine.playsOnByItself()
      XCTAssertEqual(rig.clock.soundsAsked, 1)
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      (rig.clock.refusesSound, rig.clock.isInCall) = (false, false)
      rig.registry.hear(.lineIsFree)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  // MARK: the system refuses, and nobody calls

  /// In the background it does so at times. No end of a call would follow.
  func testARefusalWithoutACallIsAskedAboutAgain() {
    onEach { rig, player, engine in
      player.change { $0.backgroundPlayback = true }
      rig.registry.appIsAway()
      rig.registry.hear(.callBegins)
      rig.clock.refusesSound = true
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.clock.refusesSound = false
      rig.run(1.5)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testItIsAskedAboutAThirdTimeAndThenAtTheReturn() {
    onEach { rig, player, engine in
      rig.clock.mayBeStopped = { false }
      player.change { $0.backgroundPlayback = true }
      rig.registry.appIsAway()
      rig.registry.hear(.callBegins)
      rig.clock.refusesSound = true
      rig.registry.hear(.callEnds(mayPlay: true))
      let snapshots = rig.outbox.snapshots().count
      rig.run(60)
      XCTAssertEqual(rig.clock.soundsAsked, 4)
      XCTAssertEqual(rig.clock.alarms, 0, "nothing runs at rest")
      XCTAssertEqual(rig.outbox.snapshots().count, snapshots, "nobody sees it try")
      rig.clock.refusesSound = false
      rig.registry.appIsBack()
      XCTAssertTrue(rig.outbox.last.playing)
      XCTAssertTrue(engine.wantsPlay)
    }
  }

  func testAPauseEndsTheAsking() {
    onEach { rig, player, engine in
      rig.registry.hear(.callBegins)
      rig.clock.refusesSound = true
      rig.registry.hear(.callEnds(mayPlay: true))
      player.pause()
      rig.clock.refusesSound = false
      rig.run(10)
      XCTAssertFalse(engine.wantsPlay)
      XCTAssertEqual(rig.clock.soundsAsked, 1)
    }
  }

  /// The first is still from the call, and comes when the call is over.
  func testOnlyTheNewestAnswerCounts() {
    onEach { rig, player, engine in
      rig.registry.hear(.callBegins)
      rig.clock.givesSoundAtOnce = false
      player.play()
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertEqual(rig.clock.soundsAsked, 2)
      rig.clock.answersSound(false)
      XCTAssertFalse(rig.outbox.last.paused)
      rig.clock.answersSound(true)
      XCTAssertTrue(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  /// The system takes the session of a playing app with them.
  func testPulledHeadphonesTakeTheSoundAlong() {
    onEach { rig, player, _ in
      rig.registry.hear(.headphonesGone)
      player.play()
      XCTAssertEqual(rig.clock.soundsAsked, 1)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  /// The system stops an app that is silent in the background, and takes its sound every time.
  func testEachPlayOnTheLockScreenAsksForTheSound() {
    onEach { rig, player, engine in
      player.change { $0.backgroundPlayback = true }
      rig.registry.appIsAway()
      for asked in 1...3 {
        engine.press(.pause)
        rig.clock.sleep(600)
        engine.press(.play)
        XCTAssertEqual(rig.clock.soundsAsked, asked)
        XCTAssertTrue(rig.outbox.last.playing)
      }
    }
  }

  // MARK: a call and an outage

  func testACallThatComesBeforeTheOutage() {
    onEach { rig, _, engine in
      rig.registry.hear(.callBegins)
      engine.fail(FailureMapper.lostConnection)
      XCTAssertTrue(rig.outbox.last.paused)
      rig.registry.hear(.callEnds(mayPlay: true))
      rig.run(1.5)
      XCTAssertEqual(engine.loads.count, 2)
      engine.comeUp()
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  /// The call comes between two tries, when no engine is at it.
  func testACallThatComesBehindTheOutage() {
    onEach { rig, _, engine in
      engine.atLoad = { engine.fail(FailureMapper.lostConnection) }
      engine.fail(FailureMapper.lostConnection)
      rig.registry.hear(.callBegins)
      XCTAssertTrue(rig.outbox.last.paused)
      engine.atLoad = nil
      rig.run(30)
      XCTAssertEqual(engine.loads.last?.request.autoPlay, false, "nobody hears it during the call")
      engine.comeUp()
      rig.registry.hear(.callEnds(mayPlay: true))
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testACallWhileItOpens() {
    let rig = PlayerRig(platform: .iOS)
    rig.open(rig.player(), .film())
    rig.registry.hear(.callBegins)
    XCTAssertFalse(rig.aether.wantsPlay)
    rig.aether.comeUp()
    XCTAssertTrue(rig.outbox.last.paused)
    rig.registry.hear(.callEnds(mayPlay: true))
    XCTAssertTrue(rig.outbox.last.playing)
    rig.check()
  }

  // MARK: the system's sound service begins anew

  func testWithoutTheSystemsSoundItIsLoadedAgain() {
    onEach { rig, _, engine in
      rig.registry.hear(.isLost)
      XCTAssertEqual(engine.asked.first, "sound is lost")
      XCTAssertEqual(engine.loads.count, 2)
      XCTAssertEqual(Double(engine.loads.last?.request.startMs ?? 0), 10_000, accuracy: 1000)
      XCTAssertEqual(rig.clock.soundsAsked, 1, "an engine sets up the session once in its life")
      engine.comeUp()
      XCTAssertTrue(rig.outbox.last.playing)
      XCTAssertEqual(rig.outbox.failures().filter { !$0.recoverable }, [])
    }
  }

  /// The engine loads by itself while the answer is on its way.
  func testTheEnginesOwnLoadLosesNoPlay() {
    onEach { rig, player, engine in
      rig.registry.hear(.callBegins)
      rig.clock.givesSoundAtOnce = false
      player.play()
      engine.beginOwnLoad(at: 10)
      rig.clock.givesSound()
      engine.comeUp(at: 10)
      XCTAssertTrue(engine.wantsPlay)
      XCTAssertTrue(rig.outbox.last.playing)
    }
  }

  func testNothingOpenHearsNothing() {
    let rig = PlayerRig(platform: .iOS)
    _ = rig.player()
    for word in [SkySoundWord.callBegins, .callEnds(mayPlay: true), .lineIsFree, .headphonesGone, .isLost] {
      rig.registry.hear(word)
    }
    XCTAssertEqual(rig.outbox.story, [])
  }
}

/// With the real backend for mpv.
@MainActor
final class CardBehindTheFilmTests: XCTestCase {
  private final class OnlyMpv: BackendFactory {
    let backend: MpvBackend
    init(_ backend: MpvBackend) { self.backend = backend }
    func aether() -> (any PlayerBackend)? { nil }
    func mpv() -> (any PlayerBackend)? { backend }
  }

  /// Its window closes while it is stopped, and says so to a player that is about to go.
  func testNoCardStaysBehindAPlayerThatGoes() {
    for another in [true, false] {
      let clock = HandClock()
      let (port, stage) = (ScriptedMpv(), ScriptedStage())
      let backend = MpvBackend(port: port, stage: stage, subtitles: ScriptedFiles(), system: clock)
      let registry = PlayerRegistry(
        platform: .iOS, facts: .planned, factory: OnlyMpv(backend), outbox: RecordingOutbox(clock), system: clock)
      let player = registry.player(registry.create())!
      player.open(.dash(), openId: 1)
      port.takes()
      port.starts()
      port.opens(length: 600)
      port.shows(at: 0)
      stage.hasWindow = true
      XCTAssertNotNil(stage.cards.last ?? nil)
      if another {
        registry.player(registry.create())!.open(nil, openId: 1)
      } else {
        registry.dispose(player.id)
      }
      XCTAssertEqual(stage.cards.last, .some(nil), another ? "another player" : "disposed")
    }
  }
}
