import XCTest

@testable import SkyPlayerCore

/// The last picture stays over the place where the next one comes: while the same source opens again.
@MainActor
final class KeptPictureTests: XCTestCase {
  private let surface = TestSurface()

  /// A film that has shown its picture at 60 s.
  private func playing(_ rig: PlayerRig, _ request: SkyOpenRequest = .film()) -> DarwinPlayer {
    let player = rig.player()
    player.attach(surface)
    rig.open(player, request)
    rig.aether.comeUp(at: 60)
    rig.run(1)
    XCTAssertNil(surface.still)
    return player
  }

  private func again(_ request: SkyOpenRequest = .film(start: 60_000)) -> SkyOpenRequest {
    var again = request
    again.keepsPicture = true
    return again
  }

  func testItStaysFromTheFailureUntilTheSameFilmHasAPicture() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.aether.fail(.lasting)
    XCTAssertEqual(rig.outbox.snapshots(of: player).last?.state, .failed)
    let still = surface.still
    XCTAssertNotNil(still)

    // The engine is let go after a while, and takes its picture along.
    rig.run(15)
    XCTAssertTrue(rig.aether.asked.contains("stop"))
    XCTAssertTrue(surface.still === still)

    rig.open(player, again())
    rig.aether.know()
    rig.run(3)
    XCTAssertTrue(surface.still === still)
    rig.aether.show()
    XCTAssertNil(surface.still)
    rig.check()
  }

  func testItOutlivesATryThatNeverShowsAPicture() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.aether.fail(.lasting)
    let still = surface.still
    for _ in 0..<3 {
      rig.open(player, again())
      rig.aether.fail(.lasting)
      XCTAssertTrue(surface.still === still)
    }
    rig.check()
  }

  func testAFilmThatPlaysOpensAgainOverIt() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.open(player, again())
    XCTAssertNotNil(surface.still)
    rig.aether.comeUp()
    XCTAssertNil(surface.still)
    // The next time it is a new one.
    rig.open(player, again())
    XCTAssertEqual(rig.aether.stills, 2)
    rig.check()
  }

  func testAnotherFilmTakesItAway() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.aether.fail(.lasting)
    XCTAssertNotNil(surface.still)
    rig.open(player, .film("next.mkv"))
    XCTAssertNil(surface.still)
    rig.check()
  }

  /// The layer still has the film before, and that one is none of this one's.
  func testAnotherFilmThatFailsBeforeItsPictureLeavesNone() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.open(player, .film("next.mkv"))
    rig.aether.fail(.lasting)
    XCTAssertEqual(rig.outbox.snapshots(of: player).last?.state, .failed)
    XCTAssertNil(surface.still)
    rig.open(player, again(.film("next.mkv")))
    rig.aether.fail(.lasting)
    XCTAssertNil(surface.still)
    rig.check()
  }

  func testTheEnginesOwnTriesKeepItToo() {
    let rig = PlayerRig()
    _ = playing(rig)
    rig.clock.refusal = .away
    rig.aether.fail(.away)
    rig.run(5)
    rig.clock.refusal = nil
    rig.run(20)
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertNotNil(surface.still)
    rig.aether.comeUp()
    XCTAssertNil(surface.still)
    rig.check()
  }

  func testItStaysWhereTheOtherEngineTakesTheFilmOver() {
    let rig = PlayerRig()
    _ = playing(rig)
    rig.aether.fail(.notHere)
    XCTAssertEqual(rig.mpv.loads.count, 1)
    XCTAssertNotNil(surface.still)
    rig.mpv.comeUp()
    XCTAssertNil(surface.still)
    rig.check()
  }

  /// mpv's picture goes a quarter of a second before mpv says why, and that was black.
  func testAnEngineThatLosesItsPictureBeforeItFailsLeavesIt() {
    let rig = PlayerRig()
    let player = rig.player()
    player.attach(surface)
    rig.open(player, .dash())
    rig.mpv.comeUp(at: 60)
    rig.run(1)
    let still = rig.mpv.losesPicture()
    XCTAssertTrue(surface.still === still)
    rig.run(1)
    XCTAssertTrue(surface.still === still, "no look takes it off")
    rig.mpv.fail(.lasting)
    XCTAssertTrue(surface.still === still)

    rig.open(player, again(.dash(start: 60_000)))
    XCTAssertTrue(surface.still === still)
    rig.mpv.comeUp()
    XCTAssertNil(surface.still)
    rig.check()
  }

  func testAPictureThatIsLostElsewhereOrAfterAStopIsNoneOfOurs() {
    let rig = PlayerRig(platform: .iOS)
    let player = rig.player()
    player.attach(surface)
    rig.open(player, .dash())
    rig.mpv.comeUp(at: 60)
    rig.mpv.shows(on: false, true)
    rig.mpv.losesPicture()
    XCTAssertNil(surface.still)
    rig.mpv.shows(on: false, false)
    rig.mpv.show()
    player.stop()
    rig.mpv.losesPicture()
    XCTAssertNil(surface.still)
    rig.check()
  }

  func testAFirstOpenHasNone() {
    let rig = PlayerRig()
    let player = rig.player()
    player.attach(surface)
    rig.open(player, again())
    XCTAssertNil(surface.still)
    XCTAssertEqual(rig.aether.stills, 0)
    rig.check()
  }

  func testWhoeverStopsTakesItAway() {
    for end in [{ $0.stop() }, { [surface] in $0.detach(surface) }] as [(DarwinPlayer) -> Void] {
      let rig = PlayerRig()
      let player = playing(rig)
      rig.aether.fail(.lasting)
      XCTAssertNotNil(surface.still)
      end(player)
      XCTAssertNil(surface.still)
      rig.check()
    }
  }

  func testThePlayerThatLosesTheEnginesLosesIt() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.aether.fail(.lasting)
    let next = rig.player()
    rig.open(next, .film("next.mkv"))
    XCTAssertNil(surface.still)
    withExtendedLifetime(player) {}
    rig.check()
  }

  func testAPlayerThatIsGoneTakesItAlong() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.aether.fail(.lasting)
    rig.registry.dispose(player.id)
    XCTAssertNil(surface.still)
  }

  func testAViewThatComesMeanwhileShowsIt() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.aether.fail(.lasting)
    let (still, new) = (surface.still, TestSurface())
    player.attach(new)
    XCTAssertTrue(new.still === still)
    XCTAssertNil(surface.still)
    // Flutter lets go of the old one last.
    player.detach(surface)
    XCTAssertTrue(new.still === still)
    rig.check()
  }

  func testSoundAloneShowsNoPictureOfTheFilmBefore() {
    let rig = PlayerRig()
    let player = playing(rig)
    rig.aether.atLoad = { rig.aether.needsPicture = false }
    rig.open(player, again())
    XCTAssertNotNil(surface.still)
    rig.aether.comeUp()
    XCTAssertNil(surface.still)
    rig.check()
  }

  func testAPictureThatShowsElsewhereIsLeftThere() {
    for tv in [false, true] {
      let rig = PlayerRig(platform: .iOS)
      let player = playing(rig)
      rig.aether.shows(on: tv, true)
      rig.open(player, again())
      XCTAssertNil(surface.still)
      rig.check()
    }
  }
}

extension FailureMapper.Finding {
  fileprivate static let lasting = FailureMapper.wrongKey
  fileprivate static let away = FailureMapper.lostConnection
  fileprivate static let notHere = FailureMapper.notForAVPlayer
}
