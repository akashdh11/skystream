import Foundation

/// What an HLS playlist says of the stream. AetherEngine never finds out by itself that one is live.
public struct HlsPlaylist: Equatable, Sendable {
  /// It lists the variants of a stream. Whether the stream is live, only a variant's own playlist says.
  public var isMaster: Bool
  /// The addresses of a master's variants as they stand there, so mostly relative ones. Each of them once.
  public var variants: [String]
  public var isLive: Bool
  /// It is live and keeps all it has shown (`EVENT`): the window begins where the stream did.
  public var windowFromStart: Bool
  /// Of the first segment that it lists. Where it grows, the playlist has let go of what was there before, and no film
  /// does that. By itself it says nothing: a film may count from any number on.
  public var firstNumber: Int
  /// In seconds. No segment is longer, and a live playlist changes about as often.
  public var targetDuration: Double?

  public init(
    isMaster: Bool = false, variants: [String] = [], isLive: Bool = false, windowFromStart: Bool = false,
    firstNumber: Int = 0, targetDuration: Double? = nil
  ) {
    self.isMaster = isMaster
    self.variants = variants
    self.isLive = isLive
    self.windowFromStart = windowFromStart
    self.firstNumber = firstNumber
    self.targetDuration = targetDuration
  }

  /// Nil for text that is no playlist.
  ///
  /// `complete` is false when only the beginning was read. Such a playlist is never live: that of a long film, cut
  /// off, has no end either.
  public static func parse(_ text: String, complete: Bool) -> HlsPlaylist? {
    // By bytes: a playlist can have some megabytes, and Swift takes a CRLF for one character.
    let endsLine = { (byte: UInt8) in byte == 10 || byte == 13 }
    let start = text.utf8.starts(with: byteOrderMark) ? byteOrderMark.count : 0
    var lines = text.utf8.dropFirst(start).split(whereSeparator: endsLine)[...]
    guard lines.first?.starts(with: tag) == true else { return nil }

    // Half a line says something else than the whole one.
    if !complete, let last = text.utf8.last, !endsLine(last) { lines = lines.dropLast() }

    var playlist = HlsPlaylist()
    var type: String?
    var hasEnd = false
    for line in lines.dropFirst() {
      if let value = value(of: "#EXT-X-TARGETDURATION:", in: line) {
        playlist.targetDuration = Double(value).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
      } else if let value = value(of: "#EXT-X-PLAYLIST-TYPE:", in: line) {
        type = value
      } else if let value = value(of: "#EXT-X-MEDIA-SEQUENCE:", in: line) {
        playlist.firstNumber = Int(value).flatMap { numbers.contains($0) ? $0 : nil } ?? 0
      } else if line.starts(with: "#EXT-X-ENDLIST".utf8) {
        hasEnd = true
      } else if line.starts(with: "#EXT-X-STREAM-INF".utf8) {
        playlist.isMaster = true
      } else if playlist.isMaster, line.first != UInt8(ascii: "#") {
        let address = trimmed(line)
        if address.isEmpty || playlist.variants.contains(address) { continue }
        playlist.variants.append(address)
        if playlist.variants.count == mostVariants { break }
      }
    }
    playlist.isLive = complete && !playlist.isMaster && !hasEnd && type != "VOD"
    playlist.windowFromStart = playlist.isLive && type == "EVENT"
    return playlist
  }

  /// The address of the first part that says what is in the stream: of the header that MP4 has apart, else of the first
  /// segment. As it stands there.
  public static func firstPart(of text: String) -> String? {
    for line in text.utf8.split(whereSeparator: { $0 == 10 || $0 == 13 }) {
      if let map = value(of: "#EXT-X-MAP:", in: line), let address = address(in: map) {
        return address
      } else if line.first != UInt8(ascii: "#"), case let address = trimmed(line), !address.isEmpty {
        return address
      }
    }
    return nil
  }

  /// A part of a film.
  public struct Part: Equatable, Sendable {
    /// In seconds from the film's beginning, by the playlist's own count.
    public var start: Double
    public var end: Double
    /// As it stands there.
    public var address: String
    /// Where several parts are one file: its bytes in it.
    public var bytes: Range<Int>?
  }

  /// It names its parts' lengths in whole seconds alone.
  public static func isRounded(_ text: String) -> Bool {
    let lengths = text.utf8.split { $0 == 10 || $0 == 13 }.lazy.compactMap { value(of: "#EXTINF:", in: $0) }
    return !lengths.isEmpty && !lengths.contains { $0.prefix { $0 != "," }.contains(".") }
  }

  /// All parts of a playlist that isn't a master.
  public static func parts(of text: String) -> [Part] {
    var parts: [Part] = []
    var (length, bytes) = (Double?.none, Range<Int>?.none)
    for line in text.utf8.split(whereSeparator: { $0 == 10 || $0 == 13 }) {
      if let value = value(of: "#EXTINF:", in: line) {
        length = Double(value.prefix { $0 != "," }).flatMap { $0.isFinite && $0 >= 0 ? min($0, longestPart) : nil }
      } else if let value = value(of: "#EXT-X-BYTERANGE:", in: line) {
        // Without a beginning it goes on where the part before it ends.
        let numbers = value.split(separator: "@").map { Int($0) }
        guard let count = numbers.first ?? nil, count > 0 else { continue }
        let begin = numbers.count > 1 ? numbers[1] ?? 0 : parts.last?.bytes?.upperBound ?? 0
        if begin >= 0, begin <= Int.max - count { bytes = begin..<begin + count }
      } else if line.first != UInt8(ascii: "#"), case let address = trimmed(line), !address.isEmpty {
        let start = parts.last?.end ?? 0
        parts.append(Part(start: start, end: start + (length ?? 0), address: address, bytes: bytes))
        (length, bytes) = (nil, nil)
      }
    }
    return parts
  }

  /// The addresses of the sounds, or of the texts, that a master lists apart from its pictures. `like`: only the one of
  /// that name. Several can have it, in several languages. Nil: the master has none like it.
  public static func addresses(
    of type: SkyTrackType, like one: HlsStream.Rendition? = nil, in text: String
  ) -> [String]? {
    let kind = type == .audio ? "TYPE=AUDIO" : "TYPE=SUBTITLES"
    var all = text.utf8.split { $0 == 10 || $0 == 13 }.compactMap { value(of: "#EXT-X-MEDIA:", in: $0) }
      .filter { $0.contains(kind) }
    if let one {
      all = all.filter { line in one.name.map { line.contains("NAME=\"\($0)\"") } == true }
      let same = all.filter { line in one.language.map { line.contains("LANGUAGE=\"\($0)\"") } == true }
      guard let found = same.first ?? all.first else { return nil }
      all = [found]
    }
    return all.compactMap(address(in:))
  }

  /// `URI="…"` in the attributes of a tag.
  private static func address(in value: String) -> String? {
    value.range(of: "URI=\"").map { String(value[$0.upperBound...].prefix { $0 != "\"" }) }
  }

  /// Whoever runs a server writes what they like. With these nobody's sum runs over.
  private static let numbers = 0...(1 << 62)
  /// In seconds.
  private static let longestPart = 86_400.0
  /// No real master has more.
  private static let mostVariants = 64
  private static let tag = Array("#EXTM3U".utf8)
  private static let byteOrderMark = Array("\u{FEFF}".utf8)

  /// Whether a playlist can begin with these bytes. Most of what a server sends under a wrong type shows by its first.
  public static func canBegin(with data: Data) -> Bool {
    [[], byteOrderMark].contains { mark in
      guard data.starts(with: mark) else { return mark.starts(with: data) }
      let rest = data.dropFirst(mark.count).drop { $0 == 10 || $0 == 13 }
      return tag.starts(with: rest.prefix(tag.count))
    }
  }

  /// What stands behind `tag`. Nil for a line with another tag.
  private static func value(of tag: String, in line: Substring.UTF8View) -> String? {
    line.starts(with: tag.utf8) ? trimmed(line.dropFirst(tag.utf8.count)) : nil
  }

  private static func trimmed(_ line: Substring.UTF8View) -> String {
    String(decoding: line, as: UTF8.self).trimmingCharacters(in: .whitespaces)
  }
}

// A variant's address can carry a token.
extension HlsPlaylist: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String {
    let duration = targetDuration.map { "\($0) s" } ?? "-"
    return isMaster
      ? "HlsPlaylist(master, \(variants.isEmpty ? "no variant" : "with a variant"))"
      : "HlsPlaylist(live: \(isLive), from its start: \(windowFromStart), target duration: \(duration))"
  }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}

extension HlsPlaylist.Part: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "Part(\(start) to \(end) s)" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}
