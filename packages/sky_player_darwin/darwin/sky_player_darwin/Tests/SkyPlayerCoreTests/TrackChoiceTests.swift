import XCTest

@testable import SkyPlayerCore

final class TrackChoiceTests: XCTestCase {
  // The sound.

  func testTheSoundIsInTheFirstWishedLanguageThereIs() {
    let tracks = [
      sound("a:1", "eng", isDefault: true, selected: true), sound("a:2", "hin"), sound("a:3", "ta-IN"),
    ]
    XCTAssertEqual(audio(tracks, ["ta", "hi"]), "a:3")
    XCTAssertEqual(audio(tracks, ["ja", "hi", "ta"]), "a:2")
    XCTAssertEqual(audio(tracks, ["klingon", "tam"]), "a:3")
  }

  func testTheExactTagGoesBeforeAnotherOfItsLanguage() {
    let tracks = [
      sound("a:1", "pt-PT", isDefault: true, selected: true), sound("a:2", "pt-BR"), sound("a:3", "por"),
    ]
    XCTAssertEqual(audio(tracks, ["pt-BR"]), "a:2")
    XCTAssertEqual(audio(tracks, ["pt"]), "a:3")
    XCTAssertEqual(audio(tracks, ["pt-AO"]), "a:1")
  }

  func testCommentaryIsPassedOverWhereThereIsAnotherSound() {
    let tracks = [
      sound("a:1", "eng", isDefault: true, commentary: true), sound("a:2", "jpn"),
      sound("a:3", "eng", commentary: true, selected: true),
    ]
    XCTAssertEqual(audio(tracks, []), "a:2")
    XCTAssertEqual(audio(tracks, ["en"]), "a:2")
    XCTAssertEqual(audio(tracks, ["en"], avoidCommentary: false), "a:3")
    XCTAssertEqual(audio([tracks[0]], ["ja"]), "a:1")
  }

  func testOfEqualSoundsTheOneThatPlaysStays() {
    let tracks = [
      sound("a:1", "eng", isDefault: true), sound("a:2", "eng", selected: true), sound("a:3", "hin"),
      sound("a:4", "hin", isDefault: true),
    ]
    XCTAssertEqual(audio(tracks, ["en"]), "a:2")
    XCTAssertEqual(audio(tracks, ["hi"]), "a:4")
  }

  /// An engine plays another than the default where it can't decode that one.
  func testWithoutAWishThatFitsTheSoundThatPlaysStays() {
    let english = sound("a:1", "eng")
    let japanese = sound("a:2", "jpn", selected: true)
    let hindi = sound("a:3", "hin", isDefault: true)
    XCTAssertEqual(audio([english, japanese, hindi], []), "a:2")
    XCTAssertEqual(audio([english, japanese, hindi], ["ta"]), "a:2")
    XCTAssertEqual(audio([english, hindi], ["ta"]), "a:3")
    XCTAssertEqual(audio([english, sound("a:4", nil)], []), "a:1")
    XCTAssertNil(audio([], ["en"]), "there is none to choose")
  }

  func testALabelCountsWhereATrackHasNoLanguage() {
    let tracks = [
      sound("a:1", nil, label: "English 5.1", isDefault: true, selected: true),
      sound("a:2", "und", label: "Hindi DD 5.1"), sound("a:3", "ta", label: "Hindi"),
    ]
    XCTAssertEqual(audio(tracks, ["hi"]), "a:2")
    XCTAssertEqual(audio(tracks, ["ta"]), "a:3")
  }

  // The subtitles.

  func testAFullSubtitleGoesBeforeAForcedOne() {
    let forcedEnglish = subtitle("t:1", "eng", isDefault: true, forced: true)
    let english = subtitle("t:2", "eng")
    let german = subtitle("t:3", "ger")
    XCTAssertEqual(text([forcedEnglish, english, german], ["en"]), "t:2")
    XCTAssertEqual(text([german, forcedEnglish], ["en"]), "t:1")
    // Whoever reads both gets all of it in the second language, not a few signs in the first.
    XCTAssertEqual(text([forcedEnglish, german], ["en", "de"]), "t:3")
  }

  func testASubtitleIsInTheFirstWishedLanguageThereIs() {
    let tracks = [
      subtitle("t:1", "spa"), subtitle("t:2", "por"), subtitle("t:3", "pt-BR"), subtitle("x:0", "pt-BR"),
      subtitle("x:1", "sv"),
    ]
    XCTAssertEqual(text(tracks, ["pt-BR", "es"]), "t:3")
    XCTAssertEqual(text(tracks, ["pt"]), "t:2")
    XCTAssertEqual(text(tracks, ["fr", "es"]), "t:1")
    XCTAssertEqual(text(tracks, ["sv"]), "x:1")
  }

  func testInNoneOfTheLanguagesOnlyTheDefaultShows() {
    let german = subtitle("t:1", "ger", selected: true)
    let french = subtitle("t:2", "fre", isDefault: true)
    XCTAssertEqual(text([german, french], ["en"]), "t:2")
    XCTAssertEqual(text([german, french], []), "t:2")
    XCTAssertEqual(text([german], ["en"]), SkyTrack.offId)
    XCTAssertEqual(text([], ["en"]), SkyTrack.offId)
  }

  func testForcedOnlyFollowsTheLanguageOfTheSound() {
    let tracks = [
      sound("a:1", "hin"), sound("a:2", "pt-BR", selected: true), sound("a:3", "jpn"), sound("a:4", "und"),
      subtitle("t:1", "eng", isDefault: true, forced: true), subtitle("t:2", "hin"),
      subtitle("t:3", "hin", forced: true), subtitle("t:4", "pt-PT", forced: true),
      subtitle("t:5", "pt-BR", forced: true),
    ]
    let table = [
      ("a:1", "t:3"), ("a:2", "t:5"), (nil, "t:5"), ("a:3", SkyTrack.offId), ("a:4", SkyTrack.offId),
      ("a:9", SkyTrack.offId),
    ]
    for (sound, expected) in table {
      XCTAssertEqual(text(tracks, ["en"], .forcedOnly, sound: sound), expected, sound ?? "the one that plays")
    }
    XCTAssertEqual(text(tracks.filter { $0.type == .text }, ["en"], .forcedOnly), SkyTrack.offId)
  }

  func testASubtitleForTheCommentaryIsPassedOverWhereThereIsAnother() {
    let commentary = subtitle("t:1", "eng", isDefault: true, commentary: true)
    let english = subtitle("t:2", "eng")
    XCTAssertEqual(text([commentary, english], ["en"]), "t:2")
    XCTAssertEqual(text([commentary, english], []), SkyTrack.offId)
    XCTAssertEqual(text([commentary, english], ["en"], avoidCommentary: false), "t:1")
    XCTAssertEqual(text([commentary], ["en"]), "t:1")
  }

  func testOffIsNone() {
    let tracks = [sound("a:1", "eng", selected: true), subtitle("t:1", "eng", isDefault: true, forced: true)]
    XCTAssertEqual(text(tracks, ["en"], .off), SkyTrack.offId)
  }

  /// A video track has a language too, and is never the answer.
  private let picture = SkyTrack(type: .video, id: "v:1", language: "en", isDefault: true, selected: true)

  private func audio(_ tracks: [SkyTrack], _ languages: [String], avoidCommentary: Bool = true) -> String? {
    let preferences = SkyPreferences(audioLanguages: languages, avoidCommentary: avoidCommentary)
    return TrackChoice.audio(in: [picture] + tracks, for: preferences)
  }

  private func text(
    _ tracks: [SkyTrack], _ languages: [String], _ mode: SkyPreferences.Subtitles = .auto, sound: String? = nil,
    avoidCommentary: Bool = true
  ) -> String {
    let preferences = SkyPreferences(
      subtitleLanguages: languages, subtitles: mode, avoidCommentary: avoidCommentary)
    return TrackChoice.subtitle(in: [picture] + tracks, for: preferences, sound: sound)
  }

  private func sound(
    _ id: String, _ language: String?, label: String = "", isDefault: Bool = false, commentary: Bool = false,
    selected: Bool = false
  ) -> SkyTrack {
    SkyTrack(
      type: .audio, id: id, label: label, language: language, isDefault: isDefault, commentary: commentary,
      selected: selected)
  }

  private func subtitle(
    _ id: String, _ language: String?, isDefault: Bool = false, forced: Bool = false, commentary: Bool = false,
    selected: Bool = false
  ) -> SkyTrack {
    SkyTrack(
      type: .text, id: id, language: language, isDefault: isDefault, forced: forced, commentary: commentary,
      external: TrackIds.sideCarId(id) != nil, selected: selected)
  }

  // MARK: the same track somewhere else

  func testAChosenTrackIsFoundAgainWhereItsNumberIsAnother() {
    func sound(_ id: String, _ label: String, _ language: String?, commentary: Bool = false) -> SkyTrack {
      SkyTrack(type: .audio, id: id, label: label, language: language, commentary: commentary)
    }
    let chosen = sound("a:2", "Hindi DD 5.1", "hin")
    let cases: [(tracks: [SkyTrack], found: String?, why: String)] = [
      ([sound("a:1", "Hindi DD 5.1", "hin"), chosen], "a:2", "the same one, of two twins"),
      ([sound("a:2", "English", "eng"), sound("a:5", "Hindi DD 5.1", "hi")], "a:5", "its number is another one's"),
      ([sound("a:1", "English", "eng"), sound("a:3", "Stereo", "hin")], "a:3", "the other engine has another label"),
      ([sound("a:1", "Hindi", nil)], "a:1", "only its label names the language"),
      ([sound("a:1", "Talk", "hin", commentary: true), sound("a:4", "Film", "hin")], "a:4", "no commentary instead"),
      ([sound("a:2", "English", "eng")], nil, "there is none"),
      ([SkyTrack(type: .text, id: "t:1", label: "Hindi DD 5.1", language: "hin")], nil, "that is no sound"),
    ]
    for (tracks, found, why) in cases {
      XCTAssertEqual(TrackChoice.find(chosen, in: tracks)?.id, found, why)
      XCTAssertEqual(SkyPicks.Pick.track(chosen).id(in: tracks), found ?? SkyTrack.autoId, why)
    }
    XCTAssertEqual(SkyPicks.Pick.off.id(in: [chosen]), SkyTrack.offId)
  }

  func testATrackWithoutALanguageIsOnlyFoundByItsLabel() {
    let chosen = SkyTrack(type: .text, id: "t:1", label: "Signs")
    let other = SkyTrack(type: .text, id: "t:1", label: "Songs")
    XCTAssertEqual(TrackChoice.find(chosen, in: [other, chosen]), chosen)
    XCTAssertNil(TrackChoice.find(chosen, in: [other]))
  }

  func testAVideoTrackIsFoundByItsHeight() {
    let heights = [720, 1080, 1080]
    let tracks = heights.indices.map {
      SkyTrack(type: .video, id: "v:\($0)", label: "\(heights[$0])p", height: heights[$0])
    }
    XCTAssertEqual(TrackChoice.find(tracks[2], in: tracks)?.id, "v:2")
    XCTAssertEqual(TrackChoice.find(SkyTrack(type: .video, id: "v:7", height: 1080), in: tracks)?.id, "v:1")
    XCTAssertNil(TrackChoice.find(SkyTrack(type: .video, id: "v:0", height: 480), in: tracks))
  }
}
