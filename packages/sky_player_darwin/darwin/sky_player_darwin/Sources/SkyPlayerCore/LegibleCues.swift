/// The subtitles of HLS, as AVPlayer hands them over: at each change all lines that show from then on. When a line ends
/// it says only with the next change.
public struct LegibleCues: Equatable, Sendable {
  /// A part of a line with one look, in the words of Core Media's text attributes.
  public struct Run: Equatable, Sendable {
    public var text: String
    public var bold: Bool
    public var italic: Bool
    public var underline: Bool
    /// Alpha, red, green and blue, each from 0 to 1.
    public var argb: [Double]?
    /// How far down the line stands, in percent of the picture. 100, and more, is the usual place at the bottom.
    public var linePercent: Double?

    public init(
      _ text: String, bold: Bool = false, italic: Bool = false, underline: Bool = false, argb: [Double]? = nil,
      linePercent: Double? = nil
    ) {
      self.text = text
      self.bold = bold
      self.italic = italic
      self.underline = underline
      self.argb = argb
      self.linePercent = linePercent
    }
  }

  /// Longer than any line stays: its end isn't known yet.
  static let secondsUntilItsEndIsKnown = 3600.0
  /// More than show within the longest delay.
  static let kept = 100

  /// In the order in which they begin. The last ones may still be without their true end.
  public private(set) var cues: [SkyCue] = []
  private var lastId = 0

  public init() {}

  /// From `time` on, in seconds of the media, these lines show and no others.
  public mutating func take(_ lines: [[Run]], at time: Double) {
    guard time.isFinite else { return }
    var new = lines.map(Self.read).filter { !$0.spans.isEmpty }
    // Whatever was to come after this moment is told anew.
    cues.removeAll { $0.start >= time }
    for index in cues.indices where cues[index].end > time {
      let staying = new.firstIndex { $0.spans == cues[index].spans && $0.placement == cues[index].placement }
      if let staying { new.remove(at: staying) } else { cues[index].end = time }
    }
    for line in new {
      lastId += 1
      cues.append(
        SkyCue(
          id: lastId, start: time, end: time + Self.secondsUntilItsEndIsKnown, spans: line.spans,
          placement: line.placement))
    }
    cues.removeFirst(max(cues.count - Self.kept, 0))
  }

  /// The viewer went elsewhere: nothing that was told holds any more.
  public mutating func flush() { cues = [] }

  static func read(_ runs: [Run]) -> CueText {
    var spans: [SkyCueSpan] = []
    for run in runs {
      let style = SkyCueSpan(
        "", bold: run.bold, italic: run.italic, underline: run.underline, textArgb: colour(run.argb))
      spans.write(run.text.unicodeScalars[...], style)
    }
    return CueText(spans: spans.withoutOuterBlanks(), placement: placement(runs.first?.linePercent))
  }

  /// Nil for white: AVPlayer names it for each line that has no colour, and the viewer's own is for those.
  private static func colour(_ argb: [Double]?) -> UInt32? {
    guard let argb, argb.count == 4, argb.allSatisfy(\.isFinite) else { return nil }
    let value = argb.reduce(UInt32(0)) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
    return value == 0xFFFF_FFFF ? nil : value
  }

  private static func placement(_ percent: Double?) -> SkyCuePlacement {
    switch percent ?? 100 {
    case ..<34: .top
    case ..<67: .middle
    default: .bottom
    }
  }
}
