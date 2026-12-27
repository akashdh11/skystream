import AetherEngine
import Foundation
import SkyPlayerCore

/// Keeps addresses out of the system's log. AetherEngine writes there what it opens, in a release build too, and takes
/// out only what it was told before.
@MainActor
final class AetherLogGuard {
  /// Those of the load of the moment last.
  private var hidden: [[String]] = []

  /// Before the engine hears of `source`.
  func hide(_ source: SkySource, and files: [SkySubtitle]) {
    let secrets = ([source.url] + (source.subtitles + files).map(\.url)).flatMap(LogSecrets.of)
    // While a server is away the same film is loaded again and again.
    guard secrets != hidden.last else { return }
    secrets.forEach { EngineLog.registerSecret($0) }
    hidden.append(secrets)
  }

  /// Another address of the film of the moment, which a redirect has led to.
  func hide(_ url: URL) {
    let secrets = LogSecrets.of(url)
    guard !hidden.isEmpty, secrets.contains(where: { !hidden[hidden.count - 1].contains($0) }) else { return }
    secrets.forEach { EngineLog.registerSecret($0) }
    hidden[hidden.count - 1] += secrets
  }

  /// The film of the moment is up. The engine has said its last word about those before it.
  func forgetTheOlder() {
    for secrets in hidden.dropLast() { secrets.forEach(EngineLog.unregisterSecret) }
    hidden = hidden.suffix(1)
  }
}
