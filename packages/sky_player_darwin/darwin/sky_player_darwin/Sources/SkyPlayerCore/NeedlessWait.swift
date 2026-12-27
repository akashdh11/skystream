/// AVPlayer can wait for ever although a channel has come back and all is loaded again: after a server that said nothing
/// for a while, or was away. Told to play at once it goes on from the same place, where a seek to the edge changes
/// nothing (measured on macOS 27).
public struct NeedlessWait: Sendable, Equatable {
  /// In seconds: what it needs to have, and how long it may think about it.
  private static let enough = 6.0
  private static let patience = 2.0
  private static let untilTheNext = 5.0

  private var since: Double?
  private var toldAt: Double?

  public init() {}

  /// True: tell it now. `time` and `pieces`, its `loadedTimeRanges`, on the item's clock. `segment`: the length of one.
  ///
  /// The first piece may begin a segment later than it stands. It plays what lies between from what it had before.
  ///
  /// `endOfList`: of a film's playlist, where nothing comes behind it.
  public mutating func look(
    isWaiting: Bool, at time: Double, pieces: [ClosedRange<Double>], segment: Double?, endOfList: Double? = nil,
    now: Double
  ) -> Bool {
    let gap = 1.5 * (segment ?? Self.enough)
    // With one part it stands again at the next.
    let needed = min(time + max(Self.enough, gap), endOfList.map { $0 - 1 } ?? .infinity)
    let isLoaded = pieces.contains { $0.lowerBound <= time + gap && $0.upperBound >= needed }
    guard isWaiting, isLoaded else {
      since = nil
      return false
    }
    let since = since ?? now
    self.since = since
    guard now - since >= Self.patience, now - (toldAt ?? -.infinity) >= Self.untilTheNext else { return false }
    toldAt = now
    return true
  }
}
