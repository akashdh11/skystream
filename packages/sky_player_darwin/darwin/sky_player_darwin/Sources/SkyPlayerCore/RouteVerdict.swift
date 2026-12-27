/// What to do about a route that AetherEngine has picked.
///
/// Its software route draws into a sample-buffer layer. On macOS such a layer can hang the display of the whole
/// machine: when it is taken down while it shows, and when its clock goes back, as it does with a seek. So there it
/// never shows, and mpv plays what AVPlayer can't carry.
public enum RouteVerdict: Equatable, Sendable {
  /// Nobody knows yet what the picture will be drawn with.
  case wait
  case show
  case handOver

  public init(_ route: SkyRoute?, on platform: SkyPlatform) {
    guard let route else {
      self = .wait
      return
    }
    self = route == .aetherSoftware && platform == .macOS ? .handOver : .show
  }
}
