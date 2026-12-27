import XCTest

@testable import SkyPlayerCore

final class LegibleCuesTests: XCTestCase {
  private typealias Run = LegibleCues.Run

  /// `1.0-2.5 text` for each, and `1.0- text` while the end isn't known.
  private func lines(_ all: LegibleCues) -> [String] {
    all.cues.map { cue in
      let isOpen = cue.end == cue.start + LegibleCues.secondsUntilItsEndIsKnown
      return "\(cue.start)-\(isOpen ? "" : "\(cue.end)") \(cue.spans.map(\.text).joined())"
    }
  }

  func testALineLastsUntilTheNextChange() {
    var all = LegibleCues()
    all.take([[Run("one")]], at: 0)
    XCTAssertEqual(lines(all), ["0.0- one"])
    all.take([], at: 3)
    XCTAssertEqual(lines(all), ["0.0-3.0 one"])
    all.take([[Run("two")]], at: 4)
    all.take([[Run("three")]], at: 6)
    XCTAssertEqual(lines(all), ["0.0-3.0 one", "4.0-6.0 two", "6.0- three"])
    XCTAssertEqual(all.cues.map(\.id), [1, 2, 3])
  }

  /// With each change comes all that shows, so a line that stays is told again.
  func testALineThatStaysIsStillTheSame() {
    var all = LegibleCues()
    all.take([[Run("long")]], at: 1)
    all.take([[Run("long")], [Run("short", linePercent: 5)]], at: 2)
    all.take([[Run("long")]], at: 3)
    all.take([], at: 4)
    XCTAssertEqual(lines(all), ["1.0-4.0 long", "2.0-3.0 short"])
    XCTAssertEqual(all.cues.map(\.placement), [.bottom, .top])
  }

  func testTwoAlikeAtOnceAreTwo() {
    var all = LegibleCues()
    all.take([[Run("la")]], at: 1)
    all.take([[Run("la")], [Run("la")]], at: 2)
    all.take([[Run("la")]], at: 3)
    XCTAssertEqual(lines(all), ["1.0- la", "2.0-3.0 la"])
  }

  func testAfterAJumpNothingOldIsLeft() {
    var all = LegibleCues()
    all.take([[Run("old")]], at: 60)
    all.flush()
    XCTAssertEqual(all.cues, [])
    all.take([[Run("new")]], at: 5)
    XCTAssertEqual(lines(all), ["5.0- new"])
    XCTAssertEqual(all.cues.map(\.id), [2], "an id is never another line's")
  }

  /// A change that is told once more takes the place of the first time, and so does all behind it.
  func testWhatIsToldAnewCounts() {
    var all = LegibleCues()
    all.take([[Run("one")]], at: 1)
    all.take([[Run("two")]], at: 2)
    all.take([[Run("three")]], at: 2)
    XCTAssertEqual(lines(all), ["1.0-2.0 one", "2.0- three"])
    all.take([[Run("one")]], at: 1)
    XCTAssertEqual(lines(all), ["1.0- one"])
  }

  func testATimeThatIsNoneIsLeftOut() {
    var all = LegibleCues()
    all.take([[Run("one")]], at: .nan)
    XCTAssertEqual(all.cues, [])
  }

  func testAFilmsLinesDontPileUp() {
    var all = LegibleCues()
    for line in 0..<500 { all.take([[Run("\(line)")]], at: Double(line)) }
    XCTAssertEqual(all.cues.count, LegibleCues.kept)
    XCTAssertEqual(all.cues.last?.spans.first?.text, "499")
  }

  /// The words are those AVPlayer had for a WebVTT line of each kind (macOS 27.3).
  func testTheLookOfALine() {
    let white = [1.0, 1, 1, 1]
    let read = LegibleCues.read([
      Run("plain ", argb: white, linePercent: 100), Run("bold", bold: true, argb: white, linePercent: 102.1875),
      Run(" ", argb: white), Run("italic", italic: true, argb: white), Run("under", underline: true, argb: white),
      Run("yellow", argb: [1, 1, 1, 0]), Run("warm", argb: [1, 1, 0.800000011920929, 0]),
    ])
    XCTAssertEqual(
      read.spans,
      [
        SkyCueSpan("plain "), SkyCueSpan("bold", bold: true), SkyCueSpan(" "), SkyCueSpan("italic", italic: true),
        SkyCueSpan("under", underline: true), SkyCueSpan("yellow", textArgb: 0xFFFF_FF00),
        SkyCueSpan("warm", textArgb: 0xFFFF_CC00),
      ])
    XCTAssertEqual(read.placement, .bottom)
  }

  func testWhereALineStands() {
    let places: [(Double?, SkyCuePlacement)] = [
      (0, .top), (5, .top), (33, .top), (50, .middle), (66, .middle), (85, .bottom), (100, .bottom), (102.2, .bottom),
      (nil, .bottom),
    ]
    for (percent, place) in places {
      XCTAssertEqual(LegibleCues.read([Run("a", linePercent: percent)]).placement, place, "\(percent ?? -1)")
    }
  }

  func testALineOfBlanksIsNone() {
    var all = LegibleCues()
    all.take([[Run(" \n ")], []], at: 1)
    XCTAssertEqual(all.cues, [])
  }
}
