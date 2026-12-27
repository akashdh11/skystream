import Foundation

// `SkyBudget` in the words of each engine. What an engine has no setting for is left out.

/// For the routes where AetherEngine reads the source itself. The names are those of its `LoadOptions`.
public struct AetherBufferPlan: Equatable, Sendable {
  /// What stays free on the disk beside a film, as beside the app's downloads (`kRoomToSpare`). AetherEngine can't play
  /// without the disk: where there is less room than this it writes nothing more and gives the film up, and mpv, which
  /// keeps nothing there, takes it over. Its software route knows no such line, and keeps to a quarter of what is free.
  public static let bytesLeftFree = 200 << 20

  public let forwardBufferSegments: Int
  public let vodStartsPromptly: Bool
  /// This engine keeps all on disk. What is about to play counts, and the next ten segments stay even where they are
  /// more. The 20 segments behind the picture come on top; what lies further back stays as long as all of it fits.
  public let sessionCacheByteBudget: Int
  /// Nil for a film.
  public let liveRebufferResumeSeconds: Double?
  /// Nil for a film, and never for a live stream: without a window the engine takes no seek.
  public let dvrWindowSeconds: Double?

  public init(_ budget: SkyBudget, isLive: Bool) {
    // A segment has 4 s. Above 150 of them the engine's cache outgrows the bytes it was given.
    let ahead = min(max(budget.maxBufferMs, 4 * 4_000), 150 * 4_000)
    forwardBufferSegments = Int((ahead + 3_999) / 4_000)
    vodStartsPromptly = budget.startBufferMs <= 2_000
    let (bytes, isTooMuch) = max(0, budget.maxBytes).addingReportingOverflow(max(0, budget.diskCacheBytes))
    sessionCacheByteBudget = isTooMuch ? .max : Int(clamping: bytes)
    liveRebufferResumeSeconds = resume(budget, isLive: isLive)
    dvrWindowSeconds = window(budget, isLive: isLive)
  }
}

/// For remote HLS, which AVPlayer reads itself.
public struct BypassBufferPlan: Equatable, Sendable {
  /// `AVPlayerItem.preferredForwardBufferDuration`. 0 leaves it to AVPlayer.
  public let preferredForwardBufferSeconds: Double
  /// Nil: AVPlayer decides, and behind a stall it waits for two parts. With one it would stand again at the next, and
  /// going back to the edge for more would show the last three once more.
  public let liveRebufferResumeSeconds: Double? = nil
  /// As in `AetherBufferPlan`: a live stream may move to the engine's own reader in the middle.
  public let dvrWindowSeconds: Double?

  public init(_ budget: SkyBudget, isLive: Bool) {
    preferredForwardBufferSeconds = isLive ? 0 : min(seconds(budget.maxBufferMs), 120)
    dvrWindowSeconds = window(budget, isLive: isLive)
  }
}

private func resume(_ budget: SkyBudget, isLive: Bool) -> Double? {
  isLive ? seconds(budget.afterRebufferMs) : nil
}

private func window(_ budget: SkyBudget, isLive: Bool) -> Double? {
  isLive ? min(max(seconds(budget.backBufferMs), 30), 1_800) : nil
}

/// For mpv. Whether a stream is DASH, or live, may show only once it is open: then make the plan for what it is.
public struct MpvBufferPlan: Equatable, Sendable {
  /// Where memory is short it is halved, but never below this: about five seconds of a large film.
  public static let leastBytes: Int64 = 16 << 20

  /// For the map of one `loadfile`.
  public let options: [String: String]
  /// `cache-pause-wait` from the start, and from every seek, until it plays: mpv waits after a seek too.
  public let startWait: String
  /// `cache-pause-wait` once it plays.
  public let stallWait: String

  public init(_ budget: SkyBudget, isDash: Bool, isLive: Bool) {
    let maxBytes = max(0, budget.maxBytes)
    // What has played, at about 20 Mbit/s.
    let played = seconds(budget.backBufferMs) * 2.5 * 1_024 * 1_024
    let third = maxBytes / 3
    let behind = played < Double(third) ? Int64(played) : third

    let ahead: Double
    let readOnAt: Double
    if isDash, isLive {
      // With more, FFmpeg's reader runs past the edge, asks for fragments that don't exist yet, and the stream ends.
      ahead = 5
      readOnAt = 5
      startWait = decimals(2)
      stallWait = decimals(2)
    } else {
      ahead = seconds(budget.maxBufferMs)
      // 0 keeps it full all the time.
      readOnAt = budget.minBufferMs < budget.maxBufferMs ? seconds(budget.minBufferMs) : 0
      // A live stream comes no faster than it plays: what is there at the start is all it has against a stall.
      startWait = decimals(max(seconds(budget.startBufferMs), isLive ? 6 : 0))
      stallWait = decimals(seconds(budget.afterRebufferMs))
    }
    options = [
      "cache-secs": decimals(ahead),
      "demuxer-hysteresis-secs": decimals(readOnAt),
      "demuxer-max-bytes": "\(maxBytes - behind)",
      "demuxer-max-back-bytes": "\(behind)",
      "cache-pause-initial": "yes",
      "cache-pause-wait": startWait,
      // It would only grow.
      "cache-on-disk": "no",
    ]
  }
}

private func seconds(_ milliseconds: Int64) -> Double {
  Double(max(0, milliseconds)) / 1_000
}

/// Seconds as mpv reads them, without an exponent.
private func decimals(_ seconds: Double) -> String {
  String(format: "%.3f", seconds)
}
