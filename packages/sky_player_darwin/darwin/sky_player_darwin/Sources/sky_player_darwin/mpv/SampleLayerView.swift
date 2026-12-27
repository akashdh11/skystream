import AVFoundation

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// A view with the layer that mpv draws into, and which stays the same for the life of the app.
///
/// On macOS 27 the whole display can hang when such a layer is pulled out while it shows (plezy#2823). Where the player
/// lets go of the picture, its container hides it first. But when the player's screen goes, or another one covers it,
/// Flutter takes the container out of the window without a word. So the layer then moves over to the window's own view,
/// hidden, and leaves the window a little later.
@MainActor
final class SampleLayerView: NativeView {
  let display = AVSampleBufferDisplayLayer()

  /// Nothing of the film has come yet, or it is over.
  var isEmpty = true {
    didSet {
      still(arrange)
      // Whoever hides it lets mpv take its screen down right behind that. In the middle of other changes it would reach
      // the display only with the last of them.
      if isEmpty { CATransaction.flush() }
    }
  }

  /// The picture's size, while the layer should be no larger than the picture. Nil: it fills the view.
  var shape: CGSize? { didSet { if shape != oldValue { still(arrange) } } }

  /// The time on the clock that mpv shows its pictures by, in seconds. Nil: it hasn't given the layer one.
  var clock: Double? { display.controlTimebase.map { CMTimebaseGetTime($0).seconds } }

  override init(frame: CGRect) {
    super.init(frame: frame)
    #if canImport(UIKit)
      layer.addSublayer(display)
    #elseif canImport(AppKit)
      wantsLayer = true
      layer?.addSublayer(display)
    #endif
    display.isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("It is made in code only") }

  private func arrange() {
    #if canImport(AppKit)
      if leaving != nil { return }
    #endif
    display.isHidden = isEmpty
    display.frame = shape.map { AVMakeRect(aspectRatio: $0, insideRect: bounds) } ?? bounds
  }

  private func still(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
  }

  #if canImport(UIKit)
    override func layoutSubviews() {
      super.layoutSubviews()
      still(arrange)
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if let window { display.contentsScale = window.screen.scale }
    }
  #elseif canImport(AppKit)
    private static let hiddenBeforeItLeaves = 0.2
    /// What takes the layer out of the window's own view.
    private var leaving: DispatchWorkItem?

    override func layout() {
      super.layout()
      still(arrange)
    }

    override func viewWillMove(toWindow next: NSWindow?) {
      super.viewWillMove(toWindow: next)
      guard next !== window, leaving == nil, let shelter = window?.contentView?.layer else { return }
      still {
        display.isHidden = true
        shelter.addSublayer(display)
      }
      let leave = DispatchWorkItem { MainActor.assumeIsolated { self.comesHome() } }
      leaving = leave
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.hiddenBeforeItLeaves, execute: leave)
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if window != nil { comesHome() }
      viewDidChangeBackingProperties()
    }

    override func viewDidChangeBackingProperties() {
      super.viewDidChangeBackingProperties()
      if let window { still { display.contentsScale = window.backingScaleFactor } }
    }

    private func comesHome() {
      guard let leaving else { return }
      leaving.cancel()
      self.leaving = nil
      still {
        layer?.addSublayer(display)
        arrange()
      }
    }
  #endif
}
