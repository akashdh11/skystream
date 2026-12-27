/// Whether a stream that an engine plays as a channel is one, and may be called live.
///
/// An engine plays every stream so that doesn't say where it ends, and that may be a film: its server doesn't know how
/// large it is, its playlist lacks the last line, or it is still being made. All of these stand still or grow faster than
/// they play. Only a channel grows as fast as time passes.
///
/// Whoever makes a film just as fast as it plays can't be told from a channel by that. So a title that is a known film isn't
/// live by its pace, only by what a channel alone does (`isCertain`).
public struct LiveProof: Equatable, Sendable {
  /// What an engine knows of such a stream.
  public struct Doubt: Equatable, Sendable {
    /// Where it ends by now, in seconds on the open's clock. Nil: nobody can say. The engine's reader may have all that
    /// it wants, and then it goes on with the picture, whatever it reads.
    public var end: Double?
    /// The length of a segment, where a playlist lists all that there is. Else nobody can say of a stream that stands
    /// still whether that is its end.
    public var segment: Double?
    /// A playlist lists it, from its beginning on. So a place in it is one, whatever it is.
    public var isListed: Bool

    public init(end: Double?, segment: Double? = nil, isListed: Bool = false) {
      self.end = end
      self.segment = segment
      self.isListed = isListed
    }
  }

  private struct Mark: Equatable, Sendable {
    var end: Double
    var at: Double
  }

  /// It goes on for ever. Nothing takes that back.
  public private(set) var isLive: Bool
  /// It is a film, and as long as this. Nil: nobody knows.
  public private(set) var length: Double?
  /// The end as it is, and since when it has been seen there.
  private var last: Mark?
  /// Where the end came to, and when. The first one isn't among them: nobody knows since when it was there.
  private var steps: [Mark] = []
  /// Of this load, also when it has gone out of `steps`.
  private var first: Mark?
  private var largest = 0.0
  /// It has gained more on the time than any channel could. Whoever makes a film faster than it plays, and then waits for
  /// its viewer, keeps pace from there on, and that would look like a channel. So nothing takes this back.
  private var hasGained = false
  private let isKnownFilm: Bool

  /// So long it has to keep pace with the time, and for ten of its largest steps. An uneven film over a line that is a
  /// little faster than it does so for some seconds in many a scene.
  private static let longEnough = 60.0
  private static let steps = 10.0
  /// By so much a step may be seen late.
  private static let late = 0.5
  /// No channel runs further ahead of the time than its server has kept for it, and none by more than two of its steps.
  private static let ahead = 20.0
  /// Segments of 9 s that a player looks for every 12 s need 192 of them.
  private static let oldest = 240.0

  /// `isLive`: somebody has said so who knows.
  public init(isLive: Bool = false, isKnownFilm: Bool = false) { (self.isLive, self.isKnownFilm) = (isLive, isKnownFilm) }

  /// The engine knows it for sure.
  public mutating func isCertain() { self = LiveProof(isLive: true, isKnownFilm: isKnownFilm) }

  /// Another load reads it from now on, and where that comes in is no step. A film's length stays what it was.
  public mutating func loadBegan() {
    last = nil
    beginsAnew()
  }

  private mutating func beginsAnew() { (steps, first, largest) = ([], nil, 0) }

  /// At each look while it should play. In a pause AVPlayer reads no playlist, so nil then: all begins anew behind it.
  public mutating func look(at doubt: Doubt?, now: Double) {
    guard !isLive else { return }
    guard let end = doubt?.end, let last, end > last.end - 1.5 else {
      last = doubt?.end.map { Mark(end: $0, at: now) }
      beginsAnew()
      if let length, let last, last.end > length + 1.5 { self.length = nil }
      return
    }
    guard end > last.end + 0.01 else {
      // AVPlayer asks for a playlist again after half a segment, and after a whole one where the last answer had news.
      if let segment = doubt?.segment, now - last.at >= max(3 * segment, 15) { length = last.end }
      return
    }
    // Another engine reads it from the viewer's place on.
    if let length, end > length + 1.5 { self.length = nil }
    let step = Mark(end: end, at: now)
    self.last = step
    // Where it comes in small pieces, one of each second is enough.
    if let newest = steps.last {
      if now - newest.at < 1 { return }
      largest = max(largest, end - newest.end)
    }
    let first = first ?? step
    self.first = first
    if end - first.end - (now - first.at) > max(Self.ahead, 2 * largest) { hasGained = true }
    steps.removeAll { now - $0.at > Self.oldest }
    steps.append(step)
    isLive = keepsPace
  }

  /// Seen from one of its steps on. A playlist is read only now and then, and has one segment more by then, or two: so
  /// each step may be off by the largest one. Ten of them show the difference to a film that is made a little faster than
  /// it plays, and that at first looks the same.
  private var keepsPace: Bool {
    guard let newest = steps.last, !isKnownFilm, !hasGained, !runsAhead else { return false }
    var (next, largest) = (newest, 0.0)
    for index in steps.indices.reversed().dropFirst() {
      let first = steps[index]
      largest = max(largest, next.end - first.end)
      next = first
      let isLong = newest.at - first.at >= max(Self.longEnough, Self.steps * largest)
      if isLong, steps[index...].allSatisfy({ abs($0.end - first.end - ($0.at - first.at)) <= largest + Self.late }) {
        return true
      }
    }
    return false
  }

  /// Behind a gap a channel makes up for it, so this one is forgotten.
  private var runsAhead: Bool {
    var (least, most, largest) = (Double.infinity, 0.0, 0.0)
    for (index, step) in steps.enumerated() {
      least = min(least, step.end - step.at)
      most = max(most, step.end - step.at - least)
      if index > 0 { largest = max(largest, step.end - steps[index - 1].end) }
    }
    return most > max(Self.ahead, 2 * largest)
  }
}
