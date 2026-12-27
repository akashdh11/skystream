import XCTest

@testable import SkyPlayerCore

final class HeldPlayerTests: XCTestCase {
  func testAStartIsNoWait() {
    var held = HeldPlayer()
    held.look(isRebuffering: false, holds: true, now: 5)
    held.look(isRebuffering: false, holds: true, now: 5.9)
    XCTAssertFalse(held.isWaiting)
    held.look(isRebuffering: false, holds: false, now: 6)
    held.look(isRebuffering: false, holds: true, now: 9)
    XCTAssertFalse(held.isWaiting, "another start, which counts from its own beginning")
  }

  func testAWaitGoesOnUnderAnotherName() {
    var held = HeldPlayer()
    held.look(isRebuffering: true, holds: true, now: 5)
    XCTAssertTrue(held.isWaiting)
    held.look(isRebuffering: false, holds: true, now: 5.2)
    XCTAssertTrue(held.isWaiting, "a silent server: AVPlayer says that it looks how fast data comes")
    held.look(isRebuffering: false, holds: false, now: 9)
    XCTAssertFalse(held.isWaiting)
  }

  func testAStartThatTakesTooLongIsAWait() {
    var held = HeldPlayer()
    held.look(isRebuffering: false, holds: true, now: 5)
    held.look(isRebuffering: false, holds: true, now: 6)
    XCTAssertTrue(held.isWaiting)
  }
}
