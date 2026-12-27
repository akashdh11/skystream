/// The cues of one text track, and which of them show at a time.
///
/// AetherEngine hands over the whole list again for each cue it adds, and a clock asks many times a second. So a list
/// in order is taken as it is, and a question looks only at the cues near its answer.
public struct CueTimeline: Sendable {
  /// How long a cue stays that doesn't say it. AetherEngine gives a line without a length as much.
  private static let secondsWithoutAnEnd = 5.0

  /// In the order in which they show: by start, then by id.
  private var cues: [SkyCue] = []
  /// A tree over `cues`: 1 stands for all of them, 2n and 2n + 1 for the halves of n, and each says when the last one
  /// in it ends. A cue may stay for a whole film, so the starts alone don't say how far back to look.
  private var latestEnds: [Double] = []

  public init() {}

  /// `cues` take the place of all the old ones. One whose end isn't behind its start goes after some seconds, and one
  /// without a start is left out.
  public mutating func replace(_ cues: [SkyCue]) {
    self.cues = Self.areInOrder(cues) ? cues : cues.compactMap(Self.mended).sorted(by: Self.showsFirst)
    var width = 1
    while width < self.cues.count { width *= 2 }
    latestEnds = Array(repeating: -.infinity, count: 2 * width)
    for index in self.cues.indices { latestEnds[width + index] = self.cues[index].end }
    for node in stride(from: width - 1, to: 0, by: -1) {
      latestEnds[node] = max(latestEnds[2 * node], latestEnds[2 * node + 1])
    }
  }

  /// The cues that show at `time`, by start and then by id. A cue shows from its start until just before its end.
  public func cues(at time: Double) -> [SkyCue] {
    var showing: [SkyCue] = []
    collect(1, 0..<latestEnds.count / 2, started: startedCount(at: time), at: time, into: &showing)
    return showing
  }

  /// When `cues(at:)` answers differently for the first time after `time`. Nil: never again.
  public func nextChange(after time: Double) -> Double? {
    let started = startedCount(at: time)
    let nextStart = started < cues.count ? cues[started].start : nil
    let nextEnd = cues(at: time).map(\.end).min()
    return [nextStart, nextEnd].compactMap { $0 }.min()
  }

  /// How many cues have begun at `time`. In the order of `cues` these are the first ones.
  private func startedCount(at time: Double) -> Int {
    var low = 0
    var high = cues.count
    while low < high {
      let middle = (low + high) / 2
      if cues[middle].start <= time { low = middle + 1 } else { high = middle }
    }
    return low
  }

  private func collect(
    _ node: Int, _ range: Range<Int>, started: Int, at time: Double, into showing: inout [SkyCue]
  ) {
    guard range.lowerBound < started, latestEnds[node] > time else { return }
    guard range.count > 1 else { return showing.append(cues[range.lowerBound]) }
    let middle = range.lowerBound + range.count / 2
    collect(2 * node, range.lowerBound..<middle, started: started, at: time, into: &showing)
    collect(2 * node + 1, middle..<range.upperBound, started: started, at: time, into: &showing)
  }

  private static func areInOrder(_ cues: [SkyCue]) -> Bool {
    cues.indices.allSatisfy { index in
      isSound(cues[index]) && (index == 0 || !showsFirst(cues[index], cues[index - 1]))
    }
  }

  private static func isSound(_ cue: SkyCue) -> Bool {
    cue.start.isFinite && cue.end.isFinite && cue.start < cue.end
  }

  private static func mended(_ cue: SkyCue) -> SkyCue? {
    guard cue.start.isFinite else { return nil }
    var cue = cue
    if !isSound(cue) { cue.end = cue.start + secondsWithoutAnEnd }
    return cue
  }

  private static func showsFirst(_ one: SkyCue, _ other: SkyCue) -> Bool {
    (one.start, one.id) < (other.start, other.id)
  }
}
