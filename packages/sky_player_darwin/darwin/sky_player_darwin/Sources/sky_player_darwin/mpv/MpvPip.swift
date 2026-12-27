import AVKit
import SkyPlayerCore
import os

/// The picture-in-picture window of a film on mpv. The system knows nothing of mpv: it shows what comes into the layer,
/// and asks here how things stand.
@MainActor
final class MpvPip: NSObject {
  private let view: SampleLayerView
  /// This film's.
  private var window: PipWindow?
  /// The same, kept from film to film for as long as the layer lives. AVKit ties a layer to its first window's
  /// controller with a pointer that nobody owns: a second one for the same layer crashes the app once the first is gone.
  private var kept: PipWindow?
  private var shown: SkySnapshot?
  private var clock = PipClock()
  /// `clock` for the system, which asks on any thread, and maybe while the main thread waits for it.
  private nonisolated let answer = OSAllocatedUnfairLock(initialState: PipClock())

  var onChange: (@MainActor (Bool) -> Void)?
  var onPress: (@MainActor (SkyPress) -> Void)?

  init(_ view: SampleLayerView) {
    self.view = view
    super.init()
  }

  /// Whether it comes when the app leaves the screen.
  var comesByItself = false { didSet { if comesByItself != oldValue { fit() } } }

  /// Whether the app allows it.
  var offersSeek = true { didSet { if offersSeek != oldValue, let shown { follow(shown) } } }

  /// How the film stands, at each look.
  func follow(_ shown: SkySnapshot) {
    let isFirst = self.shown == nil
    self.shown = shown
    if isFirst { fit() }
    guard let window else { return }
    window.hasNoWayBack = !shown.isSeekable || !offersSeek
    view.shape = window.isActive ? shape : nil
    guard clock.take(shown, clock: view.clock) else { return }
    answer.withLock { [clock] in $0 = clock }
    window.looksAgain()
  }

  func enter(then answer: @escaping @MainActor (Bool) -> Void) {
    fit(isWanted: true)
    guard let window else { return answer(false) }
    window.open(then: answer)
  }

  func callOff() { window?.leave() }

  /// The film is over, and the window with it.
  func close() {
    window?.close()
    (window, shown) = (nil, nil)
    clock = PipClock()
    view.shape = nil
  }

  private func fit(isWanted: Bool = false) {
    if window == nil, let shown, isWanted || comesByItself, AVPictureInPictureController.isPictureInPictureSupported() {
      _ = clock.take(shown, clock: view.clock)
      answer.withLock { [clock] in $0 = clock }
      let next = kept ?? made
      (window, kept) = (next, next)
      next?.begins()
      // The kept one still has the last film's word.
      next?.looksAgain()
    }
    window?.comesByItself = comesByItself
  }

  private var made: PipWindow? {
    let content = AVPictureInPictureController.ContentSource(
      sampleBufferDisplayLayer: view.display, playbackDelegate: self)
    return PipWindow(AVPictureInPictureController(contentSource: content)) { [weak self] in self?.turned(to: $0) }
  }

  private func turned(to isActive: Bool) {
    // The window shows the layer as it is, black bars and all. So for as long the layer is only as large as the picture.
    view.shape = isActive ? shape : nil
    onChange?(isActive)
  }

  private var shape: CGSize? {
    guard let shown, let width = shown.videoWidth, let height = shown.videoHeight, width > 0, height > 0 else {
      return nil
    }
    return CGSize(width: width, height: height)
  }

  /// Asked at once whose window it is: the one that goes with its film says "pause" on its way, and the next film may
  /// play already. The viewer's own X says so too, right before the window is over.
  private nonisolated func press(_ press: SkyPress) {
    if Thread.isMainThread {
      MainActor.assumeIsolated { passOn(press) }
    } else {
      DispatchQueue.main.async { MainActor.assumeIsolated { self.passOn(press) } }
    }
  }

  /// A turn later, for the system asks how things stand in the midst of it.
  private func passOn(_ press: SkyPress) {
    guard window?.isActive == true else { return }
    DispatchQueue.main.async { MainActor.assumeIsolated { self.onPress?(press) } }
  }
}

extension MpvPip: AVPictureInPictureSampleBufferPlaybackDelegate {
  nonisolated func pictureInPictureController(_: AVPictureInPictureController, setPlaying playing: Bool) {
    press(playing ? .play : .pause)
  }

  nonisolated func pictureInPictureControllerTimeRangeForPlayback(_: AVPictureInPictureController) -> CMTimeRange {
    guard let film = answer.withLock({ $0.film }) else {
      return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }
    return CMTimeRange(
      start: CMTime(seconds: film.start, preferredTimescale: 1_000_000),
      duration: CMTime(seconds: film.length, preferredTimescale: 1_000_000))
  }

  nonisolated func pictureInPictureControllerIsPlaybackPaused(_: AVPictureInPictureController) -> Bool {
    answer.withLock { $0.isPaused }
  }

  nonisolated func pictureInPictureController(
    _: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions
  ) {}

  /// Where it lands comes back by `follow`.
  nonisolated func pictureInPictureController(
    _: AVPictureInPictureController, skipByInterval interval: CMTime, completion done: @escaping () -> Void
  ) {
    if interval.isNumeric { press(.skip(seconds: interval.seconds)) }
    done()
  }
}
