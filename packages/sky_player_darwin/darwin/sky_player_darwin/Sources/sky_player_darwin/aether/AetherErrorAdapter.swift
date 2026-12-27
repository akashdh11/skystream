import AetherEngine
import SkyPlayerCore

/// AetherEngine's errors as the core reads them. Their texts can hold an address and go no further than here.
enum AetherErrorAdapter {
  /// `info`: what the engine has published. `thrown`: what its `load` threw, for a failure it didn't publish.
  /// `container`: the engine's name for the file's format. `sourceIsAway`: right before it the engine was waiting for its
  /// source. Nil: that was no failure.
  static func finding(
    _ info: PlaybackErrorInfo?, thrown: (any Error)? = nil, container: String?, sourceIsAway: Bool
  ) -> FailureMapper.Finding? {
    guard let info else { return thrown.flatMap(FailureMapper.thrown) }
    return FailureMapper.aether(
      kind: info.kind.rawValue, domain: info.underlyingDomain, code: info.underlyingCode, ffmpeg: info.ffmpegErrorCode,
      container: container, sourceIsAway: sourceIsAway)
  }
}
