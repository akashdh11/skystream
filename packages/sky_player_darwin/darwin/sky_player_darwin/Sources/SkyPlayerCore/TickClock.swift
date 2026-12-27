/// The engine's clock as it is at this moment. AetherEngine passes AVPlayer's on ten times a second, and its own of the
/// software route four times, over the main thread: where that was busy for a second, the place it says is a second old.
/// A report with it counts from now, so the viewer's bar would go back, and stay there until the next one.
///
/// The player's own clock is never late, but it may count from another beginning. How far the two are apart the ticks tell.
/// One that came late says too much, so the least of the last ones counts.
///
/// On the software route none comes late, since the engine reads its clock in the turn in which it passes it on. But that
/// clock is set to start a quarter of a second ahead: until then it stands before the place that the engine says, and a
/// tick from there says too little. So there the last one counts, and one that says the same place again says nothing.
///
/// Not for a channel, whose place `LiveTimeline` works out.
public struct TickClock: Sendable, Equatable {
  private static let ticks = 10
  /// Nobody keeps the main thread for longer. What is farther ahead isn't about this place.
  private static let latest = 5.0

  /// The player's time less the engine's, at the last ticks.
  private var leads: [Double] = []

  public init() {}

  /// The engine passes `time` on, and the player is at `player` by now. Only while the film plays: in a seek the one is
  /// where it goes, and the other where it was. `before`: on the software route, what the engine said before `time`.
  public mutating func hear(_ time: Double, player: Double, before: Double? = nil) {
    guard player.isFinite else { return }
    if let before {
      if time != before { leads = [player - time] }
      return
    }
    if leads.count == Self.ticks { leads.removeFirst() }
    leads.append(player - time)
  }

  /// The film goes elsewhere, or another one comes.
  public mutating func forget() { leads = [] }

  /// Where the film is, if the engine last said `time` and the player is at `player`. `isOne`: the engine has no clock of
  /// its own there. `length`: 0 where nobody knows it.
  public func place(_ time: Double, player: Double, isOne: Bool, length: Double) -> Double {
    guard let lead = isOne ? 0 : leads.min() else { return time }
    let place = length > 0 ? min(player - lead, length) : player - lead
    return time...time + Self.latest ~= place ? place : time
  }
}
