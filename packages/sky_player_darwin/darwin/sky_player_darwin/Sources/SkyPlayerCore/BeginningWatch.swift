/// A film from a server without ranges begins at its beginning, and nobody can seek in it. AetherEngine hands it to
/// AVPlayer as a playlist that grows, and AVPlayer begins such a one near its end: 4 to 44 seconds into a light film,
/// 1:50 on a busy Mac (measured with 7.85). The engine asks for 0:00 then, but says no to itself while it holds nothing
/// of the film. So nothing shows until the film stands at its beginning, and it is sent there again.
public struct BeginningWatch: Sendable, Equatable {
  /// In seconds. AVPlayer never begins closer to the beginning than one piece of the film.
  private static let closeBy = 1.0
  private static let rest = 0.1
  private static let patience = 5.0

  /// The film is at its beginning, or can't be brought there.
  public private(set) var isThere = false
  /// It has played from there, so nothing can move it any more. While it stands, AVPlayer may still say 0:00 and begin
  /// elsewhere.
  private var isOver = false
  /// When it had surely not begun.
  private var stood: Double?
  private var firstAsked: Double?
  private var lastAsked: Double?
  private var isOnItsWay = false

  public init() {}

  /// Whether a film that should begin at `place`, in seconds, begins elsewhere if it begins at its beginning.
  public static func isMissed(_ place: Double?) -> Bool { place ?? 0 > closeBy }

  /// It is told to play now.
  public mutating func starts(now: Double) {
    stood = now
    // However long it has stood at its beginning, that was no try.
    if isThere { firstAsked = nil }
  }

  /// `isOpen`: `place` is this film's, by AVPlayer's own clock. `now` in seconds. True: the engine has to seek to 0:00
  /// now, and then `returned` comes next.
  public mutating func look(
    at place: Double, isOpen: Bool, isPlaying: Bool, isSeeking: Bool, rate: Double, now: Double
  ) -> Bool {
    guard !isOver else { return false }
    if let firstAsked, now - firstAsked > Self.patience {
      (isThere, isOver) = (true, true)
      return false
    }
    guard isOpen, !isSeeking, !isOnItsWay else {
      stood = now
      return false
    }
    let mayHavePlayed = isPlaying ? (now - (stood ?? now)) * max(rate, 1) : 0
    if !isPlaying { stood = now }
    isThere = place <= mayHavePlayed + Self.closeBy
    isOver = isThere && isPlaying
    guard !isThere else { return false }
    if let lastAsked, now - lastAsked < Self.rest { return false }
    (firstAsked, lastAsked) = (firstAsked ?? now, now)
    isOnItsWay = true
    return true
  }

  /// The engine is through with the seek, or has said no.
  public mutating func returned() { isOnItsWay = false }
}
