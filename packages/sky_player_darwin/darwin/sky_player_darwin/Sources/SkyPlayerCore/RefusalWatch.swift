import Foundation

/// A server that refuses a film in the middle, with a 401 or a 403, and has sent it until now. Many do so for less than a
/// minute, because the line has asked too often. AetherEngine's reader asks three times in four seconds and lets go of
/// the source ten seconds later, unless it is told that the headers are new. Then it begins again at its place, and what
/// is loaded plays on.
///
/// While that plays nobody waits, and the server gets three quarters of a minute: the engine begins again three times.
/// Where the picture stands it is asked once more and no longer: the link may have run out, and only the app can get a
/// new one.
public struct RefusalWatch: Sendable, Equatable {
  public enum Step: Sendable, Equatable {
    case nothing
    /// Tell the engine to begin again.
    case askAgain
    /// The viewer waits for what isn't there, and the server has refused it twice.
    case giveUp
  }

  /// The three questions of the reader's take not quite so long.
  private static let questions = 4.0
  /// And so long the engine waits for new headers behind them.
  private static let grace = 10.0
  /// So often it begins again before a new part has come. A fourth word would end the film at once
  /// (`credentialReviveGate`), and without one the engine waits its ten seconds.
  private static let mostRounds = 3

  /// The first refusal of this round. Nil: none, or it was let in since.
  private var refusedAt: Double?
  /// How often the engine has begun again.
  private var rounds = 0
  /// It has just been told to, and nobody has refused it since.
  private var hasAsked = false
  /// Since when the picture stands without a break. Each jump makes it stand for a moment, also one within what is loaded.
  private var standsSince: Double?
  /// Where what is loaded ended then.
  private var bufferEnd = 0.0

  public init() {}

  /// Somebody has to look now and then.
  public var isOn: Bool { refusedAt != nil }

  /// The first refusal of a round.
  public mutating func refused(bufferEnd: Double, now: Double) {
    if refusedAt != nil, bufferEnd > self.bufferEnd + 1 { rounds = 0 }
    (refusedAt, self.bufferEnd, hasAsked) = (now, bufferEnd, false)
  }

  /// `isStanding`: the film should play and can't, or is on its way to a place that isn't loaded.
  public mutating func look(bufferEnd: Double, isStanding: Bool, now: Double) -> Step {
    guard let refusedAt else { return .nothing }
    standsSince = isStanding ? standsSince ?? now : nil
    let since = now - refusedAt
    if hasAsked {
      // Nobody has refused it again since, for longer than the next questions take.
      if since > 2 * Self.grace { self = RefusalWatch() }
      return .nothing
    }
    if isStanding, rounds > 0 {
      let stands = now - (standsSince ?? now)
      guard min(since, stands) >= Self.questions, bufferEnd <= self.bufferEnd else { return .nothing }
      self = RefusalWatch()
      return .giveUp
    }
    // What the reader had in hand still comes, and says nothing about the server.
    self.bufferEnd = max(self.bufferEnd, bufferEnd)
    guard rounds < Self.mostRounds, since >= (isStanding ? Self.questions + 1 : Self.grace - 1) else { return .nothing }
    hasAsked = true
    rounds += 1
    return .askAgain
  }
}
