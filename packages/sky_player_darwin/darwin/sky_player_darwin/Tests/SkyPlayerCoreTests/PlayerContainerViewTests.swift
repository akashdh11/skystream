#if os(macOS)
  import AVFoundation
  import AppKit
  import SkyPlayerCore
  import XCTest

  /// The view of the shell, which stands here as a link: it needs no engine and no Flutter.
  @MainActor
  final class PlayerContainerViewTests: XCTestCase {
    private let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered,
      defer: true)
    private let root = TopDownView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
    private let picture = NSView()
    private let subtitles = NSView()
    private var gravities: [AVLayerVideoGravity] = []
    private lazy var shown = PlayerPicture(view: picture) { [unowned self] in gravities.append($0) }

    override func setUp() async throws {
      root.wantsLayer = true
      // Nobody ever sees the window.
      window.contentView = root
      for view in [picture, subtitles] { view.wantsLayer = true }
    }

    private func container(_ x: CGFloat = 0, _ y: CGFloat = 0, _ width: CGFloat = 200, _ height: CGFloat = 100)
      -> PlayerContainerView
    {
      let view = PlayerContainerView(frame: CGRect(x: x, y: y, width: width, height: height))
      root.addSubview(view)
      return view
    }

    private func wait(_ seconds: Double) { RunLoop.main.run(until: Date() + seconds) }

    /// Where `view` is seen in `container`, y down, with every transform.
    private func place(of view: NSView, in container: NSView) throws -> CGRect {
      window.layoutIfNeeded()
      window.displayIfNeeded()
      let (inner, outer) = (try XCTUnwrap(view.layer), try XCTUnwrap(container.layer))
      var top = outer
      while let next = top.superlayer { top = next }
      let (a, b) = (inner.convert(inner.bounds, to: top), outer.convert(outer.bounds, to: top))
      // A Mac's outermost layer has y going up.
      let y = top.isGeometryFlipped ? a.minY - b.minY : b.maxY - a.maxY
      return CGRect(x: a.minX - b.minX, y: y, width: a.width, height: a.height)
    }

    private func assertPlace(
      of view: NSView, in container: NSView, _ wanted: CGRect, _ message: String, line: UInt = #line
    ) throws {
      let place = try place(of: view, in: container)
      for (seen, wanted) in zip(
        [place.minX, place.minY, place.width, place.height], [wanted.minX, wanted.minY, wanted.width, wanted.height])
      { XCTAssertEqual(seen, wanted, accuracy: 0.01, "\(message): \(place)", line: line) }
    }

    func testAZoomMovesThePictureAndLeavesTheSubtitles() throws {
      let view = container(100, 50)
      let box = view.bounds
      view.show(shown, subtitles: subtitles)
      try assertPlace(of: picture, in: view, box, "it fills the view")
      try assertPlace(of: subtitles, in: view, box, "they fill it too")

      var settings = SkySettings()
      settings.fit = .crop
      settings.transform = SkyVideoTransform(scale: 2, panX: 0.25, panY: 0.1)
      view.apply(settings)
      // Twice as large around the middle: from -100, -50. Then 50 to the right and 10 down.
      try assertPlace(of: picture, in: view, CGRect(x: -50, y: -40, width: 400, height: 200), "zoomed and moved")
      try assertPlace(of: subtitles, in: view, box, "they stay")
      XCTAssertEqual(gravities, [.resizeAspect, .resizeAspectFill])

      view.frame = CGRect(x: 0, y: 0, width: 400, height: 200)
      try assertPlace(of: picture, in: view, CGRect(x: -100, y: -80, width: 800, height: 400), "after a resize")
      try assertPlace(of: subtitles, in: view, view.bounds, "after a resize")
      for layer in [view, picture, subtitles, picture.superview].compactMap({ $0?.layer }) {
        XCTAssertNil(layer.animationKeys(), "nothing moves by itself")
      }
      XCTAssertIdentical(view.subviews.last, subtitles)
      XCTAssertIdentical(root.hitTest(NSPoint(x: 50, y: 50)), root, "clicks are Flutter's")
    }

    // MARK: the last picture

    /// Red above and blue below, 40 by 20 pixels that are twice as wide as they are high.
    private func still() throws -> LayerStill {
      var made: CVPixelBuffer?
      CVPixelBufferCreate(nil, 40, 20, kCVPixelFormatType_32BGRA, nil, &made)
      let pixels = try XCTUnwrap(made)
      CVPixelBufferLockBaseAddress(pixels, [])
      let row = CVPixelBufferGetBytesPerRow(pixels)
      let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(to: UInt8.self)
      for y in 0..<20 {
        for x in 0..<40 {
          let blueGreenRed: [UInt8] = y < 10 ? [0, 0, 255, 255] : [255, 0, 0, 255]
          for (i, value) in blueGreenRed.enumerated() { bytes[y * row + x * 4 + i] = value }
        }
      }
      CVPixelBufferUnlockBaseAddress(pixels, [])
      return try XCTUnwrap(LayerStill(pixels, size: CGSize(width: 80, height: 20)))
    }

    /// What is seen at a place of `view`, y down: "red", "blue", or "black".
    private func colour(_ view: PlayerContainerView, _ x: Int, _ y: Int) throws -> String {
      window.layoutIfNeeded()
      let seen = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: seen)
      let scale = seen.pixelsWide / Int(view.bounds.width)
      let colour = try XCTUnwrap(seen.colorAt(x: x * scale, y: y * scale)?.usingColorSpace(.deviceRGB))
      return colour.redComponent > 0.7 ? "red" : colour.blueComponent > 0.7 ? "blue" : "black"
    }

    func testTheLastPictureLiesWhereTheFilmWasUntilItIsTakenOff() throws {
      let view = container()
      view.show(shown, subtitles: subtitles)
      view.show(still: try still())
      // Four times as wide as high, in a view of two to one: 200 by 50, in the middle.
      XCTAssertEqual(try [10, 30, 70, 90].map { try colour(view, 100, $0) }, ["black", "red", "blue", "black"])

      // The next engine's view comes below it.
      picture.layer?.backgroundColor = NSColor.black.cgColor
      let next = NSView()
      next.wantsLayer = true
      next.layer?.backgroundColor = NSColor.black.cgColor
      view.show(PlayerPicture(view: next) { _ in })
      XCTAssertEqual(try [30, 70].map { try colour(view, 100, $0) }, ["red", "blue"])

      var settings = SkySettings()
      settings.fit = .stretch
      view.apply(settings)
      XCTAssertEqual(try [10, 45, 55, 90].map { try colour(view, 5, $0) }, ["red", "red", "blue", "blue"])
      settings.fit = .crop
      settings.transform = SkyVideoTransform(panY: 0.25)
      view.apply(settings)
      XCTAssertEqual(try [10, 60, 70, 90].map { try colour(view, 5, $0) }, ["black", "red", "red", "blue"])

      view.show(still: nil)
      XCTAssertEqual(try [10, 60, 90].map { try colour(view, 5, $0) }, ["black", "black", "black"])
    }

    /// Flutter makes the new view first, and then lets go of the old one.
    func testThePictureMovesToTheNextViewAndStaysThere() throws {
      let (old, new) = (container(), container())
      old.show(shown, subtitles: subtitles)
      new.show(shown, subtitles: subtitles)
      old.frame = CGRect(x: 0, y: 0, width: 80, height: 40)
      try assertPlace(of: picture, in: new, new.bounds, "while the old one is laid out")
      old.show(nil)
      old.removeFromSuperview()
      wait(0.3)
      XCTAssertFalse(picture.isHidden || subtitles.isHidden)
      try assertPlace(of: picture, in: new, new.bounds, "the old one took nothing with it")
      try assertPlace(of: subtitles, in: new, new.bounds, "the old one took nothing with it")
    }

    /// On macOS 27 the whole display can hang when a layer with pictures is pulled out while it shows.
    func testAViewThatGoesIsHiddenAtOnceAndLeavesALittleLater() {
      let view = container()
      view.show(shown, subtitles: subtitles)
      view.show(shown)
      XCTAssertTrue(subtitles.isHidden && subtitles.superview === view && !picture.isHidden)

      let next = NSView()
      view.show(PlayerPicture(view: next) { _ in })
      XCTAssertTrue(picture.isHidden && picture.superview != nil)
      XCTAssertTrue(!next.isHidden && next.superview != nil, "the next one shows at once")
      wait(0.12)
      XCTAssertNotNil(picture.superview, "its time isn't over")
      wait(0.18)
      XCTAssertNil(picture.superview)
      XCTAssertNil(subtitles.superview)
      XCTAssertTrue(!next.isHidden && next.superview != nil)
    }

    /// A backend hides the view in the frame, and no container brings it up.
    func testWhatIsHiddenInAFrameStaysHidden() {
      let frame = PictureFrame(around: picture)
      let inFrame = PlayerPicture(view: frame) { _ in }
      picture.isHidden = true
      let first = container()
      first.show(inFrame)
      let second = container()
      second.show(inFrame)
      first.show(nil)
      wait(0.3)
      XCTAssertTrue(!frame.isHidden && picture.isHidden)
      XCTAssertTrue(picture.superview === frame && frame.frame == second.bounds && picture.frame == frame.bounds)

      // And the other way round: a surface that goes says nothing about the picture.
      picture.isHidden = false
      second.show(nil)
      XCTAssertTrue(frame.isHidden && !picture.isHidden)
    }

    func testOneThatComesBackInTimeStays() {
      let view = container()
      view.show(shown)
      view.show(nil)
      wait(0.1)
      view.show(shown)
      wait(0.3)
      XCTAssertTrue(!picture.isHidden && picture.superview != nil)

      // The end of the first time doesn't count for the second.
      view.show(nil)
      wait(0.12)
      view.show(shown)
      view.show(nil)
      wait(0.12)
      XCTAssertTrue(picture.isHidden && picture.superview != nil)

      // Nor does it take the view from another container.
      let other = container()
      other.show(shown)
      wait(0.3)
      XCTAssertTrue(!picture.isHidden && picture.superview?.superview === other)
    }

    func testAContainerThatGoesHoldsAViewForItsTime() {
      weak var own: NSView?
      autoreleasepool {
        let (view, short) = (NSView(), container())
        own = view
        short.show(PlayerPicture(view: view) { _ in })
        short.show(nil)
        short.removeFromSuperview()
      }
      XCTAssertNotNil(own?.superview)
      wait(0.4)
      XCTAssertNil(own)
    }
  }

  private final class TopDownView: NSView {
    override var isFlipped: Bool { true }
  }
#endif
