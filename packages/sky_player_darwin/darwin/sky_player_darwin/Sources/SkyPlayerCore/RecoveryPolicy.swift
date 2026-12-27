import Foundation

/// Whether and when to try again, and when a failure counts: the same rules for every engine. One of these for each
/// open. What is wrong comes from `FailureMapper`, `MpvBreak` and `StandstillWatch`.
///
/// Before the first picture a lost connection gets one more try, then the app takes the next mirror. After it the
/// picture may stand still for a minute.
public struct RecoveryPolicy: Sendable, Equatable {
  public enum Step: Sendable, Equatable {
    case nothing
    /// The app hears of the trouble: `Failed` with `recoverable`. It shows that until the picture moves again, so it
    /// hears of it once more if the picture stops again.
    case tell(SkyFailure)
    /// A new load with our own position, wish to play and picks. An engine's own reload knows none of them.
    case tryAgain
    /// It counts: `Failed`, and this open is over.
    case giveUp(SkyFailure)
    /// The engine says nothing, and it is lost all the same. As if it had failed: the other one may play it.
    case fail(FailureMapper.Finding)
  }

  /// From a failure until ten seconds have played.
  private struct Outage: Sendable, Equatable {
    /// What was wrong last. Its failure is the final one.
    var last: FailureMapper.Finding
    var tries = 0
    /// How often a part was refused in a row, and when that began.
    var refusals = 0
    var refusedAt = 0.0
    /// How often the server has forbidden the film.
    var bans = 0
    /// The last try.
    var triedAt = 0.0
    /// The first failure since nobody waits.
    var pausedAt: Double?
    var notice = Notice.none
    /// The last that the app has heard is that the link is gone, or that the server forbids the film. Otherwise that is
    /// news to it whatever it shows: only for this it fetches a new link.
    var isKnownBan = false
  }
  /// What the app shows of an outage: nothing yet, that we try again, or nothing any more since the picture has moved.
  private enum Notice: Sendable { case none, shown, gone }

  private let isTorrent: Bool
  /// It comes in parts that a playlist names, each a file of its own.
  private let hasParts: Bool
  private var outage: Outage?
  /// When the next try is due. Infinite: as soon as somebody plays on.
  private var due: Double?
  private var isOver = false

  /// Notices that the app was away.
  private var presence = RunningClock()
  private var isWaitedFor = false
  /// Before the first picture: since something new has come. After it: how long the picture has stood still.
  private var waited = RunningClock()
  private var standing = RunningClock()
  private var wasSeeking = false
  private var position = 0.0
  private var bufferEnd = 0.0
  private var bytes: Int64 = 0

  /// How long the engine has played without the picture that it should show, and where and on which route it was last.
  private var unseen = RunningClock()
  private var unseenAt: Double?
  private var route: SkyRoute?

  private var played = RunningClock()
  /// How far a live stream was known, and how far it has to get before playing says that all is well.
  private var farthest = 0.0
  private var mark: Double?

  public init(isTorrent: Bool = false, hasParts: Bool = false) {
    (self.isTorrent, self.hasParts) = (isTorrent, hasParts)
  }

  /// For `StateMapper`: an engine's error isn't the end yet.
  public var isTrying: Bool { outage != nil }

  /// A server has answered, and said no.
  public var wasTurnedAway: Bool { outage?.last.failure.httpStatus != nil }

  /// The last load has failed, and until the next one there is nothing to watch.
  public var isBetweenTries: Bool { due != nil }

  /// After a picture: so many seconds whoever asks a server before a try may wait for its answer. The last ten of the
  /// minute are for a try without that, since a server may answer the engine and nobody else.
  public var timeToAsk: Double { max(longestWait - 10 - (outage == nil ? 0 : waited.seconds), 0) }

  /// When the next try is due. In a pause this is the only moment for which a timer is needed. Nil between two tries:
  /// it waits for the viewer, and tries when `look` hears that they play on.
  public var nextLook: Double? { due.flatMap { $0.isFinite ? $0 : nil } }

  /// Another engine goes on with a live stream, by a clock of its own.
  public mutating func clockIsNew() { (farthest, mark) = (0, nil) }

  /// Something went wrong. `route`: nil while AetherEngine has picked none. Whoever can play the source on another route
  /// asks this only afterwards.
  public mutating func failed(
    _ finding: FailureMapper.Finding, on route: SkyRoute?, reading: SkyReading, now: Double
  ) -> Step {
    guard !isOver else { return .nothing }
    notice(reading, now)
    var last = finding
    last.failure.recoverable = false
    // The film has played, so its format isn't the reason: the connection broke again while the file opened.
    if let before = outage?.last, before.cause == .connection, reading.hasBeenReady, cannotBeOpened(finding) {
      last = before
    }
    // With a try planned already this is the old load's second word.
    let isHopeful = finding.failure.recoverable || last.cause == .connection
    if due != nil, isHopeful { return .nothing }

    outage = outage ?? Outage(last: last)
    outage?.last = last
    played.restart(at: now)
    mark = nil
    // The engine is at it by itself. Only the minute runs.
    if finding.failure.recoverable { return tell(reading, isNews: true) }

    guard let wait = wait(for: last, on: route, reading, now) else { return giveUp(last.failure) }
    due = now + wait
    // The app looks for a new link from the first refusal on. Many servers say 403 of a part that they don't have, and a
    // channel may have the next one: that is tried first.
    if wait > 0 || last.isForbidden && !(isGrowing(reading) && outage?.bans == 1) {
      let word = tell(reading, isNews: true)
      if word != .nothing || wait > 0 { return word }
    }
    return tryAgain(now)
  }

  private mutating func tryAgain(_ now: Double) -> Step {
    due = nil
    outage?.triedAt = now
    return .tryAgain
  }

  /// At each tick, and at `nextLook`.
  public mutating func look(at reading: SkyReading, now: Double) -> Step {
    guard !isOver else { return .nothing }
    notice(reading, now)
    let limit = isTorrent || reading.hasBeenReady ? longestWait : 30
    if waited.has(limit) { return giveUp(outage?.last.failure ?? FailureMapper.silence(Int(limit)).failure) }
    if unseen.has(Self.longestUnseen) {
      unseen.restart()
      return .fail(FailureMapper.noPicture)
    }
    if let due, now >= due - 0.001 {
      played.restart(at: now)
      mark = nil
      return tryAgain(now)
    }
    return tell(reading, isNews: false)
  }

  /// So long the picture may stand still.
  private var longestWait: Double { isTorrent ? 180 : 60 }

  private func cannotBeOpened(_ finding: FailureMapper.Finding) -> Bool {
    finding.failure.kind == .source && (finding.cause == .lasting || finding.cause == .unknownFormat)
  }

  // MARK: when to try

  /// The picture stands by then.
  private static let waits = [0.0, 1, 2]
  /// A server that has said by itself that it is in trouble.
  private static let waitsForAServer = [1.0, 2, 4, 8]
  /// A try is a whole new load, and a pause can last a night.
  private static let longestPause = 600.0

  /// Nil: it counts.
  private mutating func wait(
    for finding: FailureMapper.Finding, on route: SkyRoute?, _ reading: SkyReading, _ now: Double
  ) -> Double? {
    // TorrServer answers only once others have sent something.
    let triesOn = reading.hasBeenReady || isTorrent
    if finding.isForbidden { return reading.hasBeenReady ? waitAtTheDoor(reading, now) : nil }
    switch finding.cause {
    case .connection:
      let tries = outage?.tries ?? 0
      outage?.tries += 1
      if !triesOn { return tries > 0 ? nil : finding.retryAfter.map { $0 > 5 ? 1 : max($0, 1) } ?? 1 }
      if !reading.wantsPlay {
        // Who drags the bar in a pause waits for the picture there.
        if reading.isSeeking, tries == 0 { return 0 }
        let since = outage?.pausedAt ?? now
        outage?.pausedAt = since
        return now - since < Self.longestPause ? 10 : .infinity
      }
      if !reading.hasNetwork { return 2 }
      let waits = finding.failure.httpStatus != nil ? Self.waitsForAServer : Self.waits
      return max(waits[min(tries, waits.count - 1)], min(finding.retryAfter ?? 0, 30))
    case .refused where triesOn && (route == .mpv && hasParts || route == .aetherBypass && isGrowing(reading)):
      // AetherEngine's reader has asked again by itself, and so has AVPlayer. mpv's hasn't: three times within five
      // seconds. What still grows gets them from AVPlayer too: a segment that is refused now may be there a moment later.
      let refusals = outage?.refusals ?? 0
      if refusals == 0 { outage?.refusedAt = now }
      outage?.refusals += 1
      return refusals < 3 ? max((outage?.refusedAt ?? now) + 2 * Double(refusals) - now, 0) : nil
    default: return nil
    }
  }

  private func isGrowing(_ reading: SkyReading) -> Bool { hasParts && (reading.isLive || reading.isUnfinished) }

  /// Many servers say 403 for less than a minute to a line that has asked too often. The link may have run out as well,
  /// and then only the app can help. Until one of the two is over the server is asked now and then, and never in a pause.
  private mutating func waitAtTheDoor(_ reading: SkyReading, _ now: Double) -> Double {
    let bans = outage?.bans ?? 0
    outage?.bans += 1
    if !reading.wantsPlay { return reading.isSeeking && bans == 0 ? 0 : .infinity }
    if !reading.hasNetwork { return 2 }
    guard bans > 0 else { return 0 }
    return max((outage?.triedAt ?? now) + (waited.has(19.9) ? 10 : 5) - now, 0)
  }

  /// `isNews`: something has just gone wrong.
  private mutating func tell(_ reading: SkyReading, isNews: Bool) -> Step {
    let isBan = outage?.last.failure.kind == .expired
    let isNewBan = isNews && isBan && outage?.isKnownBan == false
    guard var failure = outage?.last.failure, let notice = outage?.notice, notice != .shown || isNewBan,
      reading.hasBeenReady, reading.wantsPlay, !reading.isPlaying || isNewBan,
      // A picture that was back and stops may only be on its way to another place: people go back a few seconds then.
      // One that came up in a pause needs a moment to begin.
      isNews || notice == .none && !reading.pictureIsUp || standing.has(2)
    else { return .nothing }
    outage?.notice = .shown
    outage?.isKnownBan = isBan
    // As long as it is tried again nobody knows whether that is the last word.
    if failure.kind == .wholeFileOnly { failure = FailureMapper.lostConnection.failure }
    failure.recoverable = true
    return .tell(failure)
  }

  private mutating func giveUp(_ failure: SkyFailure) -> Step {
    isOver = true
    outage = nil
    due = nil
    return .giveUp(failure)
  }

  // MARK: how long it has been

  /// Of a channel AetherEngine finds out by itself that AVPlayer shows nothing, after four seconds at the latest, and
  /// goes another way.
  private static let longestUnseen = 12.0

  private mutating func noticeThePicture(_ reading: SkyReading, _ now: Double) {
    if reading.unseenAt == nil || reading.isSeeking || reading.shown.route != route {
      unseen.restart(at: now)
    } else if reading.unseenAt == unseenAt {
      unseen.rest(at: now)
    } else {
      unseen.tick(now)
    }
    (unseenAt, route) = (reading.unseenAt, reading.shown.route)
  }

  private mutating func notice(_ reading: SkyReading, _ now: Double) {
    noticeThePicture(reading, now)
    if reading.wantsPlay {
      outage?.pausedAt = nil
      if due == .infinity { due = now }
    } else if reading.isSeeking, !wasSeeking {
      // Somebody is there after all. A try that was planned is made now, and is the one that `wait` makes at once.
      outage?.tries = due == nil ? 0 : 1
      outage?.pausedAt = nil
      if due != nil { due = now }
    }
    wasSeeking = reading.isSeeking
    let wasAway = presence.tick(now)
    let isOpening = !reading.hasBeenReady
    let isWaited = isOpening && !isTorrent || reading.wantsPlay && reading.hasNetwork
    if isWaited, wasAway || !isWaitedFor {
      // Somebody waits again: a whole minute, the first tries, and one of them at once.
      waited.restart(at: now)
      played.restart(at: now)
      outage?.tries = 0
      outage?.refusals = 0
      if due != nil { due = now }
    } else if !isWaited, isWaitedFor, due != nil {
      due = now + (reading.wantsPlay ? 2 : outage?.last.isForbidden == true ? .infinity : 10)
    }
    isWaitedFor = isWaited

    // An engine may say that it plays, and its picture is frozen.
    let isMoving = reading.isPlaying && reading.position != position
    position = reading.position
    if isMoving {
      standing.restart(at: now)
      if outage?.notice == .shown { outage?.notice = .gone }
    } else if reading.wantsPlay {
      standing.tick(now)
    } else {
      standing.restart(at: now)
    }
    let hasCome = reading.bufferEnd > bufferEnd || reading.bytes > bytes
    // Each try asks for the same first bytes again. While it opens, only more than ever is news.
    bufferEnd = isOpening ? max(bufferEnd, reading.bufferEnd) : reading.bufferEnd
    bytes = isOpening ? max(bytes, reading.bytes) : reading.bytes

    if !isWaited {
      waited.restart(at: now)
    } else if isMoving, outage != nil {
      waited.rest(at: now)
    } else if isMoving || hasCome && (isOpening || outage == nil) {
      waited.restart(at: now)
    } else {
      waited.tick(now)
    }
    noticePlaying(reading, isMoving: isMoving, now)
  }

  /// Ten seconds end an outage. A buffer that plays on proves nothing, and neither does a server that hands out the
  /// last segments of a dead channel with every load: something new has to come behind them.
  private mutating func noticePlaying(_ reading: SkyReading, isMoving: Bool, _ now: Double) {
    let end = reading.window?.upperBound ?? reading.bufferEnd
    // While a load opens, the window is still the one from before it.
    if reading.pictureIsUp { farthest = max(farthest, end) }
    if mark == nil, reading.pictureIsUp {
      // Without a window nobody says where the old ones end. A load begins three segments before the edge.
      mark = !reading.isLive ? end : reading.window == nil ? farthest + 30 : farthest
    }
    // Whoever goes back in a film takes the buffer's end back, and what comes behind it there is new as well.
    if !reading.isLive, let mark, end < mark { self.mark = end }
    guard reading.isPlaying, let mark, end > mark else { return played.restart(at: now) }
    guard isMoving else { return played.rest(at: now) }
    played.tick(now)
    if played.has(10), outage != nil, due == nil {
      outage = nil
      waited.restart(at: now)
    }
  }
}

extension FailureMapper {
  /// The sound plays, and the picture can't be shown.
  public static let noPicture = Finding(
    failure: SkyFailure(kind: .decoder, message: "Sound without its picture"), cause: .lasting)
}
