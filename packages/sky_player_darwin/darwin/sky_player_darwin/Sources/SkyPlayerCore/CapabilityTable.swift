public enum SkyPlatform: CaseIterable, Sendable { case iOS, macOS }

/// What each route can do. The loopback route has the most in common with the others, so they are written as what
/// differs from it.
public enum CapabilityTable {
  /// The answer while nothing is open.
  public static func general(platform: SkyPlatform, facts: SkyBuildFacts) -> SkyCapabilities {
    capabilities(for: .aetherLoopback, platform: platform, facts: facts)
  }

  public static func capabilities(
    for route: SkyRoute, platform: SkyPlatform, facts: SkyBuildFacts
  ) -> SkyCapabilities {
    var can = loopback(facts)
    switch route {
    case .aetherLoopback, .aetherSoftware:
      break
    case .aetherAudio:
      can.maxRate = 3
      // There is no picture. The sound plays on AVPlayer mostly, and nothing gets in between there.
      can.seekPreviews = false
      can.pip = false
      can.audioDelay = false
      can.audioDelayMostMs = nil
      can.audioCompressor = false
    case .aetherBypass:
      // AVPlayer reads the source itself, so what takes a reader or a pipeline of the engine's own is missing.
      can.headers = facts.bypassSendsAllHeaders ? .all : .userAgentAndReferer
      can.backBuffer = false
      can.diskCache = false
      can.adaptiveBitrate = true
      can.videoSelection = .cap
      can.preload = false
      can.seekPreviews = false
      can.audioDelay = false
      can.audioDelayMostMs = nil
      can.audioCompressor = false
      can.decoderModes = [.auto]
      can.rendersTextSubtitles = !facts.bypassHidesText
      can.embeddedSubtitleDelay = facts.bypassSubtitleDelay
      can.secondarySubtitles = false
    case .mpv:
      can.name = "mpv"
      // It keeps its buffer in memory. AetherEngine's is on the disk and counted in segments.
      can.byteBudget = true
      can.diskCache = false
      can.videoSelection = .pin
      can.preload = false
      can.seekPreviews = false
      can.scrubbing = true
      can.frameStep = true
      can.liveEdgeSeek = false
      can.dvrWindow = false
      can.maxRate = 4
      can.maxVolume = 2
      can.audioDelayMostMs = nil
      can.audioCompressor = facts.mpvHasCompressor
      can.decoderModes = [.auto, .swPlusHw, .hwOnly]
      can.deinterlace = true
      can.pip = platform == .iOS || facts.mpvPipOnMac
    }
    return can
  }

  private static func loopback(_ facts: SkyBuildFacts) -> SkyCapabilities {
    var can = SkyCapabilities(name: "aether")
    // A source's type picks its engine, so what mpv alone can open counts for every route.
    can.hls = true
    can.dash = true
    can.dashLive = true
    can.clearKey = true
    can.clearKeyMultiKey = facts.mpvMultiKey
    can.headers = .all
    can.serverCookies = true
    // One gap, left on purpose: when a source's first HLS list stays where it is and one of its variant lists is
    // redirected to another server, AVPlayer still sends that server `Authorization` for the parts the list names.
    can.authorizationStays = true

    can.keepsPicture = true
    can.backBuffer = true
    can.diskCache = true
    can.preload = true
    can.seekPreviews = true
    can.liveEdgeSeek = true
    can.dvrWindow = true
    can.minRate = 0.25
    // Above it AVPlayer gets unstable with a picture.
    can.maxRate = 2

    can.audioDelay = true
    can.audioDelayMostMs = AetherBuild.audioDelayMostMs
    can.audioCompressor = true
    can.decoderModes = [.auto, .swPlusHw]
    can.hdrOutput = facts.displaySupportsHdr
    can.videoFits = [.fit, .crop, .stretch]
    can.videoTransform = true

    can.externalSubtitles = true
    can.externalSubtitlesWithoutReload = true
    can.assStyleOverride = true
    can.subtitleDelay = true
    can.embeddedSubtitleDelay = true
    can.subtitleEncoding = true
    can.secondarySubtitles = true

    can.pip = true
    can.backgroundAudio = true
    can.mediaSession = true
    can.stats = true
    return can
  }
}
