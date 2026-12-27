import XCTest

@testable import SkyPlayerCore

final class TrackWishesTests: XCTestCase {
  /// The tracks of a film with two sounds and four subtitles. `sound` and `text` play.
  private func film(sound: Int? = 1, text: Int? = nil) -> [SkyTrack] {
    [
      SkyTrack(type: .audio, id: "a:1", label: "Film", language: "eng", isDefault: true, selected: sound == 1),
      SkyTrack(type: .audio, id: "a:2", label: "Film", language: "jpn", selected: sound == 2),
      SkyTrack(type: .text, id: "t:3", label: "English", language: "eng", forced: true, selected: text == 3),
      SkyTrack(type: .text, id: "t:4", label: "English", language: "eng", selected: text == 4),
      SkyTrack(type: .text, id: "t:5", label: "Spanish", language: "spa", isDefault: true, selected: text == 5),
      SkyTrack(type: .text, id: "t:6", label: "Japanese", language: "jpn", forced: true, selected: text == 6),
    ]
  }

  private func wishes(
    sounds: [String] = [], texts: [String] = [], _ subtitles: SkyPreferences.Subtitles = .auto,
    picks: (inout SkyPicks) -> Void = { _ in }
  ) -> TrackWishes {
    var wishes = TrackWishes()
    wishes.preferences = SkyPreferences(audioLanguages: sounds, subtitleLanguages: texts, subtitles: subtitles)
    picks(&wishes.picks)
    return wishes
  }

  func testTheSoundThatPlaysIsLeftAloneUnlessTheViewerWantsAnother() {
    XCTAssertNil(wishes().sound(in: film(), engineChose: false))
    XCTAssertNil(wishes(sounds: ["en"]).sound(in: film(), engineChose: false))
    XCTAssertEqual(wishes(sounds: ["ja"]).sound(in: film(), engineChose: false), "a:2")
    let japanese = wishes(sounds: ["en"]) { [film = film()] in $0.audio = .track(film[1]) }
    XCTAssertEqual(japanese.sound(in: film(), engineChose: false), "a:2")
    XCTAssertNil(japanese.sound(in: film(sound: 2), engineChose: false))
    XCTAssertNil(wishes().sound(in: [], engineChose: false))
    // No film is without its sound because of a word that means subtitles.
    XCTAssertNil(wishes { $0.audio = .off }.sound(in: film(), engineChose: false))
  }

  func testTheSoundThatTheEngineChoseStandsUnlessItCouldNotKnowBetter() {
    XCTAssertNil(wishes(sounds: ["ja"]).sound(in: film(), engineChose: true))
    let picked = wishes(sounds: ["en"]) { [film = film()] in $0.audio = .track(film[1]) }
    XCTAssertEqual(picked.sound(in: film(), engineChose: true), "a:2")
    let untagged = [
      SkyTrack(type: .audio, id: "a:1", label: "English DD 5.1", isDefault: true, selected: true),
      SkyTrack(type: .audio, id: "a:2", label: "Hindi DD 5.1"),
    ]
    XCTAssertEqual(wishes(sounds: ["hi"]).sound(in: untagged, engineChose: true), "a:2")
    XCTAssertNil(wishes(sounds: ["en"]).sound(in: untagged, engineChose: true))
    XCTAssertNil(wishes().sound(in: untagged, engineChose: true))
  }

  /// In a new load it may have another number, and in another copy of the film it may be missing.
  func testAPickIsFoundAgainByLanguageAndNameElseThePreferencesDecide() {
    let picked = SkyTrack(type: .text, id: "t:9", label: "Spanish", language: "es")
    XCTAssertEqual(wishes(texts: ["en"]) { $0.text = .track(picked) }.text(in: film()), "t:5")
    let french = SkyTrack(type: .text, id: "t:4", label: "French", language: "fr")
    XCTAssertEqual(wishes(texts: ["en"]) { $0.text = .track(french) }.text(in: film()), "t:4")
    XCTAssertEqual(wishes(.off) { $0.text = .track(french) }.text(in: film()), SkyTrack.offId)
    XCTAssertNil(
      wishes { $0.audio = .track(SkyTrack(type: .audio, id: "a:2", language: "fr")) }.sound(
        in: film(), engineChose: false))
  }

  func testSubtitlesFollowThePreferencesUntilTheViewerChooses() {
    XCTAssertEqual(wishes().text(in: film()), "t:5")
    XCTAssertEqual(wishes(texts: ["en"]).text(in: film()), "t:4")
    XCTAssertEqual(wishes(texts: ["en"], .off).text(in: film()), SkyTrack.offId)
    XCTAssertEqual(wishes(texts: ["en"]) { $0.text = .off }.text(in: film()), SkyTrack.offId)
    XCTAssertEqual(wishes(texts: ["en"], .off) { [film = film()] in $0.text = .track(film[4]) }.text(in: film()), "t:5")
  }

  /// The lines for the signs of a film belong to the sound that plays, also after another one was chosen.
  func testForcedLinesAreThoseOfTheSoundThatPlays() {
    XCTAssertEqual(wishes(.forcedOnly).text(in: film()), "t:3")
    XCTAssertEqual(wishes(.forcedOnly).text(in: film(sound: 2)), "t:6")
    XCTAssertEqual(wishes(.forcedOnly).text(in: film(sound: nil)), SkyTrack.offId)
  }

  func testTheSecondSubtitleIsOnlyWhatTheViewerChose() {
    XCTAssertNil(wishes(texts: ["en"]).second(in: film()))
    let picked = SkyTrack(type: .text, id: "t:1", label: "Spanish", language: "spa")
    XCTAssertEqual(wishes { $0.secondText = picked }.second(in: film()), "t:5")
    XCTAssertNil(wishes { $0.secondText = picked }.second(in: []))
  }
}
