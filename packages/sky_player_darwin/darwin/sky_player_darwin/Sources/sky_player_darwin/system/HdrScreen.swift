import AVFoundation

#if canImport(AppKit)
  import AppKit
#endif

/// Says whether the screen can show HDR: once at the start, and again whenever that changes. A Mac may have several, and
/// the one counts that the app's window is on.
///
/// The system can take a tenth of a second for its first answer, so no start of the app waits for it.
@MainActor
final class HdrScreen {
  private let watch: Task<Void, Never>

  init(_ tell: @escaping @MainActor (Bool) -> Void) {
    watch = Task.detached(priority: .utility) {
      await Self.look(tell)
      await withTaskGroup(of: Void.self) { group in
        for change in Self.changes {
          group.addTask {
            for await _ in NotificationCenter.default.notifications(named: change).map({ _ in }) {
              await Self.look(tell)
            }
          }
        }
      }
    }
  }

  deinit { watch.cancel() }

  private nonisolated static var changes: [Notification.Name] {
    var changes = [AVPlayer.eligibleForHDRPlaybackDidChangeNotification]
    #if canImport(AppKit)
      changes += [NSWindow.didChangeScreenNotification, NSApplication.didChangeScreenParametersNotification]
    #endif
    return changes
  }

  private nonisolated static func look(_ tell: @MainActor (Bool) -> Void) async {
    let isEligible = AVPlayer.eligibleForHDRPlayback
    await MainActor.run { tell(isEligible && screenShowsMoreThanWhite) }
  }

  /// `eligibleForHDRPlayback` is about the Mac, and true with an HDR screen anywhere.
  @MainActor
  private static var screenShowsMoreThanWhite: Bool {
    #if canImport(AppKit)
      let window = NSApp?.windows.first { $0.isVisible && $0.canBecomeMain }
      guard let screen = window?.screen ?? NSScreen.main else { return true }
      return screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1
    #else
      true
    #endif
  }
}
