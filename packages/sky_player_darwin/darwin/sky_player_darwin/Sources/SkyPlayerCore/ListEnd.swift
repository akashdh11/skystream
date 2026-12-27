/// Whether mpv has come to the end of a film whose playlist lacks its last line. It takes such a one for a channel, and
/// waits there for more without a word. A part that hangs looks the same, and what mpv calls the length is only what it
/// has read.
///
/// So the server is asked for the list: once nothing has come for a while, and again where the picture has got there.
struct ListEnd: Equatable {
  enum Step: Equatable {
    case nothing
    /// The film has played all that there is.
    case over
    case failed(FailureMapper.Finding)
  }

  /// In seconds. Before `MpvBreak` calls it silence, also behind a slow answer.
  private static let patience = 8.0

  /// Then only what no film ever does makes a channel of it.
  private let isKnownFilm: Bool
  /// The length of a segment, once the reader has all that the list names. `LiveProof` goes by it.
  private(set) var segment: Double?
  /// It has let go of its beginning, and no film does that.
  private(set) var isChannel = false
  private(set) var isAsking = false
  /// How far mpv has read, and since when.
  private var end = 0.0
  private var since = 0.0
  /// The list has more by now, and mpv hasn't.
  private var isBehind = false
  /// The first answer that put the reader at the list's end.
  private var opened: HlsProbe.Answer?
  /// As the last answer had it.
  private var length: Double?

  init(isKnownFilm: Bool = false) { self.isKnownFilm = isKnownFilm }

  /// Nothing is missing yet, as far as anybody knows.
  var isWaiting: Bool { isAsking || segment != nil || isBehind || isChannel }

  /// `end`: nil while the reader has all it wants. `isPlayedOut`: the picture has stood there for so long that this must
  /// have been all. True: ask now, and then `answered` comes next.
  mutating func look(end: Double?, isPlayedOut: Bool, now: Double) -> Bool {
    guard let end, abs(end - self.end) < 0.01 else {
      (self.end, since, segment, isBehind) = (end ?? 0, now, nil, false)
      return false
    }
    guard !isAsking, !isChannel, segment == nil ? now - since >= Self.patience : isPlayedOut else { return false }
    isAsking = true
    return true
  }

  /// Nil: nobody has looked. `isPlayedOut`: as it is by now.
  mutating func answered(_ answer: HlsProbe.Answer?, isPlayedOut: Bool, now: Double) -> Step {
    isAsking = false
    guard segment != nil else {
      since = now
      if let answer, isAtTheEnd(of: answer) {
        (segment, opened, length, isBehind) = (answer.targetDuration ?? 6, answer, answer.length, false)
      }
      return isBehind ? .failed(answer?.failure ?? FailureMapper.lostConnection) : .nothing
    }
    guard isPlayedOut, let answer else { return .nothing }
    let known = length ?? end
    length = answer.length ?? length
    switch answer.rest(behind: known, opened: opened, known: known, isKnownFilm: isKnownFilm) {
    case .nothing: return .over
    // mpv looks at the list by itself, and goes on. It has a moment for that.
    case .more: (segment, since, isBehind) = (nil, now, true)
    case .channel: (segment, isChannel) = (nil, true)
    case .unknown(let finding): return .failed(finding)
    }
    return .nothing
  }

  /// Lengths are never exact, and over a long film they add up, those in whole seconds by far more. A channel's list has
  /// let go of what mpv had of it first, so that is shorter.
  private func isAtTheEnd(of answer: HlsProbe.Answer) -> Bool {
    guard answer.failure == nil, answer.isLive, let length = answer.length else { return false }
    return abs(length - end) <= max(3, length / (answer.isRounded ? 100 : 1000))
  }
}
