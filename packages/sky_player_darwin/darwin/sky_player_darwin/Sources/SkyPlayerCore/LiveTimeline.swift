import Foundation

/// One clock for a live stream over a whole open, and the stream's window on it. Each new item, after a reload or on
/// another route, starts a clock of its own. Here `now` is any clock that goes on while the app is stopped: the stream
/// does too.
public struct LiveTimeline: Sendable, Equatable {
  private struct Look: Sendable, Equatable {
    var position: Double
    var date: Double?
    var at: Double
  }

  private struct Edge: Sendable, Equatable {
    var place: Double
    var movedAt: Double
  }

  /// From the oldest place that one can go back to, to where a start at the live edge begins. It only moves on.
  public private(set) var window: ClosedRange<Double>?
  /// The item is another one, and hasn't said yet where it is.
  public private(set) var isNew = false
  /// What the item's clock lacks to the open's.
  private var offset = 0.0
  private var last: Look?
  /// The last place that anybody has seen, but for places further back.
  private var farthest = 0.0
  /// The window's end as an item said it last, and when it last moved. The stream's own goes on from there.
  private var edge: Edge?
  /// False behind a jump on another clock, see `startsOver`.
  private var trustsDates = true
  /// Where somebody has sent the item, on its own clock, until it says that it is somewhere.
  private var goal: Double?
  /// Where what is loaded ends, as the item said it last. Nil: nobody knows.
  private var loadedUntil: Double?
  /// Where the next item's window ends, on the open's clock.
  private var nextEdge: Double?
  /// Further apart than this, and the dates come from another encoder's clock.
  private static let mostApart = 60.0
  /// The window moves on with every segment, and the longest usual one has ten seconds.
  private static let longestStep = 10.0
  /// With less than this left a picture has played all that there is. Up to a second was left where it was measured.
  private static let almostNothing = 2.0
  /// So far behind the place where going live leads a picture still counts as live.
  static let nearTheEdge = 10.0

  public init() {}

  /// The next `see` is about another item. Until then the old one's clock holds. `edge`: where its window ends on the
  /// open's clock, for whoever has counted what has come since.
  public mutating func itemChanged(edge: Double? = nil) {
    isNew = last != nil
    trustsDates = true
    (loadedUntil, nextEdge) = (nil, edge)
  }

  /// The next `see` is about another clock of the same item. The program dates that AVPlayer gives from then on are
  /// those of the old one (measured on macOS 27).
  public mutating func startsOver() {
    itemChanged()
    trustsDates = false
  }

  /// The item goes from `time` to the live edge, where its clock is another one.
  public mutating func jumps(from time: Double, now: Double) {
    playsOn(time: time, now: now)
    startsOver()
  }

  /// The item is sent to `time` on its own clock.
  public mutating func goesElsewhere(to time: Double) { goal = time }

  /// AVPlayer says that somebody has sent the item elsewhere, and nobody has told us where to: the system's window has a
  /// button for it.
  public mutating func isSoughtByOthers() {
    // Any place will do. Of a seek of our own the place is known better.
    goal = goal ?? 0
  }

  /// The item is at `time`, before the place where it was and where it was sent: its clock has started over. AVPlayer
  /// does that behind playlists or segments that a server has refused for a while, once it has played all that it had.
  /// Where there was more to play somebody has sent it there and told nobody, as the system's window does.
  ///
  /// `since`: where it was, on the open's clock, when it was asked for `time`. An answer can take seconds.
  public func hasGoneBack(to time: Double, since place: Double? = nil) -> Bool {
    guard !isNew, let last, position(of: time) < (place ?? last.position) - 1 else { return false }
    if let goal { return time < goal - 1 }
    return loadedUntil.map { last.position > $0 - Self.almostNothing } ?? true
  }

  /// At each look: the item's own time, its window, and the program date of that time in seconds. `isLoaded`: there is
  /// something at that time, and `loaded` is where it ends. An item that stands at 0 with nothing there hasn't begun:
  /// AVPlayer says so until it goes to its place.
  public mutating func see(
    time: Double, window: ClosedRange<Double>? = nil, date: Double? = nil, isLoaded: Bool = true, loaded: Double? = nil,
    now: Double
  ) {
    guard time != 0 || isLoaded else { return }
    goal = nil
    let date = trustsDates ? date : nil
    if isNew, let last {
      offset = offset(after: last, time: time, edge: window?.upperBound, date: date, now: now)
      (isNew, nextEdge) = (false, nil)
    }
    let old = self.window
    self.window = window.map { said in
      let start = max(said.lowerBound + offset, old?.lowerBound ?? 0)
      return start...max(said.upperBound + offset, old?.upperBound ?? 0, start)
    }
    let place = window.map { $0.upperBound + offset }
    if place != edge?.place { edge = place.map { Edge(place: $0, movedAt: now) } }
    last = Look(position: time + offset, date: date, at: now)
    loadedUntil = loaded.map { $0 + offset }
    farthest = max(farthest, time + offset)
  }

  /// The item's clock says `time` between two looks. A big step may be another clock's: that is for the next look to say.
  public mutating func goesOn(to time: Double, now: Double) {
    guard let last, goal == nil, 0...3 ~= position(of: time) - last.position else { return }
    playsOn(time: time, now: now)
  }

  /// The item plays on, but its window has nothing to say any more. The stream goes on without it.
  public mutating func playsOn(time: Double, date: Double? = nil, loaded: Double? = nil, now: Double) {
    guard !isNew, let last else { return }
    goal = nil
    let position = time + offset
    if let loaded { loadedUntil = loaded + offset }
    self.last = Look(position: position, date: date ?? last.date.map { $0 + position - last.position }, at: now)
    farthest = max(farthest, position)
  }

  /// Where it was when it was last seen.
  public var lastPosition: Double { last?.position ?? 0 }

  public func position(of itemTime: Double) -> Double { itemTime + offset }

  /// Where the item has to go for `position`. A place outside of the window is the nearest one inside, but for one that
  /// has been seen already: a picture plays into what comes behind the window.
  public func itemTime(of position: Double) -> Double {
    let place = window.map { min(max(position, $0.lowerBound), max($0.upperBound, farthest)) } ?? position
    return place - offset
  }

  /// How far `position` is behind the place where going live leads. Nil: nobody knows.
  ///
  /// In a pause AVPlayer asks for no playlist, so its window stands. The stream doesn't.
  public func offsetFromTheEdge(of position: Double, now: Double) -> Double? {
    guard let window else { return nil }
    let since = edge.map { now - $0.movedAt } ?? 0
    return max(window.upperBound + max(since - Self.longestStep, 0) - position, 0)
  }

  /// Nil: nobody knows.
  public func isAtTheEdge(_ position: Double, now: Double) -> Bool? {
    offsetFromTheEdge(of: position, now: now).map { $0 <= Self.nearTheEdge }
  }

  /// In how many seconds a picture that stands at `position` isn't live any more, if nothing new comes until then. Nil:
  /// it isn't now, or nobody knows.
  public func leavesTheEdge(at position: Double, now: Double) -> Double? {
    guard let window, let edge, isAtTheEdge(position, now: now) == true else { return nil }
    let moment = edge.movedAt + Self.longestStep + Self.nearTheEdge - (window.upperBound - position)
    // At that very moment it still is.
    return max(moment - now, 0) + 0.05
  }

  private func offset(after last: Look, time: Double, edge: Double?, date: Double?, now: Double) -> Double {
    let counted = nextEdge.flatMap { next in edge.map { next - $0 } }
    // The edge moves on with the clock. The position doesn't, after a pause.
    let byEdge = counted ?? self.edge.flatMap { old in edge.map { old.place + max(now - old.movedAt, 0) - $0 } }
    if let date, let old = last.date {
      let byDate = last.position + date - old - time
      if byEdge.map({ abs($0 - byDate) <= Self.mostApart }) ?? true { return byDate }
    }
    if let counted { return counted }
    // Without dates it is a guess, a segment long or short. At least it doesn't lead back.
    return max(byEdge ?? last.position + max(now - last.at, 0) - time, last.position - time)
  }
}
