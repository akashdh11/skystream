/// How long a paused film is asked for the line at its place. AVPlayer mostly keeps it to itself in a pause, and tells it
/// only when it is asked: not before it has loaded the place, and never where no line belongs. So both have an end, or
/// something would run for as long as the pause lasts.
public struct LineQuestions: Sendable, Equatable {
  /// Between two looks, in seconds.
  public static let period = 0.25
  private var asks = 4
  /// A place that hasn't come after 15 s may never come.
  private var looks = 60

  public init() {}

  public var isOver: Bool { asks == 0 || looks == 0 }

  /// At each look. True: ask now.
  public mutating func look(isLoaded: Bool) -> Bool {
    guard !isOver else { return false }
    looks -= 1
    if isLoaded { asks -= 1 }
    return isLoaded
  }
}
