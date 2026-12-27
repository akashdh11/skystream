/// Which lines of the two subtitle tracks show, by an engine's clock and the viewer's delay.
///
/// The clock speaks while the film moves: ten times a second over AVPlayer, four times in AetherEngine's own renderer. In
/// a pause it is silent, or says the same. Each of its words is a `look`. Only for a change that comes before the next one
/// does anybody need a timer: `wait` says for how long.
public struct CueSchedule: Sendable {
  public struct Lines: Equatable, Sendable {
    public var first: [SkyCue] = []
    /// Nil: no second track is chosen.
    public var second: [SkyCue]?

    public init(first: [SkyCue] = [], second: [SkyCue]? = nil) {
      self.first = first
      self.second = second
    }

    /// Without what has nothing to read, as pictures and drawings.
    public var spoken: Lines {
      Lines(first: first.filter { !$0.spans.isEmpty }, second: second?.filter { !$0.spans.isEmpty })
    }
  }

  /// A timer goes by a guess, so the clock may be a little behind what shows already.
  private static let slip = 0.3
  /// In seconds that pass: more than a clock is ever silent for while the film moves, and so little that a film which
  /// stops meanwhile can't show a line much too early.
  private static let reach = 0.4

  private var first = CueTimeline()
  private var second: CueTimeline?
  /// By the engine's clock. Nil after a jump, until it speaks again.
  private var time: Double?

  public private(set) var lines = Lines()
  /// The time in the file that shows now. Nil after a jump.
  public var place: Double? { time.map { $0 - delay } }

  /// In seconds. Above 0 the lines come later than the file says.
  public var delay = 0.0 { didSet { show() } }

  public init() {}

  /// `cues` take the place of all the old ones of the first track.
  public mutating func replace(_ cues: [SkyCue]) {
    first.replace(cues)
    show()
  }

  /// Nil: no second track is chosen.
  public mutating func replaceSecond(_ cues: [SkyCue]?) {
    if let cues {
      if second == nil { second = CueTimeline() }
      second?.replace(cues)
    } else {
      second = nil
    }
    show()
  }

  /// The clock says `time`.
  @discardableResult
  public mutating func look(at time: Double) -> Lines {
    guard time.isFinite else { return lines }
    if let last = self.time, time < last, last - time < Self.slip { return lines }
    self.time = time
    show()
    return lines
  }

  /// For how many seconds a timer has to run at `rate`, so that the next change is on time, with the film at `now`. Nil:
  /// the clock will speak before that.
  public func wait(from now: Double, at rate: Double) -> Double? {
    guard let place, rate > 0 else { return nil }
    let next = [first.nextChange(after: place), second?.nextChange(after: place)].compactMap { $0 }.min()
    return next.map { max($0 + delay - now, 0) / rate }.flatMap { $0 <= Self.reach ? $0 : nil }
  }

  /// What the clock says next is another place: nothing shows until then.
  public mutating func jump() {
    time = nil
    show()
  }

  private mutating func show() {
    let place = place
    func now(_ track: CueTimeline) -> [SkyCue] { place.map(track.cues(at:)) ?? [] }
    lines = Lines(first: now(first), second: second.map(now))
  }
}
