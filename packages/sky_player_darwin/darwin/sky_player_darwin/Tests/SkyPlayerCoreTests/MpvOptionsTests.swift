import XCTest

@testable import SkyPlayerCore

/// No check here prints an option: they hold keys and headers.
final class MpvOptionsTests: XCTestCase {
  private let first = String(repeating: "1", count: 32), second = String(repeating: "2", count: 32)
  private let third = String(repeating: "3", count: 32), fourth = String(repeating: "4", count: 32)

  // The map of a `loadfile`.

  func testAPlainFileNeedsLittle() {
    var options = options()
    options["demuxer-lavf-o"] = nil
    XCTAssertTrue(
      options == [
        "pause": "no", "vid": "auto", "aid": "auto", "sid": "auto", "secondary-sid": "no",
        "subs-with-matching-audio": "yes", "subs-fallback": "default", "subs-fallback-forced": "no",
        "subs-match-os-language": "no",
      ], "something is missing or too much")
  }

  func testTheStartAndThePauseTravelWithTheFile() {
    let table: [(ms: Int64?, start: String?)] = [
      (nil, nil), (0, nil), (-1, nil), (7, "0.007"), (12_500, "12.500"), (3_600_000, "3600.000"),
      (86_399_999, "86399.999"),
    ]
    for (ms, start) in table {
      XCTAssertEqual(options(startMs: ms)["start"], start, "\(ms ?? -1) ms")
    }
    // A playlist without a last line, by FFmpeg's own option: `start` does nothing there.
    let isFirst = { (some: [String: String]) in some["demuxer-lavf-o"]?.contains("live_start_index=") == true }
    XCTAssertTrue(isFirst(options(.hls, startMs: 0)), "else it begins near the end")
    XCTAssertTrue(isFirst(options(.hls, startMs: 90_000)), "nearer to it than the end")
    XCTAssertFalse(isFirst(options(.hls)), "a channel begins at its edge")
    XCTAssertFalse(isFirst(options(startMs: 0)))
    XCTAssertEqual(options(autoPlay: true)["pause"], "no")
    XCTAssertEqual(options(autoPlay: false)["pause"], "yes")
  }

  func testFfmpegReadsHlsAndDashAndMpvFindsOutTheRest() {
    XCTAssertEqual(options(.hls)["demuxer"], "lavf")
    XCTAssertEqual(options(.dash)["demuxer"], "lavf")
    XCTAssertNil(options(.progressive)["demuxer"])
  }

  /// Extensions often type a manifest as a file. The router goes by its name, and so has to whoever reads it.
  func testAManifestThatIsTypedAsAFileIsReadAsWhatItIs() {
    let rows: [(name: String, typed: SkySource.MediaType, really: SkySource.MediaType)] = [
      ("a.mpd", .progressive, .dash), ("a.mpd", .hls, .dash), ("A.MPD", .progressive, .dash),
      ("a.m3u8", .progressive, .hls), ("a.mkv", .progressive, .progressive),
    ]
    for (name, typed, really) in rows {
      let url = "https://film.example/\(name)"
      let source = SkySource(url: URL(string: url)!, mediaType: typed, clearKeys: [first: second])
      XCTAssertEqual(source.format, really, "\(typed) \(name)")
      XCTAssertEqual(
        Router.decide(source, facts: .planned), .mpv(really == .dash ? .dash : .clearKey), "\(typed) \(name)")
      XCTAssertTrue(
        options(typed, url: url, keys: [first: second]) == options(really, keys: [first: second]),
        "\(typed) \(name): other options than a source of its real type")
    }
  }

  /// What a playlist names is asked for again, from the start: most first loads would fail otherwise on a server that
  /// refuses every third request. The address itself only once a picture was there, so a dead mirror fails fast.
  func testWhatIsAskedForAgainAndHowLongAnAnswerMayTake() {
    let dash = URL(string: "https://film.example/a.mpd")!
    for (kind, seconds) in [(SkySource.Kind.remote, 15), (.torrent, 180)] {
      let source = SkySource(kind: kind, url: dash, mediaType: .dash)
      var request = SkyOpenRequest.dash()
      request.source = source
      let nested = reader(MpvOptions(request, headers: [:]).values)
      XCTAssertEqual(nested?["reconnect_on_network_error"], "1")
      XCTAssertEqual(nested?["reconnect_on_http_error"], "408,429,5xx")
      XCTAssertEqual(nested?["reconnect_delay_max"], "3")
      XCTAssertEqual(nested?["timeout"], "\(seconds)000000")

      let first = MpvOptions.asking(for: source, hasPlayed: false)
      XCTAssertEqual(MpvReader.pairs(first["stream-lavf-o"] ?? ""), ["reconnect_on_network_error": "0"])
      XCTAssertEqual(first["network-timeout"], "\(max(seconds, 30))")
      let later = MpvOptions.asking(for: source, hasPlayed: true)
      XCTAssertEqual(MpvReader.pairs(later["stream-lavf-o"] ?? "")?["reconnect_on_http_error"], "408,429,5xx")
      XCTAssertEqual(later["network-timeout"], "\(seconds)")
    }
    for scheme in Router.liveSchemes {
      XCTAssertNil(reader(options(.progressive, url: "\(scheme)://film.example/a"))?["timeout"], scheme)
    }
  }

  func testAPlaylistFromTheNetworkMayNameNoFileOnThisDevice() {
    let network = "http,https,tls,rtp,tcp,udp,crypto,httpproxy,data"
    var table = [
      ("https://film.example/a", network), ("HTTP://film.example/a", network), ("film.example/a", network),
      ("file:///a", "file," + network), ("FILE:///a", "file," + network),
    ]
    // Nobody but us sets a limit for these.
    table += Router.liveSchemes.map { ("\($0)://film.example/a", network) }
    for type in [SkySource.MediaType.hls, .dash, .progressive] {
      for (url, whitelist) in table {
        let options = reader(options(type, url: url))
        XCTAssertEqual(options?["protocol_whitelist"], whitelist, "\(type) at \(url)")
        // Beside a playlist on this device lie key files and parts with any name. FFmpeg would refuse them.
        XCTAssertEqual(options?["allowed_extensions"], whitelist == network ? nil : "ALL", "\(type) at \(url)")
        XCTAssertEqual(options?["seg_max_retry"], "3")
      }
    }
  }

  func testOneKeyIsGivenByItself() {
    let keys = [first: second]
    XCTAssertTrue(keyOptions(.dash, keys) == ["cenc_decryption_key": second], "DASH")
    XCTAssertTrue(keyOptions(.progressive, keys) == ["decryption_key": second], "a file")
    XCTAssertTrue(keyOptions(.hls, keys) == ["seg_format_options": "decryption_key=\(second)"], "HLS")
  }

  /// The FFmpeg of an mpv may not know several keys yet: then the first one is better than none.
  func testSeveralKeysAreGivenWithTheirIdsInOneOrder() {
    let keys = [third: fourth, first: second]
    let list = "\(first)=\(second):\(third)=\(fourth)"
    XCTAssertTrue(
      keyOptions(.dash, keys) == ["cenc_decryption_key": second, "cenc_decryption_keys": list], "DASH")
    XCTAssertTrue(keyOptions(.progressive, keys) == ["decryption_key": second, "decryption_keys": list], "a file")
    XCTAssertTrue(
      keyOptions(.hls, keys) == ["seg_format_options": "decryption_key=\(second):decryption_keys='\(list)'"], "HLS")
  }

  func testAKeyThatIsNoneIsLeftOut() {
    let letters = String(repeating: "aB", count: 16)
    let wrong = [
      "", "1", String(first.dropLast()), first + "1", first.dropLast() + "g", first.dropLast() + " ", first + "\n",
      "0x" + first.dropLast(2), String(repeating: "\u{0661}", count: 32), first + ",protocol_whitelist=file",
    ]
    for type in [SkySource.MediaType.hls, .dash, .progressive] {
      for text in wrong {
        XCTAssertTrue(keyOptions(type, [text: second]) == [:], "\(type): an id that is none")
        XCTAssertTrue(keyOptions(type, [first: text]) == [:], "\(type): a key that is none")
        XCTAssertTrue(
          keyOptions(type, [text: second, third: fourth]) == keyOptions(type, [third: fourth]),
          "\(type): the good one beside it")
      }
    }
    XCTAssertTrue(keyOptions(.dash, [letters: letters]) == ["cenc_decryption_key": letters], "letters of either case")
  }

  func testEachHeaderArrivesAsItIs() {
    let headers = [
      "User-Agent": "Player/1 (a, b)", "referer": "https://film.example/a,b?c=\\,d", "Cookie": "a=1; b=\"x,y\"; c=%2C%",
      "X-Commas": ",a,,b\\,c,", "X-Slash": "a\\", "Z-Last": "[z]", "authorization": "Größe \u{4E2D}",
      // The mark joins the comma to one letter, for whoever goes by letters.
      "X-Mark": "a,\u{301}X-Other: b",
    ]
    let options = options(headers: headers)
    XCTAssertTrue(options["user-agent"] == "Player/1 (a, b)", "the user agent")
    // mpv 0.41 would send an empty one with every film after this one.
    XCTAssertNil(options["referrer"], "the referrer in mpv's own option")
    XCTAssertTrue(
      MpvReader.list(options["http-header-fields"] ?? "") == [
        "authorization: Größe \u{4E2D}", "Cookie: a=1; b=\"x,y\"; c=%2C%",
        "referer: https://film.example/a,b?c=\\,d", "X-Commas: ,a,,b\\,c,", "X-Mark: a,\u{301}X-Other: b",
        // A backslash at the end would take the comma behind it away. Servers drop a blank there.
        "X-Slash: a\\ ", "Z-Last: [z]",
      ], "the others")
  }

  func testAHeaderThatIsNoneIsLeftOut() {
    let names = ["", " ", "X Y", "X:", "X\n", "X\r\nY", "Größe", "X,Y", "X\u{0}"]
    let values = ["", " ", "\t", "a\nb", "a\r\nX-Other: b", "a\rb", "a\u{0}b"]
    for headers in names.map({ [$0: "a"] }) + values.map({ ["X-Any": $0] }) {
      XCTAssertNil(options(headers: headers)["http-header-fields"], "one of \(names.count + values.count)")
    }
    for value in values {
      XCTAssertNil(options(headers: ["User-Agent": value])["user-agent"], "one of \(values.count)")
    }
    XCTAssertEqual(options(headers: ["X-Any": " a "])["http-header-fields"], "X-Any: a")
  }

  func testTheViewersLanguagesAreMpvsFirstGuess() {
    let wishes = SkyPreferences(audioLanguages: ["ta", "pt-BR"], subtitleLanguages: ["en"])
    XCTAssertEqual(options(preferences: wishes)["alang"], "ta,pt-BR")
    XCTAssertEqual(options(preferences: wishes)["slang"], "en")
    let broken = SkyPreferences(audioLanguages: ["", "a,b", "en"], subtitleLanguages: [" "])
    XCTAssertEqual(options(preferences: broken)["alang"], "en")
    // An empty list would be one with an empty language in it.
    XCTAssertNil(options(preferences: broken)["slang"])
  }

  /// mpv knows no "forced only", so nothing shows until the tracks are known.
  func testMpvPicksASubtitleOnlyWhereAnyMayShow() {
    XCTAssertEqual(options(preferences: SkyPreferences(subtitles: .auto))["sid"], "auto")
    XCTAssertEqual(options(preferences: SkyPreferences(subtitles: .off))["sid"], "no")
    XCTAssertEqual(options(preferences: SkyPreferences(subtitles: .forcedOnly))["sid"], "no")
  }

  /// However a line prints them, their headers and keys stay inside.
  func testTheOptionsPrintNothingOfWhatTheyHold() {
    let options = MpvOptions(
      request(.dash, url: "https://film.example/a", keys: [first: second]), headers: ["Cookie": "private"])
    for value in [options, [options], Optional(options) as Any] as [Any] {
      var dumped = ""
      dump(value, to: &dumped)
      for text in ["\(value)", String(describing: value), String(reflecting: value), dumped] {
        XCTAssertFalse(text.contains("private") || text.contains("1111") || text.contains("2222"), "it printed them")
      }
    }
  }

  // What changes while a film plays.

  func testTheCompressorIsHeldToWhatFfmpegTakes() {
    let table: [(SkyCompressor?, String)] = [
      (nil, ""),
      (
        SkyCompressor(thresholdDb: -24, ratio: 8, attackMs: 5, releaseMs: 400, makeupDb: 12),
        "threshold=-24.00dB:ratio=8.00:attack=5.00:release=400.00:makeup=12.00dB"
      ),
      (
        SkyCompressor(thresholdDb: -90, ratio: 0, attackMs: 0, releaseMs: -1, makeupDb: -3),
        "threshold=-60.00dB:ratio=1.00:attack=0.01:release=0.01:makeup=0.00dB"
      ),
      (
        SkyCompressor(thresholdDb: 3, ratio: 99, attackMs: 1e9, releaseMs: .infinity, makeupDb: 40),
        "threshold=0.00dB:ratio=20.00:attack=2000.00:release=9000.00:makeup=36.00dB"
      ),
      (
        SkyCompressor(thresholdDb: .nan, ratio: .nan, attackMs: .nan, releaseMs: .nan, makeupDb: .nan),
        "threshold=-60.00dB:ratio=1.00:attack=0.01:release=0.01:makeup=0.00dB"
      ),
    ]
    for (compressor, values) in table {
      XCTAssertEqual(
        setting("af", SkyOptions(compressor: compressor)), values.isEmpty ? "" : "lavfi=[acompressor=\(values)]")
    }
  }

  func testSubtitlesKeepClearOfWhatCoversASide() {
    func room(_ left: Double, _ right: Double) -> [String] {
      var settings = SkySettings()
      (settings.coveredLeft, settings.coveredRight) = (left, right)
      let all = MpvOptions.settings(settings, hardware: true)
      return ["sub-room-left", "sub-room-right"].compactMap { name in all.first { $0.name == name }?.value }
    }
    XCTAssertEqual(room(0, 0), ["0.000", "0.000"])
    XCTAssertEqual(room(0, 0.3), ["0.000", "0.300"])
    XCTAssertEqual(room(0.25, 0), ["0.250", "0.000"])
    for (left, right) in [(0.5, 0.5), (-0.1, 0.3), (.nan, 0.3)] {
      XCTAssertEqual(room(left, right), ["0.000", "0.000"], "\(left), \(right)")
    }
  }

  func testDeinterlacingIsWhatTheViewerSays() {
    for (mode, value) in [(SkyOptions.Deinterlace.auto, "auto"), (.on, "yes"), (.off, "no")] {
      XCTAssertEqual(setting("deinterlace", SkyOptions(deinterlace: mode)), value)
    }
  }

  func testTheDecoderModeSaysWhoDecodes() {
    let table: [(SkyDecoderMode, hwdec: String, fallback: String)] = [
      (.auto, "videotoolbox", "3"), (.hwPlusSw, "videotoolbox", "3"), (.swPlusHw, "no", "3"),
      (.hwOnly, "videotoolbox", "no"), (.hwPreferSwAudio, "videotoolbox", "3"),
      (.hwPreferHwAudio, "videotoolbox", "3"),
    ]
    for (mode, hwdec, fallback) in table {
      let options = SkyOptions(decoderMode: mode)
      XCTAssertEqual(setting("hwdec", options), hwdec, mode.rawValue)
      XCTAssertEqual(setting("hwdec-software-fallback", options), fallback, mode.rawValue)
      // On the simulator there is nothing but software.
      XCTAssertEqual(setting("hwdec", options, hardware: false), "no", mode.rawValue)
      XCTAssertEqual(setting("hwdec-software-fallback", options, hardware: false), "3", mode.rawValue)
    }
  }

  /// With `hwdec=no` and no way back to software, mpv ends the film, and it never takes that back.
  func testNoStepBetweenTwoModesForbidsBothDecoders() {
    for before in SkyDecoderMode.allCases {
      for after in SkyDecoderMode.allCases {
        var now: [String: String] = [:]
        for setting in MpvOptions.settings(SkyOptions(decoderMode: before), hardware: true) {
          now[setting.name] = setting.value
        }
        for setting in MpvOptions.settings(SkyOptions(decoderMode: after), hardware: true) {
          now[setting.name] = setting.value
          XCTAssertFalse(
            now["hwdec"] == "no" && now["hwdec-software-fallback"] == "no", "from \(before) to \(after)")
        }
      }
    }
  }

  private func setting(_ name: String, _ options: SkyOptions, hardware: Bool = true) -> String? {
    MpvOptions.settings(options, hardware: hardware).first { $0.name == name }?.value
  }

  private func request(
    _ type: SkySource.MediaType, url: String, keys: [String: String] = [:], autoPlay: Bool = true,
    startMs: Int64? = nil, preferences: SkyPreferences = SkyPreferences()
  ) -> SkyOpenRequest {
    let budget = SkyBudget(
      maxBytes: 1, minBufferMs: 1, maxBufferMs: 1, startBufferMs: 1, afterRebufferMs: 1, backBufferMs: 1,
      diskCacheBytes: 0)
    let source = SkySource(url: URL(string: url)!, mediaType: type, clearKeys: keys)
    return SkyOpenRequest(
      source: source, autoPlay: autoPlay, budget: budget, preferences: preferences, startMs: startMs)
  }

  private func options(
    _ type: SkySource.MediaType = .progressive, url: String = "https://film.example/a", keys: [String: String] = [:],
    headers: [String: String] = [:], autoPlay: Bool = true, startMs: Int64? = nil,
    preferences: SkyPreferences = SkyPreferences()
  ) -> [String: String] {
    let request = request(
      type, url: url, keys: keys, autoPlay: autoPlay, startMs: startMs, preferences: preferences)
    return MpvOptions(request, headers: headers).values
  }

  /// What FFmpeg gets from `demuxer-lavf-o`. Nil where mpv would refuse the option.
  private func reader(_ options: [String: String]) -> [String: String]? {
    MpvReader.pairs(options["demuxer-lavf-o"] ?? "")
  }

  /// Those of them that hold keys.
  private func keyOptions(_ type: SkySource.MediaType, _ keys: [String: String]) -> [String: String]? {
    let others: Set = [
      "seg_max_retry", "protocol_whitelist", "reconnect_on_network_error", "reconnect_on_http_error",
      "reconnect_delay_max", "timeout",
    ]
    return reader(options(type, keys: keys))?.filter { !others.contains($0.key) }
  }
}

/// Reads options as mpv's `options/m_option.c` does, so that a test sees what arrives there.
private enum MpvReader {
  /// `parse_keyvalue_list`: `name=value,name=value`, each of them plain or as `%<bytes>%<text>`.
  static func pairs(_ text: String) -> [String: String]? {
    var rest = Array(text.utf8)[...]
    var pairs: [String: String] = [:]
    while !rest.isEmpty {
      guard let name = part(&rest, endingAt: "="), rest.popFirst() == UInt8(ascii: "="),
        let value = part(&rest, endingAt: ","), pairs.updateValue(value, forKey: name) == nil
      else { return nil }
      guard let next = rest.popFirst() else { return pairs }
      guard next == UInt8(ascii: ","), !rest.isEmpty else { return nil }
    }
    return pairs
  }

  /// `read_subparam`. The other two ways to quote, `"` and `[`, aren't ours.
  private static func part(_ rest: inout ArraySlice<UInt8>, endingAt end: Unicode.Scalar) -> String? {
    guard let start = rest.first, start != UInt8(ascii: "\""), start != UInt8(ascii: "[") else { return nil }
    var length = rest.firstIndex(of: UInt8(ascii: end)).map { $0 - rest.startIndex } ?? rest.count
    if start == UInt8(ascii: "%") {
      rest.removeFirst()
      let digits = rest.prefix { $0 != UInt8(ascii: "%") }
      rest.removeFirst(digits.count)
      guard rest.popFirst() != nil, let counted = Int(String(decoding: digits, as: UTF8.self)), counted <= rest.count
      else { return nil }
      length = counted
    }
    defer { rest.removeFirst(length) }
    return String(decoding: rest.prefix(length), as: UTF8.self)
  }

  /// `separate_input_param`: a comma ends an item, unless a backslash stands before it.
  static func list(_ text: String) -> [String] {
    var items: [[UInt8]] = [[]]
    for byte in text.utf8 {
      if byte != UInt8(ascii: ",") {
        items[items.count - 1].append(byte)
      } else if items[items.count - 1].last == UInt8(ascii: "\\") {
        items[items.count - 1][items[items.count - 1].count - 1] = byte
      } else {
        items.append([])
      }
    }
    return items.map { String(decoding: $0, as: UTF8.self) }
  }
}
