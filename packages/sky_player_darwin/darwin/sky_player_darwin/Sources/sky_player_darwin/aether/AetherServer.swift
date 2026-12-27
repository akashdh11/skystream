import AetherEngine
import Combine
import Foundation
import SkyPlayerCore

/// Asks the film's server itself while the engine's reader has lost it: see `ServerWatch`. Not that of a channel, which has
/// its own way back, nor of what AVPlayer reads by itself.
@MainActor
final class AetherServer: AetherPart {
  private unowned let backend: AetherBackend
  private var watch = ServerWatch()
  private var source: SkySource?
  /// The player's own looks rest in a pause, and a jump may be on its way then too.
  private var looks: Task<Void, Never>?
  private var sink: AnyCancellable?

  init(_ backend: AetherBackend) {
    self.backend = backend
    sink = backend.engine.$playbackPhase.sink { [weak self] phase in
      if case .stalled = phase { self?.begins() }
    }
  }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) {
    end()
    source = load.request.source
  }

  func end() {
    looks?.cancel()
    (watch, source, looks) = (ServerWatch(), nil, nil)
  }

  private func begins() {
    guard looks == nil, source != nil, !backend.engine.isLive else { return }
    looks = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard let self, !Task.isCancelled else { return }
        await look()
      }
    }
  }

  /// It has only hung up on the engine's reader.
  var isThere: Bool { watch.isThere }

  private var isInTrouble: Bool {
    if case .stalled = backend.engine.playbackPhase { return true }
    return false
  }

  private func look() async {
    guard let source, isInTrouble, !backend.isOver else {
      _ = watch.look(isInTrouble: false, isStanding: false, wantsPlay: false, now: now)
      looks?.cancel()
      looks = nil
      return
    }
    // It may begin while the film still opens at its place. To one that has said no `AetherRefusal` sees.
    guard backend.isLoaded, !backend.isRefused, isDue() else { return }
    let asked = now
    let finding = await SkyFetcher.refusal(of: source)
    // Another film, or none.
    guard !Task.isCancelled else { return }
    _ = isDue()
    switch watch.hears(ServerWatch.Answer(finding, after: now - asked), now: now) {
    case .nothing: break
    case .tell:
      if let finding { backend.tell { $0.backend(backend, didFail: finding.asLinkGone.whileTheEngineTries) } }
    case .giveUp: finding.map { backend.isGivenUp($0, isTheFilm: true) }
    // To the player that is an outage, and it opens the film again at once.
    case .openAgain: backend.isGivenUp(FailureMapper.lostConnection, isTheFilm: true)
    }
  }

  private func isDue() -> Bool {
    let isStanding = backend.isSeeking || backend.wantsPlay && backend.phase != .playing
    return watch.look(isInTrouble: isInTrouble, isStanding: isStanding, wantsPlay: backend.wantsPlay, now: now)
  }

  private var now: Double { ProcessInfo.processInfo.systemUptime }
}

extension AetherBackend {
  /// The engine's reader has lost the film's server, or is refused by it.
  var hasLostItsServer: Bool {
    switch engine.playbackPhase {
    case .stalled, .error: return true
    default: return isRefused
    }
  }
}
