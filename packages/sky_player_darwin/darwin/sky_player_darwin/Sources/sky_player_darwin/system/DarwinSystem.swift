import Foundation
import Network
import SkyPlayerCore

#if os(iOS)
  import UIKit
#endif

/// The clock, the network and the timers of this device.
@MainActor
final class DarwinSystem: PlayerSystem {
  private let start = ContinuousClock.now
  private var monitor: NWPathMonitor?
  private var path: NWPath?

  /// `ContinuousClock` goes on while the device sleeps.
  var now: Double { start.duration(to: .now) / .seconds(1) }

  /// True until the system has said otherwise. A path that has to be set up first, such as a VPN's, counts.
  var hasNetwork: Bool { path?.status != .unsatisfied }

  /// Begins with the first player, so that the answer is there when one asks. From then on it costs nothing: the system
  /// calls only when the network changes.
  func watchNetwork() {
    guard monitor == nil else { return }
    let monitor = NWPathMonitor()
    monitor.pathUpdateHandler = { [weak self] path in
      MainActor.assumeIsolated { self?.path = path }
    }
    monitor.start(queue: .main)
    self.monitor = monitor
  }

  deinit { monitor?.cancel() }

  /// iOS gives about half a minute. What that isn't enough for goes on at the app's return.
  var staysAwake = false {
    didSet { if staysAwake { asksForTime() } else { needsNoMoreTime() } }
  }

  #if os(iOS)
    private var time = UIBackgroundTaskIdentifier.invalid

    private func asksForTime() {
      guard time == .invalid else { return }
      time = UIApplication.shared.beginBackgroundTask(withName: "SkyPlayer") { [weak self] in
        MainActor.assumeIsolated { self?.needsNoMoreTime() }
      }
    }

    private func needsNoMoreTime() {
      guard time != .invalid else { return }
      UIApplication.shared.endBackgroundTask(time)
      time = .invalid
    }
  #elseif os(macOS)
    private var time: (any NSObjectProtocol)?

    /// Against App Nap. The Mac itself may still fall asleep.
    private func asksForTime() {
      guard time == nil else { return }
      time = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "A film plays")
    }

    private func needsNoMoreTime() {
      time.map(ProcessInfo.processInfo.endActivity)
      time = nil
    }
  #endif

  #if os(iOS)
    private var calls: CallWatch?

    /// From now on `isInCall` is right, and `tell` hears of each change.
    func watchCalls(then tell: @escaping @MainActor (SkySoundWord) -> Void) {
      if calls == nil { calls = CallWatch(then: tell) }
    }

    var isInCall: Bool { calls?.isOn ?? false }
  #elseif os(macOS)
    let isInCall = false
  #endif

  func takeSound(then answer: @escaping @MainActor (Bool) -> Void) {
    #if os(iOS)
      SoundSession.ask(SoundSession.takeForAFilm, then: answer)
    #elseif os(macOS)
      answer(true)
    #endif
  }

  func ask(_ source: SkySource, then answer: @escaping @MainActor (FailureMapper.Finding?) -> Void) {
    Task { answer(await SkyFetcher.refusal(of: source)) }
  }

  func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) -> any PlayerTimer {
    MainQueueTimer(seconds, work)
  }
}

/// Lives until it has fired or was cancelled, also when nobody keeps it.
@MainActor
private final class MainQueueTimer: PlayerTimer {
  private let source = DispatchSource.makeTimerSource(queue: .main)

  init(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
    // The leeway lets the system wake the processor for several timers at once.
    let leeway = min(seconds / 10, 0.5)
    source.schedule(deadline: .now() + seconds, leeway: .milliseconds(Int(leeway * 1000)))
    source.setEventHandler {
      MainActor.assumeIsolated {
        self.cancel()
        work()
      }
    }
    source.activate()
  }

  func cancel() {
    source.cancel()
  }
}
