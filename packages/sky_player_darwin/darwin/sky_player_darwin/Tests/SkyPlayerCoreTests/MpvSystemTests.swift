import XCTest

@testable import SkyPlayerCore

/// What the system does to a film on mpv: the app goes, somebody calls, a button is pressed.
@MainActor
final class MpvSystemTests: XCTestCase {
  fileprivate func film(_ tracks: [MpvValue]? = nil) -> MpvRig {
    let mpv = MpvRig()
    mpv.port.tracks =
      tracks ?? [
        .row("video", 1, selected: true, ["codec": "h264", "demux-h": 1080, "decoder": "h264"]),
        .row("audio", 1, selected: true, ["lang": "en", "decoder": "aac"]),
      ]
    mpv.play(.dash(), at: 50)
    mpv.port.say(.shows, values: ["video-params/dw": .number(1920), "video-params/dh": .number(1080)])
    mpv.look()
    mpv.forget()
    mpv.stage.forget()
    return mpv
  }

  // MARK: memory is short

  private func large(_ mib: Int64) -> SkyOpenRequest {
    var request = SkyOpenRequest.dash()
    request.budget.maxBytes = mib << 20
    request.budget.backBufferMs = 0
    return request
  }

  private func room(_ mpv: MpvRig) -> [String] { mpv.port.asked.filter { $0.hasPrefix("demuxer-max") } }

  func testWhereMemoryIsShortHalfHasToDoForTheRestOfTheFilm() {
    let mpv = MpvRig()
    mpv.play(large(100))
    mpv.forget()
    mpv.backend.memoryIsShort()
    XCTAssertEqual(room(mpv), ["demuxer-max-back-bytes=0", "demuxer-max-bytes=\(50 << 20)"])
    XCTAssertEqual(mpv.told, [], "nobody has to know")
    // The system may say it twice at once.
    mpv.backend.memoryIsShort()
    XCTAssertEqual(room(mpv).count, 2)

    for last in ["demuxer-max-bytes=\(25 << 20)", "demuxer-max-bytes=\(16 << 20)", nil] {
      mpv.clock.run(6)
      mpv.forget()
      mpv.backend.memoryIsShort()
      XCTAssertEqual(room(mpv).last, last)
    }
  }

  func testALaterLoadOfTheFilmHasNoMoreRoom() {
    let mpv = MpvRig()
    mpv.play(large(100))
    mpv.backend.memoryIsShort()
    mpv.backend.load(SkyLoad(request: large(100), settings: SkySettings(), picks: SkyPicks(), hasPlayed: true))
    mpv.port.takes()
    XCTAssertEqual(mpv.port.loads.last?.options["demuxer-max-bytes"], "\(50 << 20)")
  }

  func testTheNextFilmMayHoldAllOfItAgain() {
    let mpv = MpvRig()
    mpv.play(large(100))
    mpv.backend.memoryIsShort()
    mpv.play(large(100))
    XCTAssertEqual(mpv.port.loads.last?.options["demuxer-max-bytes"], "\(100 << 20)")
    mpv.forget()
    mpv.backend.memoryIsShort()
    XCTAssertEqual(room(mpv).last, "demuxer-max-bytes=\(50 << 20)", "that is a word about this film")
  }

  func testWithoutAFilmThereIsNothingToHalve() {
    let mpv = MpvRig()
    mpv.backend.memoryIsShort()
    mpv.play(large(100))
    mpv.backend.stop(forNext: false) {}
    mpv.forget()
    mpv.clock.run(6)
    mpv.backend.memoryIsShort()
    XCTAssertEqual(room(mpv), [])
  }

  // MARK: out of sight

  func testNoPictureIsDecodedForNobody() {
    let mpv = film()
    let tracks = mpv.tracks
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["vid=no"])
    XCTAssertEqual(mpv.tracks, tracks, "the viewer's list doesn't show it")
    XCTAssertEqual(mpv.reading?.phase, .playing)
    XCTAssertEqual(mpv.reading?.snapshot.videoWidth, 1920)
    mpv.backend.setOutOfSight(false)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["vid=no", "vid=1"])
    XCTAssertEqual(mpv.tracks, tracks)
    XCTAssertFalse(mpv.stage.asked.contains("hide"), "the old picture stands until the new one is there")
  }

  func testAQualityChosenMeanwhileShowsAtTheReturn() {
    let mpv = film([
      .row("video", 1, selected: true, ["codec": "h264", "demux-h": 1080, "hls-bitrate": 5_000_000]),
      .row("video", 2, ["codec": "h264", "demux-h": 480, "hls-bitrate": 1_000_000]),
      .row("audio", 1, selected: true),
    ])
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    mpv.backend.selectTrack(.video, id: "v:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["vid=no"])
    XCTAssertEqual(mpv.tracks.filter(\.selected).map(\.id), ["v:2", "a:1"])
    mpv.backend.setOutOfSight(false)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["vid=no", "vid=2"])
  }

  /// With neither picture nor sound mpv would be at the end at once.
  func testAFilmWithoutSoundKeepsItsPicture() {
    let mpv = film([.row("video", 1, selected: true, ["codec": "h264"])])
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, [])
  }

  func testAFilmThatOpensOutOfSightShowsItsPictureOnceThereIsOne() {
    let mpv = MpvRig()
    mpv.port.tracks = [.row("video", 1, selected: true, ["codec": "h264"]), .row("audio", 1, selected: true)]
    mpv.play(.dash(), at: 0)
    mpv.backend.stop(forNext: true) {}
    mpv.backend.setOutOfSight(true)
    mpv.stage.forget()
    mpv.play(.dash(), at: 0)
    XCTAssertFalse(mpv.stage.asked.contains("show"), "it may still be the film before")
    XCTAssertEqual(mpv.port.orders.last, "vid=no")
    mpv.backend.setOutOfSight(false)
    mpv.port.answerAll()
    mpv.port.say(.seeks, values: ["video-params/dw": .number(1920), "video-params/dh": .number(1080)])
    XCTAssertTrue(mpv.stage.asked.contains("show"))
  }

  /// On HLS a sound may be inside each quality. Another part of it would be loaded anew, with a gap at each lock and
  /// unlock.
  func testOutOfSightTheSoundStaysWithItsQuality() {
    let mpv = film([
      .row("video", 1, ["codec": "h264", "demux-h": 480, "hls-bitrate": 1_000_000, "program-id": 0]),
      .row("audio", 1, ["hls-bitrate": 1_000_000, "program-id": 0, "demux-bitrate": 64_000]),
      .row(
        "video", 2, selected: true, ["codec": "h264", "demux-h": 1080, "hls-bitrate": 5_000_000, "program-id": 1]),
      .row("audio", 2, selected: true, ["hls-bitrate": 5_000_000, "program-id": 1, "demux-bitrate": 128_000]),
    ])
    let tracks = mpv.tracks
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["vid=no"])
    XCTAssertEqual(mpv.tracks, tracks)
    mpv.backend.setOutOfSight(false)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["vid=no", "vid=2"])
    XCTAssertEqual(mpv.tracks, tracks)
  }

  // MARK: standing out of sight

  /// Without a picture mpv goes by the sound, and that place creeps on in a pause by what the output still holds.
  func testAFilmThatStandsOutOfSightStaysWhereItWas() {
    let mpv = film()
    mpv.backend.pause()
    mpv.port.stands(at: 50.04)
    mpv.look()
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    mpv.port.stands(at: 51.3)
    mpv.look()
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 50_040, "nobody has moved it")
    mpv.backend.pause()
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 50_040, "and it is paused once more")
    mpv.port.forget()
    mpv.backend.setOutOfSight(false)
    XCTAssertEqual(mpv.port.asked.filter { !$0.hasSuffix("?") }, ["vid=1", "seek 50.040 absolute+exact"])
    mpv.backend.play()
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 50_040, "mpv hasn't gone back yet")
    mpv.port.seeksOff()
    mpv.port.shows(at: 50.04)
    mpv.port.stands(at: 50.5)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 50_500)
    XCTAssertEqual(mpv.told, [], "nobody asked for a seek, and nobody hears of one")
  }

  func testAPauseOutOfSightHoldsItsOwnPlace() {
    let mpv = film()
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    mpv.port.stands(at: 200)
    mpv.backend.pause()
    mpv.look()
    mpv.port.stands(at: 201.2)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 200_000)
    mpv.backend.play()
    mpv.port.stands(at: 230)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 230_000)
    mpv.port.forget()
    mpv.backend.setOutOfSight(false)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("seek ") }, [], "it plays, and goes nowhere")
  }

  func testASeekOutOfSightIsWhereItStandsThen() {
    let mpv = film()
    mpv.backend.pause()
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    mpv.seek(to: 300, number: 1)
    mpv.port.seeksOff()
    mpv.port.shows(at: 300, isPaused: true)
    mpv.port.stands(at: 301.2)
    XCTAssertEqual(mpv.told, ["seek 1 is over"])
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 300_000)
    mpv.backend.setOutOfSight(false)
    XCTAssertEqual(mpv.port.asked.last, "seek 300.000 absolute+exact")
  }

  func testAPauseDuringASeekOutOfSightStandsWhereThatGoes() {
    let mpv = film()
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    mpv.seek(to: 300, number: 1)
    mpv.backend.pause()
    mpv.look()
    mpv.port.seeksOff()
    mpv.port.shows(at: 300, isPaused: true)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 300_000)
  }

  func testAFilmThatOpensOutOfSightAndStandsBeginsAtItsBeginning() {
    let mpv = MpvRig()
    mpv.port.tracks = [.row("video", 1, selected: true, ["codec": "h264"]), .row("audio", 1, selected: true)]
    mpv.backend.setOutOfSight(true)
    mpv.play(.dash(start: 12_000, autoPlay: false))
    mpv.port.stands(at: 13.2)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 12_000)
    mpv.backend.setOutOfSight(false)
    XCTAssertEqual(mpv.port.asked.last { !$0.hasSuffix("?") }, "seek 12.000 absolute+exact")
  }

  /// Its picture has stood there all the time.
  func testAFilmWithoutSoundGoesNowhereAtTheReturn() {
    let mpv = film([.row("video", 1, selected: true, ["codec": "h264"])])
    mpv.backend.pause()
    mpv.port.forget()
    mpv.backend.setOutOfSight(true)
    mpv.backend.setOutOfSight(false)
    XCTAssertEqual(mpv.port.asked, [])
  }

  // MARK: the controls

  func testAPressIsOnlyHandedOn() {
    let mpv = film()
    mpv.stage.onPress?(.pause)
    XCTAssertEqual(mpv.told, ["press pause"])
    XCTAssertEqual(mpv.backend.reading().snapshot.paused, false, "the player does what it says")
  }

  func testNothingComesBehindAStop() {
    let mpv = film()
    mpv.backend.stop(forNext: false) {}
    mpv.backend.show(SkyCard(named: "Film", positionMs: 0, rate: 0))
    XCTAssertEqual(mpv.stage.cards, [nil], "nobody would take it off again")
  }

  func testTheControlsGoAtOnceWithAStop() {
    let mpv = film()
    mpv.stage.leavesAtOnce = false
    mpv.backend.show(SkyCard(named: "Film", positionMs: 0, rate: 1))
    XCTAssertEqual(mpv.stage.cards.count, 1)
    mpv.backend.stop(forNext: true) {}
    XCTAssertEqual(mpv.stage.cards.count, 2)
    XCTAssertEqual(mpv.stage.cards.last, .some(nil))
    mpv.stage.onPress?(.play)
    XCTAssertEqual(mpv.told, [], "nothing is left to press")
  }
}

// MARK: - picture-in-picture

extension MpvSystemTests {
  func testTheWindowIsTheScreensPart() {
    let mpv = film()
    var answers: [Bool] = []
    mpv.backend.enterPictureInPicture { answers.append($0) }
    XCTAssertEqual(mpv.stage.asked, ["pip"])
    XCTAssertEqual(answers, [true])
    mpv.stage.onPip?(true)
    mpv.stage.onPip?(false)
    XCTAssertEqual(mpv.told, ["pip true", "pip false"])
  }

  /// None of the app's bars and panels lies over the picture there, and the app may sleep before it has said so.
  func testInTheWindowNothingIsCovered() {
    let mpv = film()
    var settings = SkySettings()
    (settings.subtitleInset, settings.coveredRight) = (0.2, 0.4)
    mpv.backend.apply(settings)
    mpv.port.forget()
    mpv.stage.onPip?(true)
    XCTAssertEqual(mpv.port.asked, ["sub-pos=100.0", "sub-room-right=0.000"])
    mpv.port.forget()
    settings.coveredRight = 0.3
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked, [])
    mpv.stage.onPip?(false)
    XCTAssertEqual(mpv.port.asked, ["sub-pos=80.0", "sub-room-right=0.300"])
  }

  func testTheWindowKnowsWhereTheFilmStands() {
    let mpv = film()
    mpv.look()
    XCTAssertEqual(mpv.stage.followed?.route, .mpv)
    XCTAssertEqual(mpv.stage.followed?.paused, false)
  }

  func testTheWindowClosesWithTheFilmAndStaysForTheNext() {
    let mpv = film()
    mpv.play(.dash(), at: 0)
    XCTAssertFalse(mpv.stage.asked.contains("no pip"))
    mpv.backend.stop(forNext: false) {}
    XCTAssertEqual(mpv.stage.asked.filter { $0 == "no pip" || $0 == "hide" }, ["no pip", "hide"])
  }

  func testTheNumbersSayThatOnlyTheSoundIsOnTheTv() {
    let mpv = film()
    XCTAssertNil(mpv.backend.stats().extra["airPlay"])
    mpv.stage.playsElsewhere = true
    XCTAssertEqual(mpv.backend.stats().extra["airPlay"], "sound")
  }
}
