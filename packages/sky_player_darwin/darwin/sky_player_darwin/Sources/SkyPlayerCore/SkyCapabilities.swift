/// Which request headers a route can send by itself.
public enum SkyHeaderSupport: String, CaseIterable, Sendable { case none, userAgentAndReferer, userAgentAndCookie, all }

/// What choosing a video quality does: nothing, pin that quality, or cap at it.
public enum SkyVideoSelection: String, CaseIterable, Sendable { case none, pin, cap }

/// What a route can do: one property for each field of the contract's `CapabilitiesMessage`, in its order, and nothing
/// until `CapabilityTable` says otherwise.
public struct SkyCapabilities: Equatable, Sendable {
  public var name: String
  public var hls = false
  public var dash = false
  public var dashLive = false
  public var dashMultiPeriod = false
  public var clearKey = false
  public var clearKeyMultiKey = false
  public var widevine = false
  public var headers = SkyHeaderSupport.none
  public var videoInterceptor = false
  public var dnsOverHttps = false
  public var serverCookies = false
  public var authorizationStays = false

  public var byteBudget = false
  public var backBuffer = false
  public var diskCache = false
  public var adaptiveBitrate = false
  public var videoSelection = SkyVideoSelection.none
  public var preload = false
  public var keepsPicture = false
  public var seekPreviews = false
  public var scrubbing = false
  public var frameStep = false
  public var liveEdgeSeek = false
  public var dvrWindow = false
  public var minRate = 1.0
  public var maxRate = 1.0

  /// 1.0 is 100 %. Above it is boost.
  public var maxVolume = 1.0
  public var audioDelay = false
  /// The longest it takes, earlier or later. Nil: it has no limit, or no delay at all.
  public var audioDelayMostMs: Int64?
  public var audioPassthrough = false
  public var audioCompressor = false

  public var decoderModes: [SkyDecoderMode] = [.auto]
  public var tunneling = false
  public var frameRateMatching = false
  public var toneMapping = false
  public var deinterlace = false
  public var hdrOutput = false
  public var videoFits: [SkyVideoFit] = [.fit]
  public var videoTransform = false

  public var rendersTextSubtitles = false
  public var externalSubtitles = false
  public var externalSubtitlesWithoutReload = false
  /// Always empty here: Dart draws the text, and styles it.
  public var subtitleStyleFields: [String] = []
  public var assStyleOverride = false
  public var subtitleDelay = false
  public var embeddedSubtitleDelay = false
  public var subtitleEncoding = false
  public var secondarySubtitles = false

  public var pip = false
  public var backgroundAudio = false
  public var mediaSession = false
  public var stats = false

  public init(name: String) {
    self.name = name
  }
}
