/// Hands the lines of a styled subtitle to libass, each when it first shows.
///
/// A line has to stay with libass while it shows: only so does it keep its place on the screen when another one goes. And
/// what libass has twice it draws twice. It could tell doubles by the number in each line, but many files write 0 there,
/// and the engine's own numbers change when it reads a line again after a seek. So lines are told apart by what they say.
public struct AssFeed: Sendable {
  public struct Line: Hashable, Sendable {
    /// `ReadOrder,Layer,Style,Name,MarginL,MarginR,MarginV,Effect,Text`.
    public let event: String
    public let startMs: Int64
    public let lengthMs: Int64
  }

  /// libass looks at all its lines for each picture.
  public static let most = 1000

  /// How often libass has each: some files draw a line on itself, for a thicker glow.
  private var known: [Line: Int] = [:]

  public init() {}

  /// Time to `forget`, once nothing shows.
  public var isFull: Bool { known.count >= Self.most }

  /// What libass doesn't have yet. `cues`: all that show. `raw`: a cue as the file has it, one event or several.
  public mutating func take(_ cues: [SkyCue], _ raw: (Int) -> String?) -> [Line] {
    var showing: [Line: Int] = [:]
    var new: [Line] = []
    for cue in cues {
      let (start, end) = (Int64(cue.start * 1000), Int64(cue.end * 1000))
      for event in raw(cue.id).map(AssText.lines) ?? [] {
        let line = Line(event: event, startMs: start, lengthMs: end - start)
        showing[line, default: 0] += 1
        guard showing[line, default: 0] > known[line, default: 0] else { continue }
        known[line, default: 0] += 1
        new.append(line)
      }
    }
    return new
  }

  /// libass has let go of all its lines.
  public mutating func forget() { known = [:] }
}
