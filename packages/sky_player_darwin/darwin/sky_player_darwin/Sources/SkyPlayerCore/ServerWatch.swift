import Foundation

/// Asks the server of a film in one file itself, for its first bytes, while AetherEngine's reader has lost it. The engine
/// says only that it is in trouble, and two things it finds out late:
///
/// - The film is gone, with a 404, a 410 or a web page in its place. Of a 401 and a 403 the engine tells, of these it
///   doesn't, and its reader asks eight times in half a minute.
/// - The server is there again. After a quarter of a minute the reader asks only every eight seconds.
///
/// While the viewer waits both count. While what is loaded plays only the first does: the app has that long to find
/// another link. A server that says something else is left alone after that. It may be the one that wants to be asked
/// less.
public struct ServerWatch: Sendable, Equatable {
  public enum Answer: Sendable, Equatable {
    case gone, page, away, there, other
    /// Nothing came for many seconds. It may be away, or only slow, and then the reader's own question is on its way.
    case silent
  }

  /// What is to be done about the film.
  public enum Step: Sendable, Equatable {
    case nothing
    /// The app hears that the link is gone, and nothing else changes.
    case tell
    case giveUp
    /// Open it again at its place.
    case openAgain
  }

  /// A jump that lands, and a line that is there again at once, need no question.
  private static let patience = 0.5
  private static let pace = 2.0
  /// The reader asks after 1, 3 and 7 seconds. Before the last of them it has the film sooner than a new load would.
  private static let readersPatience = 7.0
  /// While what is loaded plays the reader finds most servers again by itself.
  private static let patienceInPlay = 4.0
  private static let paceInPlay = 8.0

  private var troubleSince: Double?
  /// Since when the viewer waits for a reader in trouble.
  private var since: Double?
  private var askedAt: Double?
  private var last: Answer?
  private var wasLost = false
  private var isAnswered = false
  /// How often in a row it has said that the film is gone.
  private var noes = 0
  private var isTold = false
  /// Somebody would hear it.
  private var isWanted = false
  /// The last question was asked while the film played, and whether that has been answered for good.
  private var isInPlay = false
  private var isAnsweredInPlay = false
  /// The server was there all the time, and has only hung up on the reader.
  public private(set) var isThere = false

  public init() {}

  /// `isInTrouble`: the engine's reader has lost its source. `isStanding`: the film should play and can't, or is on its way
  /// to a place that isn't loaded. `wantsPlay`: it isn't paused, so if it doesn't stand, what is loaded plays. True: ask now.
  public mutating func look(isInTrouble: Bool, isStanding: Bool, wantsPlay: Bool, now: Double) -> Bool {
    guard isInTrouble else {
      let askedAt = askedAt
      self = ServerWatch()
      self.askedAt = askedAt
      return false
    }
    let begun = troubleSince ?? now
    troubleSince = begun
    since = isStanding ? since ?? now : nil
    isWanted = wantsPlay
    let rest = now - (askedAt ?? -.infinity)
    let isDue =
      if let since {
        !isAnswered && now - since >= Self.patience && rest >= Self.pace
      } else {
        wantsPlay && !isTold && !isAnsweredInPlay && now - begun >= Self.patienceInPlay && rest >= Self.paceInPlay
      }
    guard isDue else { return false }
    (askedAt, isInPlay) = (now, since == nil)
    return true
  }

  /// The answer to that. Nobody may wait any more by now: `look` first.
  public mutating func hears(_ answer: Answer, now: Double) -> Step {
    if answer == .gone || answer == .page { return hearsANo(answer) }
    noes = 0
    if isInPlay {
      isAnsweredInPlay = answer == .there || answer == .other
      return .nothing
    }
    let before = last
    last = answer
    switch answer {
    case .away, .silent: wasLost = true
    case .other: isAnswered = true
    // That asks again by itself.
    case .there where !wasLost: (isAnswered, isThere) = (true, true)
    case .there:
      if since != nil, before != .silent, now - (troubleSince ?? now) >= Self.readersPatience { return .openAgain }
    case .gone, .page: break
    }
    return .nothing
  }

  /// Something in front of a server that has just begun may say so too, for a moment, and rather with a page.
  private mutating func hearsANo(_ answer: Answer) -> Step {
    (last, noes) = (answer, noes + 1)
    if since != nil, noes >= (answer == .gone ? 2 : 3) { return .giveUp }
    // The reader has its film again, or nobody listens: who goes on then hears of it at the next question.
    guard isWanted, !isTold else { return .nothing }
    isTold = true
    return .tell
  }
}

extension ServerWatch.Answer {
  /// What `SkyFetcher.refusal` has found, after so many `seconds`.
  public init(_ finding: FailureMapper.Finding?, after seconds: Double) {
    guard let finding else {
      self = .there
      return
    }
    switch finding.failure.httpStatus {
    case _ where finding == FailureMapper.pageInstead: self = .page
    case 404, 410: self = .gone
    case nil where finding.cause == .connection: self = seconds < 5 ? .away : .silent
    default: self = .other
    }
  }
}
