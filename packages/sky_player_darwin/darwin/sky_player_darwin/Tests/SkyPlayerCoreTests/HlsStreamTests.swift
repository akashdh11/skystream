import XCTest

@testable import SkyPlayerCore

final class HlsStreamTests: XCTestCase {
  private typealias Rendition = HlsStream.Rendition

  func testASoundIsCalledAsInThePlaylist() {
    let sounds = HlsStream.sounds(
      [
        Rendition(name: "Main", language: "en", isDefault: true), Rendition(name: "5.1", language: "ja"),
        Rendition(language: "xx"),
      ], selected: 1)
    XCTAssertEqual(
      sounds,
      [
        SkyTrack(type: .audio, id: "a:0", label: "Main", language: "en", isDefault: true),
        SkyTrack(type: .audio, id: "a:1", label: "5.1", language: "ja", selected: true),
        SkyTrack(type: .audio, id: "a:2", label: "Track 3", language: "xx"),
      ])
  }

  /// `TrackChoice` passes over them where there is another sound in the language.
  func testWhoTalksOverTheFilmIsNoFirstChoice() {
    let sounds = HlsStream.sounds(
      [
        Rendition(name: "Described", language: "en", describesThePicture: true),
        Rendition(name: "Director's commentary", language: "en"), Rendition(name: "Main", language: "en"),
      ], selected: nil)
    XCTAssertEqual(sounds.map(\.commentary), [true, true, false])
    XCTAssertEqual(TrackChoice.audio(in: sounds, for: SkyPreferences(audioLanguages: ["en"])), "a:2")
  }

  func testATextSaysWhomItIsFor() {
    let texts = HlsStream.texts(
      [
        Rendition(name: "English", language: "en"), Rendition(name: "English CC", language: "en", isForTheDeaf: true),
        Rendition(name: "English", language: "en", isForced: true), Rendition(name: "Signs & Songs", language: "en"),
      ], selected: nil)
    XCTAssertEqual(texts.map(\.id), ["t:0", "t:1", "t:2", "t:3"])
    XCTAssertEqual(texts.map(\.type), Array(repeating: .text, count: 4))
    XCTAssertEqual(texts.map(\.hearingImpaired), [false, true, false, false])
    XCTAssertEqual(texts.map(\.forced), [false, false, true, true])
    XCTAssertFalse(texts.contains(where: \.selected))
  }

  /// AVPlayer adds texts that no playlist names. The others keep their places in its group.
  func testATextOfAVPlayersOwnIsNoTrack() {
    let texts = HlsStream.texts(
      [
        Rendition(isDefault: true, isForTheDeaf: true, isAVPlayersOwn: true),
        Rendition(name: "Deutsch", language: "de"), Rendition(language: "en-US", isAVPlayersOwn: true),
        Rendition(language: "xx"),
      ], selected: 2)
    XCTAssertEqual(
      texts,
      [
        SkyTrack(type: .text, id: "t:1", label: "Deutsch", language: "de"),
        SkyTrack(type: .text, id: "t:3", label: "Track 2", language: "xx"),
      ])
    XCTAssertEqual(TrackChoice.subtitle(in: texts, for: SkyPreferences(subtitleLanguages: ["en"])), SkyTrack.offId)
  }

  func testOnlyAPlaylistThatSaysSoIsSoundAlone() {
    let sound = (hasSound: true, hasPicture: false)
    let film = (hasSound: true, hasPicture: true)
    let silent = (hasSound: false, hasPicture: true)
    let nothingSaid = (hasSound: false, hasPicture: false)
    XCTAssertEqual(HlsStream.isSoundAlone([sound, sound]), true)
    XCTAssertEqual(HlsStream.isSoundAlone([film, sound]), false, "its smallest variant for a slow line")
    XCTAssertEqual(HlsStream.isSoundAlone([silent]), false)
    XCTAssertNil(HlsStream.isSoundAlone([nothingSaid]))
    XCTAssertNil(HlsStream.isSoundAlone([sound, nothingSaid]))
    XCTAssertNil(HlsStream.isSoundAlone([]))
  }

  func testItKnowsWhetherEveryPictureIsHevc() {
    let (hvc1, dvh1, avc1): (UInt32, UInt32, UInt32) = (0x6876_6331, 0x6476_6831, 0x6176_6331)
    XCTAssertTrue(HlsStream.isAllHevc([hvc1, 0x6865_7631, dvh1, 0x6476_6865]))
    XCTAssertFalse(HlsStream.isAllHevc([hvc1, avc1]))
    XCTAssertTrue(HlsStream.isAllHevc([]), "no master: the part alone says it")
  }
}
