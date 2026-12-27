import AVFoundation
import AetherEngine
import SkyPlayerCore

/// Why AVPlayer has given up a stream that it reads from the server by itself. It says so in one place at the start, and
/// in another one once it has played.
///
/// Once it has played, the item keeps no error at all, and the player only says "paused". The engine waits five seconds
/// more and then can't tell the reason.
@MainActor
final class AetherLastWord: AetherPart {
  private unowned let backend: AetherBackend
  private var item: AVPlayerItem?
  private var watch: (any NSObjectProtocol)?

  init(_ backend: AetherBackend) {
    self.backend = backend
    watch = NotificationCenter.default.addObserver(
      forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: .main
    ) { [weak self] note in
      let item = note.object as? AVPlayerItem
      let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? NSError
      MainActor.assumeIsolated { self?.hear(error, of: item) }
    }
  }

  deinit { watch.map(NotificationCenter.default.removeObserver) }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) { item = nil }

  /// The engine takes a failed item away. Its error is still wanted then.
  func itemDidChange(_ item: AVPlayerItem?) {
    if let item { self.item = item }
  }

  func end() { item = nil }

  private func hear(_ error: NSError?, of item: AVPlayerItem?) {
    guard let item, item === backend.engine.currentAVPlayerItem, backend.engine.videoRoute == .remoteBypass else {
      return
    }
    backend.isGivenUp(FailureMapper.item(error))
  }

  /// Nil: the engine's own word is all there is.
  func reason(for info: PlaybackErrorInfo?) -> FailureMapper.Finding? {
    guard info?.kind == .nativeItemFailed, let error = item?.error as NSError? else { return nil }
    return FailureMapper.item(error)
  }
}
