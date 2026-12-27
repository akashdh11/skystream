import SkyPlayerCore

#if os(iOS)
  import UIKit

  /// Tells the players when the app leaves the screen and when it is back, and when the system asks for memory.
  ///
  /// Both words are handed on within the notification. So a film stands already when AetherEngine decides, a moment
  /// later, what it keeps in the background: what plays with nobody to see or hear it, it would let go of at once, and
  /// what stands only after 15 seconds. A short look at another app costs nothing then.
  @MainActor
  final class AppSight {
    private var tokens: [any NSObjectProtocol] = []

    init(_ registry: PlayerRegistry) {
      listen(UIApplication.didEnterBackgroundNotification) { [weak registry] in registry?.appIsAway() }
      listen(UIApplication.willEnterForegroundNotification) { [weak registry] in registry?.appIsBack() }
      listen(UIApplication.didReceiveMemoryWarningNotification) { [weak registry] in registry?.memoryIsShort() }
    }

    private func listen(_ name: Notification.Name, then act: @escaping @MainActor () -> Void) {
      // Without a queue: on the main thread, where UIKit says it.
      tokens.append(
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
          MainActor.assumeIsolated(act)
        })
    }

    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }
  }
#elseif os(macOS)
  import AppKit

  /// Tells the players when the Mac falls asleep, which waits until they have stopped, and when it is short of memory.
  @MainActor
  final class AppSight {
    private let token: any NSObjectProtocol
    /// Not at a mere warning: a small Mac lives with that for hours, and ends nobody for it.
    private let memory = DispatchSource.makeMemoryPressureSource(eventMask: .critical, queue: .main)

    init(_ registry: PlayerRegistry) {
      memory.setEventHandler { [weak registry] in MainActor.assumeIsolated { registry?.memoryIsShort() } }
      memory.activate()
      token = NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.willSleepNotification, object: nil, queue: nil
      ) { [weak registry] _ in
        MainActor.assumeIsolated { registry?.deviceSleeps() }
      }
    }

    deinit {
      memory.cancel()
      NSWorkspace.shared.notificationCenter.removeObserver(token)
    }
  }
#endif
