import XCTest

@testable import SkyPlayerCore

final class CueTimelineTests: XCTestCase {
  func testACueShowsFromItsStartUntilJustBeforeItsEnd() {
    let timeline = timeline([cue(1, 1, 3), cue(2, 5, 7)])
    let table: [(time: Double, ids: [Int])] = [
      (-1, []), (0.999, []), (1, [1]), (2.999, [1]), (3, []), (4.999, []), (5, [2]), (6.999, [2]), (7, []), (1e9, []),
    ]
    for row in table {
      XCTAssertEqual(ids(timeline, at: row.time), row.ids, "at \(row.time)")
    }
  }

  func testCuesThatOverlapShowInTheOrderOfStartAndThenId() {
    let timeline = timeline([cue(9, 2, 6), cue(4, 2, 6), cue(12, 1, 4), cue(5, 3, 9)])
    XCTAssertEqual(ids(timeline, at: 3), [12, 4, 9, 5])
    XCTAssertEqual(ids(timeline, at: 5), [4, 9, 5])
  }

  func testTheNextChangeIsTheNearestStartOrEnd() {
    let timeline = timeline([cue(1, 1, 3), cue(2, 2, 10), cue(3, 5, 7), cue(4, 20, 21)])
    let table: [(time: Double, next: Double?)] = [
      (-5, 1), (0, 1), (1, 2), (2, 3), (2.5, 3), (3, 5), (5, 7), (7, 10), (10, 20), (20, 21), (21, nil), (99, nil),
    ]
    for row in table {
      XCTAssertEqual(timeline.nextChange(after: row.time), row.next, "after \(row.time)")
    }
  }

  /// Both tracks count their cues from one, and both show at the same time.
  func testTwoTracksHaveEachTheirOwnTimeline() {
    var first = timeline([cue(1, 1, 3), cue(2, 4, 6)])
    let second = timeline([cue(1, 2, 5)])
    XCTAssertEqual(ids(first, at: 2), [1])
    XCTAssertEqual(ids(second, at: 2), [1])
    first.replace([])
    XCTAssertEqual(ids(first, at: 2), [])
    XCTAssertEqual(ids(second, at: 2), [1])
  }

  func testANewListTakesThePlaceOfTheOld() {
    var timeline = timeline([cue(1, 0, 9)])
    timeline.replace([cue(2, 4, 5)])
    XCTAssertEqual(ids(timeline, at: 1), [])
    XCTAssertEqual(ids(timeline, at: 4), [2])
    timeline.replace([])
    XCTAssertEqual(ids(timeline, at: 4), [])
    XCTAssertNil(timeline.nextChange(after: 0))
  }

  func testACueWithoutAUsableEndGoesAfterFiveSeconds() {
    for end in [9.5, 10, -1, .nan, .infinity, -.infinity] {
      let timeline = timeline([cue(1, 10, end), cue(2, 30, 31)])
      XCTAssertEqual(ids(timeline, at: 10), [1], "end \(end)")
      XCTAssertEqual(timeline.nextChange(after: 10), 15, "end \(end)")
      XCTAssertEqual(ids(timeline, at: 15), [], "end \(end)")
      XCTAssertEqual(timeline.nextChange(after: 15), 30, "end \(end)")
    }
  }

  func testACueWithoutAStartIsLeftOut() {
    let timeline = timeline([cue(1, .nan, 4), cue(2, 1, 3), cue(3, .infinity, .infinity), cue(4, -.infinity, 9)])
    XCTAssertEqual(ids(timeline, at: 2), [2])
    XCTAssertEqual(timeline.nextChange(after: 0), 1)
    XCTAssertEqual(timeline.nextChange(after: 1), 3)
    XCTAssertNil(timeline.nextChange(after: 3))
  }

  /// Pictures go through it as well: their cues have no text.
  func testACueComesBackAsItWentIn() {
    let cue = SkyCue(id: 7, start: 1, end: 2, spans: [], placement: .top)
    XCTAssertEqual(timeline([cue]).cues(at: 1), [cue])
  }

  func testItAnswersLikeAWalkOverEveryCue() {
    var random = SplitMix(state: 1)
    for round in 0..<60 {
      let count = Int.random(in: 0...40, using: &random)
      let cues = (0..<count).map { id in
        let start = Double(Int.random(in: -4...40, using: &random)) / 2
        // Most are short, some last as long as the film.
        let length = Double(Int.random(in: 1...(id % 7 == 0 ? 80 : 6), using: &random)) / 2
        return cue(id, start, start + length)
      }
      let timeline = timeline(cues.shuffled(using: &random))
      for step in -12...130 {
        let time = Double(step) / 4
        let showing = cues.filter { $0.start <= time && time < $0.end }
        let walked = showing.sorted { ($0.start, $0.id) < ($1.start, $1.id) }.map(\.id)
        let next = (cues.map(\.start) + cues.map(\.end)).filter { $0 > time }.min()
        XCTAssertEqual(ids(timeline, at: time), walked, "round \(round), at \(time)")
        XCTAssertEqual(timeline.nextChange(after: time), next, "round \(round), after \(time)")
      }
    }
  }

  /// A long film with one cue that stays up from beginning to end, such as a watermark: a list sorted by start alone
  /// would then have to be walked every time.
  func testAFilmOfThousandsOfCuesIsNotWalkedOver() {
    let count = 20_000
    let film = [cue(0, 0, 1e6)] + (1..<count).map { cue($0, Double($0), Double($0) + 0.5) }
    var timeline = CueTimeline()
    var shown = 0
    let seconds = cpuSeconds {
      for _ in 0..<20 { timeline.replace(film) }
      for second in 0..<count {
        shown += timeline.cues(at: Double(second)).count
        _ = timeline.nextChange(after: Double(second))
      }
    }
    XCTAssertEqual(shown, 2 * count - 1)
    XCTAssertLessThan(seconds, 4)
  }

  private func cue(_ id: Int, _ start: Double, _ end: Double) -> SkyCue {
    SkyCue(id: id, start: start, end: end, spans: [SkyCueSpan("\(id)")])
  }

  private func timeline(_ cues: [SkyCue]) -> CueTimeline {
    var timeline = CueTimeline()
    timeline.replace(cues)
    return timeline
  }

  private func ids(_ timeline: CueTimeline, at time: Double) -> [Int] { timeline.cues(at: time).map(\.id) }
}

/// The same numbers in every run.
struct SplitMix: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var mixed = state
    mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
    mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
    return mixed ^ (mixed >> 31)
  }
}
