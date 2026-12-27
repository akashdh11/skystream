import Foundation

/// The options that go to mpv with a film, in the map of its `loadfile`: mpv takes them back when the film ends. How
/// far it reads ahead is the part of `MpvBufferPlan`.
public struct MpvOptions: Equatable, Sendable {
  /// By their names, each value the way mpv reads it from text. They hold keys and headers, so they are for mpv alone.
  public var values: [String: String]

  /// `headers` are the source's as `RequestHeaders` lets them through.
  public init(_ request: SkyOpenRequest, headers: [String: String]) {
    let source = request.source
    let preferences = request.preferences
    values = [
      "pause": request.autoPlay ? "no" : "yes",
      "demuxer-lavf-o": Self.readerOptions(source, hasStart: request.startMs != nil),
      // mpv's own first guess, until the tracks are known and `TrackChoice` can say. mpv has no "forced only".
      "vid": "auto", "aid": "auto", "sid": preferences.subtitles == .auto ? "auto" : "no", "secondary-sid": "no",
      "subs-with-matching-audio": "yes", "subs-fallback": "default", "subs-fallback-forced": "no",
      "subs-match-os-language": "no",
    ]
    if let startMs = request.startMs, startMs > 0 {
      values["start"] = String(format: "%lld.%03lld", startMs / 1000, startMs % 1000)
    }
    // Left to itself, mpv takes a playlist whose parts are refused for a list of films, and asks for them one by one.
    if source.format != .progressive { values["demuxer"] = "lavf" }
    values["alang"] = Self.languages(preferences.audioLanguages)
    values["slang"] = Self.languages(preferences.subtitleLanguages)
    values.merge(Self.headerOptions(headers)) { _, new in new }
  }

  // What FFmpeg's readers get.

  private static func readerOptions(_ source: SkySource, hasStart: Bool) -> String {
    // For every source: what says it is a file may turn out to be a playlist.
    //
    // A playlist from the network has no business with this device's files. For HTTP this is FFmpeg's own list; the
    // live protocols have none, and there every file would be open to it.
    //
    // A playlist on this device may name what lies beside it too, whatever that is called: by FFmpeg's own rule it
    // could have neither a key file nor parts without a media file's ending.
    let network = "http,https,tls,rtp,tcp,udp,crypto,httpproxy,data"
    let files =
      source.url.scheme?.lowercased() == "file"
      ? [("protocol_whitelist", "file," + network), ("allowed_extensions", "ALL")] : [("protocol_whitelist", network)]
    // A playlist without a last line FFmpeg begins near its end, and it can't go elsewhere in one. A film may be like
    // that: where somebody has said a place, it is one, and its beginning is nearer to that than its end.
    let first = source.format == .hls && hasStart && source.isLiveHint != true ? [("live_start_index", "0")] : []
    let options = asking(source) + [("seg_max_retry", "3")] + first + files + keyOptions(source)
    return list(options)
  }

  /// The ClearKeys. FFmpeg's reader of DASH has its own names for the options of the one that reads the segments, and
  /// the reader of HLS hands them on only in a list of their own.
  private static func keyOptions(_ source: SkySource) -> [(String, String)] {
    let keys = source.clearKeys.filter { isKey($0.key) && isKey($0.value) }.sorted { $0.key < $1.key }
    guard let first = keys.first?.value else { return [] }
    let all = keys.count > 1 ? keys.map { "\($0.key)=\($0.value)" }.joined(separator: ":") : nil
    // An FFmpeg before 8.1 knows only the first of the two options.
    switch source.format {
    case .dash: return [("cenc_decryption_key", first)] + (all.map { [("cenc_decryption_keys", $0)] } ?? [])
    case .progressive: return [("decryption_key", first)] + (all.map { [("decryption_keys", $0)] } ?? [])
    case .hls:
      return [("seg_format_options", "decryption_key=\(first)" + (all.map { ":decryption_keys='\($0)'" } ?? ""))]
    }
  }

  private static func isKey(_ text: String) -> Bool { text.wholeMatch(of: #/[0-9A-Fa-f]{32}/#) != nil }

  // The rest.

  /// An empty list would be one with an empty language in it.
  private static func languages(_ tags: [String]) -> String? {
    let sound = tags.filter { $0.wholeMatch(of: #/[A-Za-z0-9\-]+/#) != nil }
    return sound.isEmpty ? nil : sound.joined(separator: ",")
  }

  /// What HTTP can't carry is left out: a line break in a value would begin another header. So is what is empty, since
  /// mpv would send that.
  ///
  /// The referrer is a field like the others. mpv has an option for it, but after a film with a referrer it would send
  /// an empty one with each film that has none.
  private static func headerOptions(_ headers: [String: String]) -> [String: String] {
    var options: [String: String] = [:]
    var fields: [String] = []
    for (name, text) in headers.sorted(by: { $0.key.lowercased() < $1.key.lowercased() }) {
      let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard name.wholeMatch(of: #/[!#$%&'*+\-.^_`|~0-9A-Za-z]+/#) != nil, !value.isEmpty,
        !value.unicodeScalars.contains(where: { $0 == "\r" || $0 == "\n" || $0 == "\0" })
      else { continue }
      if name.lowercased() == "user-agent" {
        options["user-agent"] = value
        continue
      }
      // A comma ends a field unless a backslash stands before it. So one at the end of a value would join the next
      // field to it; servers drop the blank that keeps them apart.
      let field = "\(name): \(value)".replacingOccurrences(of: ",", with: "\\,", options: .literal)
      fields.append(field.hasSuffix("\\") ? field + " " : field)
    }
    options["http-header-fields"] = fields.isEmpty ? nil : fields.joined(separator: ",")
    return options
  }
}

// However a line prints them, their keys and headers stay inside.
extension MpvOptions: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "MpvOptions(\(values.count))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}

// What holds for every film. Where its picture and its sound go is the shell's part.
extension MpvOptions {
  /// In the order in which mpv gets them, before it starts.
  public static let standing: [(name: String, value: String)] = [
    // At the end mpv keeps the film with its last picture, and a seek takes it on from there.
    ("keep-open", "always"), ("keep-open-pause", "no"),
    // mpv has nothing of its own on the screen, looks for no files beside a film, and remembers none.
    ("osd-level", "0"), ("title", "mpv"), ("autoload-files", "no"), ("resume-playback", "no"),
    // A song's cover is no film.
    ("audio-display", "no"),
    ("tls-verify", "yes"),
    // Whatever the hardware takes. mpv's own list leaves out MPEG-2 and MPEG-4.
    ("hwdec-codecs", "all"),
    // Text goes to the app. `MpvFilmTracks` says when mpv has to draw it.
    ("sub-visibility", "no"), ("secondary-sub-visibility", "no"),
    ("deinterlace", "auto"),
  ]
}

// How often FFmpeg asks for one thing, and how long it waits for a word. Left to itself it asks once, and its readers of
// DASH and HLS then go on with the next fragment: with a server that is overloaded for a moment the film would have
// holes, and hardly a new load gets through its first four requests.
//
// Both are settled when a film opens. The address itself is mpv's to ask for, and what a playlist names its reader's.
extension MpvOptions {
  /// At once, and after 0, 1 and 3 seconds: a seek waits until the reader is through with it. What a server refuses for
  /// good (403, 404) isn't asked for again.
  private static let again = [
    ("reconnect_on_network_error", "1"), ("reconnect_on_http_error", "408,429,5xx"), ("reconnect_delay_max", "3"),
  ]

  /// Seconds, as `MpvBreak` has them.
  private static func patience(_ source: SkySource) -> Int { source.kind == .torrent ? 180 : 15 }

  /// For what the reader asks for. Of a live protocol nothing is asked twice, and there `timeout` means something else.
  private static func asking(_ source: SkySource) -> [(String, String)] {
    let isLiveProtocol = Router.liveSchemes.contains(source.url.scheme?.lowercased() ?? "")
    return isLiveProtocol ? [] : again + [("timeout", "\(patience(source))000000")]
  }

  /// For the address. `hasPlayed`: a picture was there. Before it the app would rather have a dead server fail fast, and
  /// take the next mirror; but a slow one gets as long as `RecoveryPolicy` gives it.
  static func asking(for source: SkySource, hasPlayed: Bool) -> [String: String] {
    [
      "stream-lavf-o": list(hasPlayed ? again : [("reconnect_on_network_error", "0")]),
      "network-timeout": "\(hasPlayed ? patience(source) : max(patience(source), 30))",
    ]
  }

  /// With its length in bytes in front, a value may have commas in it.
  private static func list(_ options: [(String, String)]) -> String {
    options.map { name, value in "\(name)=%\(value.utf8.count)%\(value)" }.joined(separator: ",")
  }
}

// What the viewer changes while a film plays.
extension MpvOptions {
  /// An option to set on a running mpv.
  public struct Setting: Equatable, Sendable {
    public var name: String
    public var value: String

    public init(_ name: String, _ value: String) {
      self.name = name
      self.value = value
    }
  }

  /// All that `settings` may set, as it stands before the first film.
  static func atTheStart(hardware: Bool) -> [String: String] {
    let all = settings(SkySettings(), hardware: hardware).map { ($0.name, $0.value) } + [("sub-visibility", "no")]
    return Dictionary(all) { $1 }
  }

  static func seconds(_ ms: Int64) -> String { String(format: "%.3f", Double(ms) / 1000) }

  /// What the viewer has set, in mpv's words. Fit and zoom are the screen's part.
  static func settings(_ settings: SkySettings, hardware: Bool, inWindow: Bool = false) -> [Setting] {
    [
      Setting("speed", "\(settings.rate)"),
      // mpv cubes it. The other engine takes it as it is.
      Setting("volume", String(format: "%.2f", cbrt(settings.volume) * 100)),
      Setting("audio-delay", seconds(settings.audioDelayMs)), Setting("sub-delay", seconds(settings.subtitleDelayMs)),
      Setting("secondary-sub-delay", seconds(settings.subtitleDelayMs)),
    ] + room(settings, inWindow: inWindow) + self.settings(settings.options, hardware: hardware)
  }

  /// What the app has laid over the picture: mpv keeps the subtitles that it draws clear of it. The app draws the rest.
  ///
  /// Below, that is a part of the way up the picture; at the sides, of the view's width. Those two are options of ours,
  /// see `mpv-sub-room.patch`. As in `SubtitleFrame` there is no room for a line where more than 0.9 is covered. In the
  /// small window nothing lies over it.
  static func room(_ settings: SkySettings, inWindow: Bool = false) -> [Setting] {
    let (left, right) = (settings.coveredLeft, settings.coveredRight)
    let isCovered = !inWindow && left >= 0 && right >= 0 && left + right <= 0.9
    let below = inWindow ? 0 : min(max(settings.subtitleInset, 0), 1)
    let sides = [("sub-room-left", left), ("sub-room-right", right)]
    return [Setting("sub-pos", String(format: "%.1f", 100 - below * 100))]
      + sides.map { Setting($0, String(format: "%.3f", isCovered ? $1 : 0)) }
  }

  /// `options` as mpv has them. `hardware` says whether this device has a hardware decoder; the simulator has none.
  ///
  /// Set them in this order, and only those that changed: at each of the last two mpv starts its decoder anew, and one
  /// that may use neither hardware nor software ends the film for good.
  public static func settings(_ options: SkyOptions, hardware: Bool) -> [Setting] {
    let usesHardware = hardware && options.decoderMode != .swPlusHw
    let onlyHardware = usesHardware && options.decoderMode == .hwOnly
    let decoder = Setting("hwdec", usesHardware ? "videotoolbox" : "no")
    // 3 is mpv's own value: software takes over when the hardware has failed at so many frames in a row.
    let fallback = Setting("hwdec-software-fallback", onlyHardware ? "no" : "3")
    let deinterlace =
      switch options.deinterlace {
      case .auto: "auto"
      case .on: "yes"
      case .off: "no"
      }
    return [Setting("af", options.compressor.map(filter) ?? ""), Setting("deinterlace", deinterlace)]
      + (onlyHardware ? [decoder, fallback] : [fallback, decoder])
  }

  /// FFmpeg's compressor. With one value outside of what FFmpeg takes it refuses the whole filter, and mpv plays on
  /// without a word.
  private static func filter(_ compressor: SkyCompressor) -> String {
    func held(_ value: Double, _ range: ClosedRange<Double>) -> String {
      // What is no number at all is held to the lower end too.
      String(format: "%.2f", value > range.lowerBound ? min(value, range.upperBound) : range.lowerBound)
    }
    let values = [
      "threshold=\(held(compressor.thresholdDb, -60...0))dB", "ratio=\(held(compressor.ratio, 1...20))",
      "attack=\(held(compressor.attackMs, 0.01...2000))", "release=\(held(compressor.releaseMs, 0.01...9000))",
      "makeup=\(held(compressor.makeupDb, 0...36))dB",
    ]
    return "lavfi=[acompressor=\(values.joined(separator: ":"))]"
  }
}
