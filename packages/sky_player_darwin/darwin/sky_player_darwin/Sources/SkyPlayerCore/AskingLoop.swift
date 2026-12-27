/// Notices AetherEngine's reader where it asks for one place in a film over and over, without a pause.
///
/// It does that behind the last byte of a file whose server says that it is longer. Each answer brings the 4 KB that the
/// reader has already and compares, then the line ends, and the reader takes that for a file that goes on: hundreds of
/// requests a second with 7.85, and a server may shut us out for them. Its other tries it all names in the log, for
/// before those it waits. While it still has some of the film in hand it names these too and waits for none of them, so
/// more than its waits leave room for is a loop as well.
public struct AskingLoop: Sendable {
  /// What the engine's log says about the reader that plays.
  public enum Line: Sendable, Equatable {
    /// It asks for the film from the byte `place` on.
    case asks(place: Int64, reader: String)
    /// It lets some time go by before it asks again, or says so.
    case waits

    public init?(_ text: String) {
      let start = "[AVIOReader] pump "
      guard text.hasPrefix(start) else { return nil }
      if text.hasPrefix(start + "conn start ") {
        guard let place = Self.word(after: " offset=", in: text).flatMap({ Int64($0) }),
          let reader = Self.word(after: " reader=", in: text)
        else { return nil }
        self = .asks(place: place, reader: String(reader))
      } else if text.contains("reconnecting") || text.contains(" replacing a faulted connection ") {
        self = .waits
      } else {
        return nil
      }
    }

    private static func word(after name: String, in text: String) -> Substring? {
      text.range(of: name).map { text[$0.upperBound...].prefix { $0 != " " } }
    }
  }

  /// So often without a word of waiting in between, or so often at all, within so many seconds. Its waits are 1, 2, 4 and
  /// 8 seconds long.
  private static let mostInARow = 5
  private static let most = 8
  private static let span = 10.0

  private var last: Line?
  /// When it has asked for this place, and whether it said before that it waits.
  private var asks: [(at: Double, isPaced: Bool)] = []
  private var hasWaited = false
  private var isCaught = false

  public init() {}

  /// True once for a loop.
  public mutating func hear(_ line: Line, now: Double) -> Bool {
    guard line != .waits else {
      hasWaited = true
      return false
    }
    if line != last { (last, asks, isCaught) = (line, [], false) }
    guard !isCaught else { return false }
    asks = asks.filter { now - $0.at < Self.span } + [(now, hasWaited)]
    hasWaited = false
    let inARow = asks.count - (asks.lastIndex { $0.isPaced } ?? 0)
    isCaught = inARow >= Self.mostInARow || asks.count >= Self.most
    return isCaught
  }
}
