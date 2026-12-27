import Foundation

/// A film that stands because its server has stopped sending, on a line that is still open. AetherEngine waits 20 s for
/// such a one before it asks again. Where the server answers somebody else meanwhile, only the line is dead, and the film
/// goes on through `FilmRelay`.
public struct SilentLine: Sendable, Equatable {
  /// It has nothing left to play, and it wasn't only a hitch.
  private static let hitch = 0.5
  /// Some servers need seconds before they begin at another place.
  private static let forAJump = 6.0
  /// So long the film stands before a line is dropped that may still come.
  private static let forADoubt = 10.0
  /// Between two questions, in seconds.
  private static let pause = 4.0

  private var standsSince: Double?
  private var askedAt: Double?

  public init() {}

  /// `silentFor`: so long nothing has come, in seconds. `isStanding`: the viewer waits, and nothing is loaded. True: ask
  /// whether the server is there.
  public mutating func look(silentFor: Double, isStanding: Bool, isJump: Bool, now: Double) -> Bool {
    guard isStanding else {
      standsSince = nil
      return false
    }
    let stands = now - (standsSince ?? now)
    standsSince = standsSince ?? now
    // What was silent before a jump says nothing: enough was loaded.
    let isDead = isJump ? min(stands, silentFor) >= Self.forAJump : silentFor >= FilmRelay.patience
    guard isDead, stands >= Self.hitch, askedAt.map({ now - $0 >= Self.pause }) != false else { return false }
    askedAt = now
    return true
  }

  /// Whether another line would help, by what the server has said to the question: nil where it has let us in. `isOurs`:
  /// the engine still has a line there, the silent one. Many servers take one at a time, and refuse the question for it.
  public func mayGoOn(after refusal: FailureMapper.Finding?, isOurs: Bool, isJump: Bool, now: Double) -> Bool {
    guard let refusal else { return true }
    guard isOurs, let status = refusal.failure.httpStatus, FilmRelay.turnsAway.contains(status) else { return false }
    // Behind a jump it may only be slow, and with a 403 the link may have run out for all but the line that we have.
    return !isJump && status != 403 || now - (standsSince ?? now) >= Self.forADoubt
  }
}
