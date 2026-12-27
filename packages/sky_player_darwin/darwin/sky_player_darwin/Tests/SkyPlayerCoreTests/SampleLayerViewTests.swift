#if os(macOS)
  import AVFoundation
  import AppKit
  import SkyPlayerCore
  import XCTest

  /// Nothing is ever drawn into the layer here, and nobody sees the window.
  @MainActor
  final class SampleLayerViewTests: XCTestCase {
    private let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered,
      defer: true)
    private let view = SampleLayerView(frame: .zero)
    private var shelter: CALayer? { window.contentView?.layer }

    /// Flutter's views around it. They go as a whole.
    private func show() throws -> NSView {
      let outer = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
      let container = PlayerContainerView(frame: outer.bounds)
      outer.addSubview(container)
      window.contentView?.wantsLayer = true
      window.contentView?.addSubview(outer)
      container.show(PlayerPicture(view: view) { _ in })
      view.isEmpty = false
      window.layoutIfNeeded()
      _ = try XCTUnwrap(shelter)
      return outer
    }

    private func wait(_ seconds: Double) { RunLoop.main.run(until: Date() + seconds) }

    func testItFillsItsViewAndShowsOnlyAFilm() throws {
      XCTAssertTrue(view.display.isHidden)
      _ = try show()
      XCTAssertFalse(view.display.isHidden)
      XCTAssertEqual(view.display.frame, CGRect(x: 0, y: 0, width: 200, height: 100))
      view.isEmpty = true
      XCTAssertTrue(view.display.isHidden)
      XCTAssertNil(view.display.animationKeys())
    }

    func testAScreenThatGoesLeavesTheLayerHiddenInTheWindowForAMoment() throws {
      let outer = try show()
      outer.removeFromSuperview()
      XCTAssertTrue(view.display.isHidden && view.display.superlayer === shelter)
      // What else happens meanwhile doesn't bring it out.
      view.isEmpty = true
      view.isEmpty = false
      view.layoutSubtreeIfNeeded()
      XCTAssertTrue(view.display.isHidden && view.display.superlayer === shelter)
      wait(0.12)
      XCTAssertTrue(view.display.superlayer === shelter)
      wait(0.18)
      XCTAssertTrue(view.display.superlayer === view.layer)
    }

    /// Another screen covers the player's for a moment. mpv plays on into the same layer.
    func testAScreenThatComesBackShowsItAtOnce() throws {
      let outer = try show()
      for time in [0.05, 0.3] {
        outer.removeFromSuperview()
        wait(time)
        window.contentView?.addSubview(outer)
        XCTAssertTrue(!view.display.isHidden && view.display.superlayer === view.layer, "after \(time) s")
        wait(0.3)
        XCTAssertTrue(!view.display.isHidden && view.display.superlayer === view.layer, "after \(time) s")
      }
    }
  }
#endif
