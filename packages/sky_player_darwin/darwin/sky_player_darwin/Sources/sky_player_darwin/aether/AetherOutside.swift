import AVKit
import AetherEngine
import Combine
import SkyPlayerCore

/// The picture outside the app: in a window of its own, and on a TV over AirPlay. AVPlayer's routes have both. The
/// software route has the window alone, and there AirPlay gets the sound.
@MainActor
final class AetherOutside: AetherPart {
  private unowned let backend: AetherBackend
  private var window: PipWindow?
  /// What `window` shows. The engine keeps it from film to film where it can, and the window with it.
  private weak var layer: CALayer?
  private var comesByItself = false
  private var tv: NSKeyValueObservation?
  private weak var player: AVPlayer?
  private var isInWindow = false
  private var isOnTv = false
  private var looks = 0
  private var sink: AnyCancellable?

  init(_ backend: AetherBackend) {
    self.backend = backend
    sink = backend.engine.$softwarePiPSource.dropFirst().sink { [weak self, weak backend] _ in
      backend?.onNextTurn { self?.fit() }
    }
  }

  func apply(_ settings: SkySettings, insteadOf old: SkySettings) {
    guard settings.autoPip != comesByItself else { return }
    comesByItself = settings.autoPip
    fit()
  }

  func didLoad(_ probe: SourceProbe?) { fit() }
  func didReload() { fit() }

  func itemDidChange(_ item: AVPlayerItem?) {
    fit()
    watch(backend.engine.currentAVPlayer)
  }

  func complete(_ reading: inout BackendReading) {
    // The app's own layer says nothing of a film that begins in the window (seen on a Mac) or on a TV.
    if isInWindow || isOnTv, backend.engine.isSessionReady, backend.isAtItsBeginning { reading.pictureIsUp = true }
    window?.hasNoWayBack = !reading.snapshot.isSeekable || !backend.settings.offersSeek
  }

  func end() {
    drop()
    watch(nil)
    turnsTv(to: false)
  }

  // MARK: the window

  func enter(then answer: @escaping @MainActor (Bool) -> Void) {
    fit(isWanted: true)
    guard let window else { return answer(false) }
    window.open(then: answer)
  }

  func callOff() { window?.leave() }

  /// A window around the layer of the moment, where one is wanted.
  private func fit(isWanted: Bool = false) {
    let engine = backend.engine
    let layer = engine.nativePlayerLayer ?? engine.softwarePiPSource?.layer
    if layer !== self.layer { drop() }
    if window == nil, layer != nil, isWanted || comesByItself {
      let controller =
        engine.nativePlayerLayer.flatMap { AVPictureInPictureController(playerLayer: $0) }
        ?? engine.softwarePiPSource?.makePictureInPictureController()
      window = PipWindow(controller) { [weak self] in self?.turned(to: $0) }
      self.layer = layer
    }
    window?.comesByItself = comesByItself
  }

  private func drop() {
    window?.close()
    (window, layer) = (nil, nil)
  }

  private func turned(to isActive: Bool) {
    // It keeps its decoder in the background from now on, and draws the subtitles into the window.
    backend.engine.pictureInPictureActive = isActive
    isInWindow = isActive
    tellTheSubtitles()
    backend.delegate?.backend(backend, didChangePip: isActive)
  }

  private func tellTheSubtitles() { backend.tracks.isOutside(inWindow: isInWindow, onTv: isOnTv) }

  // MARK: the TV

  private func watch(_ player: AVPlayer?) {
    guard player !== self.player else { return }
    self.player = player
    tv = player?.observe(\.isExternalPlaybackActive, options: [.initial]) { [weak self] _, _ in
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.lookAtTheTv() } }
    }
    if player == nil { lookAtTheTv() }
  }

  /// A film that the engine opens anew on the TV's side isn't there for a moment.
  private func lookAtTheTv() {
    looks += 1
    let mine = looks
    if player?.isExternalPlaybackActive == true { return turnsTv(to: true) }
    guard isOnTv else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
      MainActor.assumeIsolated { if self?.looks == mine { self?.turnsTv(to: false) } }
    }
  }

  private func turnsTv(to isOn: Bool) {
    guard isOn != isOnTv else { return }
    isOnTv = isOn
    tellTheSubtitles()
    #if os(iOS)
      // It asks at each load whether the picture could go there, and has no way to see it. Only the sound's way tells
      // that the TV is gone.
      let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
      backend.engine.setAirPlayReceiverShowsVideo(isOn || outputs.contains { $0.portType == .airPlay })
    #endif
    backend.delegate?.backend(backend, didChangeTv: isOn)
  }
}
