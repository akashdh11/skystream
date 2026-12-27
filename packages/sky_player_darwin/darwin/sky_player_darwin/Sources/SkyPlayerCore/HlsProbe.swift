import Foundation

/// A look into an HLS source before an engine gets it. AetherEngine has to be told that a stream is live, and never finds
/// out by itself. It costs the viewer a request or two: `HlsLoadPlan.needsALook` says who needs one.
public enum HlsProbe {
  public struct Answer: Equatable, Sendable {
    /// Nil where nobody could read it. The engine is asked all the same, and says what is wrong.
    public var isPlaylist: Bool?
    /// Why nobody could, or why none of a master's variants could be read.
    public var failure: FailureMapper.Finding?
    /// Only what is known for sure to be live is.
    public var isLive = false
    /// All that was shown is still there: the window begins where the stream did.
    public var windowFromStart = false
    /// The playlist that says so.
    public var list: List?
    public var targetDuration: Double?
    /// Of all that the playlist lists, in seconds.
    public var length: Double?
    /// Its parts are named in whole seconds alone: over a long film the sum is off by a good deal then.
    public var isRounded = false
    /// Where the redirects have led, and the headers for a request there: `Authorization` is gone once they have left the
    /// source's origin.
    public var url: URL
    public var headers: [String: String]

    /// What there is behind a film whose playlist has no last line. AVPlayer has played all `length` seconds that it
    /// knew of, and waits. `opened`: as it was then. `known`: so long it was when it was asked for the last time, at such an
    /// end too.
    public func rest(
      behind length: Double, opened: Answer?, known: Double? = nil, isKnownFilm: Bool = false
    ) -> Rest {
      if let failure {
        // The link of a film that was whole from the beginning has run out: nobody gets more by a new one.
        let wasWhole = opened?.length.map { length <= $0 + 1.5 } ?? true
        return failure.cause == .refused && wasWhole ? .nothing : .unknown(failure)
      }
      if let list, let old = opened?.list, list.isNoFilm(since: old, known: known ?? 0, isKnownFilm: isKnownFilm) {
        return .channel
      }
      // By the lengths that a playlist names AVPlayer may be at another place than by those of its segments.
      guard let now = self.length, now > length + 1.5 else { return .nothing }
      return known.map { abs(now - $0) < 0.5 } == true ? .nothing : .more
    }
  }

  /// A playlist without a last line, as it was at one time.
  public struct List: Equatable, Sendable {
    /// As the app or a master names it, and what goes along there. Where a redirect leads may be good for one time only.
    public var url: URL
    public var headers: [String: String]
    /// Among the master's variants. Nil: there is no master.
    public var place: Int?
    /// Where that is, and what goes along there.
    public var master: Master?
    /// See `HlsPlaylist`.
    public var firstNumber: Int
    /// Of all that it lists, and of its longest part, in seconds.
    public var length: Double?
    public var targetDuration: Double?
    /// So many it lists.
    public var parts: Int?
    /// It has got its last line by now.
    public var isOver = false

    public struct Master: Equatable, Sendable {
      public var url: URL
      public var headers: [String: String]
    }

    public init(
      url: URL, headers: [String: String], place: Int? = nil, master: Master? = nil, firstNumber: Int,
      length: Double? = nil, targetDuration: Double? = nil, parts: Int? = nil
    ) {
      (self.url, self.headers, self.place) = (url, headers, place)
      (self.master, self.firstNumber) = (master, firstNumber)
      (self.length, self.targetDuration, self.parts) = (length, targetDuration, parts)
    }

    fileprivate mutating func reads(_ playlist: HlsPlaylist, _ text: Data) {
      (firstNumber, targetDuration, isOver) = (playlist.firstNumber, playlist.targetDuration, !playlist.isLive)
      let all = HlsPlaylist.parts(of: String(decoding: text, as: UTF8.self))
      (length, parts) = (all.last?.end, all.count)
    }

    /// So many seconds of a channel have come since. Nil: nobody can say.
    public func grown(since old: List) -> Double? {
      guard place == old.place, let length, let parts, let before = old.parts, parts > 0 else { return nil }
      let (end, oldEnd) = (firstNumber + parts, old.firstNumber + before)
      guard firstNumber >= old.firstNumber, firstNumber <= oldEnd, end >= oldEnd else { return nil }
      return Double(end - oldEnd) * length / Double(parts)
    }

    /// No film lets go of its beginning. Each variant may count from another number, so only the same one tells. Many a
    /// server gives it another address each time.
    public func hasMovedOn(since old: List) -> Bool { place == old.place && firstNumber > old.firstNumber }

    /// Its encoder has begun again, and with it the playlist. `known`: so long it has been in between. A cache may still
    /// send a copy that is some parts older, and a film stays one with it.
    public func startsAnew(since old: List, known: Double) -> Bool {
      guard place == old.place else { return false }
      if firstNumber < old.firstNumber { return true }
      guard let length else { return false }
      let known = max(old.length ?? 0, known)
      return length < known * 0.75 && known - length > (targetDuration ?? 6) * 1.5
    }

    /// Whoever is still making a film may begin its playlist anew too, and one that is finished may be written anew. But
    /// no film lets go of its beginning.
    public func isNoFilm(since old: List, known: Double, isKnownFilm: Bool = false) -> Bool {
      hasMovedOn(since: old) || !isKnownFilm && !isOver && startsAnew(since: old, known: known)
    }
  }

  /// `list` as it is now. Nil: nobody can say.
  public static func look(at list: List, seconds: Double = 5, bytes: Int = 4_000_000) async -> List? {
    let clock = ContinuousClock()
    let end = clock.now + .seconds(seconds)
    var left: Double { max((end - clock.now) / .seconds(1), 0.1) }
    var list = list
    var outcome = await get(list.url, list.headers, seconds, bytes)
    // Some masters name another address each time, and the one from before is good for nothing by then.
    if case .failed(let finding) = outcome, finding.cause == .refused, let master = list.master, let place = list.place,
      case .answer(let found) = await get(master.url, master.headers, left, bytes),
      let variants = playlist(in: found).map({ variants(of: $0, in: found) }), variants.indices.contains(place)
    {
      (list.url, list.headers) = (variants[place], found.headers)
      outcome = await get(list.url, list.headers, left, bytes)
    }
    guard case .answer(let found) = outcome, let now = playlist(in: found), !now.isMaster else { return nil }
    list.reads(now, found.data)
    return list
  }

  private static func variants(of master: HlsPlaylist, in found: SkyFetcher.Answer) -> [URL] {
    master.variants.compactMap { address($0, in: found.url) }
  }

  public enum Rest: Equatable, Sendable {
    /// It was all.
    case nothing
    case more
    /// It is none.
    case channel
    case unknown(FailureMapper.Finding)
  }

  /// All of it may take `seconds`, and no playlist is read past `bytes`. Nil if the task that asks is cancelled.
  public static func look(at source: SkySource, seconds: Double = 5, bytes: Int = 4_000_000) async -> Answer? {
    let clock = ContinuousClock()
    let end = clock.now + .seconds(seconds)
    var answer = Answer(url: source.url, headers: RequestHeaders.fields(for: source))
    let first = await get(answer.url, answer.headers, seconds, bytes)
    if case .failed(let finding) = first { answer.failure = finding }
    guard case .answer(let found) = first else { return first == .cancelled ? nil : answer }
    answer.url = found.url
    answer.headers = found.headers
    guard var playlist = playlist(in: found) else {
      answer.isPlaylist = false
      return answer
    }
    answer.isPlaylist = true
    var text = found.data
    var list = List(url: source.url, headers: RequestHeaders.fields(for: source), firstNumber: 0)
    if playlist.isMaster {
      // Whether it is live only a variant says. The first may be dead, and AVPlayer plays another one then.
      let variants = variants(of: playlist, in: found)
      let second = await any(of: some(of: variants), found.headers, (end - clock.now) / .seconds(1), bytes)
      if second?.outcome == .cancelled { return nil }
      if case .failed(let finding)? = second?.outcome { answer.failure = finding }
      guard let second, case .answer(let variant) = second.outcome, let own = Self.playlist(in: variant) else {
        return answer
      }
      (playlist, text) = (own, variant.data)
      list = List(
        url: second.address, headers: found.headers, place: variants.firstIndex(of: second.address),
        master: List.Master(url: list.url, headers: list.headers), firstNumber: 0)
    }
    answer.isLive = playlist.isLive
    answer.windowFromStart = playlist.windowFromStart
    if playlist.isLive {
      list.reads(playlist, text)
      answer.list = list
    }
    answer.targetDuration = playlist.targetDuration
    if !playlist.isMaster {
      let text = String(decoding: text, as: UTF8.self)
      (answer.length, answer.isRounded) = (HlsPlaylist.parts(of: text).last?.end, HlsPlaylist.isRounded(text))
    }
    return answer
  }

  /// The first and three others. Those of another server come before the rest: they are there for the time when the
  /// first one's is away.
  private static func some(of variants: [URL]) -> [URL] {
    guard let first = variants.first else { return [] }
    let others = variants.dropFirst()
    return [first]
      + (others.filter { $0.host() != first.host() } + others.filter { $0.host() == first.host() }).prefix(3)
  }

  /// What the first of them says that answers. The others are asked once the first has failed, or has said nothing for
  /// half of the time. Where nobody answers, a refusal says more than silence. Nil: there was nobody to ask.
  private static func any(
    of addresses: [URL], _ headers: [String: String], _ seconds: Double, _ bytes: Int
  ) async -> (address: URL, outcome: SkyFetcher.Outcome)? {
    let clock = ContinuousClock()
    let end = clock.now + .seconds(seconds)
    return await withTaskGroup(of: (address: URL, outcome: SkyFetcher.Outcome)?.self) { group in
      var (waiting, asked, worst) = (addresses[...], 0, (address: URL, outcome: SkyFetcher.Outcome)?.none)
      func ask(_ some: ArraySlice<URL>) {
        let left = (end - clock.now) / .seconds(1)
        guard left > 0 else { return }
        for address in some { group.addTask { (address, await get(address, headers, left, bytes)) } }
        asked += some.count
        waiting = waiting.dropFirst(some.count)
      }
      ask(waiting.prefix(1))
      if !waiting.isEmpty {
        group.addTask {
          try? await Task.sleep(for: .seconds(seconds / 2))
          return nil
        }
      }
      while asked > 0, let one = await group.next() {
        if case .failed(let finding)? = one?.outcome {
          asked -= 1
          if worst == nil || finding.cause != .connection { worst = one }
        } else if let one {
          worst = one
          break
        }
        ask(waiting)
      }
      group.cancelAll()
      return worst
    }
  }

  /// More than the lists at the head of a part ever take.
  private static let head = 65_536

  /// Whether the stream brings a picture, by the head of its first part. For one that AVPlayer shows none of. `url` and
  /// `headers` are those it was opened with. Nil: nobody can tell.
  public static func picture(
    at url: URL, headers: [String: String], seconds: Double = 5
  ) async -> HlsPartHead.Picture? {
    let clock = ContinuousClock()
    let end = clock.now + .seconds(seconds)
    var (url, headers, isPlaylist) = (url, headers, true)
    // It may be a master, and then one of its variants names the part.
    for _ in 0..<2 where isPlaylist {
      let left = (end - clock.now) / .seconds(1)
      guard left > 0, case .answer(let found) = await get(url, headers, left, 4_000_000),
        let playlist = playlist(in: found),
        let next = playlist.variants.first ?? HlsPlaylist.firstPart(of: String(decoding: found.data, as: UTF8.self)),
        let address = address(next, in: found.url)
      else { return nil }
      (url, headers, isPlaylist) = (address, found.headers, playlist.isMaster)
    }
    headers["Range"] = "bytes=0-\(head - 1)"
    let left = (end - clock.now) / .seconds(1)
    guard left > 0, case .answer(let part) = await SkyFetcher.get(url, headers: headers, seconds: left, bytes: head)
    else { return nil }
    return HlsPartHead.picture(in: part.data)
  }

  /// What a server refuses of a film at one place.
  public enum Missing: Sendable, Equatable {
    /// Of its picture or its sound, or the playlist itself.
    case film(FailureMapper.Finding)
    /// Only its text: it refuses that, or it is in trouble with it. AVPlayer doesn't play without it either, but says no
    /// more than "404".
    case text
    /// It has all that was asked for.
    case nothing
    /// It has not said, or not of everything.
    case unknown
  }

  /// Why a film can't go on at `place`, in seconds: the first no that the server says to one of the parts there, or to the
  /// playlist itself. `url` and `headers` are those it was opened with, `sound` and `text` those that are on.
  ///
  /// Which of several qualities plays nobody here knows. So any no counts, and only somebody who has seen the film stand
  /// there should ask. `everywhere`: AVPlayer may still be on its way to another one. Only what none of them has counts.
  public static func missing(
    at place: Double, of url: URL, headers: [String: String], sound: HlsStream.Rendition? = nil,
    text: HlsStream.Rendition? = nil, everywhere: Bool = false, seconds: Double = 8
  ) async -> Missing {
    let end = ContinuousClock.now + .seconds(seconds)
    let first = await get(url, headers, seconds, 4_000_000)
    if case .failed(let finding) = first { return finding.cause == .refused ? .film(finding) : .unknown }
    guard case .answer(let found) = first, let playlist = playlist(in: found) else { return .unknown }
    guard playlist.isMaster else { return missing(of: await word(on: place, in: found, until: end), .yes) }
    let master = String(decoding: found.data, as: UTF8.self)
    let sounds =
      sound.flatMap { HlsPlaylist.addresses(of: .audio, like: $0, in: master) }
      ?? Array((HlsPlaylist.addresses(of: .audio, in: master) ?? []).prefix(everywhere ? .max : most))
    let texts = text.flatMap { HlsPlaylist.addresses(of: .text, like: $0, in: master) } ?? []
    let pictures = Array(playlist.variants.prefix(most))
    async let ofFilm =
      everywhere
      ? word(on: place, inAll: playlist.variants, of: found, until: end)
      : word(on: place, inEach: pictures + sounds, of: found, until: end)
    async let ofSound = everywhere ? word(on: place, inAll: sounds, of: found, until: end) : .yes
    async let ofText = word(on: place, inEach: texts, of: found, areTexts: true, until: end)
    var film = await ofFilm
    if everywhere {
      let sound = await ofSound
      if case .no = film {} else if sound != .yes { film = sound }
    }
    // Without the text it would stand there all the same.
    if case .no = film { return missing(of: film, .yes) }
    return missing(of: film, await ofText)
  }

  /// What a server says to a question.
  private enum Word: Sendable, Equatable {
    case no(FailureMapper.Finding)
    case yes
    case nothing
  }

  private static func missing(of film: Word, _ text: Word) -> Missing {
    switch (film, text) {
    case (.no(let finding), _): .film(finding)
    case (_, .no), (.yes, .nothing): .text
    case (.yes, .yes): .nothing
    default: .unknown
    }
  }

  /// So many qualities, and so many sounds, are asked for a part.
  private static let most = 3

  /// A no only if none of them has the place. A few at once, and nobody asks for more than it takes.
  private static func word(
    on place: Double, inAll lists: [String], of master: SkyFetcher.Answer, until end: ContinuousClock.Instant
  ) async -> Word {
    var last = Word.yes
    for start in stride(from: 0, to: lists.count, by: most) {
      last = await word(
        on: place, inEach: Array(lists[start..<min(start + most, lists.count)]), of: master, needsAll: true, until: end)
      guard case .no = last else { return last }
    }
    return last
  }

  /// A list that is gone is a quality that nobody plays, but the text that is on has only one. A link that has run out
  /// has run out for all of them. `needsAll`: one no is none as long as another list has the place.
  private static func word(
    on place: Double, inEach lists: [String], of master: SkyFetcher.Answer, needsAll: Bool = false,
    areTexts: Bool = false, until end: ContinuousClock.Instant
  ) async -> Word {
    await withTaskGroup(of: Word.self) { group in
      let lists = lists.compactMap { address($0, in: master.url) }
      var noes = 0
      for list in lists {
        group.addTask {
          let left = (end - ContinuousClock.now) / .seconds(1)
          guard left > 0 else { return .nothing }
          switch await get(list, master.headers, left, 4_000_000) {
          case .answer(let found): return await word(on: place, in: found, isText: areTexts, until: end)
          case .failed(let no) where no.cause == .refused:
            return areTexts || no.failure.kind == .expired ? .no(no) : .yes
          case .failed, .cancelled: return .nothing
          }
        }
      }
      var all = Word.yes
      for await word in group {
        if case .no = word {
          noes += 1
          if needsAll, noes < lists.count { continue }
          group.cancelAll()
          return word
        }
        if word == .nothing { all = word }
      }
      return all
    }
  }

  /// Asks for the nearest part first, and for one after the other: some servers let nobody have several connections.
  ///
  /// Of the picture and the sound only what comes from there on is still wanted. AVPlayer has the small parts of a text
  /// long before their time, and asks for one that is missing until half a minute later.
  private static func word(
    on place: Double, in found: SkyFetcher.Answer, isText: Bool = false, until end: ContinuousClock.Instant
  ) async -> Word {
    let all = HlsPlaylist.parts(of: String(decoding: found.data, as: UTF8.self))
    let nearest = { (one: HlsPlaylist.Part, other: HlsPlaylist.Part) in
      abs(one.start - place) < abs(other.start - place)
    }
    // Lengths are never exact, and over a long film they add up.
    let parts =
      isText
      ? all.sorted(by: nearest).prefix(12) : all.drop { $0.end <= place - 1 }.prefix(3).sorted(by: nearest)[...]
    var word = Word.yes
    for (index, part) in parts.enumerated() {
      // A slow server has no time for all of a text. If the nearest are there, only a no counts.
      let isEnough = isText && index > 1
      guard let address = address(part.address, in: found.url) else { continue }
      let left = (end - ContinuousClock.now) / .seconds(1)
      guard left > 0 else { return isEnough ? word : .nothing }
      // As AVPlayer asks for it: some servers refuse a range that nobody needs.
      var headers = found.headers
      if let bytes = part.bytes { headers["Range"] = "bytes=\(bytes.lowerBound)-\(bytes.upperBound - 1)" }
      switch await SkyFetcher.get(address, headers: headers, seconds: left, bytes: 1) {
      case .failed(let finding) where finding.cause == .refused: return .no(finding)
      case .failed: if !isEnough { word = .nothing }
      case .cancelled: return .nothing
      case .answer: break
      }
    }
    return word
  }

  /// Left to itself, `URL` writes all of an address anew when one letter in it isn't allowed, and its `%2F` becomes
  /// `%252F`.
  private static func address(_ text: String, in playlist: URL) -> URL? {
    if URL(string: text, encodingInvalidCharacters: false) != nil { return URL(string: text, relativeTo: playlist) }
    let bytes = Array(text.utf8)
    let escaped = bytes.indices.map { place in
      let isEscape = bytes[place] == UInt8(ascii: "%") && bytes[place...].dropFirst().prefix(2).filter(isHex).count == 2
      return isEscape || allowed.contains(bytes[place])
        ? String(UnicodeScalar(bytes[place])) : String(format: "%%%02X", bytes[place])
    }
    return URL(string: escaped.joined(), relativeTo: playlist)
  }

  private static let allowed = Set(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/?#@!$&'()*+,;=".utf8)

  private static func isHex(_ byte: UInt8) -> Bool { UnicodeScalar(byte).properties.isASCIIHexDigit }

  /// A film under the wrong type can have gigabytes: its first bytes are enough.
  private static func get(
    _ url: URL, _ headers: [String: String], _ seconds: Double, _ bytes: Int
  ) async -> SkyFetcher.Outcome {
    await SkyFetcher.get(url, headers: headers, seconds: seconds, bytes: bytes) { HlsPlaylist.canBegin(with: $0) }
  }

  private static func playlist(in answer: SkyFetcher.Answer) -> HlsPlaylist? {
    HlsPlaylist.parse(String(decoding: answer.data, as: UTF8.self), complete: answer.isWhole)
  }
}

// However a line prints it, the address and the headers stay out of it.
extension HlsProbe.Answer: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String {
    "HlsProbe(playlist: \(isPlaylist.map { "\($0)" } ?? "-"), live: \(isLive), from its start: \(windowFromStart))"
  }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}

extension HlsProbe.List: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "List(from \(firstNumber))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}
