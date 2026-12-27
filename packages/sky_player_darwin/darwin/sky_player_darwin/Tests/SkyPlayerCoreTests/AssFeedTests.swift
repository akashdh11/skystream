import SkyPlayerCore
import XCTest

final class AssFeedTests: XCTestCase {
  private var feed = AssFeed()
  private let raw = [
    1: "0,0,Default,,0,0,0,,One", 2: "0,0,Default,,0,0,0,,Two", 3: "7,1,Sign,,0,0,0,,{\\pos(1,2)}A\n8,1,Sign,,0,0,0,,B",
  ]

  private func cue(_ id: Int, _ start: Double, _ end: Double) -> SkyCue {
    SkyCue(id: id, start: start, end: end, spans: [])
  }

  private func take(_ cues: SkyCue...) -> [String] { feed.take(cues) { raw[$0] }.map(\.event) }

  /// Many files number all their lines with 0, so libass can't be asked whether it has one.
  func testEachLineIsHandedOverOnce() {
    XCTAssertEqual(take(cue(1, 1, 2)), ["0,0,Default,,0,0,0,,One"])
    XCTAssertEqual(take(cue(1, 1, 2), cue(2, 1.5, 3)), ["0,0,Default,,0,0,0,,Two"])
    XCTAssertEqual(take(cue(2, 1.5, 3)), [])
    feed.forget()
    XCTAssertEqual(take(cue(2, 1.5, 3)), ["0,0,Default,,0,0,0,,Two"])
  }

  /// After a seek the engine reads it once more, and gives it another number.
  func testALineThatComesAgainIsTheSameOne() {
    XCTAssertEqual(feed.take([cue(1, 1, 2)]) { _ in raw[1] }.count, 1)
    XCTAssertEqual(feed.take([cue(40, 1, 2)]) { _ in raw[1] }, [])
    XCTAssertEqual(feed.take([cue(1, 5, 6)]) { _ in raw[1] }.count, 1)
  }

  func testTwoAlikeAtTheSameTimeAreTwo() {
    XCTAssertEqual(feed.take([cue(1, 1, 2), cue(2, 1, 2)]) { _ in raw[1] }.count, 2)
    XCTAssertEqual(feed.take([cue(1, 1, 2), cue(2, 1, 2)]) { _ in raw[1] }, [])
    XCTAssertEqual(feed.take([cue(1, 1, 2), cue(2, 1, 2), cue(3, 1, 2)]) { _ in raw[1] }.count, 1)
  }

  func testTimesAreInMilliseconds() {
    let line = feed.take([cue(1, 61.2345, 62.5)]) { raw[$0] }[0]
    XCTAssertEqual(line.startMs, 61234)
    XCTAssertEqual(line.lengthMs, 1266)
  }

  func testSeveralLinesInOneCueAreSeveralEvents() {
    XCTAssertEqual(take(cue(3, 1, 2)), ["7,1,Sign,,0,0,0,,{\\pos(1,2)}A", "8,1,Sign,,0,0,0,,B"])
  }

  func testWhatIsNoEventIsntHandedOver() {
    XCTAssertEqual(feed.take([cue(9, 1, 2)]) { _ in "Hello, you" }, [])
    XCTAssertEqual(feed.take([cue(9, 1, 2)]) { _ in nil }, [])
  }

  func testAFilmLongFeedIsEmptiedNowAndThen() {
    for id in 0..<AssFeed.most { _ = feed.take([cue(id, Double(id), Double(id) + 1)]) { _ in raw[1] } }
    XCTAssertTrue(feed.isFull)
    feed.forget()
    XCTAssertFalse(feed.isFull)
  }
}
