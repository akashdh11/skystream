import Foundation

/// Finds the place where mpv's film breaks off, which mpv itself doesn't notice: its reader passes over what it can't
/// get, all the rest of a film within a tenth of a second, and mpv calls that the end.
///
/// The first line about it marks the place where the buffer ended. The buffer plays up to there, and there `look` says
/// `over`: the shell asks `EndVerdict`, and `RecoveryPolicy` when that calls it broken. One of these for each open.
public struct MpvBreak: Sendable, Equatable {
  public enum Step: Sendable, Equatable {
    case nothing
    /// The film stops here: an end if `why` is nil, else a break. mpv has nothing more to give in this load.
    case over(at: Double, why: FailureMapper.Finding?)
    /// Only one fragment is missing and reading went on, but the picture stands before the hole. An exact seek there
    /// takes mpv over it, out of its buffer.
    case skip(to: Double)
    case failed(FailureMapper.Finding)
  }

  private struct Mark: Sendable, Equatable {
    var place: Double
    var why: FailureMapper.Finding
    /// mpv hadn't said yet how far its buffer goes: it is somewhere behind `place`.
    var isGuess: Bool
    /// How many fragments are missing from there on.
    var fragments = 1
    /// Since when something is missing there. Nil: the reader only has trouble, and may still get what it wants.
    var lostAt: Double?
    /// The server still said no two seconds later. Else only this one fragment may be missing.
    var isRefusedForGood = false
    var isLoss: Bool { lostAt != nil }
  }
  private struct Cut: Sendable, Equatable { var place, since: Double }
  private struct End: Sendable, Equatable { var error: Int?, since: Double }
  private struct Look: Sendable, Equatable { var position, bufferEnd: Double, bytes: Int64 }
  private struct Line: Sendable, Equatable {
    var meaning: MpvLine.Meaning
    var place: Double
    var isGuess: Bool
    var now: Double
  }
  /// The viewer has gone back, and nobody knows yet whether mpv still holds the film there. If not, its reader begins
  /// anew, and tells within milliseconds what is missing. mpv says only a quarter of a second later where its buffer ends
  /// now, so each line still has the end of the old one.
  private struct Return: Sendable, Equatable {
    var place: Double
    var oldEnd: Double
    /// What was marked before.
    var mark: Double?
    var readerSeeks: Double?
    var since: Double?
    /// The first of them may belong to `place` as well as to `oldEnd`. The others wait behind it: only together do they
    /// say why something is missing.
    var lines: [Line] = []
  }
  /// Where the film was sent, from where, and for how long its place has moved since then.
  private struct Leap: Sendable, Equatable {
    var place, from: Double
    var moved = 0.0
  }

  private let hasKeys: Bool
  private let isDash: Bool
  private let isLocal: Bool
  private let isTorrent: Bool

  /// The first place that counts. What lies behind it is loaded again anyway.
  private var mark: Mark?
  private struct Hole: Sendable, Equatable { var place: Double, isGuess: Bool, fragments: Int }
  /// Where the server had no fragment, and had a later one. mpv says only now and then how far its buffer goes, and a
  /// fast reader is some fragments further by then: the hole is at its place or behind it.
  private var holes: [Hole] = []
  /// Where the picture has stood before one. The viewer may go back over it, and no line tells of it again.
  private var passed: [Double] = []
  /// It was sent over one and hasn't run since. It may wait for its sound there, which looks like the next one.
  private var isLeaping = false
  /// How many pictures have come since the load or the last jump had its first one. Only they say whether it runs: a
  /// look comes late, and the next hole may be a moment behind the last. While it waits for its sound there are two or
  /// three.
  private var pictures = 0
  /// mpv still counts those from before the jump.
  private var isOnItsWay = true
  /// The last line came while nobody knew where the buffer ends.
  private var isGuess = false
  /// The server's answer, until a line says what it was about.
  private var status: Int?
  /// The last line told of a loss. What comes next without a word of trouble is about that one too.
  private var hasJustLost = false
  /// Why something was missing last, also where reading went on behind it.
  private var lastLoss: FailureMapper.Finding?
  /// A transfer that ended too early, until the next line says whether the reader goes on with it.
  private var cut: Cut?
  private var end: End?
  /// A seek was taken in this load and hasn't landed.
  private var isSought = false
  private var way: Return?
  /// How often mpv's reader has gone elsewhere. A place that mpv holds needs none of it.
  private var readerSeeks: Double?

  private var last: Look?
  private var lookedAt: Double?
  /// Where this load begins, or where a seek before the first look goes.
  private var begin: Double?
  /// The beginning of this load, or the last seek.
  private var leap: Leap?
  /// What mpv's own clock says, and the film's length.
  private var clock: Double?
  private var length: Double?
  /// Where the clock leaped to last. From there on it has run.
  private var ranFrom = 0.0
  private var unplayed = RunningClock()
  /// Where the buffer ended at the first look. Until this load has a picture, that may be a place from before it, and
  /// then nothing has come up to there. Nil once it has one.
  private var held: Double? = .infinity
  /// Since when nothing has come.
  private var quiet = RunningClock()
  /// iOS has stopped the app during this load, and its connections may have died with it.
  private var wasAway = false
  private var stands = RunningClock()
  /// It has all that a playlist without a last line names, or somebody finds out whether it has. See `ListEnd`.
  var waitsForItsList = false

  private var undecoded = 0
  /// Of one track. It counts where mpv finds nothing else to play: what else a film has knows `MpvFilmTracks`.
  private var missesDecoder = false
  private var played = RunningClock()
  private var keyFits = false
  private var isDone = false

  /// `isDash`: its manifest may want keys that nobody brought.
  public init(hasKeys: Bool = false, isDash: Bool = false, isLocal: Bool = false, isTorrent: Bool = false) {
    self.hasKeys = hasKeys
    self.isDash = isDash
    self.isLocal = isLocal
    self.isTorrent = isTorrent
  }

  /// At `MPV_EVENT_START_FILE`: a line that comes before it is still about the old file.
  public mutating func loadBegan(at place: Double? = nil) {
    self = MpvBreak(hasKeys: hasKeys, isDash: isDash, isLocal: isLocal, isTorrent: isTorrent)
    begin = place
    leap = place.map { Leap(place: $0, from: $0) }
  }

  // MARK: what mpv says

  /// Whether a line of mpv's log is one of those that `line` wants.
  public static func knows(prefix: String, level: String, text: String) -> Bool {
    MpvLine.meaning(prefix: prefix, level: level, text: text) != nil
  }

  /// `bufferEnd`: `demuxer-cache-time` when the line was read, or the beginning of this load while there is none, and
  /// then it `isGuess`.
  public mutating func line(
    prefix: String, level: String, text: String, bufferEnd: Double, isGuess: Bool = false, now: Double
  ) {
    guard let meaning = MpvLine.meaning(prefix: prefix, level: level, text: text) else { return }
    if meaning == .undecoded {
      undecoded += 1
      return
    }
    if meaning == .noDecoder {
      missesDecoder = true
      return
    }
    // mpv needs a moment for a seek, and until then it tells where the old buffer ended. The first look at a film comes
    // a moment after its picture, and the viewer may be faster.
    let place = max(bufferEnd, last?.position ?? (isSought ? begin : nil) ?? bufferEnd)
    let line = Line(meaning: meaning, place: place, isGuess: isGuess || bufferEnd < place - 1, now: now)
    if let way, !way.lines.isEmpty || !isGuess && place >= way.oldEnd {
      self.way?.lines.append(line)
    } else {
      take(line)
    }
  }

  private mutating func take(_ line: Line) {
    let (meaning, bufferEnd, now) = (line.meaning, line.place, line.now)
    isGuess = line.isGuess
    if meaning == .readsOn { cut = nil } else { settleCut() }
    let refusal = status
    readOn(to: bufferEnd)
    // The server's answer was about this one, also if the buffer has grown between the two lines.
    if meaning == .leftOut { status = refusal }
    if hasJustLost, mark?.isLoss == true, meaning == .leftOut || meaning == .incomplete { return }
    hasJustLost = false
    let answer = status.map(FailureMapper.http) ?? FailureMapper.lostConnection
    switch meaning {
    case .status(let code):
      status = code
      suspect(FailureMapper.http(code), at: bufferEnd)
    case .trouble, .readsOn: suspect(answer, at: bufferEnd)
    case .cutOff:
      suspect(answer, at: bufferEnd)
      cut = Cut(place: bufferEnd, since: now)
    case .incomplete: if mark != nil { lose(at: bufferEnd, now) }
    case .leftOut: lose(at: bufferEnd, now)
    case .beside:
      if let status, mark?.isLoss == false, mark?.why == FailureMapper.http(status) { mark = nil }
      status = nil
    case .undecoded, .noDecoder: break
    }
  }

  /// Now it is clear where those lines belong. `isAnew`: mpv's reader has begun at the viewer's place.
  private mutating func settleWay(isAnew: Bool) {
    guard let way else { return }
    self.way = nil
    if isAnew {
      // It comes there once more, and says so again if something is still missing.
      if let old = way.mark, mark?.place == old { mark = nil }
      if let place = cut?.place, place >= way.oldEnd { cut = nil }
    }
    for var line in way.lines {
      if isAnew, line.place >= way.oldEnd { (line.place, line.isGuess) = (way.place, true) }
      take(line)
    }
  }

  /// `MPV_EVENT_END_FILE` with the reasons `eof` and `error`. mpv hands out its events before its lines, so `look`
  /// waits a moment with its answer. Until then the shell shows what it showed.
  public mutating func ended(error: Int? = nil, now: Double) { end = End(error: error, since: now) }

  /// It was at its end, and a seek has led away from there.
  public mutating func goesOn() { end = nil }

  /// The viewer has gone to another place. The reader begins again there, but it has lost what it asks.
  public mutating func seek(to target: Double) {
    // Where the one before went is no clearer yet.
    let isUnclear = way != nil
    settleWay(isAnew: false)
    isSought = true
    isLeaping = false
    leaves()
    leap = Leap(place: target, from: last?.position ?? leap?.place ?? target)
    lastLoss = nil
    if let place = cut?.place, target > place { cut = nil }
    if let place = mark?.place, target > place { mark?.place = target }
    if last == nil { begin = target }
    if let last {
      if target < last.position || isUnclear {
        // A reading is rounded, and a line isn't.
        way = Return(place: target, oldEnd: last.bufferEnd - 1, mark: mark?.place, readerSeeks: readerSeeks)
      }
      self.last = Look(position: target, bufferEnd: max(last.bufferEnd, target), bytes: last.bytes)
    }
  }

  private mutating func leaves() { (pictures, isOnItsWay) = (0, true) }

  /// `MPV_EVENT_PLAYBACK_RESTART`: the first picture of the load, or behind a jump.
  public mutating func lands() { isOnItsWay = false }

  /// `time-pos` as it is. `length`: nil on a live stream. `bufferEnd`: nil while mpv doesn't know it. `pictures`: see
  /// `MpvNews`. `readerSeeks`: nil from an mpv that doesn't count them.
  public mutating func hears(
    clock: Double, length: Double?, bufferEnd: Double? = nil, pictures: Int = 0, readerSeeks: Double? = nil
  ) {
    if let before = way?.readerSeeks, let readerSeeks, readerSeeks > before { settleWay(isAnew: true) }
    self.readerSeeks = readerSeeks ?? self.readerSeeks
    if !isOnItsWay { self.pictures = pictures }
    if let before = self.clock, clock >= before, clock <= before + 5 {} else { ranFrom = clock }
    (self.clock, self.length) = (clock, length)
    // The next look asks for a `trusted` place first. What is only suspected waits for it, and a clock that has leaped
    // past the buffer proves nothing.
    if let bufferEnd, mark?.isLoss == true, cut == nil, clock <= bufferEnd + 1 { readOn(to: bufferEnd) }
  }

  /// `time-pos` as far as it can be trusted: once the rest was passed over, or a seek has failed, it is the length.
  /// `hasBuffer`: mpv knows where its buffer ends.
  public func trusted(_ position: Double, hasBuffer: Bool = true) -> Double {
    // What it showed on its way there came just as little from playing.
    if isAtUnplayedEnd, let leap { return min(last?.position ?? leap.place, leap.place + leap.moved * Self.topSpeed) }
    // It found nothing where it began, all within the first moment.
    if last == nil, !hasBuffer, let begin, position > begin + 10 { return begin }
    // Perhaps no line has told of it yet, or none that we know. But no picture is where nothing was loaded.
    if let last, position > last.bufferEnd + 10 { return last.position }
    guard let place = mark?.place, position > place + 1 else { return position }
    return place
  }

  // MARK: what it comes to

  public mutating func look(at reading: SkyReading, now: Double) -> Step {
    guard !isDone else { return .nothing }
    notice(reading, now)
    if hasKeys || isDash, !keyFits, undecoded > 50 { return done(.failed(FailureMapper.wrongKey)) }
    if let end { return now - end.since >= 0.2 ? done(judge(end, reading)) : .nothing }
    // In a pause a picture that is up needs nothing.
    if reading.shown.paused, reading.shown.state == .ready { return .nothing }

    // mpv may stand there for minutes before it calls it the end.
    if unplayed.has(2) { return done(.over(at: reading.position, why: FailureMapper.unplayedEnd)) }
    // A slow host may take longer for its first answer. `RecoveryPolicy` has a limit for that.
    let patience = isTorrent ? 180.0 : 15
    let isSilent = quiet.has(patience) && (reading.hasBeenReady || wasAway) && !waitsForItsList
    let why = mark?.why ?? FailureMapper.silence(Int(patience))
    if mark?.isLoss == true || isSilent, isAt(mark?.place ?? reading.bufferEnd, reading) {
      // The next fragment may be on its way.
      if why.cause == .refused, !isSilent, !reading.readerIsIdle, mark?.isRefusedForGood == false { return .nothing }
      return done(.over(at: min(reading.position, mark?.place ?? reading.position), why: why))
    }
    guard stands.has(0.5), !isLeaping, let place = placeOfHole(reading) else { return .nothing }
    passed.append(reading.position)
    isLeaping = true
    leaves()
    return .skip(to: place + 0.5)
  }

  private mutating func done(_ step: Step) -> Step {
    isDone = true
    return step
  }

  private mutating func judge(_ end: End, _ reading: SkyReading) -> Step {
    settleWay(isAnew: false)
    settleCut()
    if let error = end.error {
      let before = status.map(FailureMapper.http) ?? mark?.why
      return .failed(
        FailureMapper.mpv(error, before: before, isLocal: isLocal, hasKeys: hasKeys, missesDecoder: missesDecoder))
    }
    // The file may have been over before mpv read the seek. Only a new load gets there then, as after a loss. Where
    // there is really nothing, that one ends as well.
    let why = mark?.why ?? lastLoss ?? (isSought ? FailureMapper.lostConnection : nil)
    // With nothing loaded there, mpv has only found nothing where it began. A new load may.
    if why == nil, isAtUnplayedEnd, let clock, clock <= reading.bufferEnd + 10 {
      return .over(at: reading.position, why: FailureMapper.unplayedEnd)
    }
    return .over(at: min(reading.position, mark?.place ?? reading.position), why: why)
  }

  /// It can't have played so far since it was sent somewhere. A server that sends other bytes of an MP4 than those it was
  /// asked for gives mpv nothing to show: it reads on, for a moment or for a minute, and is at the end without a word.
  /// (Whoever goes back at the end may find that mpv takes no seek.)
  private var isAtUnplayedEnd: Bool {
    guard let leap, let clock, let length, clock > length - 1 else { return false }
    // Behind a hole that it passed over it may well play to the end.
    guard clock - ranFrom < 3 else { return false }
    return clock - max(leap.place, leap.from) > (leap.moved + 1) * Self.topSpeed + 5
  }

  /// mpv's `maxRate`.
  private static let topSpeed = 4.0

  private mutating func notice(_ reading: SkyReading, _ now: Double) {
    // Until mpv takes the seek, it still says where the film was.
    let position = reading.isSeeking ? way?.place ?? reading.position : reading.position
    let look = Look(position: position, bufferEnd: reading.bufferEnd, bytes: reading.bytes)
    let hasCome = last.map { look.bufferEnd > $0.bufferEnd || look.bytes > $0.bytes } ?? true
    if hasCome || reading.readerIsIdle { quiet.restart(at: now) } else if quiet.tick(now) { wasAway = true }
    let isStanding = look.position == last?.position && reading.wantsPlay && !reading.isSeeking
    if isStanding { stands.tick(now) } else { stands.restart(at: now) }
    if reading.isPlaying { played.tick(now) } else { played.rest() }
    if played.has(3) { keyFits = true }
    if let lookedAt, look.position != last?.position {
      leap?.moved += now - lookedAt
    }
    // No sound takes five seconds: a picture that has landed stands before the next one then, right behind the first.
    let isStill = stands.has(5) && look.position != passed.last
    if pictures >= 6 || isStill { isLeaping = false }
    lookedAt = now
    if isAtUnplayedEnd { unplayed.tick(now) } else { unplayed.restart(at: now) }
    last = look
    if reading.pictureIsUp { held = nil } else if held == .infinity { held = look.bufferEnd }
    if !reading.isSeeking { isSought = false }
    // Its reader would have begun by now, and mpv would have said so.
    if let since = way?.since, now - since >= 1 { settleWay(isAnew: false) }
    if way != nil, way?.since == nil { way?.since = now }
    if let cut, now - cut.since > 0.5 { settleCut() }
    readOn(to: look.bufferEnd)
  }

  /// The picture gets there with the next look, or it stands a little before it: sound and picture don't end together,
  /// and mpv waits until it has a few seconds in hand.
  private func isAt(_ place: Double, _ reading: SkyReading) -> Bool {
    let ahead = place - reading.position
    return ahead <= max(0.5, reading.shown.rate) || ahead <= 10 && stands.has(1)
  }

  /// The picture stands. Nil: not before a hole. A fragment that is missing is good for one jump: else a film of a few
  /// pictures would never come to rest.
  private mutating func placeOfHole(_ reading: SkyReading) -> Double? {
    let position = reading.position
    func isHere(_ place: Double) -> Bool { abs(place - position) <= 1 }
    // Before one mpv says that it plays, and has all that comes behind it. The same is true behind a start and a seek
    // while the picture waits for a sound that comes late, or stutters.
    let isStuck = reading.isPlaying && reading.bufferEnd > position + 1 && (pictures >= 12 || stands.has(2.5))
    let found = holes.firstIndex { !$0.isGuess && isHere($0.place) || isStuck && $0.place < position + 1 }
    guard let found else { return isStuck && passed.contains(where: isHere) ? position : nil }
    let hole = holes[found]
    holes[found].fragments -= 1
    if hole.fragments == 1 { holes.remove(at: found) }
    return isHere(hole.place) ? max(hole.place, position) : position
  }

  // MARK: the mark

  private mutating func suspect(_ why: FailureMapper.Finding, at place: Double) {
    if isFirst(place) {
      mark = Mark(place: place, why: why, isGuess: isGuess)
    } else if mark?.isLoss == false {
      mark?.why = why
    }
  }

  private mutating func lose(at place: Double, _ now: Double) {
    let why = status.map(FailureMapper.http) ?? FailureMapper.lostConnection
    status = nil
    let before = mark?.isLoss == true ? mark?.fragments ?? 0 : 0
    // A connection that was lost may come back. That outweighs a server that says no.
    if isFirst(place) || mark?.isLoss == false || why.cause == .connection && mark?.why.cause == .refused {
      mark = Mark(
        place: min(place, mark?.place ?? place), why: why, isGuess: isGuess || mark?.isGuess == true, lostAt: now)
    } else if why.cause == .refused, let since = mark?.lostAt, now - since >= 2 {
      mark?.isRefusedForGood = true
    }
    mark?.fragments = before + 1
    hasJustLost = true
    lastLoss = why
  }

  private func isFirst(_ place: Double) -> Bool { mark.map { place < $0.place - 1 } ?? true }

  private mutating func settleCut() {
    guard let cut else { return }
    self.cut = nil
    lose(at: cut.place, cut.since)
  }

  /// Something has come from behind the mark. Then the trouble there is over, unless something was lost to it.
  private mutating func readOn(to bufferEnd: Double) {
    guard let place = mark?.place, bufferEnd > place + 1 else { return }
    if let held, bufferEnd <= held { return }
    settleCut()
    guard let mark, mark.isLoss else {
      status = nil
      self.mark = nil
      return
    }
    if mark.why.cause == .refused {
      holes.append(Hole(place: mark.place, isGuess: mark.isGuess, fragments: mark.fragments))
      self.mark = nil
    }
  }
}
