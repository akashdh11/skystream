#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// A view around the engine's own. Two decide whether a picture shows: `PlayerContainerView` shows and hides this one as
/// surfaces come and go, and `AetherBackend` the one in it. With one view for both, a surface that comes while a film
/// opens would bring up what the backend is hiding.
@MainActor
final class PictureFrame: NativeView {
  /// Nobody sees the picture, and the engine plays on as if one did.
  var isClear = false {
    didSet {
      guard isClear != oldValue else { return }
      #if canImport(UIKit)
        alpha = isClear ? 0 : 1
      #elseif canImport(AppKit)
        alphaValue = isClear ? 0 : 1
      #endif
    }
  }

  init(around view: NativeView) {
    super.init(frame: .zero)
    #if canImport(UIKit)
      isUserInteractionEnabled = false
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    #elseif canImport(AppKit)
      wantsLayer = true
      view.autoresizingMask = [.width, .height]
    #endif
    view.frame = bounds
    addSubview(view)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("It is made in code only") }
}
