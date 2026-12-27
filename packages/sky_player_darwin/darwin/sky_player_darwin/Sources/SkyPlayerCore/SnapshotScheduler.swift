import Foundation

/// When a snapshot goes out, and how often anybody has to look. At rest nothing runs.
public struct SnapshotScheduler: Sendable, Equatable {
  private var last: SkySnapshot?
  /// The earliest moment for the next one that nobody waits for.
  private var due = 0.0
  /// When the buffer last grew in a pause. A segment can take seconds to come on a slow line.
  private var grewAt = 0.0
  private var isFull = false
  private static let patience = 5.0

  public init() {}

  /// Whether this one goes out now. `seekChanged`: a seek was taken or has landed; Dart waits for its number, also
  /// where nothing else is new.
  public mutating func offer(_ snapshot: SkySnapshot, seekChanged: Bool = false, now: Double) -> Bool {
    let isWaitedFor = seekChanged || last.map { Self.isWaitedFor(from: $0, to: snapshot) } ?? true
    if isWaitedFor || snapshot.bufferedMs > (last?.bufferedMs ?? 0) || !snapshot.paused {
      grewAt = now
      isFull = false
    } else if now - grewAt >= Self.patience {
      isFull = true
    }
    // A timer comes a little early at times.
    guard isWaitedFor || (snapshot != last && now >= due - 0.01) else {
      // What is new and has to wait still needs a look.
      if snapshot != last { isFull = false }
      return false
    }
    let period = Self.period(snapshot.state)
    // From the last date, not from now, or each late tick would push the next one behind its own.
    due = isWaitedFor ? now + period : max(due + period, now + period - 0.02)
    last = snapshot
    return true
  }

  /// How long until the next look, nil for no timer. `whileTryWaits`: `RecoveryPolicy.isBetweenTries`; in a pause its
  /// `nextLook` is ten seconds away, and one timer for that moment is enough.
  public func interval(whileTryWaits: Bool = false) -> Double? {
    guard let last else { return nil }
    switch last.state {
    case .idle, .ended, .failed: return nil
    case .opening, .buffering: return last.paused && whileTryWaits ? nil : Self.period(last.state)
    case .ready: return last.paused && isFull ? nil : Self.period(.ready)
    }
  }

  private static func period(_ state: SkyPlaybackState) -> Double {
    state == .opening || state == .buffering ? 0.25 : 1
  }

  private static func isWaitedFor(from old: SkySnapshot, to new: SkySnapshot) -> Bool {
    old.state != new.state || old.paused != new.paused || old.playing != new.playing || old.rate != new.rate
      || old.volume != new.volume || old.route != new.route
  }
}
