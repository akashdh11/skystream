import AetherEngine
import Foundation
import SkyPlayerCore
import os

extension LastFilm.Room {
  init(_ options: LoadOptions) {
    self.init(bytes: options.sessionCacheByteBudget, segments: options.forwardBufferSegments)
  }
}

extension LastFilm {
  /// The engine keeps one for the whole app.
  nonisolated static let ofThisApp = LastFilm(
    World(
      discard: { AetherEngine.discardRetainedSessionCache() },
      ask: { await SkyFetcher.marks(of: $0, headers: $1) },
      freeBytes: {
        let disk = FileManager.default.temporaryDirectory
        let free = try? disk.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
        return free.map { Int64($0) }
      },
      now: { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 },
      rest: { try? await Task.sleep(for: .seconds($0)) }))
}

/// The app's one AetherEngine, and what it said about the FFmpeg that answers its calls.
@MainActor
final class AetherHost {
  static let shared = AetherHost()

  private var made: AetherEngine?
  private nonisolated static let line = OSAllocatedUnfairLock<String?>(initialState: nil)

  /// What the log says about the end of a file, see `CutFile`.
  var onLine: (@MainActor (CutFile.Line) -> Void)?
  /// And about the server, see `MadeUpRanges`.
  var onMadeUpRanges: (@MainActor () -> Void)?
  var onRequest: (@MainActor (_ compares: Bool) -> Void)?
  /// And about how often it is asked, see `AskingLoop`.
  var onAsking: (@MainActor (AskingLoop.Line) -> Void)?
  /// And about its first answer, with the size of the film, see `OneRequest`.
  var onAnswer: (@MainActor (OneRequest.Answer, Int64?) -> Void)?
  /// And that it has said anything at all.
  var onWord: (@MainActor () -> Void)?
  /// And when the last bytes of a film have come.
  var onEnd: (@MainActor () -> Void)?

  var isMade: Bool { made != nil }

  /// The engine's log line `[FFmpeg] …`: the versions that answered it, or `ERROR:` when they aren't its own. Nil
  /// until there is an engine.
  nonisolated static var ffmpegLine: String? { line.withLock { $0 } }

  /// Makes the engine on first use.
  func engine() throws -> AetherEngine {
    if let made { return made }
    // The first engine of a process logs that line once, on whatever thread, so the handler goes in before it.
    EngineLog.handler = { @Sendable text in
      LastFilm.ofThisApp.hears(text)
      if let line = AskingLoop.Line(text) {
        DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.onAsking?(line) } }
      }
      if OneRequest.isAWord(in: text) {
        DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.onWord?() } }
      }
      if let line = CutFile.Line(text) {
        DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.onLine?(line) } }
      } else if MadeUpRanges.isNamed(in: text) {
        DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.onMadeUpRanges?() } }
      } else if let compares = MadeUpRanges.compares(in: text) {
        DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.onRequest?(compares) } }
      } else if let answer = OneRequest.answer(in: text) {
        let size = OneRequest.size(in: text)
        DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.onAnswer?(answer, size) } }
      } else if OneRequest.isTheEnd(in: text) {
        DispatchQueue.main.async { MainActor.assumeIsolated { Self.shared.onEnd?() } }
      } else if text.hasPrefix("[FFmpeg]") {
        Self.line.withLock { $0 = $0 ?? text }
      }
    }
    let engine = try AetherEngine()
    // We show the bare layer and no AVPlayerViewController, so nobody else activates the audio session.
    engine.nativeAudioSessionActivationEnabled = true
    // The music that our film has stopped comes back once the film is stopped for good.
    engine.deactivatesAudioSessionOnStop = true
    // The system's controls on every route, and all of them ours to answer, see `AetherCard`.
    engine.ownsVideoNowPlayingSession = true
    engine.ownsVideoNowPlayingCommands = true
    engine.ownsSoftwareNowPlaying = true
    engine.ownsAudioNowPlaying = true
    engine.remoteSkipInterval = SystemCard.skip
    // Above 0 the engine reads a film on a server a second time, for subtitles that are shown earlier than they are due.
    engine.maximumSubtitleAdvanceSeconds = 0
    #if os(macOS)
      // At a change of the sound it would lay a still over the picture, in a layer that must not show here, see
      // `RouteVerdict`.
      engine.heldPictureFrameWaitSeconds = 0
    #endif
    made = engine
    return engine
  }
}
