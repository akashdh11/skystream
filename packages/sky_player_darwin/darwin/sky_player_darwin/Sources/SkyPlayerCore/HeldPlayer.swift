/// Whether AVPlayer stands and waits for data. The engine only counts the wait that AVPlayer gives that reason itself. A
/// server that has gone silent makes it take another one after a few seconds, "looking how fast data comes", and the
/// engine calls that playing: right in the blink before each start, wrong while nothing comes.
public struct HeldPlayer: Sendable, Equatable {
  /// It waits, and longer than a start takes.
  public private(set) var isWaiting = false
  private var since: Double?

  private static let aStart = 1.0

  public init() {}

  /// `isRebuffering`: the engine's word. `holds`: AVPlayer wants to play and doesn't, for whatever reason.
  public mutating func look(isRebuffering: Bool, holds: Bool, now: Double) {
    guard holds else {
      self = HeldPlayer()
      return
    }
    since = since ?? now
    isWaiting = isWaiting || isRebuffering || now - (since ?? now) >= Self.aStart
  }
}
