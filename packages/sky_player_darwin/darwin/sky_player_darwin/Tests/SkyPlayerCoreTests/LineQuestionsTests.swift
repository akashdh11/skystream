import XCTest

@testable import SkyPlayerCore

final class LineQuestionsTests: XCTestCase {
  /// At which looks somebody asks, and how many looks there are, over an hour of pause.
  private func asks(_ isLoaded: (Int) -> Bool) -> (asked: [Int], looks: Int) {
    var questions = LineQuestions()
    var (asked, looks) = ([Int](), 0)
    while !questions.isOver, looks < 14_400 {
      looks += 1
      if questions.look(isLoaded: isLoaded(looks)) { asked.append(looks) }
    }
    return (asked, looks)
  }

  func testFourTimesAndNoMore() {
    let all = asks { _ in true }
    XCTAssertEqual(all.asked, [1, 2, 3, 4])
    XCTAssertEqual(all.looks, 4)
  }

  func testNotBeforeThePlaceIsThere() {
    XCTAssertEqual(asks { $0 > 20 }.asked, [21, 22, 23, 24])
  }

  /// A film that is paused because it stalls.
  func testAPlaceThatNeverComesIsGivenUp() {
    let all = asks { _ in false }
    XCTAssertEqual(all.asked, [])
    XCTAssertEqual(Double(all.looks) * LineQuestions.period, 15)
  }
}
