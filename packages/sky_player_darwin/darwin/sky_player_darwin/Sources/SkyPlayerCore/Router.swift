import Foundation

/// Which engine opens a source.
public enum RouteDecision: Equatable, Sendable {
  /// AetherEngine, which picks its own route. `hls`: the source says that it is an HLS playlist.
  case aether(hls: Bool)
  case mpv(MpvReason)
  /// No engine sees it.
  case refused(SkyFailure)

  /// The route it will most likely play on. A file may still end on the software route: the engine says so once it
  /// knows. Nil for what is refused.
  public var route: SkyRoute? {
    switch self {
    case .aether(let hls): hls ? .aetherBypass : .aetherLoopback
    case .mpv: .mpv
    case .refused: nil
    }
  }
}

public enum MpvReason: Equatable, Sendable {
  case dash, clearKey, liveScheme
  /// AetherEngine couldn't play it.
  case fallback
}

public enum Router {
  /// Only mpv's FFmpeg speaks them. It has no `srt`.
  public static let liveSchemes: Set<String> = [
    "rtmp", "rtmpe", "rtmps", "rtmpt", "rtmpte", "rtmpts", "rtsp", "rtsps", "mms", "rtp", "udp",
  ]

  /// The first rule that matches decides.
  public static func decide(_ source: SkySource, facts: SkyBuildFacts) -> RouteDecision {
    switch source.url.scheme?.lowercased() ?? "" {
    case "file":
      // A stranger's link must not name a file on this device.
      if source.kind != .local { return refusedAddress }
    case "http", "https":
      guard source.url.host()?.isEmpty == false else { return refusedAddress }
    case let scheme where liveSchemes.contains(scheme):
      // It needs no host: `udp://@:1234` plays what arrives here. Without the "//" mpv would open a file of that name.
      let isNetwork = source.url.absoluteString.dropFirst(scheme.count).hasPrefix("://")
      return isNetwork ? .mpv(.liveScheme) : refusedAddress
    default:
      return refusedAddress
    }
    if source.drm == .widevine { return refused(.drm, "The player does not play Widevine.") }
    if source.clearKeys.count > 1, !facts.mpvMultiKey {
      return refused(.drm, "The player takes one key, and this source needs several.")
    }
    if source.format == .dash { return .mpv(.dash) }
    if !source.clearKeys.isEmpty { return .mpv(.clearKey) }
    return .aether(hls: source.format == .hls)
  }

  private static let refusedAddress = refused(.unsupported, "The player does not open addresses of this kind.")

  private static func refused(_ kind: SkyFailureKind, _ message: String) -> RouteDecision {
    .refused(SkyFailure(kind: kind, message: message))
  }
}
