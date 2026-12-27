import Foundation

/// The text of ASS subtitles, with what a plain line can show of their overrides: bold, italic, underline, the colour,
/// and whether it stands at the top, in the middle or at the bottom. The rest needs libass.
public enum AssText {
  /// An event as Matroska keeps it: `ReadOrder,Layer,Style,Name,MarginL,MarginR,MarginV,Effect,Text`. A line that is no
  /// event is text from its beginning.
  public static func event(_ line: String) -> CueText {
    guard let fields = fields(line) else { return text(line) }
    return text(String(fields[8]))
  }

  private static func fields(_ line: String) -> [Substring.UnicodeScalarView]? {
    let fields = line.unicodeScalars.split(separator: ",", maxSplits: 8, omittingEmptySubsequences: false)
    return fields.count == 9 && Int(String(fields[0])) != nil ? fields : nil
  }

  /// The events of a cue, which may have several.
  static func lines(_ cue: String) -> [String] {
    cue.unicodeScalars.split { $0 == "\n" || $0 == "\r" || $0 == "\0" }.map(String.init).filter { fields($0) != nil }
  }

  /// Kept, for making it takes ten times as long as asking it, and a typeset sign asks with each picture of the film.
  private static let moving = #/\\(move|t|fade?)[ \t]*\(|\\(k|K|kf|ko|kt)[ \t]*\d/#

  /// Whether an event of `cue` changes its look while it shows: it moves, fades, or is sung along.
  public static func moves(_ cue: String) -> Bool {
    lines(cue).compactMap(fields).contains { event in
      let effect = String(event[7]).trimmingCharacters(in: .whitespaces).lowercased()
      if effect.hasPrefix("banner;") || effect.hasPrefix("scroll ") { return true }
      var rest = event[8][...]
      while let brace = rest.firstIndex(of: "{") {
        rest = rest[brace...]
        guard let block = AssOverrides.block(&rest) else {
          rest = rest.dropFirst()
          continue
        }
        if String(block).contains(Self.moving) { return true }
      }
      return false
    }
  }

  /// The events that show together, a line for each, as mpv gives them in `sub-text/ass`. Those without text are left
  /// out.
  public static func events(_ lines: String) -> [CueText] {
    lines.unicodeScalars.split(separator: "\n").map { text(String($0)) }.filter { !$0.spans.isEmpty }
  }

  /// The text of one event.
  public static func text(_ text: String) -> CueText {
    var rest = text.unicodeScalars[...]
    var spans: [SkyCueSpan] = []
    var style = SkyCueSpan("")
    var overrides = AssOverrides()
    func write(_ text: Substring.UnicodeScalarView) {
      if !overrides.isDrawing { spans.write(text, style) }
    }

    while let mark = rest.firstIndex(where: { $0 == "{" || $0 == "\\" }) {
      write(rest[..<mark])
      rest = rest[mark...]
      if let block = AssOverrides.block(&rest) {
        overrides.read(block, style: &style)
      } else if let escaped = escaped(&rest) {
        write(escaped)
      } else {
        write(rest.prefix(1))
        rest = rest.dropFirst()
      }
    }
    write(rest)
    return CueText(spans: spans.withoutOuterBlanks(), placement: overrides.placement ?? .bottom)
  }

  /// Takes off what `rest` begins with if it is a backslash that says something, and gives the letter it stands for.
  /// Any other backslash is one of the text.
  private static func escaped(_ rest: inout Substring.UnicodeScalarView) -> Substring.UnicodeScalarView? {
    let letter: Substring.UnicodeScalarView
    switch String(rest.prefix(2)) {
    case "\\N", "\\n": letter = "\n".unicodeScalars[...]
    case "\\h": letter = "\u{A0}".unicodeScalars[...]
    case "\\{", "\\}": letter = rest.dropFirst().prefix(1)
    default: return nil
    }
    rest = rest.dropFirst(2)
    return letter
  }
}

/// The overrides of one event: the blocks in braces.
struct AssOverrides {
  /// For the whole event, wherever it stands in it. The first one counts, as in libass.
  private(set) var placement: SkyCuePlacement?
  /// What follows are the lines of a drawing, not text.
  private(set) var isDrawing = false

  /// Takes the block off that `rest` begins with, and gives what is inside. Nil for a brace that isn't closed before
  /// the next one opens: to take that for a block would swallow text.
  static func block(_ rest: inout Substring.UnicodeScalarView) -> Substring.UnicodeScalarView? {
    guard rest.first == "{" else { return nil }
    let inside = rest.dropFirst()
    guard let end = inside.firstIndex(where: { $0 == "{" || $0 == "}" }), inside[end] == "}" else { return nil }
    rest = inside[end...].dropFirst()
    return inside[..<end]
  }

  /// Reads the tags of a block. Each is a backslash and a name, with the value right behind it.
  mutating func read(_ block: Substring.UnicodeScalarView, style: inout SkyCueSpan) {
    var rest = block
    while let backslash = rest.firstIndex(of: "\\") {
      rest = rest[backslash...].dropFirst()
      let end = rest.firstIndex { $0 == "\\" || $0 == "(" } ?? rest.endIndex
      apply(String(rest[..<end]).trimmingCharacters(in: .whitespaces), to: &style)
      rest = rest[end...]
      // The tags in the brackets of `\t(…)` aren't true yet: they come by and by.
      var depth = 0
      rest = rest.drop { scalar in
        if scalar == "(" { depth += 1 } else if scalar == ")" { depth -= 1 }
        return depth > 0
      }
    }
  }

  private mutating func apply(_ tag: String, to style: inout SkyCueSpan) {
    guard let name = Self.names.first(where: tag.hasPrefix) else { return }
    let value = tag.dropFirst(name.count).trimmingCharacters(in: .whitespaces)
    // Without a value a tag takes itself back. One that only begins like ours, such as `\pos`, has no number here.
    let number = value.isEmpty ? 0 : Int(value.prefix { ("0"..."9").contains($0) })
    switch (name, number) {
    case ("r", _): style = SkyCueSpan("")
    case ("c", _), ("1c", _): style.textArgb = value.isEmpty ? nil : Self.colour(value) ?? style.textArgb
    // 1, or how heavy the letters are: 400 is usual, 700 is bold.
    case ("b", let weight?): style.bold = weight == 1 || weight >= 600
    case ("i", let number?): style.italic = number != 0
    case ("u", let number?): style.underline = number != 0
    case ("p", let scale?): isDrawing = scale != 0
    case ("an", let key?): placement = placement ?? SkyCuePlacement(numpad: key)
    case ("a", let number?): placement = placement ?? Self.oldPlacement(number)
    default: break
    }
  }

  /// The longer one first where two begin alike.
  private static let names = ["an", "1c", "a", "b", "c", "i", "p", "r", "u"]

  /// `&HBBGGRR&`, in 0xAARRGGBB. Files leave out the signs or the zeros in front, or have two digits more there.
  private static func colour(_ value: String) -> UInt32? {
    let digits = value.drop { "&Hh".contains($0) }.prefix(while: \.isHexDigit)
    guard let number = UInt32(digits.suffix(6), radix: 16) else { return nil }
    return 0xFF00_0000 | (number & 0xFF) << 16 | number & 0xFF00 | number >> 16
  }

  /// `\a` has numbers of its own: 1 to 3 at the bottom, 5 to 7 at the top, 9 to 11 in the middle. libass takes the 4
  /// and the 8 between them for a 5.
  private static func oldPlacement(_ number: Int) -> SkyCuePlacement {
    switch number {
    case 4...8: .top
    case 9...11: .middle
    default: .bottom
    }
  }
}
