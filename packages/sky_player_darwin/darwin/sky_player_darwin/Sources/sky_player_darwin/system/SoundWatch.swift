#if os(iOS)
  import AVFoundation
  import CallKit
  import SkyPlayerCore

  /// Hears from the system what happens to the app's sound. AetherEngine listens to the same words, but tells its host
  /// only by standing still, and that shows nowhere while it opens a source or has failed. So the player pauses it at
  /// once, and it plays on when the player says so.
  @MainActor
  final class SoundWatch {
    private var tokens: [any NSObjectProtocol] = []

    init(then act: @escaping @MainActor (SkySoundWord) -> Void) {
      let session = AVAudioSession.sharedInstance()
      let words: [(Notification.Name, @Sendable (Notification) -> SkySoundWord?)] = [
        (AVAudioSession.interruptionNotification, Self.call), (AVAudioSession.routeChangeNotification, Self.headphones),
        (AVAudioSession.mediaServicesWereResetNotification, { _ in .isLost }),
      ]
      tokens = words.map { name, read in
        NotificationCenter.default.addObserver(forName: name, object: session, queue: .main) { word in
          if let word = read(word) { MainActor.assumeIsolated { act(word) } }
        }
      }
    }

    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }

    @Sendable private nonisolated static func call(_ word: Notification) -> SkySoundWord? {
      func value(_ key: String) -> UInt? { word.userInfo?[key] as? UInt }
      switch value(AVAudioSessionInterruptionTypeKey).flatMap(AVAudioSession.InterruptionType.init) {
      case .began:
        switch value(AVAudioSessionInterruptionReasonKey) {
        // The app itself was asleep, and nobody has pressed anything.
        case 1: return nil
        // The headphones or the car are gone. Nobody calls, and no end would follow.
        case 4: return .headphonesGone
        default: return .callBegins
        }
      case .ended:
        let options = AVAudioSession.InterruptionOptions(rawValue: value(AVAudioSessionInterruptionOptionKey) ?? 0)
        return .callEnds(mayPlay: options.contains(.shouldResume))
      default: return nil
      }
    }

    /// The outputs at which AVPlayer and the engine stop too.
    @Sendable private nonisolated static func headphones(_ word: Notification) -> SkySoundWord? {
      let reason = word.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
      let before = word.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
      let personal: [AVAudioSession.Port] = [
        .headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .airPlay, .usbAudio,
      ]
      let isGone =
        reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
        && before?.outputs.contains { personal.contains($0.portType) } == true
      return isGone ? .headphonesGone : nil
    }
  }

  /// Knows whether somebody is on the line: by phone, FaceTime or any app that the system shows calls of. The session's
  /// words don't reach a film that was opened during a call.
  @MainActor
  final class CallWatch: NSObject, CXCallObserverDelegate {
    private let observer = CXCallObserver()
    private let tell: @MainActor (SkySoundWord) -> Void
    private var wasOn = false

    init(then tell: @escaping @MainActor (SkySoundWord) -> Void) {
      self.tell = tell
      super.init()
      observer.setDelegate(self, queue: .main)
      wasOn = isOn
    }

    var isOn: Bool { observer.calls.contains { !$0.hasEnded } }

    nonisolated func callObserver(_ observer: CXCallObserver, callChanged call: CXCall) {
      MainActor.assumeIsolated {
        guard isOn != wasOn else { return }
        wasOn = isOn
        tell(isOn ? .lineIsBusy : .lineIsFree)
      }
    }
  }
#endif
