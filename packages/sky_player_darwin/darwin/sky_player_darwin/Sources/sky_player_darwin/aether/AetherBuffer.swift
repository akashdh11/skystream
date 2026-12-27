import AVFoundation
import AetherEngine
import SkyPlayerCore

/// Where what is loaded begins. The engine only knows where it ends, so AVPlayer is asked. Its route without AVPlayer
/// says nothing of it. `AetherGap` goes by the same answers.
@MainActor
final class AetherBuffer: AetherPart {
  private unowned let backend: AetherBackend
  /// On the engine's clock.
  private var from: Double?
  private var isAsking = false
  /// An answer about another item, or from before a seek, is nobody's.
  private var looks = 0

  init(_ backend: AetherBackend) { self.backend = backend }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) {
    forget()
    backend.gap.leaves()
  }
  func didReload() { forget() }
  func itemDidChange(_ item: AVPlayerItem?) { forget() }
  func end() { forget() }

  /// Also when a seek is over: it can be a quick one, and no look falls into it.
  func forget() {
    asksAnew()
    backend.gap.forget()
  }

  private func asksAnew() {
    looks += 1
    (from, isAsking) = (nil, false)
  }

  func look(at reading: SkyReading, now: Double) {
    if backend.isSeeking {
      asksAnew()
      return backend.gap.looksAtTheSeek()
    }
    guard !isAsking, let item = backend.engine.currentAVPlayerItem else { return }
    isAsking = true
    let mine = looks
    ItemLook.take(at: item) { [weak self] look in
      guard let self, mine == looks else { return }
      isAsking = false
      // The item can have another clock than the engine. The engine's last word on its own may be old by now.
      from = look.behind.map { self.backend.timeByNow - $0 }
      backend.gap.hears(look, of: item)
    }
  }

  func complete(_ reading: inout BackendReading) {
    reading.snapshot.bufferedFromMs = from.map { Int64(milliseconds: backend.live.position(of: $0)) }
    backend.gap.holds(&reading)
  }
}
