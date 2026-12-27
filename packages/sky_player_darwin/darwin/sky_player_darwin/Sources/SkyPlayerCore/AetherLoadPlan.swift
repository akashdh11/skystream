import Foundation

/// What one load asks of AetherEngine for a film that it reads itself. The shell puts it into the engine's
/// `LoadOptions`; tracks, HLS and live streams add what is theirs there.
public struct AetherLoadPlan: Equatable, Sendable {
  /// In seconds. Nil: from the beginning.
  public let start: Double?
  public let headers: [String: String]
  /// The engine picks the sound before its first picture.
  public let audioLanguages: [String]
  public let buffers: AetherBufferPlan
  /// Right before the engine's own `load` it is made anew: a setting may have come behind the `open`.
  public let build: AetherBuild
  /// `generatesBackgroundScrubPreviews`: a second reader on the source.
  public let makesSeekPreviews: Bool
  /// A Matroska file's fonts are tens of megabytes, and only subtitles in the file's own style are drawn with them.
  public let readsFonts: Bool
  /// How long the server may take to answer. Nil leaves it to the engine, which gives up after 15 s.
  public let firstByteSeconds: Double?

  public init(_ load: SkyLoad, on platform: SkyPlatform) {
    let request = load.request
    start = request.startMs.flatMap { $0 > 0 ? Double($0) / 1000 : nil }
    headers = RequestHeaders.fields(for: request.source)
    audioLanguages = request.preferences.audioLanguages
    buffers = AetherBufferPlan(request.budget, isLive: false)
    build = AetherBuild(load.settings, on: platform)
    makesSeekPreviews = load.settings.options.seekPreviews
    let showsText =
      switch load.picks.text {
      case .auto: request.preferences.subtitles != .off
      case .off: false
      case .track: true
      }
    readsFonts = showsText && load.settings.assRendering == .fileStyle
    // TorrServer has nothing to say until others have sent the first pieces.
    firstByteSeconds = request.source.kind == .torrent ? 60 : nil
  }
}
