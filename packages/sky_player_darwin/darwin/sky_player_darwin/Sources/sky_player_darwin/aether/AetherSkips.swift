import AVFoundation
import AetherEngine
import SkyPlayerCore

/// Hears that somebody has sent AVPlayer elsewhere and has told nobody: the small window and a TV have buttons for it.
/// AVPlayer names each such seek in its metrics, and never the steps back that it takes by itself behind a missing part
/// (measured on macOS 27).
@MainActor
final class AetherSkips: AetherPart {
  private unowned let backend: AetherBackend
  /// Whoever listens keeps the item alive.
  private var ears: [Task<Void, Never>] = []

  init(_ backend: AetherBackend) { self.backend = backend }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) { end() }

  func itemDidChange(_ item: AVPlayerItem?) {
    end()
    guard let item else { return }
    // The first word comes before the clock has moved, and the other one once it is there.
    ears = [
      hears(AVMetricPlayerItemSeekEvent.self, of: item), hears(AVMetricPlayerItemSeekDidCompleteEvent.self, of: item),
    ]
  }

  func end() {
    ears.forEach { $0.cancel() }
    ears = []
  }

  private func hears<Event: AVMetricEvent>(_ kind: Event.Type, of item: AVPlayerItem) -> Task<Void, Never> {
    let seeks = item.metrics(forType: kind)
    return Task { [weak self] in
      do {
        for try await _ in seeks {
          guard !Task.isCancelled else { return }
          self?.isSought()
        }
      } catch {}
    }
  }

  /// Also for a seek of ours. Each of the others knows whether one is on its way.
  private func isSought() {
    guard backend.engine.videoRoute == .remoteBypass, backend.isLoaded else { return }
    backend.live.isSoughtByOthers()
    backend.gap.isSoughtByOthers()
    backend.hls.isSoughtByOthers()
    // Whatever fails now, the next load begins there.
    backend.lookSoon()
  }
}
