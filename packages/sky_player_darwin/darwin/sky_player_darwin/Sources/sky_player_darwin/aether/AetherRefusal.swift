import AetherEngine
import Combine
import Foundation
import SkyPlayerCore

/// Keeps a film whose server refuses it for a while in the middle: see `RefusalWatch`. Only where the engine reads the
/// film into segments: nowhere else it begins again at its place by itself. The app hears of it at once on every route,
/// for the link may have run out.
@MainActor
final class AetherRefusal: AetherPart {
  private unowned let backend: AetherBackend
  private var watch = RefusalWatch()
  private var finding: FailureMapper.Finding?
  /// The engine tells of the first refusal alone until it is given headers, and that may have come while the film opened.
  private var isTold = false
  private var (toldAt, givenAt) = (0.0, -Double.infinity)
  /// What had come until then.
  private var fetched: Int64 = 0
  /// Those bytes are counted once a second.
  private static let count = 1.5
  /// New headers let a reader of the engine's ask three times more, which takes it three seconds. Where one is refused
  /// again so soon, another one of them may go on all the while, and it isn't to begin over and over.
  private static let (again, anew) = (4.5, 10.0)
  /// The player's own looks rest in a pause, and the engine's patience doesn't.
  private var looks: Task<Void, Never>?
  private var sink: AnyCancellable?

  init(_ backend: AetherBackend) {
    self.backend = backend
    sink = backend.engine.sourceAuthorizationRefused.receive(on: DispatchQueue.main).sink { [weak self] status in
      MainActor.assumeIsolated { self?.isRefused(status) }
    }
  }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) {
    end()
    (isTold, givenAt) = (false, -.infinity)
  }

  func didLoad(_ probe: SourceProbe?) { beginsAnew() }
  func didReload() { beginsAnew() }

  /// The film has opened all the same, and the next refusal counts.
  private func beginsAnew() {
    end()
    if isTold { giveHeaders() }
  }

  /// They are the ones it has: for the address that it has opened, which a redirect may have led to. It only wants to
  /// hear that somebody has seen to them.
  private func giveHeaders() {
    (isTold, givenAt) = (false, now)
    backend.engine.updateRequestHeaders(backend.headers)
  }

  func end() {
    looks?.cancel()
    (watch, finding, looks) = (RefusalWatch(), nil, nil)
  }

  /// The server has said no, and nothing has come since.
  var isOn: Bool { watch.isOn }

  private var now: Double { ProcessInfo.processInfo.systemUptime }

  private func isRefused(_ status: Int) {
    let engine = backend.engine
    (isTold, toldAt, fetched) = (true, now, backend.numbers.fetched)
    guard backend.isLoaded, !engine.isLive else { return }
    let finding = FailureMapper.http(status)
    backend.tell { $0.backend(backend, didFail: finding.whileTheEngineTries) }
    if engine.videoRoute == .loopback {
      self.finding = finding
      watch.refused(bufferEnd: engine.bufferedPosition, now: now)
    }
    looks =
      looks
      ?? Task { [weak self] in
        while !Task.isCancelled {
          try? await Task.sleep(nanoseconds: 500_000_000)
          guard let self, !Task.isCancelled else { return }
          look()
        }
      }
  }

  /// Once the server sends again its next refusal counts. New headers before that would only make the engine ask for
  /// longer.
  private func hearsTheNext() {
    guard isTold else { return }
    if now - toldAt < (toldAt - givenAt < Self.anew ? Self.again : Self.count) {
      fetched = backend.numbers.fetched
    } else if backend.numbers.fetched > fetched + OneRequest.proof {
      giveHeaders()
    }
  }

  private func look() {
    guard backend.isLoaded else { return end() }
    hearsTheNext()
    guard let finding else {
      if !isTold { end() }
      return
    }
    let isStanding = backend.isSeeking || backend.wantsPlay && backend.phase != .playing
    switch watch.look(bufferEnd: backend.engine.bufferedPosition, isStanding: isStanding, now: now) {
    case .nothing: if !watch.isOn { end() }
    case .askAgain: giveHeaders()
    case .giveUp:
      end()
      backend.isGivenUp(finding, isTheFilm: true)
    }
  }
}
