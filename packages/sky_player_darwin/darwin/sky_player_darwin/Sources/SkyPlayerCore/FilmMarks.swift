import Foundation

/// What a server says of the file behind an address. A later look tells by it whether another file is there now.
public struct FilmMarks: Sendable, Equatable {
  /// In bytes.
  public var size: Int64
  /// Whether it is a weak one is no matter of the file's.
  public var tag: String?
  /// `Last-Modified`, as the server writes it.
  public var date: String?
  /// So many seconds ago that was, by the server's own clock.
  public var age: Double?

  public init(size: Int64, tag: String? = nil, date: String? = nil, age: Double? = nil) {
    (self.size, self.tag, self.date, self.age) = (size, tag, date, age)
  }

  /// Nil where it doesn't say how large the file is.
  init?(_ answer: HTTPURLResponse) {
    func word(_ name: String) -> String? { answer.value(forHTTPHeaderField: name) }
    func time(_ name: String) -> Date? { word(name).flatMap(SkyFetcher.date) }
    let whole = word("Content-Range")?.split(separator: "/").last
    let size = answer.statusCode == 206 ? whole.flatMap { Int64($0) } : answer.expectedContentLength
    guard let size, size > 0 else { return nil }
    let tag = word("ETag").map { $0.hasPrefix("W/") ? String($0.dropFirst(2)) : $0 }
    let age = time("Date").flatMap { now in time("Last-Modified").map { now.timeIntervalSince($0) } }
    self.init(size: size, tag: tag, date: word("Last-Modified"), age: age)
  }

  /// A mark that only one of the two has says nothing.
  public func isSame(as other: FilmMarks) -> Bool {
    func fits(_ one: String?, _ two: String?) -> Bool { one == nil || two == nil || one == two }
    return size == other.size && fits(tag, other.tag) && fits(date, other.date)
  }

  /// Whether they are those of a film that was opened so many `seconds` ago with that `size`, if somebody has said it.
  /// Another file may have been put there meanwhile. A script that names each answer's own time can't be told from
  /// that.
  func areStill(_ size: Int64?, after seconds: Double) -> Bool {
    // The date has whole seconds.
    if let age, age < seconds + 2 { return false }
    return size.map { $0 == self.size } ?? (age != nil)
  }
}

extension SkyFetcher {
  /// Asks for as little of the film as it can. `headers` come from `RequestHeaders`.
  public static func marks(of film: URL, headers: [String: String]) async -> FilmMarks? {
    let headers = headers.merging(["Range": "bytes=0-1"]) { $1 }
    guard case .answer(let answer) = await get(film, headers: headers, seconds: 8, bytes: 1) else { return nil }
    return answer.marks
  }
}
