import CoreGraphics
import SkyPlayerCore
import XCTest

final class SubtitleFrameTests: XCTestCase {
  private let hd = CGSize(width: 1920, height: 1080)

  private func frame(
    _ view: CGSize, shown: CGSize? = nil, coded: CGSize? = nil, _ fit: SkyVideoFit = .fit, left: Double = 0,
    right: Double = 0
  ) throws -> SubtitleFrame {
    try XCTUnwrap(
      SubtitleFrame(view: view, shown: shown ?? hd, coded: coded ?? hd, fit: fit, left: left, right: right))
  }

  private func assertEqual(
    _ sides: (Double, Double), _ left: Double, _ right: Double, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertEqual(sides.0, left, accuracy: 0.01, file: file, line: line)
    XCTAssertEqual(sides.1, right, accuracy: 0.01, file: file, line: line)
  }

  private func assertEqual(_ one: CGRect, _ other: CGRect, file: StaticString = #filePath, line: UInt = #line) {
    for (a, b) in [
      (one.minX, other.minX), (one.minY, other.minY), (one.width, other.width), (one.height, other.height),
    ] {
      XCTAssertEqual(a, b, accuracy: 0.01, "\(one) instead of \(other)", file: file, line: line)
    }
  }

  // MARK: - the picture

  func testThePictureHasTheRectangleThatItsLayerGivesIt() throws {
    let phone = CGSize(width: 400, height: 800)
    assertEqual(try frame(phone).picture, CGRect(x: 0, y: 287.5, width: 400, height: 225))
    assertEqual(try frame(phone, .original).picture, CGRect(x: 0, y: 287.5, width: 400, height: 225))
    let wide = CGSize(width: 2100, height: 900)
    assertEqual(try frame(wide, .crop).picture, CGRect(x: 0, y: -140.625, width: 2100, height: 1181.25))
    assertEqual(try frame(wide, .stretch).picture, CGRect(x: 0, y: 0, width: 2100, height: 900))
  }

  func testWithoutAViewOrAPictureThereIsNoFrame() {
    XCTAssertNil(SubtitleFrame(view: .zero, shown: hd, coded: hd, fit: .fit))
    XCTAssertNil(SubtitleFrame(view: hd, shown: .zero, coded: hd, fit: .fit))
    // Where nobody knows how it is coded, it is coded as it is shown.
    XCTAssertEqual(SubtitleFrame(view: hd, shown: hd, coded: .zero, fit: .fit)?.coded, hd)
  }

  // MARK: - pictures on it

  private let low = CGRect(x: 0.25, y: 0.9, width: 0.5, height: 0.08)

  func testACanvasOfTheFilmsOwnShapeLiesOnThePicture() throws {
    let view = CGSize(width: 960, height: 640)
    let place = CGRect(x: 240, y: 50 + 0.9 * 540, width: 480, height: 0.08 * 540)
    assertEqual(try frame(view).places([(low, hd)])[0], place)
    // A canvas of another size, or none.
    assertEqual(try frame(view).places([(low, CGSize(width: 1280, height: 720))])[0], place)
    assertEqual(try frame(view).places([(low, .zero)])[0], place)
  }

  /// A film without its black bars, with the subtitles of the disc that had them.
  func testATallerCanvasKeepsItsWidthAndItsMiddle() throws {
    let film = CGSize(width: 1920, height: 800)
    let one = try frame(CGSize(width: 1920, height: 1200), shown: film, coded: film)
    // 0.5 of the canvas is the middle of the picture, and a line in its lower bar stands under the picture.
    assertEqual(
      one.places([(CGRect(x: 0, y: 0.5, width: 1, height: 0.1), hd)])[0],
      CGRect(x: 0, y: 600, width: 1920, height: 108))
    assertEqual(
      one.places([(low, hd)])[0], CGRect(x: 480, y: 60 + 972, width: 960, height: 86.4))
  }

  /// 1440 × 1080 pixels that are shown as 16:9.
  func testPixelsThatArentSquareStretchTheSubtitlesWithThePicture() throws {
    let one = try frame(CGSize(width: 1920, height: 1080), shown: hd, coded: CGSize(width: 1440, height: 1080))
    let canvas = CGSize(width: 1440, height: 1080)
    assertEqual(one.places([(low, canvas)])[0], CGRect(x: 480, y: 972, width: 960, height: 86.4))
  }

  func testWhatACropCutsOffComesBackTogether() throws {
    // 16:9 on a wider phone: 98 points of the picture are gone below, and as many above.
    let one = try frame(CGSize(width: 1400, height: 590), .crop)
    XCTAssertEqual(one.picture.height, 787.5, accuracy: 0.01)
    let upper = CGRect(x: 0.2, y: 0.80, width: 0.6, height: 0.05)
    let lower = CGRect(x: 0.2, y: 0.88, width: 0.6, height: 0.05)
    let places = one.places([(upper, hd), (lower, hd)])
    XCTAssertEqual(places[1].maxY, 590, accuracy: 0.01)
    // They keep the distance from each other.
    XCTAssertEqual(places[1].minY - places[0].minY, 0.08 * 787.5, accuracy: 0.01)
    let sign = one.places([(CGRect(x: 0.2, y: 0.02, width: 0.6, height: 0.05), hd)])[0]
    XCTAssertEqual(sign.minY, 0, accuracy: 0.01)
    // What is as large as the picture stays with it.
    assertEqual(one.places([(CGRect(x: 0, y: 0, width: 1, height: 1), hd)])[0], one.picture)
  }

  func testOneInTheMiddleStaysWhereItIs() throws {
    let one = try frame(CGSize(width: 1400, height: 590), .crop)
    let middle = CGRect(x: 0.4, y: 0.45, width: 0.2, height: 0.1)
    let place = one.places([(middle, hd), (CGRect(x: 0.2, y: 0.95, width: 0.6, height: 0.05), hd)])[0]
    XCTAssertEqual(place.midY, 295, accuracy: 0.01)
  }

  // MARK: - for libass

  func testLibassGetsTheViewAndHowFarThePictureIsFromItsEdges() throws {
    let bars = try frame(CGSize(width: 400, height: 800)).pixels(scale: 3, lift: 0)
    XCTAssertEqual([bars.width, bars.height], [1200, 2400])
    XCTAssertEqual([bars.top, bars.bottom, bars.left, bars.right], [863, 863, 0, 0])
    XCTAssertEqual([bars.codedWidth, bars.codedHeight], [1920, 1080])
    let crop = try frame(CGSize(width: 1400, height: 590), .crop).pixels(scale: 1, lift: 0)
    XCTAssertEqual([crop.top, crop.bottom, crop.left, crop.right], [-99, -99, 0, 0])
  }

  func testAVeryLargeViewIsDrawnAtFewerPixels() throws {
    let wall = try frame(CGSize(width: 2560, height: 1440)).pixels(scale: 2, lift: 0)
    XCTAssertEqual([wall.width, wall.height], [2560, 1440])
    XCTAssertEqual(wall.scale, 1, accuracy: 0.001)
    let small = try frame(CGSize(width: 800, height: 450)).pixels(scale: 2, lift: 0)
    XCTAssertEqual(small.scale, 2)
  }

  func testTextRisesAsFarAsTheControlsNeed() throws {
    XCTAssertEqual(try frame(hd).pixels(scale: 1, lift: 0.2).linePosition, 20, accuracy: 0.01)
    XCTAssertEqual(try frame(hd).pixels(scale: 1, lift: 0).linePosition, 0)
    // In a tall view the picture ends far above the controls: nothing has to rise.
    XCTAssertEqual(try frame(CGSize(width: 400, height: 800)).pixels(scale: 3, lift: 0.2).linePosition, 0)
    // 512.5 of 800 is the picture's lower edge, and 480 the controls' upper one: 32.5 of its 225.
    XCTAssertEqual(
      try frame(CGSize(width: 400, height: 800)).pixels(scale: 3, lift: 0.4).linePosition, 14.44, accuracy: 0.01)
    // With a crop libass counts from the edges of the view.
    XCTAssertEqual(
      try frame(CGSize(width: 1400, height: 590), .crop).pixels(scale: 1, lift: 0.1).linePosition, 10, accuracy: 0.01)
    XCTAssertEqual(try frame(hd).pixels(scale: 1, lift: 7).linePosition, 100)
    XCTAssertEqual(try frame(hd).pixels(scale: 1, lift: .nan).linePosition, 0)
  }

  // MARK: - beside what covers a side

  private let window = CGSize(width: 1600, height: 900)

  /// `rect` in a film that fills the window, as a subtitle says it.
  private func part(_ rect: CGRect) -> CGRect {
    CGRect(x: rect.minX / 1600, y: rect.minY / 900, width: rect.width / 1600, height: rect.height / 900)
  }

  func testPicturesAreLaidIntoTheRoomThatIsLeft() throws {
    let low = CGRect(x: 400, y: 783.333, width: 800, height: 83.333)
    let high = CGRect(x: 400, y: 33.333, width: 800, height: 83.333)
    let middle = CGRect(x: 600, y: 400, width: 400, height: 100)
    let right = try frame(window, right: 0.3)
    let places = right.places([(part(low), hd), (part(high), hd), (part(middle), hd)])
    assertEqual(places[0], CGRect(x: 280, y: 818.333, width: 560, height: 58.333))
    assertEqual(places[1], CGRect(x: 280, y: 23.333, width: 560, height: 58.333))
    assertEqual(places[2], CGRect(x: 420, y: 415, width: 280, height: 70))
    assertEqual(
      try frame(window, left: 0.3).places([(part(low), hd)])[0],
      CGRect(x: 760, y: 818.333, width: 560, height: 58.333))
  }

  func testAPlaneThatHasRoomEnoughStaysAsLarge() throws {
    let old = CGSize(width: 1440, height: 1080)
    let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
    assertEqual(try frame(window, shown: old, coded: old, right: 0.3).places([(whole, old)])[0].horizontal, 0, 1120)
    // Clear of it as it is.
    assertEqual(
      try frame(window, shown: old, coded: old, right: 0.125).places([(low, old)])[0],
      try frame(window, shown: old, coded: old).places([(low, old)])[0])
    // Narrower than the room, but partly under the panel: it only moves.
    let square = CGSize(width: 1000, height: 900)
    assertEqual(
      try frame(window, shown: square, coded: square, right: 0.3).places([(whole, square)])[0].horizontal, 60, 1060)
  }

  func testALineInTheDiscsBarKeepsToTheDiscsEdge() throws {
    let film = CGSize(width: 1920, height: 800)
    // The canvas is 900 high around a picture of 666.7.
    let place = try frame(window, shown: film, coded: film, right: 0.3)
      .places([(part(CGRect(x: 400, y: 783.333, width: 800, height: 83.333)), hd)])[0]
    assertEqual(place, CGRect(x: 280, y: 818.333, width: 560, height: 58.333))
  }

  func testWhatMakesNoSenseCoversNothing() throws {
    for (left, right) in [(0.6, 0.6), (1, 0), (.nan, 0), (-1, 0)] {
      XCTAssertEqual(try frame(window, left: left, right: right), try frame(window), "\(left) \(right)")
    }
  }

  func testLibassLaysLinesOutInTheRoom() throws {
    let free = try frame(window).pixels(scale: 1, lift: 0)
    XCTAssertEqual([free.x, free.y, free.width, free.height], [0, 0, 1600, 900])
    XCTAssertFalse(free.usesMargins)
    let right = try frame(window, right: 0.3).pixels(scale: 1, lift: 0)
    XCTAssertEqual([right.x, right.y, right.width, right.height], [0, 0, 1120, 900])
    XCTAssertEqual([right.left, right.right, right.top, right.bottom], [0, -480, 0, 0])
    XCTAssertTrue(right.usesMargins)
    let left = try frame(window, left: 0.3).pixels(scale: 2, lift: 0.2)
    // 1600 points are drawn at 2560 pixels at most.
    XCTAssertEqual([left.x, left.y, left.width, left.height], [768, 0, 1792, 1440])
    XCTAssertEqual([left.left, left.right, left.top, left.bottom], [-768, 0, 0, 0])
    XCTAssertEqual(left.linePosition, 20, accuracy: 0.01)
    // Above and below, the frame is the picture's, or the window's where the picture is higher.
    let film = CGSize(width: 1920, height: 800)
    let bars = try frame(window, shown: film, coded: film, right: 0.3).pixels(scale: 1, lift: 0)
    XCTAssertEqual([bars.y, bars.height, bars.top, bars.bottom], [117, 667, 0, 0])
    let crop = try frame(CGSize(width: 1400, height: 590), .crop, right: 0.3).pixels(scale: 1, lift: 0)
    XCTAssertEqual([crop.y, crop.height, crop.top, crop.bottom], [0, 590, -99, -99])
    // What is clear of the panel stays as it was.
    let old = CGSize(width: 1440, height: 1080)
    XCTAssertEqual(
      try frame(window, shown: old, coded: old, right: 0.125).pixels(scale: 1, lift: 0),
      try frame(window, shown: old, coded: old).pixels(scale: 1, lift: 0))
  }
}

extension CGRect {
  fileprivate var horizontal: (Double, Double) { (minX, maxX) }
}
