import Foundation

/// What can be believed of what AVPlayer says about the window of a channel that it reads from the server by itself. One
/// for each of its items; all of it is on the item's own clock, in seconds.
///
/// AVPlayer reports none of this as an error (measured on macOS 27):
/// - An encoder starts again, and its stream has another clock: the picture freezes for good where the old buffer ends,
///   and the time runs on. Going to the live edge brings it back.
/// - A server that says nothing for a while, and a pause of some minutes: a single point stands where the window was, and
///   nothing leads anywhere any more. Only a new item helps.
/// - A playlist that failed for a while: it takes the newest segment for the next one and leaves out what lay between.
///   Then it plays at the very end of the stream, and stalls for a second at each segment. The live edge has its
///   reserve again, and what was left out.
///
/// That a place lies before the window means nothing: after a pause AVPlayer plays on from there, from what it has.
public struct ChannelWindow: Sendable, Equatable {
  /// The last one that counted.
  public private(set) var window: ClosedRange<Double>?
  /// Where going live leads. Nil: nowhere, without a new item.
  public private(set) var edge: Double?
  /// When the window's end last moved.
  private var movedAt = 0.0
  /// How far it can play without another byte.
  private var loaded = 0.0
  private var hadRoom = false
  private var isWaking = false
  /// Behind this nothing more comes.
  private var playsUntil: Double?
  /// No film's window does what this one has done.
  public private(set) var isNoFilm = false
  /// Nobody has called it a channel, and AVPlayer has lost much of what there was: `window` is the one from before, until
  /// somebody knows what it is.
  public private(set) var isInDoubt = false

  /// A playlist can come late and bring several segments at once.
  private static let mostAhead = 20.0
  private static let mostBack = 10.0
  /// Of the way that AVPlayer keeps to the stream's end. A healthy channel is down to six tenths when a playlist comes.
  private static let leastReserve = 0.4

  public init() {}

  /// Somebody plays on after a long pause.
  public mutating func wakes() { isWaking = true }

  /// The server has said so. What AVPlayer says next counts.
  public mutating func isAFilm() { if isInDoubt { (window, isInDoubt) = (nil, false) } }

  /// `said`: AVPlayer's last `seekableTimeRanges`. `loaded`: where the piece of `loadedTimeRanges` ends that it plays in.
  /// `time`: where it plays. `holdBack`: how far it keeps `said` from the stream's end. `isWaiting`: it stands, and may
  /// want another part before it plays. `mayBeFilm`: nobody knows yet whether it is a channel. A film in the making grows
  /// as fast as it can, and all of it stays. `isKnownFilm`: its title says so, and only its playlist may say otherwise.
  public mutating func see(
    _ said: ClosedRange<Double>?, loaded: Double, time: Double? = nil, holdBack: Double? = nil, isWaiting: Bool = false,
    mayBeFilm: Bool = false, isKnownFilm: Bool = false, now: Double
  ) {
    defer { isWaking = false }
    let hasRoom = said.map { $0.upperBound - $0.lowerBound > 0.5 } ?? false
    // A short playlist never has more than a point, and there it counts.
    guard let said, hasRoom || !hadRoom else {
      edge = nil
      if hadRoom, isWaking { playsUntil = -.infinity }
      return
    }
    hadRoom = hadRoom || hasRoom
    edge = said.upperBound
    guard playsUntil == nil else { return }
    if let window {
      let moved = said.upperBound - window.upperBound
      let isAhead = moved > now - movedAt + Self.mostAhead
      if mayBeFilm {
        let isElsewhere =
          isAhead && window.upperBound - window.lowerBound > 0.5 && said.lowerBound > window.upperBound - 0.5
        isNoFilm = isElsewhere && !isWaking && !isKnownFilm
        isInDoubt = isElsewhere && !isNoFilm || moved < -Self.mostBack
        if isInDoubt { return }
      }
      if isNoFilm || !mayBeFilm && (isInDoubt || isAhead || moved < -Self.mostBack) {
        (playsUntil, isInDoubt) = (self.loaded, false)
        return
      }
      if moved != 0 { movedAt = now }
      // Right behind a new segment, or the reserve is only what a late playlist has left of it.
      if !mayBeFilm, !isWaiting, moved > 0, let time, let holdBack,
        said.upperBound + holdBack - time < holdBack * Self.leastReserve
      {
        playsUntil = loaded
        return
      }
    } else {
      movedAt = now
    }
    window = said
    self.loaded = loaded
  }

  /// This clock is another one than the item's by now, or has nothing more to say: `window` is an old one.
  public var isOver: Bool { playsUntil != nil }

  /// Going live leads to the end of what it plays.
  public var isWhole: Bool { edge != nil && !isOver && !isInDoubt }

  /// Nothing more comes at `time`, whatever AVPlayer says.
  public func isPlayedOut(at time: Double) -> Bool { playsUntil.map { time >= $0 - 0.5 } ?? false }
}
