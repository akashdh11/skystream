import Foundation

/// Counts the seconds of a limit. iOS stops an app without a word, and its next tick comes an hour later: nobody has
/// waited in that hour. `now` is in seconds of a clock that goes on while the device sleeps (`ContinuousClock`); on
/// one that stops with it the hour couldn't be seen.
public struct RunningClock: Sendable, Equatable {
  /// A late timer is time that passed, but only up to here.
  static let mostPerTick = 2.0
  /// After a longer silence than this the app wasn't running.
  static let absence = 5.0

  public private(set) var seconds = 0.0
  private var last: Double?

  public init() {}

  /// True when the app was away since the last tick. The count begins again then, or the first look afterwards would
  /// already be the last one.
  @discardableResult
  public mutating func tick(_ now: Double) -> Bool {
    defer { last = now }
    guard let last else { return false }
    guard now - last <= Self.absence else {
      seconds = 0
      return true
    }
    seconds += min(max(now - last, 0), Self.mostPerTick)
    return false
  }

  /// Keeps what was counted. Goes on from `now`, or from the next tick.
  public mutating func rest(at now: Double? = nil) { last = now }

  /// Counts from the beginning, from `now` or from the next tick.
  public mutating func restart(at now: Double? = nil) {
    seconds = 0
    last = now
  }

  /// A sum of ticks is never exact.
  func has(_ limit: Double) -> Bool { seconds >= limit - 0.001 }
}
