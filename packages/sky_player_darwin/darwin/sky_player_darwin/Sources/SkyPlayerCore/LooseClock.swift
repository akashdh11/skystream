/// The clock of AetherEngine's software route. It starts two seconds after a seek also where nothing has come by then,
/// and it goes on when a server is away and all is played: the film would play on 13 seconds further, without what was
/// meant to be there (measured with 7.85). So the place where it waits is kept here, and the film goes back to it.
public struct LooseClock: Sendable, Equatable {
  /// In seconds. A shorter piece isn't worth a seek.
  private static let shortest = 1.0
  /// So long nothing comes although nobody says that the server is away: then there is nothing more to come.
  private static let patience = 20.0
  private static let mostTries = 2
  /// The engine's reader gives a silent line up by then, and says so itself.
  private static let silence = 2.0..<22
  /// The engine's software route reads 60 seconds ahead.
  private static let readAhead = 70.0

  /// Where the film stands, whatever the clock says. Nil while it plays.
  public private(set) var waitsAt: Double?
  /// What the clock said when the server was last away.
  private var lastAway = 0.0
  private var tries = 0
  private var isOnItsWay = false

  public init() {}

  /// The film goes to `place`, and has nothing there yet.
  public mutating func seeks(to place: Double) {
    self = LooseClock()
    (waitsAt, isOnItsWay) = (place, true)
  }

  /// The engine is through with a seek, and its clock stands at `place`.
  public mutating func landed(at place: Double) {
    guard isOnItsWay else { return }
    (waitsAt, isOnItsWay) = (place, false)
  }

  /// The server keeps its line open and sends nothing. The engine calls that a stall only once its reader gives the line
  /// up, after many seconds, and its clock would run through all of them. `silentFor`: so long nothing has come. `left`:
  /// so much of the film is still ahead. Close to the end all of it may be there, and one track ends before the other. Of a
  /// small film all is there long before.
  public static func isUnheard(isFed: Bool, silentFor: Double, left: Double) -> Bool {
    !isFed && silence.contains(silentFor) && left > readAhead
  }

  /// `isFed`: there is something behind `time` to play. `isStalled`: the engine's reader waits for its server. Answers
  /// where the engine has to go back to, and then `landed` comes next.
  public mutating func look(at time: Double, isFed: Bool, isStalled: Bool) -> Double? {
    guard !isOnItsWay else { return nil }
    guard let place = waitsAt else {
      if isStalled, !isFed { (waitsAt, lastAway, tries) = (time, time, 0) }
      return nil
    }
    if isStalled { lastAway = time }
    if isFed, time > place + Self.shortest, tries < Self.mostTries {
      tries += 1
      isOnItsWay = true
      return place
    }
    if isFed || time > max(place, lastAway) + Self.patience { waitsAt = nil }
    return nil
  }
}
