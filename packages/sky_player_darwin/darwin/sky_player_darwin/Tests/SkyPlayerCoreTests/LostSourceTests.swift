import XCTest

@testable import SkyPlayerCore

final class LostSourceTests: XCTestCase {
  func testItIsAskedThreeTimesAndThenLoadedAnew() {
    var source = LostSource()
    XCTAssertEqual((0..<5).map { source.isGone(now: Double($0)) }, [0, 1, 2, nil, nil])
  }

  /// What was in the buffer plays on for some seconds, and the server is still away.
  func testOnlyTenSecondsThatPlayMakeItNew() {
    for (seconds, wait) in [(9.0, 1.0), (10, 0)] {
      var source = LostSource()
      XCTAssertEqual(source.isGone(now: 0), 0)
      for now in stride(from: 1.0, through: 1 + seconds, by: 1) { source.plays(now: now) }
      XCTAssertEqual(source.isGone(now: 1 + seconds), wait, "\(seconds) s")
    }
  }

  func testWhatPlayedBeforeTheLastLossDoesNotCount() {
    var source = LostSource()
    source.plays(now: 0)
    XCTAssertEqual(source.isGone(now: 100), 0)
    XCTAssertEqual(source.isGone(now: 101), 1)
    source.plays(now: 102)
    XCTAssertEqual(source.isGone(now: 103), 2)
    XCTAssertNil(source.isGone(now: 104))
  }
}
