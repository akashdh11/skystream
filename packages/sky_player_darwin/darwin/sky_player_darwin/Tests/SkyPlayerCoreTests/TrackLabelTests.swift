import XCTest

@testable import SkyPlayerCore

final class TrackLabelTests: XCTestCase {
  func testATrackIsCalledByItsTitleThenItsLanguageThenItsPlace() {
    let table: [(title: String?, language: String?, label: String)] = [
      ("Film", "eng", "Film"), (" Director's cut ", "eng", "Director's cut"), (nil, "eng", "English"),
      ("", "jpn", "Japanese"), ("  ", "spa", "Spanish"), (nil, "pt-BR", "Portuguese (Brazil)"),
      (nil, "zh-Hant", "Chinese, Traditional"), (nil, nil, "Track 3"), (nil, "und", "Track 3"), ("", "", "Track 3"),
      // A title that says little is the file's own all the same.
      ("eng", "eng", "eng"),
    ]
    for row in table {
      XCTAssertEqual(
        TrackLabel.text(title: row.title, language: row.language, place: 3, in: Locale(identifier: "en_US")), row.label)
    }
  }

  func testALanguageIsCalledAsTheViewerCallsItWithACapital() {
    let table = [("es_ES", "jpn", "Japonés"), ("de_DE", "eng", "Englisch"), ("hi_IN", "hin", "हिन्दी")]
    for (viewer, language, label) in table {
      XCTAssertEqual(
        TrackLabel.text(title: nil, language: language, place: 1, in: Locale(identifier: viewer)), label)
    }
  }

  /// `Demuxer.swift` of AetherEngine 7.85, where it says the name of a stream.
  func testANameThatAetherEngineMadeUpIsNoTitle() {
    XCTAssertNil(TrackLabel.title("ENG (subrip)", id: 4, language: "eng", codec: "subrip"))
    XCTAssertNil(TrackLabel.title("Track 4 (ass)", id: 4, language: nil, codec: "ass"))
    XCTAssertNil(TrackLabel.title("", id: 4, language: nil, codec: "ass"))
    XCTAssertEqual(TrackLabel.title("English", id: 4, language: "eng", codec: "subrip"), "English")
    XCTAssertEqual(TrackLabel.title("Track 5 (ass)", id: 4, language: nil, codec: "ass"), "Track 5 (ass)")
    XCTAssertEqual(TrackLabel.title("ENG (SDH)", id: 4, language: "eng", codec: "subrip"), "ENG (SDH)")
  }

  func testACodecIsCalledAsOnTheOtherEngines() {
    for (decoder, codec) in [("srt", "subrip"), ("ssa", "ass"), ("pgssub", "hdmv_pgs_subtitle"), ("aac", "aac")] {
      XCTAssertEqual(TrackLabel.codec(decoder), codec)
    }
  }

  /// As the desktop's engine reads them. Few files set the flags, and a film whose signs count as its subtitles is one
  /// without any.
  func testPicturesAreToldFromTextByTheirCodec() {
    func track(_ codec: String?) -> SkyTrack { SkyTrack(type: .text, id: "1", codec: codec) }
    for codec in ["pgssub", "dvdsub", "dvbsub", "xsub"] {
      XCTAssertTrue(track(TrackLabel.codec(codec)).isPictures, codec)
    }
    for codec in ["subrip", "ass", "webvtt", "mov_text"] {
      XCTAssertFalse(track(TrackLabel.codec(codec)).isPictures, codec)
    }
    XCTAssertFalse(track(nil).isPictures)
  }

  func testATitleSaysWhatTheFlagsDoNot() {
    for title in ["Commentary", "Director's comments", "Kommentar", "Commentaire", "Komentarz", "Комментарии"] {
      XCTAssertTrue(TrackTitle.isCommentary(title), title)
    }
    for title in ["Stereo", "Documentary", "Recommended"] { XCTAssertFalse(TrackTitle.isCommentary(title), title) }
    for title in ["Forced", "English (forced)", "Signs & Songs", "Signs (no dialogue)", "SIGNS"] {
      XCTAssertTrue(TrackTitle.isForced(title), title)
    }
    for title in [
      "Reinforced", "Designs", "Non-forced", "not forced", "no forced", "Full Subtitles [Dialogue + Signs]",
      "Dialog & Signs", "English",
    ] {
      XCTAssertFalse(TrackTitle.isForced(title), title)
    }
  }
}
