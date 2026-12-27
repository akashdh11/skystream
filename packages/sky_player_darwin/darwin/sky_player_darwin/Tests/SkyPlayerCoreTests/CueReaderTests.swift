import XCTest

@testable import SkyPlayerCore

final class CueReaderTests: XCTestCase {
  private struct Line {
    var id: Int
    var start: Double
    var end: Double
    var text: String
  }

  private var asked: [Int] = []

  private func take(_ lines: [Line], by reader: inout CueReader) -> [SkyCue] {
    func place(_ line: Line) -> (id: Int, start: Double, end: Double) { (line.id, line.start, line.end) }
    return reader.take(lines, at: place) { line in
      asked.append(line.id)
      return CueText(spans: line.text.isEmpty ? [] : [SkyCueSpan(line.text)], placement: .top)
    }
  }

  func testOnlyWhatIsNewIsRead() {
    var reader = CueReader()
    let first = [Line(id: 7, start: 1, end: 2, text: "one"), Line(id: 8, start: 3, end: 4, text: "two")]
    XCTAssertEqual(
      take(first, by: &reader),
      [
        SkyCue(id: 7, start: 1, end: 2, spans: [SkyCueSpan("one")], placement: .top),
        SkyCue(id: 8, start: 3, end: 4, spans: [SkyCueSpan("two")], placement: .top),
      ])
    XCTAssertEqual(asked, [7, 8])
    XCTAssertEqual(
      take(first.suffix(1) + [Line(id: 9, start: 5, end: 6, text: "three")], by: &reader).map(\.id), [8, 9])
    XCTAssertEqual(asked, [7, 8, 9])
  }

  /// A picture says when it goes only with the next one, and a rolling caption likewise.
  func testACueThatComesAgainWithAnotherEndHasThatEnd() {
    var reader = CueReader()
    _ = take([Line(id: 1, start: 1, end: 9999, text: "one")], by: &reader)
    let cues = take([Line(id: 1, start: 1, end: 4, text: "one")], by: &reader)
    XCTAssertEqual(cues.map(\.end), [4])
  }

  /// Another track may count from the beginning again.
  func testAfterForgettingTheSameNumberIsAnotherCue() {
    var reader = CueReader()
    _ = take([Line(id: 1, start: 1, end: 2, text: "one")], by: &reader)
    reader.forget()
    XCTAssertEqual(
      take([Line(id: 1, start: 1, end: 2, text: "uno")], by: &reader).flatMap(\.spans).map(\.text), ["uno"])
  }

  /// A drawing has no text, but it has a time: whoever draws the file's own style needs it.
  func testACueWithoutTextStays() {
    var reader = CueReader()
    XCTAssertEqual(take([Line(id: 1, start: 1, end: 2, text: "")], by: &reader).map(\.spans), [[]])
  }
}
