import Flutter
import UIKit

/// The app's page in its window. On an iPad a window that is smaller than the screen
/// has the system's three buttons over its own top corner, 43 points down, and the safe
/// area says nothing of them: they lay over Back on every page. Here the safe area
/// begins under them, so that whatever keeps clear of a status bar keeps clear of them
/// too. A window as large as the screen has none, and there nothing changes.
final class WindowViewController: FlutterViewController {
  override func viewDidLayoutSubviews() {
    keepClearOfWindowButtons()
    super.viewDidLayoutSubviews()
  }

  private func keepClearOfWindowButtons() {
    guard #available(iOS 26.0, *), traitCollection.userInterfaceIdiom == .pad,
      let window = view.window, let screen = window.windowScene?.screen
    else { return }
    // Asked in a window without them, the corners' room is that of the screen's own
    // rounded corners. The window's, which this view's own addition isn't in.
    let more =
      window.bounds.size == screen.bounds.size
      ? 0
      : window.edgeInsets(for: .safeArea(cornerAdaptation: .vertical)).top
        - window.safeAreaInsets.top
    if abs(additionalSafeAreaInsets.top - max(0, more)) > 0.5 {
      additionalSafeAreaInsets.top = max(0, more)
    }
  }
}
