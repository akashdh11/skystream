#if DEBUG
  import AetherEngine
  import Foundation

  /// The gate's half for AetherEngine: plays an address without sound and without showing it.
  @MainActor
  final class AetherGate {
    private var view: AetherPlayerView?

    /// Comes back once the engine has taken the address. With `software` its own libavcodec decodes the picture, where
    /// AVPlayer would otherwise.
    func play(_ url: URL, software: Bool) async throws {
      let engine = try AetherHost.shared.engine()
      if view == nil {
        let view = AetherPlayerView()
        engine.bind(view: view)
        self.view = view
      }
      engine.volume = 0
      var options = LoadOptions()
      if software { options.preferredDecodePath = .software }
      try await engine.load(url: url, options: options)
    }

    /// How it plays at this moment. Nil when there is no engine.
    func sample() throws -> [String: Any?]? {
      guard AetherHost.shared.isMade else { return nil }
      let engine = try AetherHost.shared.engine()
      return [
        "seconds": engine.currentTime,
        "state": "\(engine.state)",
        "route": engine.videoRoute.rawValue,
        "videoDecoder": engine.activeVideoDecoder,
        "audioDecoder": engine.activeAudioDecoder,
        "framesPerSecond": engine.liveTelemetry?.observedFps,
        "error": engine.errorInfo.map { "\($0.kind.rawValue): \($0.message)" },
      ]
    }

    func stop() throws {
      if AetherHost.shared.isMade { try AetherHost.shared.engine().stop() }
    }
  }
#endif
