import AVKit
import Combine
import SkyPlayerCore

/// The system's picture-in-picture window for one picture layer. It says `true` as soon as the window is on its way, for
/// the app may leave the screen before it is there, and `false` once it is over.
@MainActor
final class PipWindow: NSObject {
  /// A new controller says only a moment later that a window is possible, and one that is on its way needs its time.
  private static let patience = 3.0
  /// The system says of a window that it has announced whether it is there or has failed. On a busy device that can take
  /// ten seconds, and one that was given up by then would close as soon as it came. One that nobody wants any more has
  /// `patience` alone: until it is over the app shows its page for the window.
  private static let longestArrival = 20.0

  private let controller: AVPictureInPictureController
  private let onChange: @MainActor (Bool) -> Void
  private(set) var isActive = false
  private var answers: [@MainActor (Bool) -> Void] = []
  private var possible: NSKeyValueObservation?
  /// Counts the starts, so that the limit of one doesn't end the next.
  private var starts = 0
  private var isClosed = false
  /// From its start until it is there, or until nobody has heard of it for too long. The system passes over a stop in
  /// that time.
  private var arrival: Task<Void, Never>?
  /// The system has said that it comes.
  private var isAnnounced = false
  /// It was told to go while it was arriving. It goes once it is there, and until then nobody hears of it.
  private var isUnwanted = false
  /// Told to go, and not gone yet: another one has to wait for that.
  private var isLeaving = false
  /// It came by itself as the app left the screen, and goes when the app is back: the page shows the film again. The
  /// system leaves that to the app. A window that the viewer has opened stays.
  private var goesWithTheReturn = false
  private var returns: AnyCancellable?
  #if DEBUG
    /// For the device tests, which can't press its button.
    static weak var newest: PipWindow?
  #endif

  /// Nil: this device has none.
  init?(_ controller: AVPictureInPictureController?, onChange: @escaping @MainActor (Bool) -> Void) {
    guard let controller else { return nil }
    self.controller = controller
    self.onChange = onChange
    super.init()
    controller.delegate = self
    #if os(iOS)
      returns = NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification).sink {
        [weak self] _ in MainActor.assumeIsolated { self?.appIsBack() }
      }
    #endif
    #if DEBUG
      Self.newest = self
    #endif
  }

  /// Whether it comes when the app leaves the screen while it plays. A Mac has nothing like it.
  var comesByItself = false {
    didSet {
      #if os(iOS)
        controller.canStartPictureInPictureAutomaticallyFromInline = comesByItself
      #endif
    }
  }

  /// A channel without a window to go back in shows no buttons for it, nor does a film that the app allows no seek in.
  var hasNoWayBack = false {
    didSet { if hasNoWayBack != oldValue { controller.requiresLinearPlayback = hasNoWayBack } }
  }

  /// Play, pause, the place or the length are new: for a window around a sample-buffer layer.
  func looksAgain() { controller.invalidatePlaybackState() }

  func open(then answer: @escaping @MainActor (Bool) -> Void) {
    if isClosed { return answer(false) }
    if isActive, !isUnwanted, !isLeaving { return answer(true) }
    answers.append(answer)
    guard answers.count == 1 else { return }
    starts += 1
    let mine = starts
    possible = controller.observe(\.isPictureInPicturePossible, options: [.initial]) { [weak self] _, _ in
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.startIfPossible() } }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.patience) { [weak self] in
      MainActor.assumeIsolated { if self?.starts == mine { self?.runsOutOfPatience() } }
    }
  }

  private func startIfPossible() {
    // The one before may still be on its way.
    guard possible != nil, arrival == nil, !isLeaving, !controller.isPictureInPictureActive,
      controller.isPictureInPicturePossible
    else { return }
    possible = nil
    arrives()
    controller.startPictureInPicture()
  }

  /// The app has heard that it comes, and would believe a "no".
  private func runsOutOfPatience() { answer(isActive && !isUnwanted && !isLeaving) }

  private func answer(_ isThere: Bool) {
    possible = nil
    let all = answers
    answers = []
    for answer in all { answer(isThere) }
  }

  /// For another film, after `close`.
  func begins() { isClosed = false }

  /// With its film. The system takes the window away in its own time, and needs all of this until then.
  func close() {
    isClosed = true
    comesByItself = false
    leave()
    turn(to: false)
    // One that is still on its way can only be told to go when it is there.
    let time = arrival == nil ? 2 : Self.longestArrival + 2
    DispatchQueue.main.asyncAfter(deadline: .now() + time) { _ = self }
  }

  /// Only the window: another one may follow.
  func leave() {
    answer(false)
    isUnwanted = arrival != nil
    stop()
  }

  /// One that is still coming goes in `isThere`, unless the app has left once more by then.
  private func appIsBack() {
    if goesWithTheReturn, arrival == nil { leave() }
  }

  #if DEBUG && os(macOS)
    /// As its button that brings the film back into the app.
    func pressRestore() {
      pictureInPictureController(controller) { _ in }
      leave()
    }
  #endif

  private func stop() {
    isLeaving = isLeaving || controller.isPictureInPictureActive
    controller.stopPictureInPicture()
  }

  private func turn(to isActive: Bool) {
    guard isActive != self.isActive else { return }
    self.isActive = isActive
    goesWithTheReturn = isActive && answers.isEmpty
    onChange(isActive)
  }

  private func arrives() {
    guard arrival == nil else { return }
    arrival = Task { [weak self] in
      var (looks, hasHeard) = (0, false)
      while true {
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled, let self else { return }
        looks += 1
        let isWanted = !isUnwanted && !(goesWithTheReturn && appIsInFront)
        if Double(looks) / 4 > (hasHeard && isWanted ? Self.longestArrival : Self.patience) { break }
        if isAnnounced {
          // From here on it has a time of its own.
          if !hasHeard { (looks, hasHeard) = (0, true) }
          continue
        }
        if isUnwanted || answers.isEmpty { break }
        // It says that a window is possible some milliseconds before it is, and passes over a start until then.
        controller.startPictureInPicture()
      }
      guard !Task.isCancelled, let self else { return }
      if controller.isPictureInPictureActive { isThere() } else { hasFailed() }
    }
  }

  private func isStill() {
    arrival?.cancel()
    (arrival, isAnnounced, isUnwanted, isLeaving) = (nil, false, false, false)
  }

  // MARK: what the system says

  private func isComing() {
    arrives()
    isAnnounced = true
    if !isClosed, !isUnwanted { turn(to: true) }
  }

  private func isThere() {
    let goes = isUnwanted || !isActive
    isStill()
    // The app may have been back before the window was on its way.
    guard goes || goesWithTheReturn && appIsInFront else { return answer(true) }
    isLeaving = true
    // A Mac that is told to stop from within its own word never does (macOS 27.3).
    DispatchQueue.main.async { MainActor.assumeIsolated { self.stop() } }
  }

  private func hasFailed() {
    let wasWanted = !isUnwanted
    isStill()
    turn(to: false)
    // Else the question is another film's.
    if wasWanted { answer(false) } else { startIfPossible() }
  }

  private func isGone() {
    isStill()
    turn(to: false)
    DispatchQueue.main.async { MainActor.assumeIsolated { self.startIfPossible() } }
  }

  private var appIsInFront: Bool {
    #if os(iOS)
      UIApplication.shared.applicationState == .active
    #else
      false
    #endif
  }

  #if os(macOS)
    /// Its window may be minimised, hidden with the app, or behind others.
    private func bringsTheAppBack() {
      NSApp.unhide(nil)
      home?.deminiaturize(nil)
      home?.makeKeyAndOrderFront(nil)
      guard !NSApp.isActive else { return }
      // `NSApp.activate()` is refused while another app is in front (macOS 27.3): that one would have to give way first.
      // Opened once more, the app that runs comes to the front, as from the Dock.
      let how = NSWorkspace.OpenConfiguration()
      how.addsToRecentItems = false
      how.promptsUserIfNeeded = false
      NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: how) { app, _ in
        // It has been moved or taken away since it was opened, so nobody finds it there.
        guard app?.processIdentifier != getpid() else { return }
        DispatchQueue.main.async {
          MainActor.assumeIsolated {
            guard let front = NSWorkspace.shared.frontmostApplication else { return }
            NSRunningApplication.current.activate(from: front, options: [])
          }
        }
      }
    }

    /// The app's window that the film is in.
    private var home: NSWindow? {
      var layer: CALayer? = controller.contentSource?.sampleBufferDisplayLayer ?? controller.playerLayer
      while let here = layer {
        if let window = (here.delegate as? NSView)?.window { return window }
        layer = here.superlayer
      }
      return nil
    }
  #endif

  /// The system says nowhere on which thread it calls.
  private nonisolated func onMain(_ work: @escaping @MainActor (PipWindow) -> Void) {
    if Thread.isMainThread {
      MainActor.assumeIsolated { work(self) }
    } else {
      DispatchQueue.main.async { MainActor.assumeIsolated { work(self) } }
    }
  }
}

extension PipWindow: AVPictureInPictureControllerDelegate {
  nonisolated func pictureInPictureControllerWillStartPictureInPicture(_: AVPictureInPictureController) {
    onMain { $0.isComing() }
  }

  nonisolated func pictureInPictureControllerDidStartPictureInPicture(_: AVPictureInPictureController) {
    onMain { $0.isThere() }
  }

  nonisolated func pictureInPictureController(
    _: AVPictureInPictureController, failedToStartPictureInPictureWithError _: any Error
  ) { onMain { $0.hasFailed() } }

  /// On a Mac this is the moment: with its layer laid out anew behind it, Apple's own `PIPAgent` crashes
  /// (AetherEngine#1201).
  nonisolated func pictureInPictureControllerWillStopPictureInPicture(_: AVPictureInPictureController) {
    onMain {
      $0.isLeaving = true
      #if os(macOS)
        $0.turn(to: false)
      #endif
    }
  }

  nonisolated func pictureInPictureControllerDidStopPictureInPicture(_: AVPictureInPictureController) {
    onMain { $0.isGone() }
  }

  /// The viewer wants the film back in the app. The player's page is still there, as Flutter left it. An iPhone brings
  /// the app to the front by itself, a Mac doesn't.
  nonisolated func pictureInPictureController(
    _: AVPictureInPictureController,
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void
  ) {
    #if os(macOS)
      onMain { $0.bringsTheAppBack() }
    #endif
    done(true)
  }
}
