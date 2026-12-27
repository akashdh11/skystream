import SkyPlayerCore
import XCTest

final class ScreenCoverTests: XCTestCase {
  func testAPictureFillsAScreenByItsShorterMeasure() {
    let screens: [(Double, Double, Int?)] = [
      (1206, 2622, 1206),  // iPhone 17 Pro
      (1320, 2868, 1320),  // iPhone 17 Pro Max
      (750, 1334, 750),  // iPhone SE
      (1640, 2360, 1328),  // iPad 11"
      (1668, 2420, 1361),  // iPad Pro 11"
      (2064, 2752, 1548),  // iPad Pro 13"
      (3024, 1964, 1701),  // MacBook Pro 14"
      (3840, 2160, 2160), (1920, 1080, 1080),
      (0, 0, nil), (0, 1080, nil), (.nan, 1080, nil), (.infinity, 1080, nil),
    ]
    for (width, height, lines) in screens {
      XCTAssertEqual(ScreenCover.lines(ofScreen: width, height), lines, "\(width)×\(height)")
      XCTAssertEqual(ScreenCover.lines(ofScreen: height, width), lines, "\(height)×\(width)")
    }
  }

  func testInAViewThePictureIsAsWideOrAsHighAsTheView() {
    let views: [(Double, Double, Int?)] = [
      (2752, 2064, 1548), (2064, 2752, 1161), (2622, 1206, 1206), (1206, 2622, 678), (400, 225, 225),
      (0, 225, nil), (400, 0, nil), (.nan, 225, nil), (400, .infinity, nil),
    ]
    for (width, height, lines) in views {
      XCTAssertEqual(ScreenCover.lines(ofView: width, height), lines, "\(width)×\(height)")
    }
  }

  private let all = [(640, 360), (854, 480), (1280, 720), (1920, 1080), (2560, 1440), (3840, 2160)]

  private func height(_ pictures: [(Int, Int)], for screen: Int?) -> Int? {
    ScreenCover.height(of: pictures.map { (width: $0.0, height: $0.1) }, for: screen)
  }

  func testTheSmallestQualityThatCoversTheScreen() {
    let limits: [(Int, Int?)] = [
      (750, 720), (900, 720), (901, 1080), (1206, 1080), (1320, 1080), (1350, 1080), (1351, 1440), (1701, 1440),
      (2160, 2160), (2700, 2160), (2701, nil),
    ]
    for (screen, limit) in limits { XCTAssertEqual(height(all, for: screen), limit, "\(screen)") }
  }

  func testWithOnly1080And4KABigScreenTakes4K() {
    let two = [(1920, 1080), (3840, 2160)]
    for screen in [750, 1206, 1320, 1328] { XCTAssertEqual(height(two, for: screen), 1080, "\(screen)") }
    for screen in [1361, 1548, 1701, 2160] { XCTAssertEqual(height(two, for: screen), 2160, "\(screen)") }
  }

  func testAWideFilmCountsAsWhatItWouldBeIn16To9() {
    let wide = [(1280, 536), (1920, 804), (3840, 1608)]
    XCTAssertEqual(height(wide, for: 1206), 804)
    XCTAssertEqual(height(wide, for: 1701), 1608)
    XCTAssertEqual(height([(1440, 1080), (720, 540)], for: 1206), 1080, "4:3")
    XCTAssertEqual(height([(720, 1280), (1080, 1920), (2160, 3840)], for: 1206), 1920, "upright")
  }

  /// One and the same quality for the viewer.
  func testOfTwoShapesWithTheSameLinesBothMayBeTaken() {
    XCTAssertEqual(height([(1920, 804), (1440, 1080), (3840, 2160)], for: 1206), 1080)
  }

  func testNoLimitWhereNoneIsEnoughOrNobodyKnowsTheScreen() {
    XCTAssertNil(height([(1280, 720), (854, 480)], for: 1206))
    XCTAssertNil(height(all, for: nil))
    XCTAssertNil(height([], for: nil))
  }

  func testBeforeTheQualitiesAreKnownItIs1080WhereThatIsEnough() {
    XCTAssertEqual(height([], for: 750), 1080)
    XCTAssertEqual(height([], for: 1350), 1080)
    XCTAssertNil(height([], for: 1351))
  }

  func testAPictureWithoutAWidthCountsByItsHeight() {
    XCTAssertEqual(ScreenCover.height(of: [(width: nil, height: 1080), (width: 0, height: 2160)], for: 1206), 1080)
  }
}
