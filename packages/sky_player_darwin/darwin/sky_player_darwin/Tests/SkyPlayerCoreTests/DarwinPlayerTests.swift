import XCTest

@testable import SkyPlayerCore

/// What `DarwinPlayer` makes of Dart's calls. When it goes wrong: `PlayerOutageTests`.
@MainActor
final class DarwinPlayerTests: XCTestCase {
  private let english = SkyTrack(type: .audio, id: "a:1", label: "English", language: "eng", selected: true)
  private let hindi = SkyTrack(type: .audio, id: "a:2", label: "Hindi", language: "hin")
  private let subtitle = SkyTrack(type: .text, id: "t:3", label: "English", language: "eng")
  private let file = SkySubtitle(url: URL(string: "https://films.example/sub.srt")!)

  // MARK: open

  func testAnOpenShowsTheNewSourceAtOnceAndPlaysIt() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film(start: 90_000, autoPlay: false))
    XCTAssertEqual(rig.outbox.story, ["opening"])
    XCTAssertEqual(rig.outbox.last, SkySnapshot(state: .opening, paused: true, positionMs: 90_000, bufferedMs: 90_000))
    XCTAssertEqual(rig.aether.loads.count, 1)
    XCTAssertEqual(rig.aether.loads.last?.request, .film(start: 90_000, autoPlay: false))
    XCTAssertEqual(rig.mpv.asked, [], "nobody needs it")

    rig.aether.route = .aetherLoopback
    rig.aether.tracks = [english]
    rig.aether.comeUp()
    XCTAssertEqual(
      rig.outbox.story, ["opening", "opening", "tracks 1", "ready", "size"], "the second one shows the route")
    XCTAssertEqual(rig.outbox.last.positionMs, 90_000)
    XCTAssertEqual(rig.outbox.last.durationMs, 600_000)
    XCTAssertFalse(rig.outbox.last.playing)
    rig.check()
  }

  func testCreateSaysNothingAndAsksNoEngine() {
    let rig = PlayerRig()
    _ = rig.player()
    rig.run(60)
    XCTAssertEqual(rig.outbox.story, [])
    XCTAssertEqual(rig.aether.asked + rig.mpv.asked, [])
    XCTAssertEqual(rig.clock.alarms, 0)
  }

  func testTwoOpensAndAStopInOneBreath() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film("one.mkv"))
    rig.open(player, .film("two.mkv", start: 5000))
    player.stop()
    XCTAssertEqual(rig.outbox.story, ["opening", "opening", "idle"])
    XCTAssertEqual(rig.outbox.entries.map(\.openId), [1, 2, 2])
    XCTAssertEqual(rig.outbox.last, .idle)
    XCTAssertEqual(rig.aether.loads.map(\.request.source.url.lastPathComponent), ["one.mkv", "two.mkv"])
    XCTAssertEqual(rig.aether.asked.last, "stop")
    player.stop()
    player.play()
    rig.run(60)
    XCTAssertEqual(rig.outbox.story.count, 3, "nothing is open, so nothing is told")
    XCTAssertEqual(rig.clock.alarms, 0)
    rig.check()
  }

  func testWhatNoEngineTakesIsRefusedAndTheOldFilmFallsSilent() {
    var onThisDevice = SkyOpenRequest.film()
    onThisDevice.source.url = URL(filePath: "/private/film.mkv")
    let refused: [(SkyOpenRequest?, SkyFailureKind)] = [
      (nil, .unsupported), (.film(drm: .widevine), .drm), (onThisDevice, .unsupported),
    ]
    for (request, kind) in refused {
      let rig = PlayerRig()
      let player = rig.player()
      rig.open(player, .film())
      rig.aether.comeUp()
      rig.aether.forget()
      rig.outbox.forget()
      rig.open(player, request)
      XCTAssertEqual(rig.outbox.story, ["failed", "failed \(kind)"])
      XCTAssertEqual(rig.outbox.entries.map(\.openId), [2, 2])
      XCTAssertEqual(rig.aether.asked, ["pause"], "the next mirror may follow at once")
      rig.run(11)
      XCTAssertEqual(rig.aether.asked, ["pause", "stop"], "nobody came")
      XCTAssertEqual(rig.clock.alarms, 0)
      rig.check()
    }
  }

  func testWithoutAnEngineASourceIsRefused() {
    let rig = PlayerRig()
    rig.mpv.isMissing = true
    rig.open(rig.player(), .dash())
    XCTAssertEqual(rig.outbox.story, ["failed", "failed unsupported"])
    rig.check()
  }

  func testAnOpenAnswersWhateverStillWaitsAndDropsTheLateAnswer() {
    for ends in ["open", "stop", "dispose"] {
      let rig = PlayerRig()
      let player = rig.player()
      rig.open(player, .film())
      rig.aether.comeUp()
      var answers: [String] = []
      player.addSubtitle(file) { answers.append("file \($0)") }
      player.seekPreview(atMs: 1000, maxWidth: 200) { answers.append("picture \($0 != nil)") }
      player.enterPictureInPicture { answers.append("pip \($0)") }
      XCTAssertEqual(answers, [])
      switch ends {
      case "open": rig.open(player, .film("next.mkv"))
      case "stop": player.stop()
      default: rig.registry.dispose(player.id)
      }
      XCTAssertEqual(Set(answers), ["file false", "picture false", "pip false"], ends)
      XCTAssertEqual(answers.count, 3, ends)
      rig.aether.answerFiles(true)
      rig.aether.pictureAnswers.first?(Data([1]))
      rig.aether.pipAnswers.first?(true)
      XCTAssertEqual(answers.count, 3, ends)
      rig.open(player, .film("another.mkv"))
      XCTAssertEqual(rig.aether.loads.last?.picks.added, [], "\(ends): the file belongs to the film before")
    }
  }

  /// Its window is on the way and stays for the next load. The app would take a "no" for the last word on it.
  func testAWindowThatIsOnItsWayIsNoNo() {
    for ends in ["open", "load"] {
      let rig = PlayerRig()
      let player = rig.player()
      rig.open(player, .film())
      rig.aether.comeUp()
      var answers: [Bool] = []
      player.enterPictureInPicture { answers.append($0) }
      rig.aether.shows(on: false, true)
      XCTAssertEqual(answers, [], "it isn't there yet")
      if ends == "open" { rig.open(player, .film("next.mkv")) } else { rig.aether.beginOwnLoad(at: 10) }
      if ends == "open" { XCTAssertEqual(answers, [true]) }
      rig.aether.pipAnswers.first?(true)
      XCTAssertEqual(answers, [true], ends)
      XCTAssertEqual(rig.outbox.events().filter { $0 == .pip(false) }, [], ends)
    }
  }

  func testAFilmThatFailsCallsAWindowOffThatIsNotThereYet() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    var answers: [Bool] = []
    player.enterPictureInPicture { answers.append($0) }
    rig.aether.fail(FailureMapper.lostConnection)
    XCTAssertEqual(rig.aether.asked.filter { $0 == "no pip" }, [], "it is tried again, and the window may come")
    rig.aether.fail(FailureMapper.wrongKey)
    XCTAssertEqual(rig.aether.asked.filter { $0 == "no pip" }, ["no pip"])
    XCTAssertEqual(answers, [false])
    rig.check()
  }

  /// mpv takes any stream without a size for a channel that comes about as fast as it plays, and at a channel's end its
  /// server is asked anew.
  func testAFilmWithoutASizeEndsOnMpvWhereItEnds() {
    struct Case {
      var start: Int64?
      var isKnown = false
      var why: FailureMapper.Finding? = FailureMapper.notForAVPlayer
      var hint: Bool?
      var ends = true
    }
    for it in [
      Case(start: 90_000), Case(isKnown: true), Case(why: FailureMapper.noLength),
      // Nobody has said or seen that it is a film. Some extensions hand over a channel as one, and it begins at 0 then.
      Case(ends: false), Case(start: 0, ends: false), Case(start: 0, why: FailureMapper.saysNoLength, ends: false),
      Case(start: 0, hint: true, ends: false),
    ] {
      let rig = PlayerRig()
      var request = SkyOpenRequest.film("film.ts", start: it.start)
      (request.source.isKnownFilm, request.source.isLiveHint) = (it.isKnown, it.hint)
      rig.open(rig.player(), request)
      if let why = it.why { rig.aether.fail(why) }
      rig.mpv.isLive = true
      rig.mpv.doubt = LiveProof.Doubt(end: nil)
      rig.mpv.comeUp()
      rig.run(20)
      rig.mpv.end()
      XCTAssertEqual(rig.outbox.last.state == .ended, it.ends, "\(it)")
    }
  }

  func testAChannelThatWasFoundOutIsAskedAnew() {
    let rig = PlayerRig()
    rig.open(rig.player(), .film("film.ts", start: 0))
    rig.aether.fail(FailureMapper.notForAVPlayer)
    rig.mpv.isLive = true
    rig.mpv.comeUp()
    XCTAssertTrue(rig.outbox.last.isLive)
    rig.mpv.end()
    XCTAssertNotEqual(rig.outbox.last.state, .ended)
  }

  /// AVPlayer plays its sound alone, in a window or on a TV. mpv may have it only where its picture is seen at once.
  func testAFilmWithoutItsPictureLeavesTheWindowOnlyForOneThatIsSeen() {
    struct Case {
      var platform = SkyPlatform.iOS
      var isTv = false
      var isAway = false
      var hasPage = true
      var goesToMpv = false
    }
    for it in [
      Case(goesToMpv: true), Case(isAway: true), Case(hasPage: false), Case(isTv: true), Case(isTv: true, isAway: true),
      Case(platform: .macOS), Case(platform: .macOS, isTv: true),
    ] {
      let rig = PlayerRig(platform: it.platform)
      let (player, page) = (rig.player(), TestSurface())
      if it.hasPage { player.attach(page) }
      rig.open(player, .hls())
      rig.aether.comeUp()
      rig.aether.shows(on: it.isTv, true)
      if it.isAway { rig.registry.appIsAway() }
      rig.aether.fail(FailureMapper.noPicture)
      XCTAssertEqual(rig.mpv.loads.count, it.goesToMpv ? 1 : 0, "\(it)")
      XCTAssertEqual(rig.outbox.last.state, it.goesToMpv ? .buffering : .failed, "\(it)")
      let last = rig.outbox.failures().last
      XCTAssertEqual(last?.kind, .decoder, "\(it)")
      XCTAssertEqual(last?.recoverable, it.goesToMpv, "\(it)")
      // It stays for the next source.
      XCTAssertEqual(rig.outbox.events().contains(.pip(false)), it.goesToMpv, "\(it)")
      rig.check()
    }
  }

  /// Nobody loses a window by it.
  func testAFilmWithoutItsPictureGoesToMpvInTheApp() {
    for platform in [SkyPlatform.iOS, .macOS] {
      let rig = PlayerRig(platform: platform)
      rig.open(rig.player(), .hls())
      rig.aether.comeUp()
      rig.aether.fail(FailureMapper.noPicture)
      XCTAssertEqual(rig.mpv.loads.count, 1)
    }
  }

  func testAWindowThatIsThereWaitsForTheNextFilm() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    player.enterPictureInPicture { _ in }
    rig.aether.shows(on: false, true)
    rig.aether.fail(FailureMapper.wrongKey)
    XCTAssertEqual(rig.aether.asked.filter { $0 == "no pip" }, [])
    rig.check()
  }

  func testEachAnswerComesOnceAndAFileTheEngineTookGoesWithTheNextLoad() {
    let rig = PlayerRig()
    let player = rig.player()
    var answers: [String] = []
    player.addSubtitle(file) { answers.append("file \($0)") }
    player.seekPreview(atMs: 1000, maxWidth: 200) { answers.append("picture \($0 != nil)") }
    player.enterPictureInPicture { answers.append("pip \($0)") }
    XCTAssertEqual(answers, ["file false", "picture false", "pip false"], "nothing is open")
    answers = []

    rig.open(player, .film())
    player.addSubtitle(file) { answers.append("file \($0)") }
    XCTAssertEqual(rig.aether.asked, ["load"])
    rig.aether.comeUp()
    XCTAssertEqual(rig.aether.asked.last, "add sub.srt", "it has waited until the engine knew its film")
    player.seekPreview(atMs: 1000, maxWidth: 200) { answers.append("picture \($0 != nil)") }
    player.enterPictureInPicture { answers.append("pip \($0)") }
    rig.aether.answerFiles(true)
    rig.aether.pictureAnswers.first?(Data([1]))
    rig.aether.pictureAnswers.first?(Data([1]))
    rig.aether.pipAnswers.first?(true)
    XCTAssertEqual(answers, ["file true", "picture true", "pip true"])

    rig.aether.fail(FailureMapper.lostConnection)
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertEqual(rig.aether.loads.last?.picks.added, [file])
    rig.check()
  }

  // MARK: another engine

  func testAnotherEngineIsLoadedWhenTheFirstHasLetGoWithAllThatWasCalledMeanwhile() {
    let rig = PlayerRig()
    let player = rig.player()
    let surface = TestSurface()
    player.attach(surface)
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.aether.stopsAtOnce = false
    rig.aether.forget()
    rig.open(player, .dash(start: 7000))
    XCTAssertEqual(rig.aether.asked, ["stop for the next", "attach nothing"])
    XCTAssertEqual(rig.mpv.loads.count, 0)
    player.pause()
    player.change { $0.volume = 0.5 }
    XCTAssertEqual(rig.outbox.last.paused, true, "it shows at once")
    XCTAssertEqual(rig.outbox.last.volume, 0.5)
    XCTAssertEqual(rig.aether.asked.count, 2, "the old engine has nothing to do with it")
    rig.run(0.6)
    rig.aether.isDone()
    XCTAssertEqual(rig.mpv.loads.count, 1)
    XCTAssertEqual(rig.mpv.loads.last?.request.startMs, 7000)
    XCTAssertEqual(rig.mpv.loads.last?.request.autoPlay, false)
    XCTAssertEqual(rig.mpv.loads.last?.settings.volume, 0.5)
    XCTAssertTrue(rig.mpv.surface === surface)
    rig.mpv.comeUp()
    XCTAssertEqual(rig.outbox.states(), [.opening, .ready, .opening, .ready])
    rig.check()
  }

  func testAStopInBetweenMakesThatALoadLess() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.stopsAtOnce = false
    rig.open(player, .dash())
    player.stop()
    rig.aether.isDone()
    XCTAssertEqual(rig.mpv.loads.count, 0)
    XCTAssertEqual(rig.aether.asked.last, "stop", "nothing comes after it any more, so it gives the sound back")
    rig.check()
  }

  func testTheSameEngineIsLoadedAtOnceAlsoWhileItStops() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.stopsAtOnce = false
    rig.open(player, .film("one.mkv"))
    rig.open(player, .dash())
    rig.open(player, .film("two.mkv"))
    XCTAssertEqual(rig.aether.loads.count, 2)
    rig.aether.isDone()
    XCTAssertEqual(rig.aether.loads.count, 2)
    XCTAssertEqual(rig.mpv.loads.count, 0, "nobody wants it any more")
    player.stop()
    rig.open(player, .film("three.mkv"))
    XCTAssertEqual(rig.aether.loads.count, 3)
    rig.aether.isDone()
    XCTAssertEqual(rig.aether.loads.count, 3)
    rig.check()
  }

  func testTheEndOfAnOldStopIsNotTakenForTheNewOnes() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.stopsAtOnce = false
    rig.open(player, .film("one.mkv"))
    rig.open(player, .dash())
    rig.open(player, .film("two.mkv"))
    rig.open(player, .dash())
    rig.aether.isDone(1)
    XCTAssertEqual(rig.mpv.loads.count, 0, "the second stop is still under way")
    rig.aether.isDone()
    XCTAssertEqual(rig.mpv.loads.count, 1)
    rig.check()
  }

  func testOneFilmAfterAnotherNeverGoesThroughAStop() {
    let rig = PlayerRig()
    let player = rig.player()
    player.attach(TestSurface())
    rig.open(player, .film("one.mkv"))
    rig.aether.comeUp()
    rig.aether.playToTheEnd()
    XCTAssertEqual(rig.outbox.last.state, .ended)
    rig.run(600)
    rig.open(player, .film("two.mkv"))
    rig.aether.comeUp()
    rig.open(player, .hls())
    XCTAssertEqual(rig.aether.asked, ["attach", "load", "load", "load"])
    rig.check()
  }

  // MARK: capabilities

  func testAColumnIsToldBehindTheSnapshotThatShowsItsRoute() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .hls())
    XCTAssertEqual(rig.outbox.story, ["opening", "can aether"])
    XCTAssertNil(rig.outbox.last.route, "the engine hasn't picked yet")
    XCTAssertEqual(player.capabilities, column(.aetherBypass))
    rig.aether.route = .aetherBypass
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.route, .aetherBypass)
    rig.outbox.forget()

    rig.aether.route = .aetherLoopback
    rig.aether.goOn()
    XCTAssertEqual(rig.outbox.story, ["ready", "can aether"])
    XCTAssertEqual(rig.outbox.events(), [.capabilities(column(.aetherLoopback))])
    rig.aether.route = .aetherSoftware
    rig.aether.goOn()
    XCTAssertEqual(rig.outbox.story, ["ready", "can aether", "ready"], "the same column needs no word")

    rig.open(player, .dash())
    XCTAssertEqual(rig.outbox.events().last, .capabilities(column(.mpv)))
    XCTAssertEqual(rig.outbox.last.route, .mpv)
    player.stop()
    XCTAssertEqual(rig.outbox.events().last, .capabilities(general()))
    rig.check()
  }

  /// A channel has none on a route where a film has some.
  func testWithoutPicturesForTheSeekBarTheCapabilitySaysSo() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    XCTAssertTrue(player.capabilities.seekPreviews, "nobody knows yet")
    rig.aether.hasPictures = false
    rig.aether.comeUp()
    XCTAssertFalse(player.capabilities.seekPreviews)
    var expected = column(.aetherLoopback)
    expected.seekPreviews = false
    XCTAssertTrue(rig.outbox.events().contains(.capabilities(expected)), "Dart hears of it")

    let words = rig.outbox.events().count
    rig.aether.hasPictures = nil
    rig.aether.goOn()
    XCTAssertEqual(rig.outbox.events().count, words, "a load that knows nothing yet takes nothing back")

    rig.open(player, .dash())
    rig.aether.hasPictures = true
    rig.mpv.comeUp()
    XCTAssertFalse(player.capabilities.seekPreviews, "none on mpv")
    player.stop()
    XCTAssertEqual(player.capabilities, general())
    rig.check()
  }

  func testNewFactsReachEveryPlayerThatWasCalledBefore() {
    let rig = PlayerRig()
    let (one, two, silent) = (rig.player(), rig.player(), rig.player())
    XCTAssertEqual(one.capabilities, general())
    rig.open(two, .hls())
    rig.outbox.forget()
    rig.registry.facts.displaySupportsHdr = true
    XCTAssertEqual(rig.outbox.entries.map(\.player), [one.id, two.id])
    XCTAssertEqual(rig.outbox.story, ["can aether", "can aether"])
    XCTAssertTrue(silent.capabilities.hdrOutput)
    rig.registry.facts.mpvPipOnMac = true
    XCTAssertEqual(rig.outbox.entries.count, 2, "nobody plays on mpv")
  }

  func testCapabilitiesForASourceAreThoseOfTheRouteItWillTake() {
    let rig = PlayerRig()
    let player = rig.player()
    XCTAssertEqual(player.capabilities(for: SkyOpenRequest.film().source), column(.aetherLoopback))
    XCTAssertEqual(player.capabilities(for: SkyOpenRequest.hls().source), column(.aetherBypass))
    XCTAssertEqual(player.capabilities(for: SkyOpenRequest.dash().source), column(.mpv))
    XCTAssertEqual(player.capabilities(for: nil), general())
  }

  func testAServersCookiesComeBackUnlessTheSourceBringsItsOwn() {
    let rig = PlayerRig()
    let player = rig.player()
    for own in [["cookie": "a=1"], ["Cookie": "a=1", "X-Name": "b"]] {
      for type in [SkySource.MediaType.hls, .dash] {
        let request = SkyOpenRequest.film(type: type, headers: own)
        XCTAssertFalse(player.capabilities(for: request.source).serverCookies)
        rig.open(player, request)
        XCTAssertFalse(player.capabilities.serverCookies)
      }
    }
    let other = SkyOpenRequest.film(type: .hls, headers: ["Referer": "b"])
    XCTAssertTrue(player.capabilities(for: other.source).serverCookies)
    rig.open(player, other)
    XCTAssertTrue(player.capabilities.serverCookies)
  }

  func testForTheDeviceTestsMpvPlaysWhatMayFallBackToIt() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.registry.sendsAllToMpv = true
    rig.open(player, .film())
    XCTAssertEqual(rig.mpv.loads.count, 1)
    XCTAssertEqual(player.capabilities(for: SkyOpenRequest.hls().source), column(.mpv))
    rig.open(player, .film(drm: .widevine))
    XCTAssertEqual(rig.outbox.failures().map(\.kind), [.drm])
  }

  private func column(_ route: SkyRoute) -> SkyCapabilities {
    CapabilityTable.capabilities(for: route, platform: .macOS, facts: .planned)
  }
  private func general() -> SkyCapabilities { CapabilityTable.general(platform: .macOS, facts: .planned) }

  // MARK: seeks

  func testASeekShowsAtOnceAndOnlyTheLastOneLands() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.outbox.forget()
    player.seek(toMs: 200_000, keyframe: false, seekId: 1)
    XCTAssertEqual(rig.outbox.story, ["buffering"])
    XCTAssertEqual(rig.outbox.last.positionMs, 200_000)
    XCTAssertFalse(rig.outbox.last.playing)
    XCTAssertEqual(rig.outbox.lastSeekId, 1)
    player.seek(toMs: 200_000, keyframe: true, seekId: 2)
    XCTAssertEqual(rig.outbox.snapshots().count, 2, "Dart waits for its number, also where nothing else is new")
    XCTAssertEqual(rig.outbox.lastSeekId, 2)
    player.seek(toMs: 300_000, keyframe: false, seekId: 3)

    rig.aether.land(rig.aether.seeks[0].number)
    rig.aether.land(rig.aether.seeks[1].number)
    XCTAssertEqual(rig.outbox.last.positionMs, 300_000, "the end of an old seek is nothing new")
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    rig.aether.land()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 300_000)
    XCTAssertEqual(rig.aether.asked.suffix(3), ["seek 200000", "seek 200000 roughly", "seek 300000"])
    rig.check()
  }

  func testASeekThatLandsInsideTheCall() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.aether.landsAtOnce = true
    rig.outbox.forget()
    player.seek(toMs: 200_000, keyframe: false, seekId: 1)
    XCTAssertEqual(rig.outbox.story, ["ready"])
    XCTAssertEqual(rig.outbox.last.positionMs, 200_000)
    XCTAssertEqual(rig.outbox.lastSeekId, 1)
    rig.check()
  }

  func testNoSeekIsTakenWhereNothingCanBeSought() {
    let rig = PlayerRig()
    let player = rig.player()
    player.seek(toMs: 5000, keyframe: false, seekId: 1)
    rig.open(player, .film())
    player.seek(toMs: 5000, keyframe: false, seekId: 2)
    XCTAssertEqual(rig.outbox.last.positionMs, 0, "nobody knows yet whether it can")
    rig.aether.comeUp()
    rig.aether.playToTheEnd()
    player.seek(toMs: 5000, keyframe: false, seekId: 3)
    player.seekToLiveEdge()
    XCTAssertEqual(rig.outbox.last.state, .ended)
    XCTAssertEqual(rig.aether.seeks.count, 0)
    XCTAssertEqual(rig.outbox.lastSeekId, 0)
    rig.check()
  }

  /// Dart waits for a word about its seek. "Not seekable" is one.
  func testASeekThatCannotBeTakenIsAnswered() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.isLive = true
    rig.aether.window = 0...100
    rig.open(player, .hls())
    rig.aether.comeUp(at: 90)
    rig.run(0.5)
    rig.outbox.forget()
    rig.aether.window = nil
    rig.aether.goOn()
    XCTAssertEqual(rig.outbox.snapshots(), [], "nobody has heard of it yet")
    player.seek(toMs: 40_000, keyframe: false, seekId: 1)
    XCTAssertEqual(rig.outbox.snapshots().map(\.isSeekable), [false])
    XCTAssertEqual(rig.outbox.lastSeekId, 0)
    XCTAssertEqual(rig.aether.seeks.count, 0)
    rig.run(60)
    XCTAssertEqual(rig.outbox.problems(), ["1000.5: the seeks are gone"], "and they are")
  }

  /// The place is new and its picture isn't there yet, but for Dart nothing has been `ready`.
  func testASeekBeforeTheFirstPictureIsStillOpening() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.know()
    player.seek(toMs: 40_000, keyframe: false, seekId: 1)
    rig.aether.show()
    rig.run(1)
    XCTAssertEqual(rig.outbox.states(), [.opening])
    rig.aether.land()
    XCTAssertEqual(rig.outbox.states(), [.opening, .ready])
    XCTAssertEqual(rig.outbox.last.positionMs, 40_000)
    rig.check()
  }

  func testTheLiveEdgeShowsOnceItIsThereAndHasNoNumberOfDarts() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.isLive = true
    rig.aether.window = 0...100
    rig.open(player, .hls())
    rig.aether.comeUp(at: 90)
    player.seek(toMs: 20_000, keyframe: false, seekId: 1)
    rig.aether.land()
    rig.outbox.forget()
    player.seekToLiveEdge()
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    XCTAssertEqual(rig.outbox.last.positionMs, 20_000)
    XCTAssertEqual(rig.outbox.lastSeekId, 1)
    rig.aether.land()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 100_000)
    rig.check()
  }

  // MARK: a load of the engine's own

  func testNobodySeesTheEngineLoadAgain() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.tracks = [english, hindi]
    rig.aether.route = .aetherLoopback
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.run(100)
    rig.outbox.forget()
    rig.aether.beginOwnLoad(at: 100)
    XCTAssertEqual(rig.outbox.last.state, .buffering)
    XCTAssertEqual(rig.outbox.last.positionMs, 100_000)
    XCTAssertEqual(rig.outbox.last.durationMs, 600_000)
    XCTAssertTrue(rig.outbox.last.isSeekable)
    XCTAssertEqual(rig.outbox.last.route, .aetherLoopback)
    rig.run(0.5)
    rig.aether.know()
    XCTAssertEqual(rig.outbox.last.positionMs, 100_000, "its clock stands at 0:00 until the picture is there")
    rig.aether.show(at: 100)
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.events(), [], "the same tracks need no word")
    rig.aether.tracks = [english]
    rig.aether.beginOwnLoad(at: 101)
    rig.aether.comeUp(at: 101)
    XCTAssertEqual(rig.outbox.events(), [.tracks([english])])
    rig.check()
  }

  func testASeekInTheMiddleOfTheEnginesOwnLoadIsMadeAfterIt() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.aether.beginOwnLoad(at: 100)
    rig.aether.forget()
    player.seek(toMs: 400_000, keyframe: false, seekId: 1)
    XCTAssertEqual(rig.outbox.last.positionMs, 400_000)
    XCTAssertEqual(rig.aether.asked, [], "it couldn't take it now")
    rig.aether.know()
    XCTAssertEqual(rig.aether.asked, ["seek 400000"])
    rig.aether.show(at: 100)
    XCTAssertEqual(rig.outbox.last.state, .buffering, "it is at the old place")
    rig.aether.land()
    XCTAssertEqual(rig.outbox.last.state, .ready)
    XCTAssertEqual(rig.outbox.last.positionMs, 400_000)
    rig.check()
  }

  func testASeekThatTheEnginesOwnLoadCutsOffIsMadeAgain() {
    for begins in [100.0, 400.0] {
      let rig = PlayerRig()
      let player = rig.player()
      rig.open(player, .film())
      rig.aether.comeUp()
      player.seek(toMs: 400_000, keyframe: false, seekId: 1)
      let old = rig.aether.seeks[0].number
      rig.aether.beginOwnLoad(at: begins)
      rig.aether.say { $0.backend(rig.aether, didEndSeek: old) }
      XCTAssertEqual(rig.outbox.last.positionMs, 400_000)
      XCTAssertEqual(rig.outbox.last.state, .buffering)
      rig.aether.know()
      XCTAssertEqual(rig.aether.seeks.count, begins == 400 ? 1 : 2, "a load that begins there needs no seek")
      rig.aether.show(at: begins)
      if begins == 100 { rig.aether.land() }
      XCTAssertEqual(rig.outbox.last.state, .ready, "from \(begins)")
      XCTAssertEqual(rig.outbox.last.positionMs, 400_000)
      rig.check()
    }
  }

  // MARK: tracks

  func testAPickIsKeptAsItWasListed() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.tracks = [english, hindi, subtitle]
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.aether.forget()
    player.selectTrack(.audio, id: "a:2")
    player.selectTrack(.text, id: "off")
    player.selectSecondarySubtitle(id: "t:3")
    player.selectTrack(.audio, id: "a:9")
    XCTAssertEqual(
      rig.aether.asked, ["select audio a:2", "select text off", "select second t:3"], "a:9 is no track of it")
    rig.aether.fail(FailureMapper.lostConnection)
    XCTAssertEqual(rig.aether.loads.last?.picks.audio, .track(hindi))
    XCTAssertEqual(rig.aether.loads.last?.picks.text, .off)
    XCTAssertEqual(rig.aether.loads.last?.picks.secondText, subtitle)
    rig.aether.comeUp()
    player.selectTrack(.audio, id: "auto")
    rig.open(player, .film("next.mkv"))
    XCTAssertEqual(rig.aether.loads.last?.picks, SkyPicks())
    rig.check()
  }

  func testAPickDuringALoadIsMadeAfterIt() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.tracks = [english, hindi, subtitle]
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.aether.beginOwnLoad(at: 0)
    rig.aether.forget()
    player.selectTrack(.audio, id: "a:2")
    player.selectSecondarySubtitle(id: "t:3")
    XCTAssertEqual(rig.aether.asked, [])
    var moved = hindi
    moved.id = "a:5"
    var line = subtitle
    line.id = "t:6"
    rig.aether.tracks = [english, moved, line]
    rig.aether.comeUp(at: 0)
    XCTAssertEqual(rig.aether.asked, ["select audio a:5", "select second t:6"], "they have other numbers now")
    rig.check()
  }

  /// "Adds and selects", says the contract: from then on it is what the viewer has chosen.
  func testTheViewersOwnFileIsStillShownAfterANewLoad() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.tracks = [english, subtitle]
    rig.open(player, .film())
    rig.aether.comeUp()
    let own = SkyTrack(type: .text, id: "file:1", label: "sub.srt", selected: true)
    for answer in [true, false] {
      player.selectTrack(.text, id: "off")
      player.addSubtitle(file) { _ in }
      if answer { rig.aether.list([english, subtitle, own]) }
      rig.aether.answerFiles(answer)
      rig.aether.fail(FailureMapper.lostConnection)
      rig.run(1.5)
      XCTAssertEqual(rig.aether.loads.last?.picks.text, answer ? .track(own) : .off)
      rig.aether.forget()
      rig.aether.comeUp()
      XCTAssertEqual(rig.aether.asked, [], "the load has said it all")
    }
    rig.check()
  }

  // MARK: settings

  func testAKeptSpeedComesDownWhereTheRouteCannotAndStaysThere() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .dash())
    rig.mpv.comeUp()
    player.change {
      $0.rate = 4
      $0.volume = 2
    }
    XCTAssertEqual(rig.outbox.last.rate, 4)
    XCTAssertEqual(rig.outbox.last.volume, 2)
    rig.aether.route = .aetherLoopback
    rig.open(player, .film())
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.rate, 2)
    XCTAssertEqual(rig.outbox.last.volume, 1)
    XCTAssertEqual(rig.aether.settings?.rate, 2)
    rig.open(player, .dash())
    XCTAssertEqual(rig.mpv.loads.last?.settings.rate, 2)
    rig.check()
  }

  func testSoundAtThreeTimesTheSpeedKeepsItInTheNextSourceAndInANewLoad() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.aether.needsPicture = false
    rig.aether.route = .aetherAudio
    rig.open(player, .film("one.m4a"))
    rig.aether.comeUp()
    player.change { $0.rate = 3 }
    XCTAssertEqual(rig.outbox.last.rate, 3)
    rig.aether.fail(FailureMapper.lostConnection)
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.rate, 3)
    rig.open(player, .film("two.m4a"))
    rig.aether.comeUp()
    XCTAssertEqual(rig.outbox.last.rate, 3, "it would have come down before the engine had picked its route")
    rig.check()
  }

  func testSettingsOutliveAnOpenAndReachTheEngineAtOnce() {
    let rig = PlayerRig()
    let player = rig.player()
    player.change { $0.metadata = SkyMetadata(title: "One") }
    XCTAssertEqual(rig.outbox.story, [], "a snapshot shows nothing of it")
    player.change { $0.volume = 0.25 }
    XCTAssertEqual(rig.outbox.last, SkySnapshot(volume: 0.25))
    var request = SkyOpenRequest.film()
    rig.open(player, request)
    XCTAssertEqual(rig.aether.loads.last?.settings.metadata?.title, "One")
    XCTAssertEqual(rig.aether.loads.last?.settings.volume, 0.25)
    rig.aether.comeUp()
    rig.aether.playToTheEnd()
    rig.aether.forget()
    player.change { $0.fit = .crop }
    XCTAssertEqual(rig.aether.asked, ["apply"], "the last picture is still there")
    player.change { $0.volume = 1 }
    XCTAssertEqual(rig.outbox.last.volume, 1)
    XCTAssertEqual(rig.outbox.last.state, .ended)
    request.metadata = SkyMetadata(title: "Two")
    rig.open(player, request)
    XCTAssertEqual(rig.aether.loads.last?.settings.metadata?.title, "Two")
    rig.check()
  }

  // MARK: snapshots and events

  func testTheSnapshotGoesBeforeTheEventAboutTheSameChange() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.size = nil
    rig.aether.comeUp()
    rig.run(0.3)
    rig.outbox.forget()
    rig.aether.size = (1280, 720)
    rig.aether.goOn()
    XCTAssertEqual(rig.outbox.story, ["ready", "size"])
    XCTAssertEqual(rig.outbox.last.videoWidth, 1280)
    rig.outbox.forget()
    rig.aether.say { delegate in
      rig.aether.isPausedByTheSystem()
      delegate.backend(rig.aether, didPress: .pause)
    }
    XCTAssertEqual(rig.outbox.story, ["ready", "remote pause"])
    XCTAssertTrue(rig.outbox.last.paused)
    rig.check()
  }

  func testWhatTheEngineTellsIsHandedOn() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.outbox.forget()
    let cue = SkyCue(id: 1, start: 1, end: 2, spans: [SkyCueSpan("Hello")])
    rig.aether.say {
      $0.backend(rig.aether, didChangePip: true)
      $0.backend(rig.aether, didChangePip: false)
      $0.backend(rig.aether, didShowCues: [cue], second: nil)
      $0.backend(rig.aether, didSelectDecoder: "VideoToolbox", for: .video, isHardware: true)
    }
    XCTAssertEqual(
      rig.outbox.events(),
      [
        .pip(true), .pip(false), .cues([cue], second: nil),
        .decoder(name: "VideoToolbox", type: .video, isHardware: true),
      ])
    rig.check()
  }

  func testPictureInPictureAndTheRemoteWorkAfterTheEndToo() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.aether.say { $0.backend(rig.aether, didChangePip: true) }
    rig.aether.playToTheEnd()
    rig.outbox.forget()
    rig.aether.say {
      $0.backend(rig.aether, didPress: .next)
      $0.backend(rig.aether, didChangePip: false)
    }
    XCTAssertEqual(rig.outbox.story, ["remote next", "pip false"])
    rig.check()
  }

  /// Its last line would stay on the screen, over whatever comes next.
  func testNoLineStaysBehind() {
    let cue = SkyCue(id: 1, start: 1, end: 200, spans: [SkyCueSpan("Hello")])
    for ends in ["end", "stop", "another load"] {
      let rig = PlayerRig()
      let player = rig.player()
      rig.open(player, .film())
      rig.aether.comeUp()
      rig.aether.say { $0.backend(rig.aether, didShowCues: [cue], second: nil) }
      rig.outbox.forget()
      switch ends {
      case "end": rig.aether.playToTheEnd()
      case "stop": player.stop()
      default: rig.aether.fail(FailureMapper.lostConnection)
      }
      XCTAssertTrue(rig.outbox.events().contains(.cues([], second: nil)), ends)
      rig.aether.comeUp()
      rig.check()
    }
  }

  func testInSteadyPlayThereIsOneSnapshotASecondAndFourWhileItOpens() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.run(5)
    XCTAssertEqual(rig.outbox.snapshots().count, 1, "nothing changes while it opens")
    rig.aether.know()
    rig.outbox.forget()
    rig.aether.show()
    rig.run(20.5)
    XCTAssertEqual(rig.outbox.snapshots().count, 21)
    XCTAssertEqual(rig.clock.alarms, 1)
    rig.outbox.forget()
    for _ in 0..<50 {
      rig.run(0.1)
      rig.aether.goOn()
    }
    XCTAssertLessThanOrEqual(rig.outbox.snapshots().count, 6, "whoever calls more often gets no more")
    rig.check()
  }

  func testTenPausedSecondsCostNothing() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    rig.run(10)
    player.pause()
    XCTAssertTrue(rig.outbox.last.paused)
    rig.run(10)
    rig.outbox.forget()
    XCTAssertEqual(rig.clock.alarms, 0)
    rig.run(3600)
    XCTAssertEqual(rig.outbox.entries.count, 0)
    XCTAssertEqual(rig.clock.alarms, 0)
    player.play()
    XCTAssertTrue(rig.outbox.last.playing)
    XCTAssertEqual(rig.clock.alarms, 1)
    rig.check()
  }

  // MARK: transport

  func testTransportReachesTheEngineThatPlays() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .dash())
    player.pause()
    rig.mpv.comeUp()
    rig.mpv.forget()
    player.play()
    player.setScrubbing(true)
    player.frameStep(backward: true)
    XCTAssertEqual(rig.mpv.asked, ["play", "scrubbing true", "step back"])
    XCTAssertEqual(player.stats().droppedFrames, 7)
    rig.check()
  }

  /// A load forgets it, and the finger is still on the bar.
  func testScrubbingGoesOnInANewLoad() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .film())
    rig.aether.comeUp()
    player.setScrubbing(true)
    rig.aether.forget()
    rig.aether.fail(FailureMapper.lostConnection)
    XCTAssertEqual(rig.aether.asked, ["load", "scrubbing true"])
    player.setScrubbing(false)
    rig.aether.forget()
    rig.aether.fail(FailureMapper.lostConnection)
    rig.run(1.5)
    XCTAssertEqual(rig.aether.asked.filter { $0 != "pause" }, ["load"])
    rig.aether.comeUp()
    rig.check()
  }

  func testAPreloadGoesToTheEngineThatCan() {
    let rig = PlayerRig()
    let player = rig.player()
    let budget = SkyOpenRequest.film().budget
    rig.open(player, .film("one.mkv"))
    rig.aether.comeUp()
    rig.aether.forget()
    player.preload(SkyOpenRequest.film("two.mkv").source, budget: budget)
    player.preload(SkyOpenRequest.hls().source, budget: budget)
    player.preload(SkyOpenRequest.dash().source, budget: budget)
    XCTAssertEqual(rig.aether.asked, ["preload two.mkv"])
    XCTAssertEqual(rig.made, ["aether"], "a film that may never come wakes no engine")
    rig.player().preload(SkyOpenRequest.film("three.mkv").source, budget: budget)
    XCTAssertEqual(rig.aether.asked.count, 1, "another player has the engines")
    rig.check()
  }

  func testAPreloadWhileMpvPlaysWakesNoEngineEither() {
    let rig = PlayerRig()
    let player = rig.player()
    rig.open(player, .dash())
    rig.mpv.comeUp()
    player.preload(SkyOpenRequest.film().source, budget: SkyOpenRequest.film().budget)
    XCTAssertEqual(rig.made, ["mpv"])
    rig.check()
  }

  /// The engine keeps a file that is on its way when it opens the film anew by itself. A second one would be listed too.
  func testAFileIsHandedOverOnceInALoad() {
    let rig = PlayerRig()
    let player = rig.player()
    var answers: [Bool] = []
    rig.open(player, .film())
    rig.aether.comeUp()
    player.addSubtitle(file) { answers.append($0) }
    rig.aether.beginOwnLoad(at: 20)
    rig.aether.comeUp()
    XCTAssertEqual(rig.aether.asked.filter { $0.hasPrefix("add") }.count, 1)
    rig.aether.answerFiles(true)
    XCTAssertEqual(answers, [true])

    player.addSubtitle(file) { answers.append($0) }
    rig.aether.fail(FailureMapper.lostConnection)
    rig.aether.comeUp()
    XCTAssertEqual(rig.aether.asked.filter { $0.hasPrefix("add") }.count, 3, "our own load begins without it")
    rig.check()
  }

  // MARK: two players

  func testTheNextPlayerTakesTheEnginesAndTheOneBeforeItIsIdle() {
    let rig = PlayerRig()
    let (one, two) = (rig.player(), rig.player())
    let (left, right) = (TestSurface(), TestSurface())
    one.attach(left)
    two.attach(right)
    rig.open(one, .film("one.mkv"))
    rig.aether.comeUp()
    rig.aether.shows(on: false, true)
    rig.outbox.forget()
    rig.aether.forget()
    rig.open(two, .film("two.mkv"))
    // Its window closes in the middle of that. An app that heard of 0:00 there would save it as the film's place.
    XCTAssertEqual(rig.outbox.entries.map(\.player), [one.id, one.id, two.id])
    XCTAssertEqual(rig.outbox.story, ["idle", "pip false", "opening"])
    XCTAssertEqual(rig.aether.asked, ["stop for the next", "attach nothing", "attach", "load"])
    XCTAssertTrue(rig.aether.surface === right)
    rig.aether.comeUp()

    rig.aether.forget()
    rig.outbox.forget()
    one.play()
    one.pause()
    one.stop()
    one.change { $0.fit = .stretch }
    one.detach(left)
    XCTAssertEqual(one.stats(), SkyStats())
    rig.registry.dispose(one.id)
    XCTAssertEqual(rig.aether.asked, [], "the engine works for the other one")
    XCTAssertEqual(rig.outbox.story, [])
    rig.check()
  }

  func testAPlayerThatIsGoneStopsItsEngineAndSaysNothing() {
    for all in [false, true] {
      let rig = PlayerRig()
      let (player, other) = (rig.player(), rig.player())
      rig.open(player, .film())
      rig.aether.comeUp()
      rig.outbox.forget()
      rig.aether.forget()
      if all { rig.registry.disposeAll() } else { rig.registry.dispose(player.id) }
      XCTAssertEqual(rig.aether.asked, ["stop", "attach nothing"])
      XCTAssertNil(rig.registry.player(player.id))
      XCTAssertEqual(rig.registry.player(other.id) == nil, all)
      rig.aether.goOn()
      rig.aether.playToTheEnd()
      rig.run(100)
      XCTAssertEqual(rig.outbox.story, [])
      XCTAssertEqual(rig.clock.alarms, 0)
    }
  }

  func testAPlayerThatIsGoneIsNotKept() {
    let rig = PlayerRig()
    weak var gone: DarwinPlayer?
    do {
      let player = rig.player()
      gone = player
      rig.open(player, .film())
      rig.aether.comeUp()
      player.addSubtitle(file) { _ in }
      player.pause()
      rig.registry.dispose(player.id)
    }
    XCTAssertNil(gone)
  }

  // MARK: the view

  func testTheViewThatCameLastShowsThePicture() {
    let rig = PlayerRig()
    let player = rig.player()
    let (old, new) = (TestSurface(), TestSurface())
    rig.open(player, .film())
    XCTAssertEqual(rig.aether.asked, ["load"], "there is no view yet")
    player.attach(old)
    XCTAssertTrue(rig.aether.surface === old)
    player.attach(new)
    player.detach(old)
    XCTAssertTrue(rig.aether.surface === new, "Flutter made the new one before the old one went")
    player.detach(new)
    XCTAssertNil(rig.aether.surface)
    rig.check()
  }
}
