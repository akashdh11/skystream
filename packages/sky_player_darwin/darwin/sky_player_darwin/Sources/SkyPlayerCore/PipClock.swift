/// What a picture-in-picture window shows of the time, for a film on mpv.
///
/// The window counts by the clock of the picture layer, and that one is mpv's own: it runs on at one second a second,
/// whatever the film does. So the film begins, for the window, at (that clock − the place). Wherever the two drift
/// apart, after a seek, a stall or at another speed, the window has to ask again. In a pause it holds the place that it
/// was told last.
public struct PipClock: Equatable, Sendable {
  /// A tenth of a second more or less nobody sees on a bar of that size.
  static let tolerance = 0.25

  /// In seconds, on the layer's clock. Nil: no length, as for a channel.
  public private(set) var film: (start: Double, length: Double)?
  public private(set) var isPaused = true
  private var place = 0.0

  public init() {}

  /// How things stand now. `clock`: the layer's, nil while mpv hasn't given it one. True: the window has to ask again.
  public mutating func take(_ shown: SkySnapshot, clock: Double?) -> Bool {
    let old = self
    isPaused = shown.paused
    let length = Double(shown.durationMs) / 1000
    guard let clock, length > 0, !shown.isLive else {
      film = nil
      return self != old
    }
    let place = min(max(Double(shown.positionMs) / 1000, 0), length)
    if let film, film.length == length, isPaused == old.isPaused {
      let seen = isPaused ? self.place : clock - film.start
      if abs(seen - place) <= Self.tolerance { return false }
    }
    self.place = place
    film = (clock - place, length)
    return true
  }

  public static func == (one: PipClock, other: PipClock) -> Bool {
    one.film?.start == other.film?.start && one.film?.length == other.film?.length && one.isPaused == other.isPaused
      && one.place == other.place
  }
}
