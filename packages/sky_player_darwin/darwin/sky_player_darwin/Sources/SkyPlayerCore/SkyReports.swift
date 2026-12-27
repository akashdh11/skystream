import Foundation

// What the engine reports: the contract's messages as plain values.

public enum SkyPlaybackState: String, CaseIterable, Sendable {
  case idle, opening, buffering, ready, ended, failed
}

/// The whole state at one moment. The ids that Dart counts with go beside it.
public struct SkySnapshot: Equatable, Sendable {
  public var state: SkyPlaybackState
  /// The wish: true after a pause, whoever made it. `playing` is the motion.
  public var paused: Bool
  public var positionMs: Int64
  public var playing: Bool
  public var rate: Double
  /// 0 while it isn't known, and for live.
  public var durationMs: Int64
  /// How far it is loaded, as a position.
  public var bufferedMs: Int64
  public var isSeekable: Bool
  public var isLive: Bool
  public var atLiveEdge: Bool
  public var volume: Double
  public var route: SkyRoute?
  public var seekableStartMs: Int64?
  public var seekableEndMs: Int64?
  public var liveOffsetMs: Int64?
  public var videoWidth: Int?
  public var videoHeight: Int?
  /// Where the loaded piece begins that it plays in, as a position. Nil: nobody knows.
  public var bufferedFromMs: Int64?

  public init(
    state: SkyPlaybackState = .idle, paused: Bool = false, positionMs: Int64 = 0, playing: Bool = false,
    rate: Double = 1, durationMs: Int64 = 0, bufferedMs: Int64 = 0, isSeekable: Bool = false, isLive: Bool = false,
    atLiveEdge: Bool = false, volume: Double = 1, route: SkyRoute? = nil, seekableStartMs: Int64? = nil,
    seekableEndMs: Int64? = nil, liveOffsetMs: Int64? = nil, videoWidth: Int? = nil, videoHeight: Int? = nil,
    bufferedFromMs: Int64? = nil
  ) {
    self.state = state
    self.paused = paused
    self.positionMs = positionMs
    self.playing = playing
    self.rate = rate
    self.durationMs = durationMs
    self.bufferedMs = bufferedMs
    self.isSeekable = isSeekable
    self.isLive = isLive
    self.atLiveEdge = atLiveEdge
    self.volume = volume
    self.route = route
    self.seekableStartMs = seekableStartMs
    self.seekableEndMs = seekableEndMs
    self.liveOffsetMs = liveOffsetMs
    self.videoWidth = videoWidth
    self.videoHeight = videoHeight
    self.bufferedFromMs = bufferedFromMs
  }

  public static let idle = SkySnapshot()
}

public enum SkyTrackType: String, CaseIterable, Sendable { case video, audio, text }

public struct SkyTrack: Equatable, Sendable {
  /// What `selectTrack` gets for "let the engine choose" and for "none".
  public static let autoId = "auto"
  public static let offId = "off"

  public var type: SkyTrackType
  /// The engine's own, and the same for the whole open.
  public var id: String
  public var label: String
  public var language: String?
  public var codec: String?
  public var width: Int?
  public var height: Int?
  public var frameRate: Double?
  /// Bits per second.
  public var bitrate: Int?
  public var channels: Int?
  /// `hdr10`, `hlg` or `dv`.
  public var hdr: String?
  public var isDefault: Bool
  public var forced: Bool
  public var commentary: Bool
  public var hearingImpaired: Bool
  /// It came from a file beside the video.
  public var external: Bool
  /// It plays now. A second subtitle beside the first doesn't count.
  public var selected: Bool

  public init(
    type: SkyTrackType, id: String, label: String = "", language: String? = nil, codec: String? = nil,
    width: Int? = nil, height: Int? = nil, frameRate: Double? = nil, bitrate: Int? = nil, channels: Int? = nil,
    hdr: String? = nil, isDefault: Bool = false, forced: Bool = false, commentary: Bool = false,
    hearingImpaired: Bool = false, external: Bool = false, selected: Bool = false
  ) {
    self.type = type
    self.id = id
    self.label = label
    self.language = language
    self.codec = codec
    self.width = width
    self.height = height
    self.frameRate = frameRate
    self.bitrate = bitrate
    self.channels = channels
    self.hdr = hdr
    self.isDefault = isDefault
    self.forced = forced
    self.commentary = commentary
    self.hearingImpaired = hearingImpaired
    self.external = external
    self.selected = selected
  }
}

public enum SkyCuePlacement: Sendable { case bottom, middle, top }

public struct SkyCueSpan: Equatable, Sendable {
  public var text: String
  public var bold: Bool
  public var italic: Bool
  public var underline: Bool
  /// 0xAARRGGBB. Nil: the viewer's colour.
  public var textArgb: UInt32?

  public init(
    _ text: String, bold: Bool = false, italic: Bool = false, underline: Bool = false, textArgb: UInt32? = nil
  ) {
    self.text = text
    self.bold = bold
    self.italic = italic
    self.underline = underline
    self.textArgb = textArgb
  }
}

/// One line of a text subtitle with its time, in seconds of the media.
public struct SkyCue: Equatable, Sendable {
  public var id: Int
  public var start: Double
  public var end: Double
  public var spans: [SkyCueSpan]
  public var placement: SkyCuePlacement

  public init(id: Int, start: Double, end: Double, spans: [SkyCueSpan], placement: SkyCuePlacement = .bottom) {
    self.id = id
    self.start = start
    self.end = end
    self.spans = spans
    self.placement = placement
  }
}

public enum SkyFailureKind: String, CaseIterable, Sendable {
  case source, network
  /// The server sends the film only from its start, and another place was asked for.
  case wholeFileOnly
  case expired, decoder, drm, unsupported, unknown
}

public struct SkyFailure: Error, Equatable, Sendable {
  public var kind: SkyFailureKind
  /// Our own words and codes ("HTTP 403"). Never an address, a header, a key or an engine's own text.
  public var message: String
  public var httpStatus: Int?
  /// The engine goes on trying by itself.
  public var recoverable: Bool

  public init(kind: SkyFailureKind, message: String, httpStatus: Int? = nil, recoverable: Bool = false) {
    self.kind = kind
    self.message = message
    self.httpStatus = httpStatus
    self.recoverable = recoverable
  }
}

public enum SkyRemoteAction: String, CaseIterable, Sendable {
  case play, pause, next, previous, seekForward, seekBackward, seekTo, stop
}

public struct SkyRemoteCommand: Equatable, Sendable {
  public var action: SkyRemoteAction
  /// Where `seekTo` goes.
  public var positionMs: Int64?
  /// The engine has carried it out. Else the app has to.
  public var handled: Bool

  public init(_ action: SkyRemoteAction, positionMs: Int64? = nil, handled: Bool) {
    self.action = action
    self.positionMs = positionMs
    self.handled = handled
  }
}

/// A button of the system's: on the lock screen, on headphones, on a keyboard.
public enum SkyPress: Equatable, Sendable {
  case play, pause, toggle, next, previous
  /// Back where it is negative.
  case skip(seconds: Double)
  case seek(toMs: Int64)
}

/// What the system's controls show. They count the place on by themselves, so a new one is due only when something is
/// different from what they show.
public struct SkyCard: Equatable, Sendable {
  public var metadata: SkyMetadata?
  public var positionMs: Int64
  /// 0: nobody knows it.
  public var durationMs: Int64
  /// 0 while nothing moves.
  public var rate: Double
  public var isPaused: Bool
  public var isLive: Bool
  public var isSeekable: Bool

  /// Whether the controls show the same by now, `seconds` after they got `old`.
  func isShown(by old: SkyCard, after seconds: Double) -> Bool {
    var old = old
    let place = Double(old.positionMs) + seconds * old.rate * 1000
    old.positionMs = positionMs
    return old == self && abs(place - Double(positionMs)) < 1500
  }
}

/// Numbers for the stats view. What isn't known is nil or left out.
public struct SkyStats: Equatable, Sendable {
  public var route: SkyRoute?
  public var droppedFrames: Int
  public var renderedFrames: Int?
  public var videoDecoder: String?
  public var audioDecoder: String?
  public var hardwareVideo: Bool?
  /// Bits per second.
  public var videoBitrate: Int?
  public var audioBitrate: Int?
  public var bufferedBytes: Int64?
  public var extra: [String: String]

  public init(
    route: SkyRoute? = nil, droppedFrames: Int = 0, renderedFrames: Int? = nil, videoDecoder: String? = nil,
    audioDecoder: String? = nil, hardwareVideo: Bool? = nil, videoBitrate: Int? = nil, audioBitrate: Int? = nil,
    bufferedBytes: Int64? = nil, extra: [String: String] = [:]
  ) {
    self.route = route
    self.droppedFrames = droppedFrames
    self.renderedFrames = renderedFrames
    self.videoDecoder = videoDecoder
    self.audioDecoder = audioDecoder
    self.hardwareVideo = hardwareVideo
    self.videoBitrate = videoBitrate
    self.audioBitrate = audioBitrate
    self.bufferedBytes = bufferedBytes
    self.extra = extra
  }
}
