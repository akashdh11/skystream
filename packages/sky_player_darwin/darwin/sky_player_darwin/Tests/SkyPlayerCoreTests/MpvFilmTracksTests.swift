import XCTest

@testable import SkyPlayerCore

/// What of a film plays, on an mpv that selects what it is told to.
@MainActor
final class MpvFilmTracksTests: XCTestCase {
  private let film: [MpvValue] = [
    .row("video", 1, selected: true, ["codec": "h264", "demux-h": 1080, "decoder": "h264"]),
    .row("audio", 1, selected: true, ["lang": "en", "decoder": "aac"]), .row("audio", 2, ["lang": "hi"]),
    .row("sub", 1, ["lang": "en", "codec": "subrip"]), .row("sub", 2, ["lang": "de", "codec": "ass"]),
    .row("sub", 3, ["lang": "fr", "codec": "hdmv_pgs_subtitle"]),
  ]

  /// Four qualities, the best one first and playing.
  private let ladder: [MpvValue] = [
    .row("video", 1, selected: true, ["codec": "av1", "demux-h": 2160, "hls-bitrate": 12_000_000]),
    .row("video", 2, ["codec": "hevc", "demux-h": 1080, "hls-bitrate": 5_000_000]),
    .row("video", 3, ["codec": "hevc", "demux-h": 1080, "hls-bitrate": 7_000_000]),
    .row("video", 4, ["codec": "h264", "demux-h": 480, "hls-bitrate": 1_000_000]),
  ]

  private func rig(_ tracks: [MpvValue]) -> MpvRig {
    let mpv = MpvRig()
    mpv.port.tracks = tracks
    return mpv
  }

  private func request(
    _ preferences: SkyPreferences = SkyPreferences(), files: [String] = [], at url: String = "main.mpd"
  ) -> SkyOpenRequest {
    var request = SkyOpenRequest.film(url, type: .dash)
    request.preferences = preferences
    request.source.subtitles = files.map {
      SkySubtitle(url: URL(string: "https://subs.example/\($0)")!, language: $0, label: $0.uppercased())
    }
    return request
  }

  // MARK: the first choice

  func testTheTracksAreThereBeforeTheFilmIsLoaded() {
    let mpv = rig(film)
    mpv.play(request())
    XCTAssertEqual(mpv.told.prefix(2), ["tracks: v:1 a:1", "loaded"])
    XCTAssertEqual(mpv.tracks.map(\.id), ["v:1", "a:1", "a:2", "t:1", "t:2", "t:3"])
    XCTAssertEqual(mpv.port.orders, [], "mpv has guessed right")
  }

  func testTheWishesDecideWhereMpvGuessesAmiss() {
    let mpv = rig(film)
    mpv.play(request(SkyPreferences(audioLanguages: ["hi"], subtitleLanguages: ["en"])))
    XCTAssertEqual(mpv.port.orders, ["aid=2", "sid=1"])
    XCTAssertEqual(mpv.told.prefix(2), ["tracks: v:1 a:2 t:1", "loaded"], "nobody sees the sound that mpv had first")
  }

  func testTheViewersChoiceIsFoundAgainInANewLoad() {
    let mpv = rig(film)
    var picks = SkyPicks()
    picks.audio = .track(SkyTrack(type: .audio, id: "a:7", label: "hi", language: "hi"))
    picks.text = .off
    picks.secondText = SkyTrack(type: .text, id: "t:2", label: "de", language: "de")
    mpv.play(request(SkyPreferences(subtitleLanguages: ["en"])), picks: picks)
    XCTAssertEqual(mpv.port.orders, ["aid=2", "secondary-sid=2"])
  }

  func testAForcedSubtitleGoesByTheSoundThatWillPlay() {
    let mpv = rig(
      film + [.row("sub", 4, ["lang": "hi", "forced": true]), .row("sub", 5, ["lang": "en", "forced": true])])
    mpv.play(request(SkyPreferences(audioLanguages: ["hi"], subtitles: .forcedOnly)))
    XCTAssertEqual(mpv.port.orders, ["aid=2", "sid=4"])
    mpv.backend.selectTrack(.audio, id: "a:1")
    XCTAssertEqual(mpv.port.orders, ["aid=2", "sid=4", "aid=1", "sid=5"], "and by the one chosen since")
  }

  // MARK: what mpv has no decoder for

  func testAFilmWithoutADecoderForAnyPictureOrSoundHasFailed() {
    for mute: Set<String> in [["video 1"], ["audio 1", "audio 2"]] {
      let mpv = rig(film)
      mpv.port.mute = mute
      mpv.port.tracks = film.map { row in
        guard mute.contains("\(row["type"]?.text ?? "") 1"), row["id"]?.number == 1, case .map(var fields) = row
        else { return row }
        fields["selected"] = false
        return .map(fields)
      }
      mpv.play(request())
      XCTAssertEqual(mpv.told.last, "failed, decoder: mpv -16", "\(mute)")
      XCTAssertFalse(mpv.told.contains("loaded"), "\(mute)")
      XCTAssertTrue(mpv.port.asked.contains("pause=yes"), "nothing plays on")
    }
  }

  func testAQualityWithoutADecoderGivesWayToTheNextOne() {
    let mpv = rig(ladder)
    mpv.stage.decoders = ["hevc", "h264"]
    mpv.port.mute = ["video 3"]
    mpv.play(request())
    XCTAssertEqual(mpv.told.prefix(2), ["tracks: v:2", "loaded"])
  }

  func testASoundThatTheViewerTriesInVainCostsThemNothing() {
    let mpv = rig(film)
    mpv.port.mute = ["audio 2"]
    mpv.play(request())
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.say(
      .line(prefix: "ad", level: "error", text: "Failed to initialize a decoder for codec 'evc'.", bufferEnd: 9))
    mpv.port.answerAll()
    mpv.look()
    XCTAssertEqual(mpv.tracks.filter(\.selected).map(\.id), ["v:1", "a:1"])
    XCTAssertFalse(mpv.told.contains { $0.hasPrefix("failed") }, "\(mpv.told)")
  }

  func testAnotherDecoderTriesAQualityOnceMore() {
    let mpv = rig(ladder)
    mpv.stage.decoders = ["hevc", "h264"]
    mpv.port.mute = ["video 3"]
    mpv.play(request())
    mpv.port.mute = []
    var settings = SkySettings()
    settings.volume = 0.5
    mpv.backend.apply(settings)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.tracks.filter(\.selected).map(\.id), ["v:2"], "that has nothing to do with it")
    settings.options.decoderMode = .swPlusHw
    mpv.backend.apply(settings)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.tracks.filter(\.selected).map(\.id), ["v:3"])
  }

  // MARK: the quality

  func testTheBestPictureThatTheDeviceDecodesByItself() {
    let mpv = rig(ladder)
    mpv.play(request())
    XCTAssertEqual(mpv.port.orders, ["vid=3"])
    let everything = rig(ladder)
    everything.stage.decoders.insert("av1")
    everything.play(request())
    XCTAssertEqual(everything.port.orders, [])
    let nothing = rig(ladder)
    nothing.stage.decoders = []
    nothing.play(request())
    XCTAssertEqual(nothing.port.orders, [], "where all cost the same, the best")
  }

  func testNoPictureIsTallerThanWanted() {
    let small = rig(ladder)
    small.play(request(SkyPreferences(maxVideoHeight: 720)))
    XCTAssertEqual(small.port.orders, ["vid=4"])
    let tiny = rig(ladder)
    tiny.play(request(SkyPreferences(maxVideoHeight: 240)))
    XCTAssertEqual(tiny.port.orders, ["vid=4"], "all are taller: the lowest")
  }

  func testNoPictureIsLargerThanTheScreenNeeds() {
    func order(_ screen: Int?, _ preferences: SkyPreferences = SkyPreferences()) -> [String] {
      let mpv = rig(ladder)
      mpv.stage.decoders.insert("av1")
      mpv.stage.screenLines = screen
      mpv.play(request(preferences))
      return mpv.port.orders
    }
    XCTAssertEqual(order(1206), ["vid=3"], "a phone")
    XCTAssertEqual(order(1701), [], "1080p doesn't cover it")
    XCTAssertEqual(order(500), ["vid=4"])
    XCTAssertEqual(order(4320), [], "nothing covers it: the best")
    XCTAssertEqual(order(1701, SkyPreferences(maxVideoHeight: 1080)), ["vid=3"], "the app wants less")
    XCTAssertEqual(order(500, SkyPreferences(maxVideoHeight: 1080)), ["vid=4"], "the screen needs less")
  }

  /// What the device can't decode by itself doesn't count as there.
  func testTheScreenIsMeasuredByWhatTheDeviceDecodes() {
    let mpv = rig(ladder)
    mpv.stage.screenLines = 1701
    mpv.play(request())
    XCTAssertEqual(mpv.port.orders, ["vid=3"])
  }

  func testAnotherScreenInTheMiddleOfAFilmChangesNothing() {
    let mpv = rig(ladder)
    mpv.stage.screenLines = 1206
    mpv.play(request())
    mpv.forget()
    mpv.stage.screenLines = 500
    mpv.backend.apply(SkySettings())
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders.filter { $0.hasPrefix("vid") }, [])
    mpv.play(request(at: "next.mpd"))
    XCTAssertEqual(mpv.port.orders.last { $0.hasPrefix("vid") }, "vid=4")
  }

  func testAChosenQualityHoldsUntilAuto() {
    let mpv = rig(ladder)
    mpv.play(request())
    mpv.forget()
    mpv.backend.selectTrack(.video, id: "v:4")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["vid=4"])
    XCTAssertEqual(mpv.told, ["tracks: v:4"])
    mpv.backend.selectTrack(.video, id: SkyTrack.autoId)
    XCTAssertEqual(mpv.port.orders, ["vid=4", "vid=3"])
  }

  func testTwoPicturesThatAreNoQualitiesStayAsMpvHasThem() {
    let mpv = rig([
      .row("video", 1, selected: true, ["demux-h": 480]), .row("video", 2, ["demux-h": 1080]),
    ])
    mpv.play(request())
    XCTAssertEqual(mpv.port.orders, [], "the other one is another angle, and not the same in better")
  }

  /// mpv doesn't read a film in parts once more while its subtitle plays, and without that a new quality begins where the
  /// loaded part ends.
  func testTheFilmsOwnSubtitlesMakeRoomForAnotherQualityAndSound() {
    let sounds: [MpvValue] = [
      .row("audio", 1, selected: true, ["lang": "en", "hls-bitrate": 128_000]),
      .row("audio", 2, ["lang": "hi", "hls-bitrate": 128_000]),
    ]
    let texts: [MpvValue] = [.row("sub", 1, ["lang": "en"]), .row("sub", 2, ["lang": "de"])]
    let mpv = rig(ladder + sounds + texts)
    mpv.play(request(SkyPreferences(subtitleLanguages: ["en"], maxVideoHeight: 480)))
    mpv.backend.selectSecondarySubtitle(id: "t:2")
    mpv.port.answerAll()
    mpv.forget()
    mpv.backend.selectTrack(.video, id: "v:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["sid=no", "secondary-sid=no", "vid=2", "sid=1", "secondary-sid=2"])
    mpv.forget()
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["sid=no", "secondary-sid=no", "aid=2", "sid=1", "secondary-sid=2"])
    mpv.forget()
    mpv.backend.selectTrack(.text, id: SkyTrack.offId)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["sid=no"], "nothing is read again for it")
  }

  /// The first one's lines are in the way of the second one too.
  func testASubtitleMakesRoomForAnotherBesideIt() {
    let texts: [MpvValue] = [
      .row("sub", 1, ["lang": "en"]), .row("sub", 2, ["lang": "de"]), .row("sub", 3, ["lang": "fr"]),
    ]
    let mpv = rig(ladder + texts)
    mpv.play(request(SkyPreferences(subtitleLanguages: ["en"], maxVideoHeight: 480)))
    mpv.forget()
    mpv.backend.selectSecondarySubtitle(id: "t:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["sid=no", "secondary-sid=2", "sid=1"])
    mpv.forget()
    mpv.backend.selectTrack(.text, id: "t:3")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["secondary-sid=no", "sid=3", "secondary-sid=2"])
    mpv.forget()
    mpv.backend.selectSecondarySubtitle(id: nil)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["secondary-sid=no"])
    mpv.forget()
    mpv.backend.selectTrack(.text, id: "t:1")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["sid=1"], "nobody is in its way")
  }

  /// mpv goes ten seconds back for a subtitle, and reads the picture and the sound from there too: for twice as long as
  /// the film needs to go on.
  func testASubtitleTakesNothingElseFurtherBack() {
    let texts: [MpvValue] = [.row("sub", 1, ["lang": "en"]), .row("sub", 2, ["lang": "de"])]
    let mpv = rig(ladder + texts)
    mpv.play(request(SkyPreferences(subtitleLanguages: ["en"], maxVideoHeight: 480), files: ["fr"]))
    var settings = SkySettings()
    settings.subtitleDelayMs = 1500
    mpv.backend.apply(settings)
    mpv.forget()
    mpv.backend.selectTrack(.video, id: "v:2")
    mpv.port.answerAll()
    XCTAssertEqual(
      mpv.port.asked.filter { $0.contains("=") },
      ["sid=no", "vid=2", "sub-delay=-8.500", "sid=1", "sub-delay=1.500"])
    mpv.forget()
    mpv.backend.selectSecondarySubtitle(id: "t:2")
    mpv.port.answerAll()
    XCTAssertEqual(
      mpv.port.asked.filter { $0.contains("=") },
      [
        "sid=no", "secondary-sub-delay=-8.500", "secondary-sid=2", "secondary-sub-delay=1.500", "sub-delay=-8.500",
        "sid=1", "sub-delay=1.500",
      ])
    mpv.forget()
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.files.brings("fr.srt")
    mpv.port.takesFile()
    XCTAssertFalse(mpv.port.asked.contains { $0.hasPrefix("sub-delay") }, "nothing is read again for a file")
    let whole = rig(film)
    whole.play(request())
    whole.forget()
    whole.backend.selectTrack(.text, id: "t:1")
    whole.port.answerAll()
    XCTAssertEqual(whole.port.asked.filter { $0.contains("=") && !$0.hasPrefix("sub-vis") }, ["sid=1"])
  }

  /// Whatever keeps mpv from reading the film once more: the new track would begin where the loaded part ends.
  func testATrackThatMpvDoesntReadAgainForComesWithASeek() {
    let mpv = rig(ladder)
    mpv.play(request(SkyPreferences(maxVideoHeight: 480)), at: 100)
    mpv.look()
    mpv.forget()
    mpv.backend.selectTrack(.video, id: "v:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.asked.suffix(2), ["drop-buffers", "seek 100.000 absolute+exact"])
    // Until it has gone there, mpv says the place of the seek before.
    mpv.port.stands(at: 0, ahead: 0)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 100_000)
    mpv.port.seeksOff()
    mpv.port.shows(at: 100)
    mpv.port.stands(at: 101)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 101_000)
    XCTAssertFalse(mpv.told.contains { $0.contains("seek") }, "nobody asked for one: \(mpv.told)")
  }

  func testAFilmThatNobodySeesGoesOnBehindThatSeek() {
    let sounds: [MpvValue] = [
      .row("audio", 1, selected: true, ["lang": "en", "hls-bitrate": 128_000]),
      .row("audio", 2, ["lang": "hi", "hls-bitrate": 128_000]),
    ]
    let mpv = rig(ladder + sounds)
    mpv.play(request(), at: 100)
    mpv.look()
    mpv.backend.setOutOfSight(true)
    mpv.port.answerAll()
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.answerAll()
    mpv.port.seeksOff()
    mpv.port.shows(at: 100)
    mpv.port.stands(at: 105)
    XCTAssertEqual(mpv.backend.reading().snapshot.positionMs, 105_000)
  }

  func testATrackThatMpvReadsAgainForNeedsNoSeek() {
    let mpv = rig(ladder)
    mpv.play(request(SkyPreferences(maxVideoHeight: 480)), at: 100)
    mpv.look()
    mpv.forget()
    // It has let go of what it held.
    mpv.backend.selectTrack(.video, id: "v:2")
    mpv.port.stands(at: 100, ahead: 0)
    mpv.port.answerAll()
    XCTAssertFalse(mpv.port.asked.contains("drop-buffers"))
    // It has it all again already.
    mpv.port.stands(at: 100, ahead: 30)
    mpv.look()
    mpv.backend.selectTrack(.video, id: "v:3")
    mpv.port.stands(at: 100, ahead: 30, seeks: 1)
    mpv.port.answerAll()
    XCTAssertFalse(mpv.port.asked.contains("drop-buffers"))
    // What comes that soon needs no help.
    mpv.port.stands(at: 100, ahead: 0.9, seeks: 1)
    mpv.look()
    mpv.backend.selectTrack(.video, id: "v:2")
    mpv.port.answerAll()
    XCTAssertFalse(mpv.port.asked.contains("drop-buffers"))
    // For one that goes nothing has to come.
    mpv.port.stands(at: 100, ahead: 30, seeks: 1)
    mpv.look()
    mpv.backend.selectTrack(.video, id: SkyTrack.offId)
    mpv.port.answerAll()
    XCTAssertFalse(mpv.port.asked.contains("drop-buffers"))
  }

  /// The viewer's seek goes where they want to be, and brings the track along.
  func testASeekOnTheWayBringsTheTrackAlong() {
    let mpv = rig(ladder)
    mpv.play(request(SkyPreferences(maxVideoHeight: 480)), at: 100)
    mpv.look()
    mpv.seek(to: 110, number: 7)
    mpv.forget()
    mpv.backend.selectTrack(.video, id: "v:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.asked.suffix(2), ["drop-buffers", "seek 110.000 absolute+exact"])
    mpv.port.answers("seek")
    XCTAssertEqual(mpv.told.filter { $0.contains("seek") }, [])
    mpv.port.seeksOff()
    mpv.port.shows(at: 110)
    XCTAssertEqual(mpv.told.filter { $0.contains("seek") }.count, 1)
  }

  func testInAnyOtherFilmAndOnAChannelTheSubtitlesStay() {
    let mpv = rig(film)
    mpv.play(request(SkyPreferences(subtitleLanguages: ["en"])))
    mpv.forget()
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["aid=2"], "one file has its lines in order")
    let channel = rig(ladder + [.row("sub", 1, ["lang": "en"])])
    var request = request(SkyPreferences(subtitleLanguages: ["en"], maxVideoHeight: 480))
    request.source.isLiveHint = true
    channel.play(request)
    channel.forget()
    channel.backend.selectTrack(.video, id: "v:2")
    channel.port.answerAll()
    XCTAssertEqual(channel.port.orders, ["vid=2"], "mpv reads nothing of it twice")
  }

  // MARK: choosing

  func testOfTwoQuickChoicesTheLastOnePlays() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.forget()
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.backend.selectTrack(.audio, id: "a:1")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["aid=2", "aid=1"], "mpv's list still said that the first one plays")
    XCTAssertEqual(mpv.told, [], "and the viewer sees nothing of it")
  }

  func testWithAutoTheSoundIsTheSourcesAgain() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.answerAll()
    mpv.backend.selectTrack(.audio, id: SkyTrack.autoId)
    XCTAssertEqual(mpv.port.orders, ["aid=2", "aid=1"])
  }

  func testASoundThatMpvCantDecodeGivesTheOldOneBack() {
    let mpv = rig(film)
    mpv.port.mute = ["audio 2"]
    mpv.play(request())
    mpv.forget()
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["aid=2", "aid=1"], "it says yes, and the film would be silent")
    XCTAssertEqual(mpv.told, [], "the list is as it was")
    mpv.port.mute = []
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.told, ["tracks: v:1 a:2"], "whoever chooses it once more has it tried once more")
  }

  func testAWishedSoundThatMpvCantDecodeLeavesTheNextBest() {
    let mpv = rig(film)
    mpv.port.mute = ["audio 2"]
    mpv.play(request(SkyPreferences(audioLanguages: ["hi"])))
    XCTAssertEqual(mpv.port.orders, ["aid=2", "aid=1"])
    XCTAssertEqual(mpv.told.prefix(2), ["tracks: v:1 a:1", "loaded"])
  }

  func testASoundWhoseDecoderFailsOnTheWayIsReplaced() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.forget()
    mpv.port.tracks[1] = .row("audio", 1, ["lang": "en"])
    mpv.port.say(values: ["track-list": .list(mpv.port.tracks)])
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["aid=2"])
    XCTAssertEqual(mpv.told, ["tracks: v:1 a:2"])
  }

  func testAFilmThatMpvHasLetGoOfKeepsItsTracks() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.forget()
    mpv.backend.selectTrack(.audio, id: "a:2")
    mpv.port.say(.ended(mpv.port.film, error: -13), values: ["track-list": .list([])])
    mpv.port.answerAll()
    XCTAssertEqual(mpv.told, [])
  }

  // MARK: subtitles

  func testATextSubtitleComesToUsAndMpvDrawsNothing() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.forget()
    mpv.backend.selectTrack(.text, id: "t:1")
    mpv.port.answerAll()
    mpv.port.say(values: ["sub-text/ass": #"{\an8}Up \{there\}, <b>I {\i1}<3{\i0} you\Nand"#])
    XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("sub-visibility") }, [])
    XCTAssertEqual(mpv.told.last, "cues: Up {there}, <b>I <3 you\nand")
    XCTAssertEqual(mpv.cues[0].placement, .top)
    XCTAssertEqual(mpv.cues[0].spans.filter(\.italic).map(\.text), ["<3"])
    mpv.port.say(values: ["sub-text/ass": "One\nTwo"])
    XCTAssertEqual(mpv.told.last, "cues: One / Two")
    mpv.port.say(values: ["sub-text/ass": ""])
    XCTAssertEqual(mpv.told.last, "cues: ")
    XCTAssertNil(mpv.second, "none is chosen")
  }

  func testMpvDrawsWhatOnlyItCan() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.forget()
    func choose(_ id: String) {
      mpv.backend.selectTrack(.text, id: id)
      mpv.port.answerAll()
    }
    choose("t:3")
    XCTAssertEqual(mpv.port.asked.last, "sub-visibility=yes", "pictures")
    mpv.port.say(values: ["sub-text/ass": "{\\pos(1,2)}Styled"])
    choose("t:2")
    XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("sub-vis") }, ["sub-visibility=yes"], "and the file's style")
    XCTAssertEqual(mpv.told.filter { $0.hasPrefix("cues") }, [])
    var settings = SkySettings()
    settings.assRendering = .appStyle
    mpv.backend.apply(settings)
    XCTAssertEqual(mpv.port.asked.last, "sub-visibility=no")
    XCTAssertEqual(mpv.told.last, "cues: Styled", "at once, not only with the next line")
  }

  func testTheNextFilmBeginsWithNothingDrawn() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.backend.selectTrack(.text, id: "t:3")
    mpv.port.answerAll()
    mpv.port.forget()
    mpv.load(request(at: "next.mpd"))
    XCTAssertEqual(mpv.port.asked, ["sub-visibility=no", "loadfile"])
  }

  func testASecondSubtitleShowsBesideTheFirst() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.backend.selectTrack(.text, id: "t:1")
    mpv.backend.selectSecondarySubtitle(id: "t:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["sid=1", "secondary-sid=2"])
    XCTAssertEqual(mpv.tracks.filter(\.selected).map(\.id), ["v:1", "a:1", "t:1"], "the second one isn't in the list")
    mpv.port.say(values: ["sub-text/ass": "Hello", "secondary-sub-text/ass": "Hallo"])
    XCTAssertEqual(mpv.told.last, "cues: Hello | Hallo", "that one is always text")
    mpv.backend.selectSecondarySubtitle(id: nil)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders.last, "secondary-sid=no")
    XCTAssertEqual(mpv.told.last, "cues: Hello")
  }

  func testTheSecondSubtitleGivesItsTrackToTheFirst() {
    let mpv = rig(film)
    mpv.play(request())
    mpv.backend.selectSecondarySubtitle(id: "t:2")
    mpv.port.answerAll()
    mpv.backend.selectTrack(.text, id: "t:2")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["secondary-sid=2", "secondary-sid=no", "sid=2"], "mpv would leave it where it is")
    XCTAssertEqual(mpv.tracks.last(where: \.selected)?.id, "t:2")
    mpv.backend.selectTrack(.text, id: "t:1")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders.suffix(2), ["sid=1", "secondary-sid=2"], "and gets it back")
  }

  // MARK: files beside the film

  func testAFileIsListedAtOnceAndFetchedWhenItIsChosen() {
    let mpv = rig(film)
    mpv.play(request(files: ["it", "es"]))
    XCTAssertEqual(mpv.tracks.suffix(2).map(\.label), ["IT", "ES"])
    XCTAssertEqual(mpv.files.asked, [])
    mpv.forget()
    mpv.backend.selectTrack(.text, id: "x:1")
    XCTAssertEqual(mpv.files.asked, ["es"])
    XCTAssertEqual(mpv.told, ["tracks: v:1 a:1 x:1"], "it shows as chosen while it is on its way")
    mpv.files.brings("1.srt")
    XCTAssertEqual(
      mpv.port.asked, ["file-local-options/access-references=no", "sub-add /tmp/subtitles/1.srt auto ES es"])
    mpv.port.takesFile()
    XCTAssertEqual(mpv.port.orders, ["sid=4"])
    mpv.port.say(values: ["sub-text/ass": "Hola"])
    XCTAssertEqual(mpv.told, ["tracks: v:1 a:1 x:1", "tracks: v:1 a:1 x:1", "cues: Hola"], "with its codec now")

    mpv.forget()
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.files.brings("2.srt")
    XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("file-local") }, [], "once a film")
    mpv.port.takesFile()
    mpv.backend.selectTrack(.text, id: "x:1")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.files.asked, ["es", "it"], "mpv still has the first one")
    XCTAssertEqual(mpv.port.orders.last, "sid=4")
  }

  func testAFileIsWantedForAsLongAsItIsChosen() {
    let mpv = rig(film)
    mpv.play(request(files: ["it", "es"]))
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.files.wanted, [true])
    mpv.backend.selectSecondarySubtitle(id: "x:1")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.files.wanted, [true, true])
    mpv.backend.selectTrack(.text, id: SkyTrack.offId)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.files.wanted, [false, true])
    mpv.backend.selectSecondarySubtitle(id: nil)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.files.wanted, [false, false])
  }

  func testAFileThatCantBeHadGivesTheOldSubtitleBack() {
    let mpv = rig(film)
    mpv.play(request(files: ["it"]))
    mpv.backend.selectTrack(.text, id: "t:1")
    mpv.port.answerAll()
    mpv.forget()
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.port.answerAll()
    mpv.files.brings(nil)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.port.orders, ["sid=no", "sid=1"])
    XCTAssertEqual(mpv.told, ["tracks: v:1 a:1 x:0", "tracks: v:1 a:1 t:1"])
    mpv.backend.selectTrack(.text, id: "x:0")
    XCTAssertEqual(mpv.files.asked, ["it", "it"], "and is tried again when it is chosen again")
  }

  func testAWishedFileThatMpvCantReadLeavesTheNextBest() {
    let mpv = rig(film)
    mpv.play(request(SkyPreferences(subtitleLanguages: ["it", "de"]), files: ["it"]))
    XCTAssertEqual(mpv.told.prefix(2), ["tracks: v:1 a:1 x:0", "loaded"], "the film doesn't wait for it")
    mpv.files.brings("1.srt")
    mpv.port.answers("sub-add", error: -12)
    XCTAssertEqual(mpv.port.orders, ["sid=2"])
  }

  /// In a pause mpv has nothing to say, and nobody looks.
  func testNobodyWaitsInAPauseForAFileThatCantBeHad() {
    let mpv = rig(film)
    mpv.play(request(files: ["it"]))
    mpv.backend.pause()
    mpv.port.answerAll()
    var answers: [Bool] = []
    mpv.backend.addSubtitle(SkySubtitle(url: URL(string: "https://a.example/nl")!)) { answers.append($0) }
    mpv.files.brings(nil)
    XCTAssertEqual(answers, [false])

    mpv.backend.selectTrack(.text, id: "t:1")
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.told.last, "tracks: v:1 a:1 x:0")
    mpv.files.brings(nil)
    mpv.port.answerAll()
    mpv.backend.selectTrack(.text, id: SkyTrack.offId)
    mpv.port.answerAll()
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.port.answerAll()
    XCTAssertEqual(mpv.told.last, "tracks: v:1 a:1 x:0")
    mpv.files.brings(nil)
    XCTAssertEqual(mpv.told.last, "tracks: v:1 a:1", "mpv has no order to answer here")
  }

  func testAnotherChoiceOnTheWayWins() {
    let mpv = rig(film)
    mpv.play(request(files: ["it"]))
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.backend.selectTrack(.text, id: SkyTrack.offId)
    mpv.files.brings("1.srt")
    mpv.port.takesFile()
    XCTAssertEqual(mpv.port.orders, [])
    XCTAssertEqual(mpv.tracks.filter(\.selected).map(\.id), ["v:1", "a:1"])
  }

  func testAnAddedFileIsInTheListBeforeTheYes() {
    let mpv = rig(film)
    mpv.play(request(files: ["it"]))
    mpv.forget()
    var answers: [String] = []
    func add(_ language: String) {
      mpv.backend.addSubtitle(SkySubtitle(url: URL(string: "https://a.example/\(language)")!, language: language)) {
        answers.append("\(language) \($0): \(mpv.tracks.filter(\.selected).map(\.id))")
      }
    }
    add("nl")
    XCTAssertEqual(mpv.told, [], "nobody knows yet whether it can be had")
    mpv.files.brings("1.srt")
    mpv.port.takesFile()
    XCTAssertEqual(mpv.told, ["tracks: v:1 a:1 x:1"])
    XCTAssertEqual(mpv.tracks.last?.label, "nl")
    XCTAssertEqual(answers, [#"nl true: ["v:1", "a:1", "x:1"]"#])

    add("pl")
    mpv.files.brings(nil)
    add("pt")
    mpv.files.brings("2.srt")
    mpv.port.answers("sub-add", error: -12)
    XCTAssertEqual(answers.dropFirst().map { $0.prefix(8) }, ["pl false", "pt false"])
    XCTAssertEqual(mpv.told.count, 1, "and the list stays")
    XCTAssertEqual(mpv.port.orders, ["sid=4"], "as does what shows")
  }

  func testOfTwoAddedFilesTheLastOneShows() {
    let mpv = rig(film)
    mpv.play(request())
    var answers: [Bool] = []
    for language in ["nl", "pl"] {
      mpv.backend.addSubtitle(SkySubtitle(url: URL(string: "https://a.example/\(language)")!, language: language)) {
        answers.append($0)
      }
    }
    mpv.files.brings("1.srt")
    mpv.port.takesFile()
    XCTAssertEqual(mpv.port.orders, [], "the later one is still to come")
    mpv.files.brings("2.srt")
    mpv.port.takesFile()
    XCTAssertEqual(mpv.port.orders, ["sid=5"])
    XCTAssertEqual(answers, [true, true], "both are in the list")
    XCTAssertEqual(mpv.tracks.suffix(2).map(\.id), ["x:0", "x:1"])
  }

  func testALoadAnswersNoToWhoeverStillWaits() {
    let mpv = rig(film)
    mpv.play(request())
    var answers: [Bool] = []
    let subtitle = SkySubtitle(url: URL(string: "https://a.example/nl")!)
    mpv.backend.addSubtitle(subtitle) { answers.append($0) }
    mpv.load(request(at: "next.mpd"))
    XCTAssertEqual(answers, [false])
    mpv.port.forget()
    mpv.files.brings("1.srt")
    XCTAssertEqual(mpv.port.asked, [], "it isn't this film's")
    mpv.backend.addSubtitle(subtitle) { answers.append($0) }
    XCTAssertEqual(answers, [false, false], "nor is there one to add it to yet")
  }

  func testFilesAreKeptForTheSameFilmAndNoLonger() {
    let mpv = rig(film)
    var picks = SkyPicks()
    picks.added = [SkySubtitle(url: URL(string: "https://a.example/nl")!, language: "nl")]
    mpv.play(request(files: ["it"]))
    let before = mpv.files.clears
    mpv.play(request(files: ["it"]), picks: picks)
    XCTAssertEqual(mpv.files.clears, before)
    XCTAssertEqual(mpv.tracks.suffix(2).map(\.id), ["x:0", "x:1"], "the added one is there again")
    mpv.load(request(at: "next.mpd"))
    XCTAssertEqual(mpv.files.clears, before + 1)
    mpv.backend.stop(forNext: false) {}
    XCTAssertEqual(mpv.files.clears, before + 2)
  }

  func testAFileOfTheFilmBeforeIsNotForThisOne() {
    let mpv = rig(film)
    mpv.play(request(files: ["it"]))
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.play(request(files: ["es"], at: "next.mpd"))
    mpv.forget()
    mpv.files.brings("1.srt")
    XCTAssertEqual(mpv.port.asked, [])
    mpv.backend.selectTrack(.text, id: "x:0")
    XCTAssertEqual(mpv.files.asked, ["it", "es"])
  }

  func testAnotherEncodingReadsTheFileOnceMore() {
    let mpv = rig(film)
    mpv.play(request(files: ["ru"]))
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.files.brings("1.srt")
    mpv.port.takesFile()
    mpv.forget()
    var settings = SkySettings()
    settings.subtitleCharset = "windows-1251"
    mpv.backend.apply(settings)
    mpv.port.answerAll()
    XCTAssertEqual(mpv.files.asked, ["ru", "ru as windows-1251"])
    mpv.files.brings("2.srt")
    mpv.port.takesFile()
    XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("sub-") }.count, 2)
    XCTAssertEqual(mpv.port.asked.first, "sub-remove 4")
    XCTAssertEqual(mpv.port.orders.last, "sid=4")
    XCTAssertEqual(mpv.tracks.last?.selected, true)
  }

  func testAnEncodingChosenWhileTheFileComesCounts() {
    let mpv = rig(film)
    mpv.play(request(files: ["ru"]))
    mpv.backend.selectTrack(.text, id: "x:0")
    var settings = SkySettings()
    settings.subtitleCharset = "koi8-r"
    mpv.backend.apply(settings)
    mpv.files.brings("1.srt")
    XCTAssertEqual(mpv.files.asked, ["ru", "ru as koi8-r"])
    XCTAssertEqual(mpv.port.asked.filter { $0.hasPrefix("sub-add") }, [], "the first one is of no use")
  }

  func testAnEncodingChosenWhileMpvReadsTheFileCounts() {
    let mpv = rig(film)
    mpv.play(request(files: ["ru"]))
    mpv.backend.selectTrack(.text, id: "x:0")
    mpv.files.brings("1.srt")
    var settings = SkySettings()
    settings.subtitleCharset = "koi8-r"
    mpv.backend.apply(settings)
    mpv.port.takesFile()
    XCTAssertEqual(mpv.files.asked, ["ru", "ru as koi8-r"])
    XCTAssertEqual(mpv.port.orders, [], "nobody sees the first one")
    XCTAssertTrue(mpv.port.asked.contains("sub-remove 4"))
    mpv.files.brings("2.srt")
    mpv.port.takesFile()
    XCTAssertEqual(mpv.port.orders, ["sid=4"])
    XCTAssertEqual(mpv.tracks.last?.selected, true)
  }

  func testAnAddedFileIsThereOnceItsEncodingIsRight() {
    let mpv = rig(film)
    mpv.play(request())
    var answers: [Bool] = []
    mpv.backend.addSubtitle(SkySubtitle(url: URL(string: "https://a.example/ru")!, language: "ru")) {
      answers.append($0)
    }
    mpv.files.brings("1.srt")
    var settings = SkySettings()
    settings.subtitleCharset = "koi8-r"
    mpv.backend.apply(settings)
    mpv.port.takesFile()
    XCTAssertEqual(answers, [])
    XCTAssertEqual(mpv.files.asked, ["ru", "ru as koi8-r"])
    mpv.files.brings("2.srt")
    mpv.port.takesFile()
    XCTAssertEqual(answers, [true])
    XCTAssertEqual(mpv.tracks.filter(\.selected).map(\.id), ["v:1", "a:1", "x:0"])
  }

  // MARK: decoders and colours

  func testADecoderIsToldOnceItIsKnownAndWhenItChanges() {
    let mpv = rig(film)
    mpv.play(request())
    XCTAssertEqual(mpv.told.suffix(1), ["audio decoder: aac"], "whether the picture's is hardware shows later")
    mpv.port.say(values: ["hwdec-current": "videotoolbox"])
    mpv.port.say(values: ["pause": .flag(false)])
    XCTAssertEqual(mpv.told.suffix(2), ["audio decoder: aac", "video decoder: h264, hardware"])
    mpv.port.say(values: ["hwdec-current": "no"])
    XCTAssertEqual(mpv.told.last, "video decoder: h264")
  }

  func testAPictureIsHdrOnceItHasPlayed() {
    let mpv = rig(ladder)
    mpv.play(request())
    mpv.port.say(values: ["video-params/gamma": "pq"])
    XCTAssertEqual(mpv.tracks.map(\.hdr), [nil, nil, "hdr10", nil])
    mpv.backend.selectTrack(.video, id: "v:4")
    mpv.port.answerAll()
    mpv.port.say(values: ["video-params/gamma": "bt.1886"])
    XCTAssertEqual(mpv.tracks.map(\.hdr), [nil, nil, "hdr10", nil], "and it is known from then on")
  }
}

extension ScriptedMpv {
  /// The tracks it was told to play.
  var orders: [String] {
    asked.filter { order in ["vid=", "aid=", "sid=", "secondary-sid="].contains(where: order.hasPrefix) }
  }
}
