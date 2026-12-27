#if os(macOS)
  import AppKit
  import SkyPlayerCore
  import XCTest

  @MainActor
  final class SubtitleLayerViewTests: XCTestCase {
    private let view = SubtitleLayerView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))

    private func image(_ upper: UInt32, _ lower: UInt32) throws -> CGImage {
      let pixels = [upper, lower]
      let data = pixels.withUnsafeBytes { Data($0) }
      return try XCTUnwrap(
        CGImage(
          width: 1, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
          space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
          bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
          provider: XCTUnwrap(CGDataProvider(data: data as CFData)), decode: nil, shouldInterpolate: false,
          intent: .defaultIntent))
    }

    func testEachPictureHasItsPlaceAndTheLastOnesGo() throws {
      let (one, other) = (try image(1, 2), try image(3, 4))
      view.show([
        (one, CGRect(x: 10, y: 5, width: 20, height: 10)), (other, CGRect(x: 100, y: 80, width: 50, height: 15)),
      ])
      XCTAssertEqual(view.shown.map(\.place.minX), [10, 100])
      XCTAssertTrue(view.shown[1].image === other)
      view.show([(other, CGRect(x: 0, y: 0, width: 50, height: 15))])
      XCTAssertEqual(view.shown.count, 1)
      XCTAssertTrue(view.shown[0].image === other)
      view.show([])
      XCTAssertTrue(view.shown.isEmpty)
      // What has gone isn't kept in memory.
      XCTAssertEqual(view.layer?.sublayers?.compactMap(\.contents).count, 0)
      XCTAssertEqual(view.layer?.sublayers?.count, 2)
      XCTAssertEqual(view.layer?.sublayers?.flatMap { $0.animationKeys() ?? [] }, [])
    }

    func testYGoesDown() throws {
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.borderless], backing: .buffered,
        defer: true)
      window.contentView?.addSubview(view)
      window.layoutIfNeeded()
      view.show([(try image(0xFFFF_0000, 0xFF00_FF00), CGRect(x: 0, y: 10, width: 20, height: 20))])
      XCTAssertEqual(view.layer?.isGeometryFlipped, true)
      XCTAssertEqual(view.layer?.sublayers?.first?.frame.minY, 10)
    }

    func testItTellsOfAnotherSize() {
      var changes = 0
      view.onChange = { changes += 1 }
      view.setFrameSize(NSSize(width: 300, height: 100))
      view.layoutSubtreeIfNeeded()
      XCTAssertGreaterThan(changes, 0)
    }
  }
#endif
