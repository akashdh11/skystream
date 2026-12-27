import Foundation

/// Notices a server that makes up its byte ranges, on AetherEngine's software route. What it sends for a far seek is from
/// another place, and no picture comes of it. The engine finds out with its next request, and its log says so at once.
/// But it fails only when all that it has read is over, and until then the clock runs on: for 13 seconds and more with
/// 7.85. The first request is for 32 MB, so on a slow line the engine finds out late.
///
/// Where it reads the film with one long request there is no next one, see `OneRequest`. Then the server is asked itself.
public struct MadeUpRanges: Sendable, Equatable {
  /// Where the film went, in seconds, for as long as no picture has come from there.
  public private(set) var goal: Double?
  public private(set) var isCaught = false
  /// Nil: the engine has asked for nothing yet but the film's beginning. False: for another place, and had nothing from
  /// there to compare the answer with. True: it had, once at least.
  private var isChecked: Bool?
  /// How many pictures there were at the last look, if there has been one since the film went there.
  private var before: Int?
  private var hasLooked = false
  /// Since when there is something to play there, but no picture.
  private var since: Double?
  private var isAsked = false

  /// A healthy film has its picture long before.
  public static let patience = 2.0

  /// A load that begins at `place`. Nil: at its start, and there every server sends the right bytes.
  public init(at place: Double? = nil) { goal = place }

  /// `line`: one of AetherEngine's log, about the reader that plays. It has others, for pictures and for text.
  public static func isNamed(in line: String) -> Bool {
    line.hasPrefix("[AVIOReader] pump ") && line.contains("fabricates ranges")
  }

  /// `line`: another one about that reader. True: it asks for some bytes that it has, to compare them. False: it asks for
  /// what it doesn't know. Nil: it asks for the beginning, or the line says something else.
  public static func compares(in line: String) -> Bool? {
    guard line.hasPrefix("[AVIOReader] pump conn start ") else { return nil }
    return line.contains(" check=") ? true : line.contains(" offset=0 ") ? nil : false
  }

  public mutating func isFoundOut() { isCaught = true }

  /// The server was asked, and has sent the right bytes.
  public mutating func isCleared() { goal = nil }

  /// AVPlayer has played on to `place`. What the server does from here on has nothing to do with where the film began.
  public mutating func plays(at place: Double) {
    if let goal, place > goal + 60 { self.goal = nil }
  }

  public mutating func asks(compares: Bool) { isChecked = compares || isChecked == true }

  public mutating func seeks(to place: Double) { (goal, hasLooked, since) = (place, false, nil) }

  /// True once for a load: it is time to ask the server. `isFed`: something from there plays, or could.
  public mutating func isToBeAsked(isFed: Bool, after patience: Double = Self.patience, now: Double) -> Bool {
    guard goal != nil, isFed, isChecked == false, !isAsked, !isCaught else {
      since = nil
      return false
    }
    let began = since ?? now
    since = began
    isAsked = now - began >= patience
    return isAsked
  }

  /// `shown`: how many pictures the layer has shown by now, nil while it doesn't say. Only asked where the film has
  /// arrived and is to play. Answers where it is over: the place that it went to.
  public mutating func look(shown: Int?) -> Double? {
    guard let goal else { return nil }
    guard hasLooked, shown == before else {
      // A layer may also begin to count anew. Then the next look tells.
      if hasLooked, let shown, let before, shown > before { self.goal = nil }
      (before, hasLooked) = (shown, true)
      return nil
    }
    return isCaught ? goal : nil
  }
}

extension MadeUpRanges {
  /// What the film has from the byte `from` on, no more than `most` bytes of it. Nil: nothing came.
  typealias Ask = (_ from: Int64, _ most: Int) async -> Data?

  private static let part = 8192
  /// So far the second part begins behind the first. No piece that a server might keep a film in fits into it.
  private static let apart = 4099

  /// Asks for two parts of a film that overlap. Nil where nobody can say. `size`: in bytes, if it is known. `headers` come
  /// from `RequestHeaders`.
  public static func areMadeUp(by server: URL, headers: [String: String], size: Int64?) async -> Bool? {
    await areMadeUp(size: size) { from, most in
      let range = ["Range": "bytes=\(from)-\(from + Int64(most) - 1)"]
      let outcome = await SkyFetcher.get(server, headers: headers.merging(range) { $1 }, seconds: 10, bytes: most)
      // More than was asked for: it knows no ranges, says so itself, and sends the whole film.
      guard case .answer(let answer) = outcome, answer.isWhole else { return nil }
      return answer.data
    }
  }

  static func areMadeUp(size: Int64?, _ ask: Ask) async -> Bool? {
    let place = (size ?? 128 << 20) / 2 | 1
    guard size.map({ $0 - place >= part }) != false, let first = await ask(place, part), first.count == part,
      Set(first).count > 1, let second = await ask(place + Int64(apart), part - apart), second.count == part - apart
    else { return nil }
    return first.suffix(part - apart) != second
  }
}
