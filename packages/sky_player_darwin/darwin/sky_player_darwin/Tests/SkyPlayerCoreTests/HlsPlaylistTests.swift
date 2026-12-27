import XCTest

@testable import SkyPlayerCore

final class HlsPlaylistTests: XCTestCase {
  /// Whoever runs a server writes what they like, and a sum that is too large would end the app.
  func testNumbersThatNoPlaylistHasDoNoHarm() throws {
    func list(from number: String) throws -> HlsPlaylist {
      try XCTUnwrap(HlsPlaylist.parse("#EXTM3U\n#EXT-X-MEDIA-SEQUENCE:\(number)\n", complete: true))
    }
    for number in ["9223372036854775807", "-9223372036854775808", "-1", "99999999999999999999"] {
      XCTAssertEqual(try list(from: number).firstNumber, 0, number)
    }
    // A channel may count the nanoseconds since 1970.
    XCTAssertEqual(try list(from: "1798500000000000000").firstNumber, 1_798_500_000_000_000_000)

    let long = String(repeating: "#EXTINF:1e308,\npart.ts\n", count: 4)
    let end = try XCTUnwrap(HlsPlaylist.parts(of: "#EXTM3U\n" + long).last?.end)
    XCTAssertTrue(end.isFinite)
  }

  private let segments = "#EXT-X-TARGETDURATION:6\n#EXTINF:6.0,\nseg0.ts\n#EXTINF:6.0,\nseg1.ts\n"

  func testAMasterNamesItsVariantsAndIsNeverLiveItself() {
    let text = """
      #EXTM3U
      #EXT-X-VERSION:6
      #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",URI="audio/en.m3u8"
      #EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=100000,URI="iframes.m3u8"
      #EXT-X-STREAM-INF:BANDWIDTH=6400000,RESOLUTION=1920x1080

      # a comment
        v1080/index.m3u8?a=1\u{20}
      #EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360
      v360/index.m3u8

      """
    for complete in [true, false] {
      XCTAssertEqual(
        HlsPlaylist.parse(text, complete: complete),
        HlsPlaylist(isMaster: true, variants: ["v1080/index.m3u8?a=1", "v360/index.m3u8"]))
    }
  }

  func testAMasterCutOffBeforeItsFirstVariantIsStillAMaster() {
    let cut = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=6400000\nv1080/ind"
    XCTAssertEqual(HlsPlaylist.parse(cut, complete: false), HlsPlaylist(isMaster: true))
    XCTAssertEqual(HlsPlaylist.parse(cut, complete: true), HlsPlaylist(isMaster: true, variants: ["v1080/ind"]))
  }

  /// One address can stand behind several qualities, each with another sound.
  func testItNamesEachVariantOnce() {
    let lines = [1, 1, 2, 1, 3].map { "#EXT-X-STREAM-INF:BANDWIDTH=\($0)\nv\($0).m3u8\n" }
    let playlist = HlsPlaylist.parse("#EXTM3U\n" + lines.joined(), complete: true)
    XCTAssertEqual(playlist?.variants, ["v1.m3u8", "v2.m3u8", "v3.m3u8"])
  }

  func testOnlyAPlaylistWithoutAnEndIsLive() {
    let playlists: [(name: String, head: String, end: String, isLive: Bool, windowFromStart: Bool)] = [
      ("a sliding window", "#EXT-X-MEDIA-SEQUENCE:12\n", "", true, false),
      ("an event that runs", "#EXT-X-PLAYLIST-TYPE:EVENT\n", "", true, true),
      ("an event that is over", "#EXT-X-PLAYLIST-TYPE:EVENT\n", "#EXT-X-ENDLIST\n", false, false),
      ("a film", "#EXT-X-PLAYLIST-TYPE:VOD\n", "#EXT-X-ENDLIST\n", false, false),
      ("a film without an end", "#EXT-X-PLAYLIST-TYPE:VOD\n", "", false, false),
      ("a film without a type", "", "#EXT-X-ENDLIST", false, false),
    ]
    for (name, head, end, isLive, windowFromStart) in playlists {
      let text = "#EXTM3U\n" + head + segments + end
      XCTAssertEqual(
        HlsPlaylist.parse(text, complete: true),
        HlsPlaylist(
          isLive: isLive, windowFromStart: windowFromStart, firstNumber: name == "a sliding window" ? 12 : 0,
          targetDuration: 6),
        name)
      // Cut off, nobody knows whether an end would have come.
      let part = HlsPlaylist.parse(text, complete: false)
      XCTAssertEqual([part?.isLive, part?.windowFromStart], [false, false], "\(name), cut off")
    }
  }

  /// It alone says nothing about what the playlist is: a film may count from any number on.
  func testItReadsFromWhichNumberASegmentsPlaylistCounts() {
    for (first, number) in [(nil, 0), ("0", 0), ("1", 1), ("5", 5), ("8154711", 8_154_711), ("x", 0)] {
      let head = first.map { "#EXT-X-MEDIA-SEQUENCE:\($0)\n" } ?? ""
      for end in ["", "#EXT-X-ENDLIST\n"] {
        let playlist = HlsPlaylist.parse("#EXTM3U\n" + head + segments + end, complete: true)
        XCTAssertEqual(playlist?.firstNumber, number, "\(first ?? "-") \(end)")
        XCTAssertEqual(playlist?.isLive, end.isEmpty)
      }
    }
  }

  func testAMarkAtTheStartAndEveryKindOfLineBreakAreRead() {
    let film = "#EXTM3U\n#EXT-X-PLAYLIST-TYPE:VOD\n" + segments + "#EXT-X-ENDLIST\n"
    let live = "#EXTM3U\n#EXT-X-PLAYLIST-TYPE:EVENT\n" + segments
    let master = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nv.m3u8\n"
    for (name, lineBreak) in [("LF", "\n"), ("CRLF", "\r\n"), ("CR", "\r")] {
      for mark in ["", "\u{FEFF}"] {
        let parse = { (text: String) in
          HlsPlaylist.parse(mark + text.replacingOccurrences(of: "\n", with: lineBreak), complete: true)
        }
        XCTAssertEqual(parse(film), HlsPlaylist(targetDuration: 6), name)
        XCTAssertEqual(parse(live), HlsPlaylist(isLive: true, windowFromStart: true, targetDuration: 6), name)
        XCTAssertEqual(parse(master), HlsPlaylist(isMaster: true, variants: ["v.m3u8"]), name)
      }
    }
  }

  func testATargetDurationIsAPositiveNumber() {
    let values: [(String, Double?)] = [
      ("6", 6), ("9.009", 9.009), (" 6 ", 6), ("0", nil), ("-6", nil), ("", nil), ("nan", nil), ("inf", nil),
      ("6s", nil),
    ]
    for (value, duration) in values {
      let text = "#EXTM3U\n#EXT-X-TARGETDURATION:\(value)\n#EXTINF:6,\nseg0.ts\n"
      XCTAssertEqual(HlsPlaylist.parse(text, complete: true)?.targetDuration, duration, value)
    }
  }

  /// "10" cut off after its first digit is no 1.
  func testALineThatWasCutOffSaysNothing() {
    let cut = "#EXTM3U\n#EXT-X-TARGETDURATION:1"
    XCTAssertEqual(HlsPlaylist.parse(cut, complete: false), HlsPlaylist())
    XCTAssertEqual(HlsPlaylist.parse(cut + "\n", complete: false), HlsPlaylist(targetDuration: 1))
    XCTAssertEqual(HlsPlaylist.parse("#EXTM3U", complete: false), HlsPlaylist())
  }

  /// A film of a whole day, as some servers write it: without a type, so only the last line tells it from live.
  func testAPlaylistOfOneMegabyteIsReadToItsEnd() {
    var text = "#EXTM3U\n#EXT-X-TARGETDURATION:4\n"
    var segment = 0
    while text.utf8.count < 1 << 20 {
      text += "#EXTINF:4.000,\nsegment-\(segment).ts?made=up\n"
      segment += 1
    }
    let film = HlsPlaylist(targetDuration: 4)
    XCTAssertEqual(HlsPlaylist.parse(text + "#EXT-X-ENDLIST\n", complete: true), film)
    XCTAssertEqual(HlsPlaylist.parse(text, complete: false), film, "cut off")
    XCTAssertEqual(HlsPlaylist.parse(text, complete: true), HlsPlaylist(isLive: true, targetDuration: 4))
  }

  /// Where the header of an MP4 stands apart it is that, for the parts behind it name no codec.
  func testAPlaylistNamesItsFirstPart() {
    let playlists: [(name: String, text: String, part: String?)] = [
      ("segments", segments, "seg0.ts"),
      ("a channel", "#EXT-X-MEDIA-SEQUENCE:7\r\n#EXTINF:6,\r\n  a/seg7.ts?t=1 \r\n", "a/seg7.ts?t=1"),
      ("MP4", "#EXT-X-MAP:URI=\"init.mp4?a=1,2\",BYTERANGE=\"700@0\"\n#EXTINF:6,\nseg0.m4s\n", "init.mp4?a=1,2"),
      ("a header without its address", "#EXT-X-MAP:BYTERANGE=\"700@0\"\n#EXTINF:6,\nseg0.m4s\n", "seg0.m4s"),
      ("nothing yet", "#EXT-X-TARGETDURATION:6\n", nil),
    ]
    for (name, text, part) in playlists {
      XCTAssertEqual(HlsPlaylist.firstPart(of: "#EXTM3U\n" + text), part, name)
    }
  }

  func testTextThatIsNoPlaylistGivesNothing() {
    let texts = ["", "\n\n", "<html></html>", "seg0.ts\n#EXTM3U\n", "EXTM3U", "#EXTINF:6,\nseg0.ts", "\u{FEFF}", "{}"]
    for text in texts {
      for complete in [true, false] {
        XCTAssertNil(HlsPlaylist.parse(text, complete: complete), text.debugDescription)
      }
    }
  }

  func testAPlaylistNeverPrintsAnAddress() {
    let playlist = HlsPlaylist(isMaster: true, variants: ["private.m3u8"])
    var dumped = ""
    dump(playlist, to: &dumped)
    for text in ["\(playlist)", String(reflecting: playlist), "\([playlist])", dumped] {
      XCTAssertFalse(text.contains("private"), "it printed an address")
    }
  }

  /// Else a channel would be taken for a film after its first bytes.
  func testWhatIsReadAsAPlaylistMayBeginAsOne() {
    for head in [
      "#EXTM3U", "\n#EXTM3U", "\r\n\r\n#EXTM3U", "\u{FEFF}#EXTM3U", "\u{FEFF}\n#EXTM3U", " #EXTM3U", "#EXTINF:6,",
      "<html>",
    ] {
      let isOne = HlsPlaylist.parse(head + "\n#EXTINF:6,\na.ts\n", complete: true) != nil
      for count in 1...head.utf8.count {
        let begins = HlsPlaylist.canBegin(with: Data(head.utf8.prefix(count)))
        if isOne { XCTAssertTrue(begins, "\(head.debugDescription), \(count) bytes") }
        if count == head.utf8.count { XCTAssertEqual(begins, isOne, head.debugDescription) }
      }
    }
  }

  func testAMasterNamesTheSoundsThatStandApart() {
    let text =
      "#EXTM3U\r\n#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"a\",NAME=\"One, two\",URI=\"a/1.m3u8?t=1\"\r\n#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"a\",NAME=\"With the picture\"\n#EXT-X-MEDIA:TYPE=SUBTITLES,URI=\"s.m3u8\"\n#EXT-X-STREAM-INF:BANDWIDTH=1\nv.m3u8\n"
    XCTAssertEqual(HlsPlaylist.addresses(of: .audio, in: text), ["a/1.m3u8?t=1"])
    let muxed = HlsStream.Rendition(name: "With the picture")
    XCTAssertEqual(HlsPlaylist.addresses(of: .audio, like: muxed, in: text), [])
    XCTAssertEqual(HlsPlaylist.addresses(of: .audio, in: "#EXTM3U\n#EXTINF:6,\na.ts\n"), [])
  }

  func testAMasterNamesItsTexts() {
    let text =
      "#EXTM3U\r\n#EXT-X-MEDIA:TYPE=AUDIO,NAME=\"English\",URI=\"a.m3u8\"\r\n#EXT-X-MEDIA:TYPE=SUBTITLES,NAME=\"English (SDH)\",URI=\"sdh.m3u8\"\r\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID=\"s\",NAME=\"English\",LANGUAGE=\"en\",URI=\"en.m3u8?t=1\"\r\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID=\"s\",NAME=\"English\",LANGUAGE=\"hi\",URI=\"hi.m3u8\"\r\n#EXT-X-MEDIA:TYPE=CLOSED-CAPTIONS,NAME=\"CC\",INSTREAM-ID=\"CC1\"\r\n"
    let find = { (name: String?, language: String?) in
      HlsPlaylist.addresses(of: .text, like: HlsStream.Rendition(name: name, language: language), in: text)
    }
    XCTAssertEqual(find("English", nil), ["en.m3u8?t=1"])
    XCTAssertEqual(find("English (SDH)", "en"), ["sdh.m3u8"])
    // Two of one name.
    XCTAssertEqual(find("English", "en"), ["en.m3u8?t=1"])
    XCTAssertEqual(find("English", "hi"), ["hi.m3u8"])
    for name in ["CC", "Engl", "Hindi", nil] { XCTAssertNil(find(name, "en"), name ?? "-") }
  }

  // MARK: its parts

  private func parts(_ text: String) -> [String] {
    HlsPlaylist.parts(of: text).map { part in
      "\(part.start) \(part.end) \(part.address)" + (part.bytes.map { " \($0)" } ?? "")
    }
  }

  func testItsPartsLieOneBehindTheOther() {
    let text =
      "#EXTM3U\r\n#EXT-X-MAP:URI=\"i.mp4\"\r\n#EXTINF:6.006,Name, more\r\na.ts?x=1\r\n#EXTINF:4\r\n#EXT-X-DISCONTINUITY\r\n b.ts \r\n#EXT-X-ENDLIST\r\n"
    XCTAssertEqual(parts(text), ["0.0 6.006 a.ts?x=1", "6.006 10.006 b.ts"])
    XCTAssertEqual(parts("#EXTM3U\n#EXT-X-ENDLIST\n"), [])
    // Without a length that can be read it takes none.
    XCTAssertEqual(
      parts("#EXTM3U\n#EXTINF:x,\na.ts\n#EXTINF:nan,\nb.ts\nc.ts\n"), ["0.0 0.0 a.ts", "0.0 0.0 b.ts", "0.0 0.0 c.ts"])
  }

  func testAPartCanBeAPieceOfAFile() {
    let text = """
      #EXTM3U
      #EXTINF:6,
      #EXT-X-BYTERANGE:100@50
      a.ts
      #EXT-X-BYTERANGE:200
      #EXTINF:6,
      a.ts
      #EXTINF:6,
      b.ts
      #EXTINF:6,
      #EXT-X-BYTERANGE:9223372036854775807@9
      c.ts
      """
    XCTAssertEqual(
      parts(text), ["0.0 6.0 a.ts 50..<150", "6.0 12.0 a.ts 150..<350", "12.0 18.0 b.ts", "18.0 24.0 c.ts"])
  }

  func testAPartPrintsNoAddress() {
    let part = HlsPlaylist.parts(of: "#EXTM3U\n#EXTINF:6,\nhttps://a.example/private.ts\n")[0]
    var dumped = ""
    dump(part, to: &dumped)
    XCTAssertFalse("\(part) \(String(reflecting: part)) \(dumped)".contains("private"))
  }
}
