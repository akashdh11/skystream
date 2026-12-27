/// Notices a file that has less than its header promises. AetherEngine doesn't: its reader comes to the end of the
/// file, and the player waits for good, without an error, for a part that will never come. Only a line of the engine's
/// log says so.
public struct CutFile: Sendable {
  /// Two lines of AetherEngine's log.
  public enum Line: Sendable, Equatable {
    /// A reader starts, at the beginning or where the player wants to go on.
    case begins
    /// It found the file's end where it started.
    case findsNothing

    public init?(_ text: String) {
      if text.hasPrefix("[HLSSegmentProducer] init OK") {
        self = .begins
      } else if text.hasPrefix("[HLSSegmentProducer] pump finished: reason=eof packetsRead=0 ") {
        self = .findsNothing
      } else {
        return nil
      }
    }
  }

  /// In seconds. A seek to a part that is there already is over by then.
  public static let patience = 2.0

  /// An error that comes now is the file's, and not the connection's.
  public private(set) var hasFoundNothing = false
  private var since: Double?

  public init() {}

  /// The place, in seconds, that `EndVerdict` should judge by: where the film last moved, and not the `wanted` one, or
  /// a seek into the last tenth would start the next episode. But the last seconds are missing in many a whole file, and
  /// whoever drags there wants the end.
  public static func place(wanted: Double, lastMoved: Double?, length: Double) -> Double {
    wanted >= length - 5 ? wanted : lastMoved ?? 0
  }

  public mutating func hear(_ line: Line) {
    hasFoundNothing = line == .findsNothing
  }

  /// What was found belongs to the place before.
  public mutating func seekBegins() { hasFoundNothing = false }

  /// True: nothing more comes. `isWaiting`: the player wants to go on and can't.
  public mutating func look(isWaiting: Bool, now: Double) -> Bool {
    guard isWaiting, hasFoundNothing else {
      since = nil
      return false
    }
    let since = since ?? now
    self.since = since
    return now - since >= Self.patience
  }
}
