import Foundation

/// When the fonts of a film are asked for beside the film's own request, see `MatroskaFonts`. A server that takes one
/// connection at a time says no to that. Later it may let us in: it has sent all of the film, or counts anew.
///
/// The film comes first. Nobody asks while little of it is loaded, and where its own line breaks right behind a question
/// that was the last one.
public struct FontAsking: Sendable, Equatable {
  public enum Step: Sendable, Equatable {
    /// Look again in so many seconds.
    case wait(Double)
    case ask
    /// The film has lost its server while they come, and needs the line for itself.
    case letGo
  }

  /// So much of the film has to be loaded ahead, in seconds.
  private static let enough = 10.0
  /// So long the first question waits for that. Where it isn't there by then it won't be.
  private static let patience = 8.0
  /// A film that loses its server so soon behind a question has lost it to that.
  private static let harm = 10.0
  /// A line that is there again at once was no loss.
  private static let blink = 0.5
  private static let pace = 0.5
  private static let slowPace = 3.0

  /// How long nobody asks behind each no. After the last one it is asked only once more, with all of the film loaded.
  private let pauses: [Double]
  private var begunAt: Double?
  private var askedAt: Double?
  private var troubleSince: Double?
  private var isAsking = false
  private var noes = 0
  private var next = 0.0
  /// Before that the server doesn't want to be asked at all.
  private var allowedAt = 0.0
  /// It was asked with all of the film loaded. The film's own request is over then, and nothing gets better.
  private var isLast = false
  public private(set) var isOver = false

  public init(pauses: [Double] = [20, 60, 180, 600]) { self.pauses = pauses }

  /// `ahead`: how much is loaded, in seconds, and `isAllThere`: up to the film's end. `isInTrouble`: the film has lost its
  /// server, or is refused.
  public mutating func look(ahead: Double, isAllThere: Bool, isInTrouble: Bool, now: Double) -> Step {
    troubleSince = isInTrouble ? troubleSince ?? now : nil
    if let askedAt, let troubleSince, now - troubleSince >= Self.blink {
      isOver = isOver || troubleSince - askedAt < Self.harm
      if isAsking {
        hears(.refused(after: nil), now: now)
        return .letGo
      }
    }
    let isNear = noes == 0 || isAsking || askedAt.map { now - $0 < Self.harm + Self.blink } == true
    let rest = Step.wait(isNear ? Self.pace : Self.slowPace)
    guard !isOver, !isAsking, !isInTrouble else { return rest }
    let begunAt = begunAt ?? now
    self.begunAt = begunAt
    let isFed = ahead >= Self.enough || isAllThere
    let isDue =
      noes == 0
      ? isFed || now - begunAt >= Self.patience
      : now >= allowedAt && isFed && (now >= next || isAllThere && !isLast)
    guard isDue else { return rest }
    (isAsking, askedAt, isLast) = (true, now, isLast || isAllThere)
    return .ask
  }

  /// What came of the question.
  public mutating func hears(_ found: MatroskaFonts.Found, now: Double) {
    isAsking = false
    guard case .refused(let wait) = found, noes < pauses.count || !isLast else {
      isOver = true
      return
    }
    allowedAt = now + (wait ?? 0)
    next = noes < pauses.count ? max(allowedAt, now + pauses[noes]) : .infinity
    noes += 1
  }
}
