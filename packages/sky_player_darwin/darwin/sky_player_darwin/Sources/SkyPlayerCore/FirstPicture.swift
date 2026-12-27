/// Whether this load's picture is up. AetherEngine says so when AVPlayer's layer changes to "ready". A layer that goes
/// from one film to the next without letting go of its picture never changes, and the engine waits for good: the film
/// plays, and we would say that it loads (seen on a busy Mac, one film after another in the same player). So the
/// layer's own word counts as well, once it has held for a moment.
public struct FirstPicture: Sendable, Equatable {
  private var load: Int?
  private var since: Double?
  private var isHeld = false

  /// AVFoundation takes the picture of the film before away within 0.04 s of the change.
  private static let aMoment = 0.5

  public init() {}

  /// `load`: its number. `engineSays`: of this load. `isReady`: AVPlayer has opened this film. `layerHasOne`: the layer
  /// has a picture, and this film has one to show; asked only where the engine says nothing.
  public mutating func isUp(
    load: Int, engineSays: Bool, isReady: Bool, layerHasOne: @autoclosure () -> Bool, now: Double
  ) -> Bool {
    if load != self.load || !isReady { self = FirstPicture() }
    self.load = load
    if engineSays || isHeld { return true }
    guard isReady, layerHasOne() else {
      since = nil
      return false
    }
    since = since ?? now
    isHeld = now - (since ?? now) >= Self.aMoment
    return isHeld
  }
}
