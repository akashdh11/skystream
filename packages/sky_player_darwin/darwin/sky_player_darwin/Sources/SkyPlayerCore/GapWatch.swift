import Foundation

/// Notices where a film on AVPlayer can't go on, although its server is there: a part of it is missing. AVPlayer tells
/// nobody. It stands at the end of what it has loaded, or goes back by one part and plays that again and again.
///
/// Neither proves anything yet, for a slow line looks the same. It only says when and where to ask what the server has
/// answered. All places are in seconds on the item's clock, and `now` is as for `RunningClock`.
public struct GapWatch: Sendable, Equatable {
  public enum Step: Sendable, Equatable {
    case nothing
    case stands
    /// It has more, and doesn't move all the same: something else is missing than picture and sound.
    case waits
    /// `times`: how often it has done so from this place by now.
    case goesBack(from: Double, times: Int)
  }

  /// How far before the end of what is loaded AVPlayer may stop.
  private static let near = 2.0
  /// So long a film may stand before anybody is asked.
  public static let patience = 2.0
  /// While a film opens and nothing of it has come: whoever asks then finds out whether anybody has it at all.
  private static let patienceAtFirst = 0.5
  /// AVPlayer says that it has stalled just before it goes back, and somebody looks about once a second.
  private static let sinceStall = 3.0

  /// So long the bar stays where the film can't go on.
  public static let longestHold = 0.5

  /// So long nobody asks for all qualities again.
  private static let pause = 8.0

  private var askedAt: Double?
  private var time: Double?
  /// Where what is loaded ends, and since when it doesn't grow.
  private var edge = 0.0
  public private(set) var edgeSince = 0.0
  public private(set) var movedAt = 0.0
  private var still = RunningClock()
  private var times = 0
  private var stalled: Double?
  /// How far before that end the last look can have been, if it has gone back from there: more in a fast film.
  private var reach = near
  /// Where it was at the last snapshot, and since when another place is shown.
  private var shown: Double?
  private var heldSince: Double?

  public init() {}

  /// Whether a server may be asked now for what all qualities have there. That is a question for each of them, and
  /// AVPlayer may be on its way to one over the same line.
  public mutating func mayAskForAll(at now: Double) -> Bool {
    if let askedAt, now - askedAt < Self.pause { return false }
    askedAt = now
    return true
  }

  /// AVPlayer says so when it has nothing more to play.
  public mutating func stalls(at now: Double) { stalled = now }

  /// `loaded`: where that piece ends in which the picture is. `rate`: the speed that the viewer has set. `isOpening`: it
  /// has not shown a picture yet. After a seek, and with another item, a new watch begins.
  public mutating func look(
    time: Double, loaded: Double, wantsPlay: Bool, rate: Double = 1, isOpening: Bool = false, now: Double
  ) -> Step {
    defer { self.time = time }
    reach = Self.near * max(rate, 1)
    // It loads the last part anew after each time that it has gone back.
    if self.time == nil || loaded > edge + 0.1 { (edge, edgeSince, times) = (loaded, now, 0) }
    if self.time != time || !wantsPlay { movedAt = now }
    guard let before = self.time, wantsPlay else { return begin(now) }
    if time < before - 0.5 {
      _ = begin(now)
      // The small window and a TV have a button for ten seconds back, and tell nobody.
      guard before > edge - reach, let stalled, now - stalled < Self.sinceStall else { return .nothing }
      times += 1
      return .goesBack(from: edge, times: times)
    }
    guard time - before < 0.01 else { return begin(now) }
    still.tick(now)
    let isAtItsEnd = time > edge - Self.near
    guard still.has(isOpening && isAtItsEnd ? Self.patienceAtFirst : Self.patience) else { return .nothing }
    _ = begin(now)
    return isAtItsEnd ? .stands : .waits
  }

  /// Where the film can't go on, if it has gone back from there to `time`. AVPlayer may say its last word before the next
  /// look.
  public func gap(behind time: Double) -> Double? {
    guard let before = self.time, time < edge - 0.5 else { return nil }
    return times > 0 || time < before - 0.5 && before > edge - reach ? edge : nil
  }

  /// Where it can't go on, for a moment after it has gone back from there to `time`: mostly it gives the film up right
  /// then, and the bar would jump back and forth. No longer than `longestHold`, since behind a slow server it does play
  /// that part again. Nil: it is where it is.
  ///
  /// Ask at each snapshot. Whoever hears that a viewer has sent it back begins a new watch.
  public mutating func held(at time: Double, now: Double) -> Double? {
    defer { shown = time }
    if let shown, self.time != nil, time < shown - 0.5, shown > edge - reach { heldSince = now }
    guard let heldSince, now - heldSince < Self.longestHold, time < edge - 0.5 else { return nil }
    return edge
  }

  private mutating func begin(_ now: Double) -> Step {
    still.restart(at: now)
    return .nothing
  }
}

/// A line of AVPlayer's `errorLog()`.
public struct ItemLogLine: Sendable {
  let date: Date
  let address: String?
  let code: Int
  let comment: String?

  public init(date: Date?, address: String?, code: Int, comment: String?) {
    (self.date, self.address, self.code, self.comment) = (date ?? .distantPast, address, code, comment)
  }

  /// The last no of a server since then that can hold a film up. What was refused before anything more came is about
  /// another quality.
  ///
  /// `twice`: only where AVPlayer has asked for the same thing again. Then it has no way around it. For a part that it
  /// leaves out or takes in another quality it asks once, writes one line with the address, and goes on. Each further
  /// try is a line without one.
  public static func refusal(in lines: [ItemLogLine], since: Date, twice: Bool) -> FailureMapper.Finding? {
    var nos: [String?: FailureMapper.Finding] = [:]
    for line in lines.reversed().prefix(while: { $0.date >= since }) where line.holdsUp {
      guard let no = FailureMapper.errorLog(code: line.code, comment: line.comment), no.cause == .refused else {
        continue
      }
      if !twice { return no }
      if let later = nos.updateValue(no, forKey: line.address) { return later }
    }
    return nil
  }

  /// AVPlayer has asked for something twice since then in vain, whatever the server has said.
  public static func areInVain(_ lines: [ItemLogLine], since: Date) -> Bool {
    lines.filter { $0.date >= since && FailureMapper.errorLog(code: $0.code, comment: $0.comment) != nil }.count > 1
  }

  /// A line of a subtitle may be missing and nothing stands, and so may the playlist of a quality that nobody plays.
  private var holdsUp: Bool {
    let path = address.flatMap { URLComponents(string: $0)?.path } ?? address ?? ""
    return !["vtt", "webvtt", "m3u8", "m3u"].contains((path as NSString).pathExtension.lowercased())
  }
}

// An address can carry a token.
extension ItemLogLine: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "ItemLogLine(\(code))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}
