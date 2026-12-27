import AetherEngine
import SkyPlayerCore

extension LoadOptions {
  /// What the plan says, in the engine's words. Everything else keeps the engine's default.
  init(_ plan: AetherLoadPlan) {
    self.init()
    // Its own start at the end of a load asks nobody whether the viewer has paused meanwhile. `AetherBackend` does.
    autoplay = false
    httpHeaders = plan.headers
    preferredAudioLanguages = plan.audioLanguages
    forwardBufferSegments = plan.buffers.forwardBufferSegments
    vodStartsPromptly = plan.buffers.vodStartsPromptly
    sessionCacheByteBudget = plan.buffers.sessionCacheByteBudget
    sessionCacheFreeReserveBytes = Self.bytesLeftFree
    take(plan.build)
    #if os(macOS)
      // What AVPlayer refuses is for mpv there: see `RouteVerdict`.
      escalatesToSoftwarePath = false
    #endif
    generatesBackgroundScrubPreviews = plan.makesSeekPreviews
    skipsContainerAttachments = !plan.readsFonts
    if let seconds = plan.firstByteSeconds {
      sourceOpenPolicy = SourceOpenPolicy(firstByteTimeout: seconds, sizeProbeTimeout: seconds)
    }
  }

  #if DEBUG
    /// The device tests fill no disk: they ask for more than there is.
    static var bytesLeftFree = AetherBufferPlan.bytesLeftFree
  #else
    private static let bytesLeftFree = AetherBufferPlan.bytesLeftFree
  #endif

  /// Also for a film that is opened anew because of it.
  mutating func take(_ build: AetherBuild) {
    audioDelaySeconds = build.audioDelaySeconds
    audioShaping.compressor = build.compressor.map {
      AudioShaping.Compressor(
        thresholdDB: $0.thresholdDb, ratio: $0.ratio, makeupGainDB: $0.makeupDb, attackMilliseconds: $0.attackMs,
        releaseMilliseconds: $0.releaseMs)
    }
    preferredDecodePath = build.decodesItself ? .software : .automatic
    // Off by default, so interlaced television would run on the processor.
    softwarePathHardwareDecode = !build.decodesItself
  }

  /// A channel that the engine reads itself. Without a window it takes no seek.
  mutating func goLive(_ plan: AetherBufferPlan) {
    isLive = true
    dvrWindowSeconds = plan.dvrWindowSeconds
    liveRebufferResumeSeconds = plan.liveRebufferResumeSeconds
  }
}
