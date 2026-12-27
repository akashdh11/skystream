/// AetherEngine opens a film anew for another sound, and for some settings, and it does so where its clock stands. From
/// then until the film plays again that clock says the film's first moment. Asked for the next one meanwhile, the engine
/// would begin the film again. So that waits until the clock is back.
///
/// A seek to where the film is puts it right at once. Without one it would take until the film plays: some seconds on a
/// slow line, and in a pause as long as that lasts.
public struct LateClock: Sendable {
  public enum Step: Sendable { case openAnew, seek, wait }

  private var isSought = false

  public init() {}

  /// Something needs the film opened anew. `time`: what the engine's clock says. `place`: where the film is.
  public mutating func step(time: Double, place: Double) -> Step {
    guard place > time + 1 else {
      isSought = false
      return .openAnew
    }
    defer { isSought = true }
    return isSought ? .wait : .seek
  }
}
