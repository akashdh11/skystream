import AetherEngine
import Foundation
import SkyPlayerCore

/// The first bytes of the film that may come next, up to 8 MB in memory. The engine takes them by the address when it
/// opens that one. It fetches them only while the film that plays leaves room on the server, and says nothing otherwise.
@MainActor
final class AetherPreload {
  private var url: URL?
  /// What the engine has fetched them through.
  private var relay: FilmRelay?
  private var secrets: [String] = []
  private var task: Task<Void, Never>?
  /// The engine may be reading from that very request by now, so nobody may cancel it any more.
  private var isTaken = false

  /// `relay`: for a film that is to go through one.
  func begin(_ source: SkySource, budget: SkyBudget, relay: () -> FilmRelay?) {
    guard source.url != url else { return }
    drop()
    // What a playlist names AVPlayer reads by itself, and a file is there already.
    guard source.format == .progressive, ["http", "https"].contains(source.url.scheme?.lowercased()) else { return }
    url = source.url
    self.relay = relay()
    let url = self.relay?.address ?? source.url
    secrets = LogSecrets.of(source.url) + (self.relay.map { LogSecrets.of($0.address) } ?? [])
    secrets.forEach { EngineLog.registerSecret($0) }
    let headers = RequestHeaders.fields(for: source)
    let bytes = min(AetherEngine.defaultPrewarmByteBudget, Int(clamping: max(budget.maxBytes, 0)))
    task = Task.detached(priority: .utility) {
      await AetherEngine.prewarm(url: url, httpHeaders: headers, byteBudget: bytes)
    }
  }

  /// A load begins. What was fetched for its address stays for it, also when it isn't all there yet. The engine hands it
  /// out once.
  func isUsed(by url: URL) {
    guard url == self.url, !isTaken else { return drop() }
    isTaken = true
  }

  /// Its first bytes are there, or on their way.
  func has(_ url: URL, relayed isRelayed: Bool) -> Bool { url == self.url && isRelayed == (relay != nil) }

  /// The one that they have come through. From now on it is the film's.
  func relay(to url: URL) -> FilmRelay? {
    guard url == self.url, isTaken else { return nil }
    return relay
  }

  func drop() {
    guard url != nil else { return }
    if !isTaken {
      task?.cancel()
      relay?.stop()
    }
    AetherEngine.discardPrewarmedSources()
    // Until it is through it may still write a line, also about its end.
    Task { [task, secrets] in
      await task?.value
      secrets.forEach { EngineLog.unregisterSecret($0) }
    }
    (url, relay, secrets, task, isTaken) = (nil, nil, [], nil, false)
  }
}
