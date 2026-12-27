import SkyPlayerCore

#if canImport(AppKit)
  import AppKit
#else
  import UIKit
#endif

@MainActor
enum Screens {
  /// How high a picture gets on the largest screen that a window of the app can be on, in pixels. A window can go over to
  /// it at any time. Nil where there is none.
  static var lines: Int? {
    #if canImport(AppKit)
      let sizes = NSScreen.screens.map { $0.convertRectToBacking($0.frame).size }
    #else
      let sizes = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.nativeBounds.size }
    #endif
    return sizes.compactMap { ScreenCover.lines(ofScreen: $0.width, $0.height) }.max()
  }
}
