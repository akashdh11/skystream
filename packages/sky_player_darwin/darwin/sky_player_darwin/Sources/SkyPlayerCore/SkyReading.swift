import Foundation

/// How things stand at one tick. `EndVerdict`, `StandstillWatch`, `RecoveryPolicy` and `MpvBreak` all judge by this.
public struct SkyReading: Sendable, Equatable {
  /// What `SnapshotKeeper` gave out: there a load's 0:00 is no place, and a seek is at its target.
  public var shown: SkySnapshot
  /// How much of its place is only reckoned: the engine has said nothing for so long. Whoever looks for a standstill
  /// goes by its own word, or finds none.
  public var aheadMs: Int64 = 0
  /// This open has been `ready`. Only the next open takes that back.
  public var hasBeenReady: Bool
  /// The picture of this load is up, or its sound where there is no picture. Every load takes that back.
  public var pictureIsUp: Bool
  /// Where the engine is, in seconds, while the picture that it should show isn't up: whether it plays shows by this
  /// alone, for `shown` stands still then. Nil: it is up, or nobody could see one.
  public var unseenAt: Double?
  public var isSeeking: Bool
  /// What has come from the network, as far as the engine can tell. Only growth says something: mpv counts what it
  /// holds, and that also gets less.
  public var bytes: Int64
  /// The length of a live stream's segments, in seconds.
  public var targetDuration: Double?
  /// The reader has all it wants: mpv's `demuxer-cache-idle`.
  public var readerIsIdle: Bool
  /// For a source on this device always: it needs none.
  public var hasNetwork: Bool
  /// See `ChannelWindow`.
  public var isPlayedOut: Bool
  /// Its server is asked whether it is there, and the engine doesn't have this load's source yet.
  public var isAsking = false
  /// It has played all of a playlist that has no last line, and nothing new has come for so long that this was all. Only
  /// its server can say so for sure.
  public var isAtItsListsEnd = false
  /// It comes from a playlist without a last line, and nobody has shown it to be a channel.
  public var isUnfinished = false
  /// In how many seconds a channel whose picture stands isn't live any more. Nothing else tells of it in a pause.
  public var leavesTheEdgeIn: Double?

  public init(
    shown: SkySnapshot, hasBeenReady: Bool, pictureIsUp: Bool, isSeeking: Bool = false, bytes: Int64 = 0,
    targetDuration: Double? = nil, readerIsIdle: Bool = false, hasNetwork: Bool = true, isPlayedOut: Bool = false,
    leavesTheEdgeIn: Double? = nil, unseenAt: Double? = nil
  ) {
    self.shown = shown
    self.hasBeenReady = hasBeenReady
    self.pictureIsUp = pictureIsUp
    self.isSeeking = isSeeking
    self.bytes = bytes
    self.targetDuration = targetDuration
    self.readerIsIdle = readerIsIdle
    self.hasNetwork = hasNetwork
    self.isPlayedOut = isPlayedOut
    self.leavesTheEdgeIn = leavesTheEdgeIn
    self.unseenAt = unseenAt
  }

  var position: Double { Double(shown.positionMs - aheadMs) / 1000 }
  var bufferEnd: Double { Double(shown.bufferedMs) / 1000 }
  var duration: Double? { shown.durationMs > 0 ? Double(shown.durationMs) / 1000 : nil }
  var wantsPlay: Bool { !shown.paused }
  var isPlaying: Bool { shown.playing }
  var isLive: Bool { shown.isLive }

  /// The part of a live stream one can seek in.
  var window: ClosedRange<Double>? {
    guard isLive, let start = shown.seekableStartMs, let end = shown.seekableEndMs, start <= end else {
      return nil
    }
    return Double(start) / 1000...Double(end) / 1000
  }
}

extension Int64 {
  /// Of `seconds`, which an engine may say as infinite, or as no number at all.
  public init(milliseconds seconds: Double) {
    self = seconds.isFinite ? Int64((Swift.min(Swift.max(seconds, 0), 1e9) * 1000).rounded()) : 0
  }
}
