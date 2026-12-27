import Foundation

// What the app asks for: the contract's messages as plain values, so that the core knows no Pigeon.

/// The ways of playing. The raw value is what a snapshot's `route` says.
public enum SkyRoute: String, CaseIterable, Sendable {
  case aetherLoopback = "aether.loopback"
  case aetherBypass = "aether.bypass"
  case aetherSoftware = "aether.software"
  case aetherAudio = "aether.audio"
  case mpv
}

/// A stream or a file to play. What no route here can use, a Widevine licence server or an interceptor, isn't in it.
public struct SkySource: Equatable, Sendable {
  public enum Kind: Sendable { case remote, torrent, local }
  public enum MediaType: Sendable { case hls, dash, progressive }
  public enum Drm: Sendable { case none, clearKey, widevine }

  public var kind: Kind
  public var url: URL
  /// As the extension has it. `format` is what counts.
  public var mediaType: MediaType
  /// For every request made for this source. `Cookie` is a header like any other.
  public var headers: [String: String]
  /// Key id to key, each 32 lowercase hex digits.
  public var clearKeys: [String: String]
  public var drm: Drm
  public var subtitles: [SkySubtitle]
  /// Nil while nobody knows whether it is live.
  public var isLiveHint: Bool?
  /// By its entry in a film database. So its pace alone doesn't make it live (`LiveProof`).
  public var isKnownFilm: Bool

  public init(
    kind: Kind = .remote, url: URL, mediaType: MediaType, headers: [String: String] = [:],
    clearKeys: [String: String] = [:], drm: Drm = .none, subtitles: [SkySubtitle] = [], isLiveHint: Bool? = nil,
    isKnownFilm: Bool = false
  ) {
    self.kind = kind
    self.url = url
    self.mediaType = mediaType
    self.headers = headers
    self.clearKeys = clearKeys
    self.drm = drm
    self.subtitles = subtitles
    self.isLiveHint = isLiveHint
    self.isKnownFilm = isKnownFilm
  }

  /// What it is. Extensions often type a manifest as a file, so its name counts as well.
  public var format: MediaType {
    let path = url.path.lowercased()
    if mediaType == .dash || path.hasSuffix(".mpd") { return .dash }
    return mediaType == .hls || path.hasSuffix(".m3u8") ? .hls : .progressive
  }
}

/// A subtitle file beside the video.
public struct SkySubtitle: Equatable, Sendable {
  public var url: URL
  /// Its own headers. Those of the video don't go with it.
  public var headers: [String: String]
  public var language: String?
  public var label: String?
  /// Its encoding, such as `windows-1251`. Nil: found out from the bytes.
  public var charset: String?
  public var mimeType: String?

  public init(
    url: URL, headers: [String: String] = [:], language: String? = nil, label: String? = nil,
    charset: String? = nil, mimeType: String? = nil
  ) {
    self.url = url
    self.headers = headers
    self.language = language
    self.label = label
    self.charset = charset
    self.mimeType = mimeType
  }
}

// Addresses, headers and keys stay out of every log, also when a line prints the whole value by mistake.
extension SkySource: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "SkySource(\(kind), \(mediaType), drm: \(drm), \(subtitles.count) subtitles)" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}

extension SkySubtitle: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "SkySubtitle(\(language ?? "-"), \(mimeType ?? "-"))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}

/// How much one open may buffer.
public struct SkyBudget: Equatable, Sendable {
  public var maxBytes: Int64
  public var minBufferMs: Int64
  public var maxBufferMs: Int64
  public var startBufferMs: Int64
  public var afterRebufferMs: Int64
  public var backBufferMs: Int64
  public var diskCacheBytes: Int64

  public init(
    maxBytes: Int64, minBufferMs: Int64, maxBufferMs: Int64, startBufferMs: Int64, afterRebufferMs: Int64,
    backBufferMs: Int64, diskCacheBytes: Int64
  ) {
    self.maxBytes = maxBytes
    self.minBufferMs = minBufferMs
    self.maxBufferMs = maxBufferMs
    self.startBufferMs = startBufferMs
    self.afterRebufferMs = afterRebufferMs
    self.backBufferMs = backBufferMs
    self.diskCacheBytes = diskCacheBytes
  }
}

/// Which tracks the viewer wants, in the contract's words.
public struct SkyPreferences: Equatable, Sendable {
  public enum Subtitles: Sendable { case auto, off, forcedOnly }

  public var audioLanguages: [String]
  public var subtitleLanguages: [String]
  public var subtitles: Subtitles
  public var avoidCommentary: Bool
  /// The tallest picture automatic quality may choose.
  public var maxVideoHeight: Int?

  public init(
    audioLanguages: [String] = [], subtitleLanguages: [String] = [], subtitles: Subtitles = .auto,
    avoidCommentary: Bool = true, maxVideoHeight: Int? = nil
  ) {
    self.audioLanguages = audioLanguages
    self.subtitleLanguages = subtitleLanguages
    self.subtitles = subtitles
    self.avoidCommentary = avoidCommentary
    self.maxVideoHeight = maxVideoHeight
  }
}

/// What the system's media controls show.
public struct SkyMetadata: Equatable, Sendable {
  public var title: String
  public var subtitle: String?
  public var artworkUrl: URL?
  public var durationMs: Int64?
  public var hasNext: Bool
  public var hasPrevious: Bool
  /// False: the controls offer no seek, whatever is played. The app's own seeks go on.
  public var canSeek: Bool

  public init(
    title: String, subtitle: String? = nil, artworkUrl: URL? = nil, durationMs: Int64? = nil,
    hasNext: Bool = false, hasPrevious: Bool = false, canSeek: Bool = true
  ) {
    self.title = title
    self.subtitle = subtitle
    self.artworkUrl = artworkUrl
    self.durationMs = durationMs
    self.hasNext = hasNext
    self.hasPrevious = hasPrevious
    self.canSeek = canSeek
  }
}

extension SkyMetadata: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "SkyMetadata(\(artworkUrl == nil ? "no artwork" : "artwork"))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}

/// One `open`. The ids that Dart counts with go beside it.
public struct SkyOpenRequest: Equatable, Sendable {
  public var source: SkySource
  public var autoPlay: Bool
  public var budget: SkyBudget
  public var preferences: SkyPreferences
  /// Nil: the beginning, or the live edge.
  public var startMs: Int64?
  /// Nil keeps what was set last.
  public var metadata: SkyMetadata?
  /// How far behind the newest picture a live stream starts.
  public var liveTargetOffsetMs: Int64?
  /// The last picture of what was open stays until this one has its first.
  public var keepsPicture: Bool

  public init(
    source: SkySource, autoPlay: Bool = true, budget: SkyBudget, preferences: SkyPreferences = SkyPreferences(),
    startMs: Int64? = nil, metadata: SkyMetadata? = nil, liveTargetOffsetMs: Int64? = nil, keepsPicture: Bool = false
  ) {
    self.source = source
    self.autoPlay = autoPlay
    self.budget = budget
    self.preferences = preferences
    self.startMs = startMs
    self.metadata = metadata
    self.liveTargetOffsetMs = liveTargetOffsetMs
    self.keepsPicture = keepsPicture
  }
}

public enum SkyDecoderMode: String, CaseIterable, Sendable {
  case auto, hwPlusSw, swPlusHw, hwOnly, hwPreferSwAudio, hwPreferHwAudio
}

/// A dynamic range compressor for the sound.
public struct SkyCompressor: Equatable, Sendable {
  public var thresholdDb: Double
  public var ratio: Double
  public var attackMs: Double
  public var releaseMs: Double
  public var makeupDb: Double

  public init(thresholdDb: Double, ratio: Double, attackMs: Double, releaseMs: Double, makeupDb: Double) {
    self.thresholdDb = thresholdDb
    self.ratio = ratio
    self.attackMs = attackMs
    self.releaseMs = releaseMs
    self.makeupDb = makeupDb
  }
}

/// The options of `configure` that a route here can use.
public struct SkyOptions: Equatable, Sendable {
  public enum Deinterlace: Sendable { case auto, on, off }

  public var decoderMode: SkyDecoderMode
  public var deinterlace: Deinterlace
  /// Nil: off.
  public var compressor: SkyCompressor?
  public var seekPreviews: Bool

  public init(
    decoderMode: SkyDecoderMode = .auto, deinterlace: Deinterlace = .auto, compressor: SkyCompressor? = nil,
    seekPreviews: Bool = false
  ) {
    self.decoderMode = decoderMode
    self.deinterlace = deinterlace
    self.compressor = compressor
    self.seekPreviews = seekPreviews
  }
}

public enum SkyVideoFit: String, CaseIterable, Sendable { case fit, crop, stretch, original }

/// What a styled subtitle (ASS) looks like: its own way, or the viewer's.
public enum SkyAssRendering: Sendable { case fileStyle, appStyle }
