import SkyPlayerCore
import XCTest

final class HiddenCaptionsTests: XCTestCase {
  private typealias Rendition = HlsStream.Rendition

  func testEmptyPairsAreNoCaptions() {
    var hidden = HiddenCaptions()
    for lines in [[], [[]], [[LegibleCues.Run("")]], [[LegibleCues.Run(" \n\u{0}\u{a0}")]]] {
      XCTAssertFalse(hidden.read(lines))
    }
    XCTAssertFalse(hidden.isFound)
  }

  func testTheFirstSignSaysItOnce() {
    var hidden = HiddenCaptions()
    XCTAssertTrue(hidden.read([[LegibleCues.Run(" ")], [LegibleCues.Run(" "), LegibleCues.Run("H")]]))
    XCTAssertTrue(hidden.isFound)
    XCTAssertFalse(hidden.read([[LegibleCues.Run("Hello")]]))
    XCTAssertTrue(hidden.isFound)
  }

  func testOnlyWhatNoPlaylistNamesIsHidden() {
    XCTAssertEqual(
      HiddenCaptions.place(in: [
        Rendition(name: "Deutsch", language: "de"), Rendition(language: "en-US", isAVPlayersOwn: true),
        Rendition(isAGuess: true),
      ]), 2)
    XCTAssertNil(HiddenCaptions.place(in: [Rendition(name: "English", language: "en", isForTheDeaf: true)]))
  }

  /// They keep their place, and nothing chooses them by itself.
  func testOnceSeenTheyAreATrackThatNobodyChooses() {
    let all = [
      Rendition(isDefault: true, isForTheDeaf: true, isAGuess: true), Rendition(name: "Deutsch", language: "de"),
    ]
    let german = SkyTrack(type: .text, id: "t:1", label: "Deutsch", language: "de")
    XCTAssertEqual(HlsStream.texts(all, selected: nil), [german])
    let texts = HlsStream.texts(all, selected: nil, hidden: true)
    XCTAssertEqual(texts, [SkyTrack(type: .text, id: "t:0", label: "Track 1", codec: "eia_608"), german])
    for wishes in [[], ["en"], ["xx"]] {
      XCTAssertEqual(
        TrackChoice.subtitle(in: texts, for: SkyPreferences(subtitleLanguages: wishes)), SkyTrack.offId, "\(wishes)")
    }
    XCTAssertEqual(TrackChoice.find(texts[0], in: texts)?.id, "t:0")
    XCTAssertTrue(HlsStream.texts(all, selected: 0, hidden: true)[0].selected)
  }
}
