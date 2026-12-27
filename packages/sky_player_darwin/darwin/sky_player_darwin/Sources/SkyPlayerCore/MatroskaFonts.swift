import Foundation

/// The fonts that lie in a Matroska film on a server, for subtitles in the film's own style. AetherEngine reads them
/// itself, but where it asks for a film only once it does so before the first picture, and they are tens of megabytes.
///
/// Two requests: the film's first bytes say where they are, and then they come.
public enum MatroskaFonts {
  public enum Found: Sendable, Equatable {
    /// By their names.
    case fonts([String: Data])
    /// The film has none.
    case none
    /// Nobody knows: the server didn't let us in, or sent something else than the film. `after`: it wants to be left
    /// alone for so many seconds.
    case refused(after: Double?)
  }

  /// What the film has from the byte `from` on, no more than `most` bytes of it. `isEnough` is asked with what has come
  /// so far. Nil: nothing came.
  typealias Ask = (_ from: Int, _ most: Int, _ isEnough: @escaping @Sendable (Data) -> Bool) async -> Data?

  private static let head = 64 << 10
  /// No film is that long: a place behind it is made up.
  private static let largest = 1 << 50
  /// A phone hasn't the memory for more.
  private static let most = 128 << 20

  /// `headers` come from `RequestHeaders`.
  public static func read(from film: URL, headers: [String: String]) async -> Found {
    var after: Double?
    let found = await read { from, most, isEnough in
      let range = ["Range": "bytes=\(from)-\(from + most - 1)"]
      let outcome = await SkyFetcher.get(
        film, headers: headers.merging(range) { $1 }, seconds: 600, bytes: most, isWanted: { !isEnough($0) })
      if case .failed(let finding) = outcome { after = finding.retryAfter }
      guard case .answer(let answer) = outcome else { return nil }
      return answer.data
    }
    return found == .refused(after: nil) ? .refused(after: after) : found
  }

  static func read(_ ask: Ask) async -> Found {
    guard let head = await ask(0, head, { _ in false }), Element(head, at: 0)?.id == .file else {
      return .refused(after: nil)
    }
    guard let place = place(in: head) else { return .none }
    let all = await ask(place, most) { data in
      guard let first = Element(data, at: 0) else { return false }
      return first.id != .attachments || first.end.map { $0 <= data.count } ?? false
    }
    guard let all, Element(all, at: 0)?.id == .attachments else { return .refused(after: nil) }
    let fonts = fonts(in: all)
    return fonts.isEmpty ? .none : .fonts(fonts)
  }

  /// Where the film's attachments begin, by its first bytes. Nil: it has none, or doesn't say.
  static func place(in head: Data) -> Int? {
    guard let first = Element(head, at: 0), first.id == .file, let end = first.end,
      let film = Element(head, at: end), film.id == .film
    else { return nil }
    for part in Element.all(in: head, from: film.body) {
      switch part.id {
      case .attachments: return part.start
      case .places:
        for entry in Element.all(in: head, from: part.body, to: part.end) where entry.id == .place {
          let fields = Element.all(in: head, from: entry.body, to: entry.end)
          guard let id = fields.first(where: { $0.id == .placeId })?.number(in: head),
            id == Element.Id.attachments.rawValue,
            let place = fields.first(where: { $0.id == .placeOffset })?.number(in: head), place < largest
          else { continue }
          return film.body + place
        }
      default: break
      }
    }
    return nil
  }

  /// `all`: the attachments, from their first byte on. A film that was cut off has only the first of them.
  static func fonts(in all: Data) -> [String: Data] {
    guard let attachments = Element(all, at: 0), attachments.id == .attachments else { return [:] }
    var fonts: [String: Data] = [:]
    for file in Element.all(in: all, from: attachments.body, to: attachments.end) where file.id == .attachedFile {
      let fields = Element.all(in: all, from: file.body, to: file.end)
      func bytes(_ id: Element.Id) -> Data? { fields.first { $0.id == id }?.bytes(in: all) }
      func text(_ id: Element.Id) -> String { bytes(id).map { String(decoding: $0, as: UTF8.self) } ?? "" }
      let name = text(.fileName)
      guard isFont(name, text(.fileType).lowercased()), let data = bytes(.fileData) else { continue }
      fonts[name.isEmpty ? "font-\(fonts.count)" : name] = data
    }
    return fonts
  }

  /// Many files call them by a type of their own making, or by none.
  private static func isFont(_ name: String, _ type: String) -> Bool {
    if type.contains("font") || type.contains("truetype") || type.contains("opentype") { return true }
    guard type.isEmpty || type == "application/octet-stream" else { return false }
    return ["ttf", "otf", "ttc", "otc"].contains { name.lowercased().hasSuffix(".\($0)") }
  }
}

/// One element of a Matroska file: a number for what it is, its length, and what it holds.
private struct Element {
  enum Id: Int {
    case file = 0x1A45_DFA3
    case film = 0x1853_8067
    case places = 0x114D_9B74
    case place = 0x4DBB
    case placeId = 0x53AB
    case placeOffset = 0x53AC
    case attachments = 0x1941_A469
    case attachedFile = 0x61A7
    case fileName = 0x466E
    case fileType = 0x4660
    case fileData = 0x465C
  }

  /// Nil: one that nobody asks for.
  let id: Id?
  /// Its first byte, and that of what it holds.
  let start: Int
  let body: Int
  /// The byte behind it. Nil: it doesn't say, as in a film that was sent while it was made.
  let end: Int?

  /// Nil: `data` has no whole head of one there.
  init?(_ data: Data, at start: Int) {
    guard let id = Self.number(data, at: start, most: 4, keepsMark: true),
      let length = Self.number(data, at: start + id.bytes, most: 8, keepsMark: false)
    else { return nil }
    self.id = Id(rawValue: id.value)
    self.start = start
    body = start + id.bytes + length.bytes
    let (end, isTooFar) = body.addingReportingOverflow(length.value)
    // All ones is the word for "unknown".
    self.end = length.value == (1 << (7 * length.bytes)) - 1 || isTooFar ? nil : end
  }

  /// Those that stand behind each other, up to `end` or to where `data` ends.
  static func all(in data: Data, from start: Int, to end: Int? = nil) -> [Element] {
    var (all, next) = ([Element](), start)
    while next < end ?? data.count, let element = Element(data, at: next) {
      // One that reaches out of what holds it is made up, and many such would each take the same bytes again.
      if let end, let last = element.end, last > end { break }
      all.append(element)
      guard let end = element.end else { break }
      next = end
    }
    return all
  }

  /// Nil: `data` doesn't have all of it.
  func bytes(in data: Data) -> Data? {
    guard let end, end <= data.count else { return nil }
    return Data(data[(data.startIndex + body)..<(data.startIndex + end)])
  }

  func number(in data: Data) -> Int? {
    guard let bytes = bytes(in: data), bytes.count < 8 || bytes.count == 8 && bytes[0] < 0x80 else { return nil }
    return bytes.reduce(0) { $0 << 8 | Int($1) }
  }

  /// A number says by the zeros it begins with how many bytes it has.
  private static func number(_ data: Data, at place: Int, most: Int, keepsMark: Bool) -> (value: Int, bytes: Int)? {
    guard place >= 0, place < data.count else { return nil }
    let first = data[data.startIndex + place]
    let bytes = first.leadingZeroBitCount + 1
    guard bytes <= most, place + bytes <= data.count else { return nil }
    let rest = data[(data.startIndex + place + 1)..<(data.startIndex + place + bytes)]
    return (rest.reduce(Int(keepsMark ? first : first & (0xFF >> UInt8(bytes)))) { $0 << 8 | Int($1) }, bytes)
  }
}
