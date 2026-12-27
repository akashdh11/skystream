import SkyPlayerCore
import XCTest

final class CoreInfoTests: XCTestCase {
  func testTheFfmpegVersionIsThreeNumbers() {
    let parts = CoreInfo.mpvFfmpegVersion.split(separator: ".", omittingEmptySubsequences: false)
    XCTAssertEqual(parts.compactMap { Int($0) }.count, 3)
    XCTAssertEqual(parts.count, 3)
  }
}
