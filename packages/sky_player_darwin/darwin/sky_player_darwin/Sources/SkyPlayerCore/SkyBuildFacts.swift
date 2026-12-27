/// What the capability table can't know from the route alone: how the mpv framework was built, what the device tests
/// found out about this OS version, and what the screen can do now.
public struct SkyBuildFacts: Equatable, Sendable {
  /// The FFmpeg inside the mpv framework.
  public var mpvFfmpegVersion: String
  /// That FFmpeg has the filter `acompressor`.
  public var mpvHasCompressor: Bool
  /// AVPlayer sends every header with every request of remote HLS.
  public var bypassSendsAllHeaders: Bool
  /// A delay moves the subtitles inside remote HLS too.
  public var bypassSubtitleDelay: Bool
  /// AVPlayer leaves the text of remote HLS to us. Else it draws it itself.
  public var bypassHidesText: Bool
  /// mpv's picture goes into picture in picture on a Mac.
  public var mpvPipOnMac: Bool
  /// This one changes while the app runs, when a screen comes or goes.
  public var displaySupportsHdr: Bool

  public init(
    mpvFfmpegVersion: String = CoreInfo.mpvFfmpegVersion, mpvHasCompressor: Bool, bypassSendsAllHeaders: Bool,
    bypassSubtitleDelay: Bool, bypassHidesText: Bool, mpvPipOnMac: Bool, displaySupportsHdr: Bool
  ) {
    self.mpvFfmpegVersion = mpvFfmpegVersion
    self.mpvHasCompressor = mpvHasCompressor
    self.bypassSendsAllHeaders = bypassSendsAllHeaders
    self.bypassSubtitleDelay = bypassSubtitleDelay
    self.bypassHidesText = bypassHidesText
    self.mpvPipOnMac = mpvPipOnMac
    self.displaySupportsHdr = displaySupportsHdr
  }

  /// What the finished package is meant to have. `darwinGeneralCapabilities` in Dart stands on it.
  public static let planned = SkyBuildFacts(
    mpvFfmpegVersion: "8.1.4", mpvHasCompressor: true, bypassSendsAllHeaders: true, bypassSubtitleDelay: true,
    bypassHidesText: true, mpvPipOnMac: false, displaySupportsHdr: false)

  /// FFmpeg takes a key for each track since 8.1. Before, one key had to do for all.
  public var mpvMultiKey: Bool {
    let numbers = mpvFfmpegVersion.split(separator: ".").prefix(2).map { Int($0) }
    guard numbers.count == 2, let major = numbers[0], let minor = numbers[1] else { return false }
    return (major, minor) >= (8, 1)
  }
}
