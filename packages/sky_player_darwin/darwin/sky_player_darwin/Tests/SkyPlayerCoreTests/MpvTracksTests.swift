import XCTest

@testable import SkyPlayerCore

final class MpvTracksTests: XCTestCase {
  func testEachTrackSaysWhatMpvKnowsOfIt() {
    let list = MpvTracks(
      .tracks(
        .row(
          "video", 1, selected: true,
          ["codec": "hevc", "demux-w": 1920, "demux-h": 1080, "demux-fps": 23.976, "default": true]),
        .row(
          "audio", 1, selected: true,
          ["lang": "en", "title": " Main ", "codec": "eac3", "demux-channel-count": 6, "demux-bitrate": 640_000]),
        .row("audio", 2, ["lang": "und", "title": "Director's Commentary"]),
        .row("sub", 1, ["lang": "de", "codec": "subrip", "hearing-impaired": true]),
        .row("sub", 2, ["title": "English (forced)", "codec": "ass"])), gammas: [1: "pq"])
    XCTAssertEqual(
      list.all,
      [
        SkyTrack(
          type: .video, id: "v:1", label: "1080p", codec: "hevc", width: 1920, height: 1080, frameRate: 23.976,
          hdr: "hdr10", isDefault: true, selected: true),
        SkyTrack(
          type: .audio, id: "a:1", label: "Main", language: "en", codec: "eac3", bitrate: 640_000, channels: 6,
          selected: true),
        SkyTrack(type: .audio, id: "a:2", label: "Director's Commentary", commentary: true),
        SkyTrack(type: .text, id: "t:1", label: "de", language: "de", codec: "subrip", hearingImpaired: true),
        SkyTrack(type: .text, id: "t:2", label: "English (forced)", codec: "ass", forced: true),
      ])
    XCTAssertEqual(list.playing, ["vid": "1", "aid": "1", "sid": "no", "secondary-sid": "no"])
    XCTAssertFalse(list.isLadder)
  }

  func testAPictureWithoutASizeIsNamedByItsBitrate() {
    let list = MpvTracks(
      .tracks(
        .row("video", 1, ["hls-bitrate": 1_499_600]), .row("video", 2, ["hls-bitrate": 800_000]), .row("video", 3)))
    XCTAssertEqual(list.all.map(\.label), ["1500 kbps", "800 kbps", ""])
  }

  func testWhatIsHdrComesFromDolbyVisionOrFromThePictureThatHasPlayed() {
    let rows: MpvValue = .tracks(.row("video", 1, ["dolby-vision-profile": 8]), .row("video", 2), .row("video", 3))
    XCTAssertEqual(MpvTracks(rows, gammas: [1: "pq", 2: "hlg", 3: "bt.1886"]).all.map(\.hdr), ["dv", "hlg", nil])
  }

  func testACoverIsNoPicture() {
    XCTAssertEqual(MpvTracks(.tracks(.row("video", 1, ["albumart": true]), .row("audio", 1))).all.map(\.id), ["a:1"])
  }

  func testWhatMpvSaysAmissIsLeftOut() {
    let list = MpvTracks(
      .list([.text("?"), .map(["id": 1]), .map(["type": "audio"]), .row("attachment", 4), .row("audio", 5)]))
    XCTAssertEqual(list.all.map(\.id), ["a:5"])
    XCTAssertEqual(MpvTracks(.flag(true)).all, [])
    XCTAssertEqual(MpvTracks(nil).playing["aid"], "no")
  }

  func testTheSecondSubtitleDoesntCountAsTheOneThatPlays() {
    let list = MpvTracks(
      .tracks(
        .row("sub", 1, selected: true, ["main-selection": 1]), .row("sub", 2, selected: true, ["main-selection": 0])))
    XCTAssertEqual(list.all.map(\.selected), [false, true])
    XCTAssertEqual(list.second?.id, "t:1")
    XCTAssertEqual(list.playing, ["vid": "no", "aid": "no", "sid": "2", "secondary-sid": "1"])
  }

  // MARK: the sound inside each quality

  private let ladder: MpvValue = .tracks(
    .row("video", 1, ["program-id": 0, "hls-bitrate": 800_000, "demux-h": 360]),
    .row("audio", 1, ["program-id": 0, "hls-bitrate": 800_000]),
    .row("video", 2, selected: true, ["program-id": 1, "hls-bitrate": 3_000_000, "demux-h": 720]),
    .row("audio", 2, selected: true, ["program-id": 1, "hls-bitrate": 3_000_000]))

  func testSoundThatIsInsideEachQualityIsOneAndGoesWithThePicture() {
    let list = MpvTracks(ladder)
    XCTAssertTrue(list.isLadder)
    XCTAssertEqual(list.all.map(\.id), ["v:1", "v:2", "a:1"])
    XCTAssertEqual(list.all[2].selected, true)
    XCTAssertNil(list.all[2].bitrate, "that is what the quality needs, picture and sound")
    XCTAssertEqual(list.id(of: "2", in: "aid"), "a:1")
    XCTAssertEqual(
      list.numbers(for: .init(picture: "v:1", sound: "a:1")), ["vid": "1", "aid": "1", "secondary-sid": "no"])
    XCTAssertEqual(
      list.numbers(for: .init(sound: "a:1"))["aid"], "2", "the picture stays, so its own sound does as well")
  }

  func testSoundsThatDifferStayApart() {
    let list = MpvTracks(
      .tracks(
        .row("video", 1, ["program-id": 0]), .row("audio", 1, ["program-id": 0, "lang": "en"]),
        .row("audio", 2, ["program-id": 0, "lang": "hi"]), .row("audio", 3, ["program-id": 1, "lang": "hi"]),
        .row("audio", 4, ["program-id": 0, "lang": "en"])))
    XCTAssertEqual(list.all.map(\.id), ["v:1", "a:1", "a:2", "a:4"], "the third is the second in another quality")
  }

  func testTracksWithoutAProgramAreNeverOne() {
    XCTAssertEqual(MpvTracks(.tracks(.row("audio", 1), .row("audio", 2))).all.count, 2)
  }

  func testWhatIsNoLongerThereIsOff() {
    let list = MpvTracks(ladder)
    XCTAssertEqual(
      list.numbers(for: .init(picture: "off", sound: "a:9", text: "t:1", second: "t:2")),
      ["vid": "no", "aid": "no", "sid": "no", "secondary-sid": "no"])
  }

  // MARK: files beside the film

  func testAFileIsListedBeforeMpvHasItAndKeepsItsName() {
    let english = SkySubtitle(url: URL(string: "https://a.example/1")!, language: "en", label: "English")
    let other = SkySubtitle(url: URL(string: "https://a.example/2")!, language: "fr", label: " ")
    var files = [MpvTracks.File(index: 0, subtitle: english), .init(index: 1, subtitle: other)]
    let film: MpvValue = .row("sub", 1, ["lang": "de"])
    var list = MpvTracks(.tracks(film), files: files)
    XCTAssertEqual(list.all.map(\.id), ["t:1", "x:0", "x:1"])
    XCTAssertEqual(list.all.map(\.label), ["de", "English", "fr"])
    XCTAssertEqual(list.all.map(\.external), [false, true, true])
    XCTAssertFalse(list.isInMpv("x:1"))

    files[1].url = URL(fileURLWithPath: "/private/var/a b/7.srt")
    let row: MpvValue = .row(
      "sub", 2, selected: true, ["external": true, "external-filename": "/var/a b/7.srt", "codec": "subrip"])
    list = MpvTracks(.tracks(film, row), files: files)
    XCTAssertEqual(list.all.map(\.id), ["t:1", "x:0", "x:1"], "it isn't one of the film's own")
    XCTAssertEqual(list.all[2].selected, true)
    XCTAssertEqual(list.all[2].codec, "subrip")
    XCTAssertTrue(list.isInMpv("x:1"))
    XCTAssertEqual(list.numbers(for: .init(text: "x:1", second: "t:1")), ["sid": "2", "secondary-sid": "1"])
    XCTAssertEqual(list.id(of: "2", in: "sid"), "x:1")
  }

  // MARK: titles

  func testATitleSaysWhatTheFlagsDont() {
    for title in ["Commentary", "Audiokommentar", "Comentarios", "Комментарий режиссёра"] {
      XCTAssertTrue(TrackTitle.isCommentary(title), title)
    }
    XCTAssertFalse(TrackTitle.isCommentary("Common English"))
    for title in ["Forced", "English [forced]", "Signs & Songs", "Signs, no dialogue"] {
      XCTAssertTrue(TrackTitle.isForced(title), title)
    }
    for title in ["Not forced", "Non-Forced", "no forced", "Full + Signs", "Signs and Dialogue", "Designs", "English"] {
      XCTAssertFalse(TrackTitle.isForced(title), title)
    }
  }
}
