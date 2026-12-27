#if os(macOS)
  import AppKit
  import SkyPlayerCore
  import XCTest

  /// The drawing of the shell, with stand-ins for all that it asks (`DrawingRig`).
  @MainActor
  final class AetherDrawingTests: XCTestCase {
    private let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered,
      defer: true)
    private let backend = AetherBackend()
    private let film = URL(fileURLWithPath: "/a/film.mkv")
    private let style = AetherDrawing.Style(track: 3, head: "[Script Info]", isBeside: false)
    private var time = 10.5
    private lazy var drawing = AetherDrawing(backend) { [unowned self] in time }

    private let still = (
      SkyCue(id: 1, start: 10, end: 12, spans: [SkyCueSpan("Still")]),
      SubtitleCue(id: 1, body: .text("0,0,Default,,0,0,0,,Still"))
    )
    private let moving = (
      SkyCue(id: 2, start: 10, end: 12, spans: [SkyCueSpan("Moving")]),
      SubtitleCue(id: 2, body: .text(#"0,0,Default,,0,0,0,,{\fad(300,300)}Moving"#))
    )

    override func setUp() async throws {
      backend.url = film
      drawing.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
      window.contentView?.addSubview(drawing.view)
    }

    private func opens(with line: (SkyCue, SubtitleCue)) {
      drawing.forget(for: film)
      drawing.use(style)
      drawing.look()
      XCTAssertEqual(drawing.show([line.0], of: [line.1]), [], "the app has nothing to write")
      XCTAssertEqual(drawing.view.shown.count, 1)
    }

    func testALineComesAndGoes() {
      opens(with: still)
      XCTAssertFalse(drawing.isMoving)
      _ = drawing.show([], of: [])
      XCTAssertEqual(drawing.view.shown.count, 0)
      _ = drawing.show([moving.0], of: [moving.1])
      XCTAssertTrue(drawing.isMoving)
      _ = drawing.show([], of: [])
      XCTAssertFalse(drawing.isMoving)
    }

    /// The film fills 400 × 225 of the view, and a panel comes over its right half.
    func testAPictureMakesRoomForAPanel() throws {
      let dot = try XCTUnwrap(
        CGContext(
          data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)?.makeImage())
      let image = SubtitleImage(
        cgImage: dot, position: CGRect(x: 0.25, y: 0.8, width: 0.5, height: 0.1),
        canvasSize: CGSize(width: 1920, height: 1080))
      drawing.forget(for: film)
      drawing.look()
      XCTAssertEqual(
        drawing.show([SkyCue(id: 3, start: 10, end: 12, spans: [])], of: [SubtitleCue(id: 3, body: .image(image))]), [])
      XCTAssertEqual(drawing.view.shown.first?.place, CGRect(x: 100, y: 217.5, width: 200, height: 22.5))
      backend.settings.coveredRight = 0.5
      drawing.look()
      XCTAssertEqual(drawing.view.shown.first?.place, CGRect(x: 50, y: 240, width: 100, height: 11.25))
      backend.settings.coveredRight = 0
      drawing.look()
      XCTAssertEqual(drawing.view.shown.first?.place, CGRect(x: 100, y: 217.5, width: 200, height: 22.5))
    }

    func testNothingMovesOnceTheSubtitlesAreOff() {
      opens(with: moving)
      XCTAssertTrue(drawing.isMoving)
      drawing.use(nil)
      _ = drawing.show([], of: [])
      XCTAssertFalse(drawing.isMoving)
      XCTAssertEqual(drawing.view.shown.count, 0)
    }

    func testNothingMovesBehindTheFilm() {
      opens(with: moving)
      drawing.forget()
      XCTAssertFalse(drawing.isMoving)
      XCTAssertEqual(drawing.view.shown.count, 0)
    }

    func testALineIsOverAlsoWhereTheFontsHaveJustCome() {
      opens(with: still)
      backend.engine.fontAttachments = [FontAttachment(filename: "a.ttf", data: Data([1]))]
      XCTAssertEqual(AssPainter.newest?.fonts.count, 1)
      _ = drawing.show([], of: [])
      XCTAssertEqual(drawing.view.shown.count, 0)
    }

    func testEachOpeningAsksForItsFonts() {
      backend.hasSkippedFonts = true
      opens(with: still)
      XCTAssertEqual(backend.fontReads, 1)
      // A line in another track, or the film loaded once more after an outage: asked for once.
      drawing.use(AetherDrawing.Style(track: 4, head: "[Script Info]", isBeside: false))
      drawing.forget(for: film)
      drawing.use(style)
      XCTAssertEqual(backend.fontReads, 1)
      drawing.forget()
      opens(with: still)
      XCTAssertEqual(backend.fontReads, 2)
    }

    // MARK: - fonts that are asked for beside the film

    private var asked = 0
    private var lettingGo = 0

    /// `answers`: what comes of each question. Behind the last one nothing comes at all.
    private func asksBeside(_ answers: [MatroskaFonts.Found]) {
      (backend.hasSkippedFonts, backend.readsOnce) = (true, true)
      backend.engine.bufferedPosition = 50
      drawing = AetherDrawing(
        backend, asking: FontAsking(pauses: [0.1, 0.1]),
        read: { @MainActor [unowned self] _, _ in
          asked += 1
          if asked <= answers.count { return answers[asked - 1] }
          try? await Task.sleep(for: .seconds(60))
          lettingGo += 1
          return .refused(after: nil)
        }, now: { [unowned self] in time })
      drawing.view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
      window.contentView?.addSubview(drawing.view)
    }

    private func waits(for seconds: Double = 5, until isDone: () -> Bool) async {
      let end = Date(timeIntervalSinceNow: seconds)
      while !isDone(), Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
    }

    func testFontsThatWereRefusedComeLater() async {
      asksBeside([.refused(after: nil), .fonts(["a.ttf": Data([1])])])
      opens(with: still)
      await waits { AssPainter.newest?.fonts.isEmpty == false }
      XCTAssertEqual(AssPainter.newest?.fonts.count, 1)
      XCTAssertEqual(asked, 2)
      XCTAssertTrue(drawing.hasFonts(of: film))
      XCTAssertEqual(drawing.show([still.0], of: [still.1]), [], "drawn anew")
    }

    func testNobodyAsksForTheFontsOfATrackThatIsOff() async {
      asksBeside([.refused(after: nil), .none])
      opens(with: still)
      await waits { asked == 1 }
      drawing.use(nil)
      await waits(for: 1.5) { asked > 1 }
      XCTAssertEqual(asked, 1)
      drawing.use(style)
      await waits { asked == 2 }
      XCTAssertEqual(asked, 2)
      // It has none.
      drawing.use(nil)
      drawing.use(style)
      await waits(for: 1.5) { asked > 2 }
      XCTAssertEqual(asked, 2)
    }

    func testTheFilmsOwnLineComesFirst() async {
      asksBeside([])
      opens(with: still)
      await waits { asked == 1 }
      backend.hasLostItsServer = true
      await waits { lettingGo == 1 }
      XCTAssertEqual(lettingGo, 1)
      backend.hasLostItsServer = false
      await waits(for: 1.5) { asked > 1 }
      XCTAssertEqual(asked, 1)
      // Another opening may ask.
      drawing.forget()
      opens(with: still)
      await waits { asked == 2 }
      XCTAssertEqual(asked, 2)
    }
  }
#endif
