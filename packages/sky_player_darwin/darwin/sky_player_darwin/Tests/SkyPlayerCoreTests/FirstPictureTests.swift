import XCTest

@testable import SkyPlayerCore

final class FirstPictureTests: XCTestCase {
  private var picture = FirstPicture()

  private func isUp(_ now: Double, load: Int = 1, engine: Bool = false, ready: Bool = true, layer: Bool = true) -> Bool
  {
    picture.isUp(load: load, engineSays: engine, isReady: ready, layerHasOne: layer, now: now)
  }

  func testTheEnginesWordCountsAtOnce() {
    XCTAssertTrue(isUp(0, engine: true, ready: false, layer: false))
    XCTAssertFalse(isUp(1, layer: false), "the engine loads again by itself, and takes its word back")
  }

  func testALayerThatNeverLetGoCountsAfterAMoment() {
    XCTAssertFalse(isUp(0, ready: false))
    XCTAssertFalse(isUp(1))
    XCTAssertFalse(isUp(1.4))
    XCTAssertTrue(isUp(1.5))
    XCTAssertTrue(isUp(1.6, layer: false), "a picture that was there stays")
  }

  func testThePictureOfTheFilmBeforeIsNoneOfThisOne() {
    XCTAssertFalse(isUp(0))
    XCTAssertFalse(isUp(0.1, layer: false), "taken away")
    XCTAssertFalse(isUp(3), "it counts from its own beginning")
    XCTAssertTrue(isUp(3.5))
  }

  func testEveryLoadCountsAnew() {
    _ = isUp(0)
    XCTAssertTrue(isUp(1))
    XCTAssertFalse(isUp(1.1, load: 2))
    XCTAssertFalse(isUp(1.5, load: 2))
    XCTAssertTrue(isUp(1.6, load: 2))
    XCTAssertFalse(isUp(2, load: 2, ready: false), "the same load, begun again by the engine")
    XCTAssertFalse(isUp(2.1, load: 2))
  }
}
