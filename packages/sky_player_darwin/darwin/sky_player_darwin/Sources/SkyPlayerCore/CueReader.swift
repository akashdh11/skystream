/// AetherEngine hands over all the cues it holds, minutes of them, each time that one is added. Only what is new among
/// them is read.
public struct CueReader: Sendable {
  /// By the engine's number.
  private var known: [Int: SkyCue] = [:]

  public init() {}

  /// The cues for `lines`, in their order. `read` is asked for the text of those that weren't there the last time.
  /// `place`: a line that comes again with another end is the same line.
  public mutating func take<Line>(
    _ lines: [Line], at place: (Line) -> (id: Int, start: Double, end: Double), _ read: (Line) -> CueText
  ) -> [SkyCue] {
    let cues = lines.map { line in
      let (id, start, end) = place(line)
      if var cue = known[id], cue.start == start {
        cue.end = end
        return cue
      }
      let text = read(line)
      return SkyCue(id: id, start: start, end: end, spans: text.spans, placement: text.placement)
    }
    known = Dictionary(cues.map { ($0.id, $0) }) { _, last in last }
    return cues
  }

  /// Another track, or another load, may count from the beginning again.
  public mutating func forget() { known = [:] }
}
