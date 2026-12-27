import XCTest

@testable import SkyPlayerCore

/// The lock screen, the control center and the buttons of headphones: what they do, and what they show.
@MainActor
final class SystemControlsTests: XCTestCase {
  private func film(_ rig: PlayerRig, _ request: SkyOpenRequest = .dash()) -> (DarwinPlayer, ScriptedBackend) {
    let player = rig.player()
    rig.open(player, request)
    let engine = rig.aether.phase == .idle ? rig.mpv : rig.aether
    engine.comeUp()
    rig.run(100)
    engine.goOn()
    engine.forget()
    rig.outbox.forget()
    return (player, engine)
  }

  private func commands(_ rig: PlayerRig) -> [SkyRemoteCommand] {
    rig.outbox.events().compactMap { if case .remote(let command) = $0 { command } else { nil } }
  }

  // MARK: buttons

  func testEachPressIsCarriedOutOnceAndTold() {
    for request in [SkyOpenRequest.film(), .dash()] {
      let rig = PlayerRig()
      let (_, engine) = film(rig, request)
      engine.press(.pause)
      XCTAssertEqual(engine.asked, ["pause"])
      XCTAssertTrue(rig.outbox.last.paused)
      engine.press(.play)
      engine.press(.toggle)
      engine.press(.toggle)
      XCTAssertEqual(engine.asked, ["pause", "play", "pause", "play"])
      XCTAssertEqual(
        commands(rig), [.pause, .play, .pause, .play].map { SkyRemoteCommand($0, handled: true) },
        "Dart hears of a play or a pause, and never has to guess")
      rig.check()
    }
  }

  func testASkipIsASeekLikeAnyOther() {
    let rig = PlayerRig()
    let (_, engine) = film(rig)
    engine.press(.skip(seconds: 10))
    XCTAssertEqual(engine.asked, ["seek 110000"])
    XCTAssertEqual(rig.outbox.last.positionMs, 110_000, "at once, as after a seek of Dart's")
    engine.press(.skip(seconds: 10))
    XCTAssertEqual(engine.asked.last, "seek 120000", "from where the first one goes")
    engine.press(.seek(toMs: 30_000))
    engine.press(.skip(seconds: -45))
    XCTAssertEqual(engine.asked.last, "seek 0")
    engine.press(.seek(toMs: 599_000))
    engine.press(.skip(seconds: 10))
    XCTAssertEqual(engine.asked.last, "seek 600000")
    engine.land()
    XCTAssertEqual(
      commands(rig).map(\.action), [.seekForward, .seekForward, .seekTo, .seekBackward, .seekTo, .seekForward])
    XCTAssertEqual(commands(rig)[2], SkyRemoteCommand(.seekTo, positionMs: 30_000, handled: true))
    XCTAssertTrue(commands(rig).allSatisfy(\.handled))
    rig.check()
  }

  func testInAChannelASkipStaysInItsWindow() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.route = .aetherBypass
    rig.aether.isLive = true
    rig.aether.window = 40...100
    rig.open(player, .hls())
    rig.aether.comeUp(at: 45)
    rig.aether.forget()
    rig.aether.press(.skip(seconds: -10))
    XCTAssertEqual(rig.aether.asked, ["seek 40000"])
    rig.aether.land()
    rig.aether.press(.skip(seconds: 90))
    XCTAssertEqual(rig.aether.asked.last, "seek 100000")
    rig.aether.land()
    rig.check()
  }

  func testWhereNothingCanBeSoughtASkipIsNothing() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.isLive = true
    rig.open(player, .hls())
    rig.aether.comeUp()
    rig.aether.forget()
    rig.aether.press(.skip(seconds: 10))
    rig.aether.press(.seek(toMs: 0))
    XCTAssertEqual(rig.aether.asked, [])
    XCTAssertEqual(commands(rig), [], "nobody has to do anything about it")
    rig.check()
  }

  /// A film that the viewer has to watch in one go, or a guest in a room where another one leads.
  func testWhereTheAppAllowsNoSeekTheControlsOfferNone() {
    for request in [SkyOpenRequest.film(), .dash()] {
      let rig = PlayerRig()
      let (player, engine) = film(rig, request)
      player.change { $0.metadata = SkyMetadata(title: "Film", canSeek: false) }
      XCTAssertEqual(engine.cards.last?.isSeekable, false)
      engine.forget()
      engine.press(.skip(seconds: 10))
      engine.press(.seek(toMs: 0))
      XCTAssertEqual(engine.asked, [])
      XCTAssertEqual(commands(rig), [])
      player.seek(toMs: 30_000, keyframe: false, seekId: 1)
      XCTAssertEqual(engine.asked, ["seek 30000"], "the app itself may")
      engine.land()
      XCTAssertTrue(rig.outbox.last.isSeekable, "the film itself hasn't changed")
      player.change { $0.metadata = SkyMetadata(title: "Film") }
      XCTAssertEqual(engine.cards.last?.isSeekable, true)
      engine.press(.skip(seconds: 10))
      XCTAssertEqual(engine.asked.last, "seek 40000")
      engine.land()
      rig.check()
    }
  }

  func testAnotherEpisodeIsTheAppsBusiness() {
    let rig = PlayerRig()
    let (_, engine) = film(rig)
    engine.press(.next)
    engine.press(.previous)
    XCTAssertEqual(engine.asked, [])
    XCTAssertEqual(
      commands(rig), [SkyRemoteCommand(.next, handled: false), SkyRemoteCommand(.previous, handled: false)])
    rig.check()
  }

  func testBehindTheEndAPlayIsTheAppsBusiness() {
    let rig = PlayerRig()
    let (_, engine) = film(rig)
    engine.playToTheEnd()
    engine.forget()
    engine.press(.play)
    XCTAssertEqual(engine.asked, [])
    XCTAssertEqual(commands(rig).last, SkyRemoteCommand(.play, handled: false))
    rig.check()
  }

  func testAPressBetweenTwoTriesCountsForTheNextOne() {
    let rig = PlayerRig()
    let (_, engine) = film(rig)
    engine.atLoad = { [unowned engine] in engine.fail(FailureMapper.lostConnection) }
    engine.fail(FailureMapper.lostConnection)
    engine.press(.skip(seconds: 10))
    engine.press(.pause)
    engine.atLoad = nil
    rig.run(20)
    XCTAssertEqual(engine.loads.last?.request.startMs, 110_000)
    XCTAssertEqual(engine.loads.last?.request.autoPlay, false)
    engine.comeUp()
    rig.check()
  }

  // MARK: the card

  private let named = SkyMetadata(title: "Film", durationMs: 600_000)

  func testTheCardIsWrittenAtAChangeAloneAndCountsByItself() {
    let rig = PlayerRig()
    let player = rig.player()
    player.change { $0.metadata = SkyMetadata(title: "Film") }
    rig.open(player, .dash(start: 50_000))
    XCTAssertEqual(rig.mpv.cards.last, SkyCard(named: "Film", positionMs: 50_000, rate: 0))
    rig.mpv.comeUp()
    XCTAssertEqual(
      rig.mpv.cards.last, SkyCard(named: "Film", positionMs: 50_000, durationMs: 600_000, rate: 1, isSeekable: true))
    let count = rig.mpv.cards.count
    rig.run(60)
    XCTAssertEqual(rig.mpv.cards.count, count, "the system counts on by itself")
    player.pause()
    XCTAssertEqual(rig.mpv.cards.count, count + 1)
    XCTAssertEqual(rig.mpv.cards.last?.rate, 0)
    XCTAssertEqual(rig.mpv.cards.last?.positionMs, 110_000)
    rig.run(60)
    XCTAssertEqual(rig.mpv.cards.count, count + 1)
    player.play()
    player.change { $0.rate = 2 }
    XCTAssertEqual(rig.mpv.cards.last?.rate, 2)
    rig.run(20)
    XCTAssertEqual(rig.mpv.cards.count, count + 3)
    rig.check()
  }

  func testALandedSeekIsOnTheCard() {
    let rig = PlayerRig()
    let (player, _) = film(rig)
    player.seek(toMs: 300_000, keyframe: false, seekId: 1)
    rig.mpv.land()
    XCTAssertEqual(rig.mpv.cards.last?.positionMs, 300_000)
    XCTAssertEqual(rig.mpv.cards.last?.rate, 1)
    rig.check()
  }

  func testAStallStandsStillOnTheCard() {
    let rig = PlayerRig()
    let (_, engine) = film(rig)
    engine.stall()
    XCTAssertEqual(rig.mpv.cards.last?.rate, 0)
    engine.goOn()
    XCTAssertEqual(rig.mpv.cards.last?.rate, 1)
    rig.check()
  }

  func testTheNameOutlivesAnOpenAndNullClearsIt() {
    let rig = PlayerRig()
    let (player, _) = film(rig)
    player.change { $0.metadata = SkyMetadata(title: "Film") }
    XCTAssertEqual(rig.mpv.cards.last?.metadata?.title, "Film")
    rig.open(player, .dash())
    rig.mpv.comeUp()
    XCTAssertEqual(rig.mpv.cards.last?.metadata?.title, "Film")
    player.change { $0.metadata = nil }
    XCTAssertNil(rig.mpv.cards.last?.metadata)
    var request = SkyOpenRequest.dash()
    request.metadata = SkyMetadata(title: "The next", durationMs: 500_000)
    rig.open(player, request)
    XCTAssertEqual(rig.mpv.cards.last?.metadata?.title, "The next")
    XCTAssertEqual(rig.mpv.cards.last?.durationMs, 500_000, "until the engine knows it")
    rig.mpv.comeUp()
    XCTAssertEqual(rig.mpv.cards.last?.durationMs, 600_000)
    rig.check()
  }

  /// The one that comes gets it anew: its own was taken off by its `stop`.
  func testOnlyTheEngineThatPlaysHasTheCard() {
    let rig = PlayerRig()
    let (player, _) = film(rig)
    rig.open(player, .film())
    let count = rig.mpv.cards.count
    rig.aether.comeUp()
    rig.run(10)
    XCTAssertEqual(rig.mpv.cards.count, count)
    rig.open(player, .dash())
    XCTAssertGreaterThan(rig.mpv.cards.count, count)
    rig.mpv.comeUp()
    player.stop()
    let atRest = rig.mpv.cards.count
    rig.run(10)
    player.change { $0.metadata = SkyMetadata(title: "Too late") }
    XCTAssertEqual(rig.mpv.cards.count, atRest, "nothing plays")
    rig.check()
  }

  func testTheCardStandsBehindTheEndUntilSomethingComes() {
    let rig = PlayerRig()
    let (_, engine) = film(rig)
    engine.playToTheEnd()
    XCTAssertEqual(rig.mpv.cards.last?.rate, 0)
    rig.check()
  }
}

extension SkyCard {
  init(named title: String, positionMs: Int64, durationMs: Int64 = 0, rate: Double, isSeekable: Bool = false) {
    self.init(
      metadata: SkyMetadata(title: title), positionMs: positionMs, durationMs: durationMs, rate: rate,
      isPaused: false, isLive: false, isSeekable: isSeekable)
  }
}
