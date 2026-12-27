import Foundation

/// Notices that nothing comes any more, for the two players that don't say so: AVPlayer on a server's own playlist, and
/// mpv. It is asked on the snapshot timer while no try of `RecoveryPolicy` is due, and that decides what a `reload`
/// comes to.
public struct StandstillWatch: Sendable, Equatable {
  public enum Step: Sendable, Equatable {
    case nothing
    case jumpToEdge
    /// Load again: a film at its position, a live stream at its edge.
    case reload
  }

  private struct Look: Sendable, Equatable {
    var position: Double
    var bufferEnd: Double
    var bytes: Int64
  }

  /// A film's standstill, and the time in which a new load has to show its picture.
  let patience: Double
  /// So many times its own length a segment may take on a slow line, where AVPlayer tells of it only once it has all of
  /// it: in a film, whose viewer rather waits than begins again, and in a channel. A new load needs a whole one too.
  private static let (slowest, slowestLive) = (3.0, 2.0)
  /// A server that is dead has to be asked again within the minute that `RecoveryPolicy` gives it.
  private static let most = 30.0
  private var last: Look?
  /// How much of a film came last at once, in seconds: a segment, where it takes its time.
  private var piece = 0.0
  private var still = RunningClock()
  private var somethingCame = false
  private var playing = RunningClock()
  /// One jump for each standstill, or a stream that is broken at its edge would be jumped after for ever.
  private var hasJumped = false

  /// A torrent's pieces come when somebody has sent them, so its server may be silent for minutes.
  public init(isTorrent: Bool = false) { patience = isTorrent ? 180 : 15 }

  /// With each load: everything begins again.
  public mutating func restart() {
    last = nil
    still.restart()
    somethingCame = false
    playing.restart()
    hasJumped = false
  }

  public mutating func look(at reading: SkyReading, now: Double) -> Step {
    let look = Look(position: reading.position, bufferEnd: reading.bufferEnd, bytes: reading.bytes)
    let before = last ?? look
    let isFirst = last == nil
    last = look
    guard reading.hasBeenReady, reading.wantsPlay || reading.isSeeking, !reading.isAsking else { return begin(now) }

    let hasMoved = look.position != before.position
    if reading.isPlaying, hasMoved { playing.tick(now) } else { playing.restart(at: now) }
    if playing.has(2) { hasJumped = false }

    // Here the clock can run on under a frozen picture.
    if reading.isPlayedOut, !reading.isSeeking {
      if !hasJumped { return jump(now) }
      _ = begin(now)
      return .reload
    }
    let edge = reading.window.flatMap { reading.pictureIsUp && !hasJumped ? $0 : nil }
    let came = look.bufferEnd > before.bufferEnd || look.bytes > before.bytes
    if look.bufferEnd > before.bufferEnd { piece = look.bufferEnd - before.bufferEnd }
    // A slow line is no dead one. On a live stream new segments go on arriving behind a gap, so there it only gives
    // more time.
    if isFirst || hasMoved || came && !reading.isLive { return begin(now) }
    if came { somethingCame = true }
    still.tick(now)
    // The buffer has gone, and the server has nothing so old. As long as it moves, it plays from what it still has.
    if let edge, max(look.position, look.bufferEnd) < edge.lowerBound, still.has(2) { return jump(now) }
    guard still.has(limit(for: reading)) else { return .nothing }
    if let edge, edge.upperBound > look.position + 1 { return jump(now) }
    _ = begin(now)
    return .reload
  }

  private func limit(for reading: SkyReading) -> Double {
    let isAVPlayers = reading.shown.route == .aetherBypass
    let segment = reading.targetDuration ?? (isAVPlayers ? piece : 0)
    let aLoad = isAVPlayers ? max(patience, min(Self.slowest * segment, Self.most)) : patience
    guard reading.isLive, reading.pictureIsUp else { return reading.isLive && somethingCame ? 2 * aLoad : aLoad }
    let once = isAVPlayers ? min(Self.slowestLive * segment, Self.most / 2) : hasJumped ? 0 : 1.5 * segment
    return max(6, once) * (somethingCame ? 2 : 1)
  }

  private mutating func begin(_ now: Double) -> Step {
    still.restart(at: now)
    somethingCame = false
    return .nothing
  }

  private mutating func jump(_ now: Double) -> Step {
    _ = begin(now)
    hasJumped = true
    return .jumpToEdge
  }
}
