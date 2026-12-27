/// Text with the tags of WebVTT and SubRip in it. AetherEngine takes them off its cues, all but those of the subtitles
/// that a live HLS stream brings along.
public enum TaggedText {
  public static func text(_ text: String) -> CueText {
    var rest = text.unicodeScalars[...]
    var spans: [SkyCueSpan] = []
    var tags = OpenTags()
    var overrides = AssOverrides()

    while let mark = rest.firstIndex(where: { $0 == "<" || $0 == "&" || $0 == "{" }) {
      spans.write(rest[..<mark], tags.style)
      rest = rest[mark...]
      if let tag = tag(&rest) {
        tags.read(tag)
      } else if let letter = letter(&rest) {
        spans.write(String(letter).unicodeScalars[...], tags.style)
      } else if rest.dropFirst().first == "\\", let block = AssOverrides.block(&rest) {
        // SubRip has borrowed `{\an8}` from ASS, for a line at the top.
        var style = tags.style
        overrides.read(block, style: &style)
      } else {
        spans.write(rest.prefix(1), tags.style)
        rest = rest.dropFirst()
      }
    }
    spans.write(rest, tags.style)
    return CueText(spans: spans.withoutOuterBlanks(), placement: overrides.placement ?? .bottom)
  }

  /// Takes the tag off that `rest` begins with, and gives what is inside, in small letters. "I <3 you" has none.
  private static func tag(_ rest: inout Substring.UnicodeScalarView) -> String? {
    guard rest.first == "<" else { return nil }
    let inside = rest.dropFirst()
    guard let end = inside.firstIndex(where: { $0 == "<" || $0 == ">" }), inside[end] == ">" else { return nil }
    let tag = String(inside[..<end]).lowercased()
    // A name, the end of one, or the time at which the words behind it are sung.
    guard let start = tag.first, start == "/" || ("a"..."z").contains(start) || tag.allSatisfy("0123456789:.".contains)
    else { return nil }
    rest = inside[end...].dropFirst()
    return tag
  }

  /// Takes a letter off that `rest` begins with by its name or number: `&amp;`, `&#39;`, `&#x27;`.
  private static func letter(_ rest: inout Substring.UnicodeScalarView) -> Unicode.Scalar? {
    guard rest.first == "&", let end = rest.prefix(10).firstIndex(of: ";") else { return nil }
    let name = String(rest[..<end].dropFirst())
    let number =
      name.hasPrefix("#x") ? UInt32(name.dropFirst(2), radix: 16) : name.hasPrefix("#") ? UInt32(name.dropFirst()) : nil
    guard let letter = letters[name] ?? number.flatMap(Unicode.Scalar.init) else { return nil }
    rest = rest[end...].dropFirst()
    return letter
  }

  private static let letters: [String: Unicode.Scalar] = [
    "amp": "&", "lt": "<", "gt": ">", "nbsp": "\u{A0}", "lrm": "\u{200E}", "rlm": "\u{200F}", "quot": "\"", "apos": "'",
  ]
}

/// What the tags that are open make of the text. They are counted, so that it does no harm when some are closed in the
/// wrong order or not at all.
private struct OpenTags {
  private var bold = 0, italic = 0, underline = 0
  /// For every open `<c>` and `<font>` the colour it brings, or the one around it.
  private var colours: [UInt32?] = []

  var style: SkyCueSpan {
    SkyCueSpan("", bold: bold > 0, italic: italic > 0, underline: underline > 0, textArgb: colours.last ?? nil)
  }

  mutating func read(_ tag: String) {
    let isEnd = tag.hasPrefix("/")
    let step = isEnd ? -1 : 1
    switch tag.drop(while: { $0 == "/" }).prefix(while: \.isLetter) {
    case "b": bold = max(0, bold + step)
    case "i": italic = max(0, italic + step)
    case "u": underline = max(0, underline + step)
    case "c", "font":
      if isEnd { _ = colours.popLast() } else { colours.append(Self.colour(in: tag) ?? style.textArgb) }
    default: break
    }
  }

  /// `c.yellow`, `font color="yellow"` or `font color="#ffff00"`.
  private static func colour(in tag: String) -> UInt32? {
    let words = tag.split { ". =\"'#".contains($0) }
    let values = words.first == "font" ? words.drop { $0 != "color" }.dropFirst().prefix(1) : words.dropFirst()
    return values.compactMap { word in
      named[word] ?? (word.count == 6 ? UInt32(word, radix: 16).map { 0xFF00_0000 | $0 } : nil)
    }.first
  }

  /// WebVTT's own.
  private static let named: [Substring: UInt32] = [
    "white": 0xFFFF_FFFF, "lime": 0xFF00_FF00, "cyan": 0xFF00_FFFF, "red": 0xFFFF_0000, "yellow": 0xFFFF_FF00,
    "magenta": 0xFFFF_00FF, "blue": 0xFF00_00FF, "black": 0xFF00_0000,
  ]
}
