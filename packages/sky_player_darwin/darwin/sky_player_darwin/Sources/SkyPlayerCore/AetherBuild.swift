/// Those of the settings that AetherEngine works into a film when it opens it. After a change of one it opens the film
/// anew at its place: about a third of a second with the last picture held.
public struct AetherBuild: Equatable, Sendable {
  /// AetherEngine takes no longer one, earlier or later.
  public static let audioDelayMostMs: Int64 = 2000

  /// `audioDelaySeconds`. A longer one is cut: the setting outlives an open, and mpv takes any.
  public let audioDelaySeconds: Double
  /// `audioShaping`. It has limits of its own.
  public let compressor: SkyCompressor?
  /// `preferredDecodePath`: its own decoders, where AVPlayer would do as well. They go without the chip then, which
  /// helps them otherwise.
  public var decodesItself: Bool

  public init(_ settings: SkySettings, on platform: SkyPlatform) {
    let most = Self.audioDelayMostMs
    audioDelaySeconds = Double(min(max(settings.audioDelayMs, -most), most)) / 1000
    compressor = settings.options.compressor
    // On macOS nobody would see its picture: see `RouteVerdict`.
    decodesItself = settings.options.decoderMode == .swPlusHw && platform != .macOS
  }

  /// Whether a film that plays on `route`, and was opened with `old`, has to be opened anew.
  public func needsReload(from old: AetherBuild, on route: SkyRoute?) -> Bool {
    switch route {
    case .aetherLoopback, .aetherSoftware: self != old
    // AVPlayer has the sound there, and nothing of this reaches it.
    case .aetherBypass, .aetherAudio, .mpv, nil: false
    }
  }
}
