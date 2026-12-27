/// What a subtitle's own text says once its overrides or tags are read.
public struct CueText: Equatable, Sendable {
  /// Empty where there is nothing to read, as in a drawing.
  public var spans: [SkyCueSpan]
  public var placement: SkyCuePlacement

  public init(spans: [SkyCueSpan] = [], placement: SkyCuePlacement = .bottom) {
    self.spans = spans
    self.placement = placement
  }
}

extension SkyCuePlacement {
  /// From a key of the number pad, which is how ASS says where a line stands: 8 is the top, 5 the middle.
  public init(numpad key: Int) {
    switch key {
    case 4...6: self = .middle
    case 7...9: self = .top
    default: self = .bottom
    }
  }
}

// How the readers of text put their spans together. They go by scalars, since a mark that joins a brace to one letter
// would hide it from a reader of characters.
extension [SkyCueSpan] {
  /// Adds `text` with the look of `style`, which has no text itself. Neighbours of one look are one span.
  mutating func write(_ text: Substring.UnicodeScalarView, _ style: SkyCueSpan) {
    guard !text.isEmpty else { return }
    var look = last
    look?.text = ""
    if look != style { append(style) }
    self[count - 1].text.append(contentsOf: Substring(text))
  }

  /// The spans without the blanks and empty lines around the whole text, and none where there is nothing else.
  func withoutOuterBlanks() -> [SkyCueSpan] {
    func isText(_ scalar: Unicode.Scalar) -> Bool { !" \t\r\n".unicodeScalars.contains(scalar) }
    guard contains(where: { $0.text.unicodeScalars.contains { !$0.properties.isWhitespace } }),
      let first = firstIndex(where: { $0.text.unicodeScalars.contains(where: isText) }),
      let last = lastIndex(where: { $0.text.unicodeScalars.contains(where: isText) })
    else { return [] }
    var spans = self
    let end = spans[last].text.unicodeScalars
    spans[last].text = String(end[...(end.lastIndex(where: isText) ?? end.startIndex)])
    spans[first].text = String(spans[first].text.unicodeScalars.drop { !isText($0) })
    return Array(spans[first...last])
  }
}
