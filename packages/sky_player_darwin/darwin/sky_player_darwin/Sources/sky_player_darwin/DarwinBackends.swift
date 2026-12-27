import Foundation
import SkyPlayerCore

/// The app's two engines. Each is made when a player first needs it, and stays.
@MainActor
final class DarwinBackends: BackendFactory {
  private let system: any PlayerSystem

  init(system: any PlayerSystem) { self.system = system }

  /// Nil when the engine can't be made. Whatever is opened then fails as unsupported.
  func aether() -> (any PlayerBackend)? { (try? AetherHost.shared.engine()).map(AetherBackend.init) }

  func mpv() -> (any PlayerBackend)? {
    let stage = DarwinMpvStage()
    guard let core = try? MpvCore(options: MpvOptions.standing + stage.options) else { return nil }
    return MpvBackend(port: core, stage: stage, subtitles: SubtitleStore(in: Self.subtitles("mpv")), system: system)
  }

  /// Where the subtitle files beside a film lie while it plays. Each engine has a folder of its own.
  nonisolated static func subtitles(_ engine: String) -> URL {
    URL.cachesDirectory.appending(path: "dev.akash.skyplayer/subtitles/\(engine)", directoryHint: .isDirectory)
  }
}

extension SkyBuildFacts {
  /// What holds for the engines this package brings now. What the screen can do comes later, from `HdrScreen`.
  static func ofThisBuild() -> SkyBuildFacts {
    var facts = SkyBuildFacts.planned
    facts.mpvFfmpegVersion = CoreInfo.mpvFfmpegVersion
    return facts
  }
}
