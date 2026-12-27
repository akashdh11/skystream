/// How often AetherEngine is asked to fetch a channel again whose source it has lost. Each time it keeps what it has and
/// goes on behind it. When that has come to nothing, only a new load tells what the server says by now.
public struct LostSource: Sendable, Equatable {
  private static let waits = [0.0, 1, 2]

  private var tries = 0
  private var playsSince: Double?

  public init() {}

  /// The engine has given it up. How long to wait before it is asked again, or nil: that is enough.
  public mutating func isGone(now: Double) -> Double? {
    // What it still had has played on for a while, and proves nothing.
    if let playsSince, now - playsSince < 10 { self.playsSince = nil }
    if playsSince != nil { tries = 0 }
    playsSince = nil
    defer { tries += 1 }
    return tries < Self.waits.count ? Self.waits[tries] : nil
  }

  public mutating func plays(now: Double) { playsSince = playsSince ?? now }
}
