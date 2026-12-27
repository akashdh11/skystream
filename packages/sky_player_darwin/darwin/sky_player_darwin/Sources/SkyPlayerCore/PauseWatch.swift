import Foundation

/// What it means that AetherEngine stands where it should play, or plays where it should stand: somebody else has
/// pressed the button, or the film was dragged to its last picture.
public struct PauseWatch: Sendable {
  public enum Finding: Sendable, Equatable {
    case nothing
    /// It may be a late word about the call before. Look again after `patience`.
    case askAgain
    /// A call, headphones pulled out, the button of a picture-in-picture window.
    case somebodyElse
    /// The engine parks the film there and never says that it has ended.
    case atTheEnd
  }

  /// In seconds.
  public static let patience = 0.25

  private var since: Double?

  public init() {}

  /// As the engine counts it (`endOfMediaEpsilonSeconds`): told to play there, it starts the film again from 0:00.
  public static func isAtTheEnd(_ place: Double, of length: Double) -> Bool {
    length > 0 && place >= length - 0.5
  }

  /// `place` and `length` in seconds. Don't ask while a load or a seek is under way.
  public mutating func look(
    wantsPlay: Bool, enginePlays: Bool, place: Double, length: Double, now: Double
  ) -> Finding {
    guard wantsPlay != enginePlays else {
      since = nil
      return .nothing
    }
    if wantsPlay, Self.isAtTheEnd(place, of: length) { return .atTheEnd }
    let since = since ?? now
    self.since = since
    guard now - since >= Self.patience else { return .askAgain }
    self.since = nil
    return .somebodyElse
  }
}
