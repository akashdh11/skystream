/// Whether a stream in one file, whose server doesn't say how large it is, is a film.
///
/// An engine takes it for a channel: it keeps the last minute, loses the viewer's place where more than that has come,
/// and asks the server again at the end, where the film begins anew. But a film comes as fast as the line goes, and a
/// channel no faster than it plays, behind what its server has kept. That comes with every answer, so each may bring it.
public struct EndlessFile: Equatable, Sendable {
  /// From where on it is counted: a place on the engine's clock, and how often the server had been asked by then.
  private struct Mark: Equatable, Sendable {
    var place: Double
    var answers: Int
    var at: Double
  }

  private let answers: Int
  private let askedAt: Double
  private var first: Mark?

  /// So many seconds ahead of the time no channel is with one answer. Most keep ten, and some thirty.
  private static let kept = 45.0
  /// Another engine begins it at its start. Whoever has seen more than this doesn't want to go back there.
  private static let longest = 120.0

  /// The server is asked now. `answers`: how often anybody was asked again before, for whatever film.
  public init(answers: Int, now: Double) { (self.answers, askedAt) = (answers, now) }

  /// `window`: what the engine has of it, on its clock. In doubt it is a channel.
  public mutating func isAFilm(window: ClosedRange<Double>?, answers: Int, now: Double) -> Bool {
    guard let window, now - askedAt <= Self.longest else { return false }
    // Behind a second answer nobody knows how much the first one had.
    let isTheFirst = answers == self.answers
    let first =
      first
      ?? Mark(
        place: isTheFirst ? window.lowerBound : window.upperBound, answers: answers, at: isTheFirst ? askedAt : now)
    self.first = first
    let gained = window.upperBound - first.place - (now - first.at)
    return gained / Double(answers - first.answers + 1) > Self.kept
  }
}
