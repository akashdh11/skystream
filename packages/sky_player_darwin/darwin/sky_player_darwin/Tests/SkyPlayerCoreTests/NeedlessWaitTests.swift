import XCTest

@testable import SkyPlayerCore

final class NeedlessWaitTests: XCTestCase {
  /// When it was told, looking four times a second.
  private func told(
    until end: Double = 12, at time: Double = 47.3, _ pieces: [ClosedRange<Double>], segment: Double? = 7,
    endOfList: Double? = nil, isWaiting: (Double) -> Bool = { _ in true }
  ) -> [Double] {
    var wait = NeedlessWait()
    return stride(from: 0, through: end, by: 0.25).filter {
      wait.look(
        isWaiting: isWaiting($0), at: time, pieces: pieces, segment: segment, endOfList: endOfList, now: $0)
    }
  }

  func testItIsToldAfterTwoSecondsAndThenNowAndThen() {
    // The server had been away, and the server had said nothing.
    for pieces in [[30.5...59.9], [53.3...83.2]] { XCTAssertEqual(told(pieces), [2, 7, 12], "\(pieces)") }
  }

  func testWhereThereIsTooLittleItWaitsRightly() {
    // Nothing, too little, another clock's, and a gap in which the picture would stand while the time runs.
    for pieces in [[], [30.5...52.0], [0.0...30.0], [60.0...90.0]] {
      XCTAssertEqual(told(pieces), [], "\(pieces)")
    }
    XCTAssertEqual(told([57.0...90.0], segment: 7), [2, 7, 12])
    XCTAssertEqual(told([57.0...90.0], segment: 4), [])
  }

  func testCloseToTheEndOfAListItNeedsNoMoreThanThereIs() {
    XCTAssertEqual(told([40.0...51.9]), [], "nobody knows that this is the end")
    XCTAssertEqual(told([40.0...51.9], endOfList: 52), [2, 7, 12])
    XCTAssertEqual(told([40.0...49.0], endOfList: 52), [], "a part is still missing")
    XCTAssertEqual(told([40.0...51.9], endOfList: 90), [])
  }

  func testWhileItPlaysNobodyWaits() {
    XCTAssertEqual(told([30.0...80.0]) { $0.truncatingRemainder(dividingBy: 2) != 0 }, [])
    XCTAssertEqual(told([30.0...80.0]) { $0 >= 5 }, [7, 12])
  }
}
