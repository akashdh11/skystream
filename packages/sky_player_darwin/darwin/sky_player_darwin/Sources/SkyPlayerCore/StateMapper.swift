import Foundation

/// The contract's state from what an engine does. Asked only while something is open: `idle` is the player's own word.
/// `ended` and `failed` are too. An engine calls a broken stream its end, and an error that another try mends an error:
/// `EndVerdict` and `RecoveryPolicy` say what it comes to, and until then the viewer waits.
public enum StateMapper {
  /// AetherEngine's `playbackPhase`, by its names.
  public enum Phase: Sendable, CaseIterable {
    case idle, loading, seeking, rebuffering, stalled, playing, paused, ended, error
  }

  /// - `hasBeenReady`: in this open, whichever engine it was. So `opening` never comes back inside one.
  /// - `pictureIsUp`: of this load.
  /// - `needsPicture`: false for sound alone and while the app is away. No engine says "picture" there.
  public static func state(
    _ phase: Phase, hasBeenReady: Bool, pictureIsUp: Bool, needsPicture: Bool = true
  ) -> SkyPlaybackState {
    let waiting: SkyPlaybackState = hasBeenReady ? .buffering : .opening
    switch phase {
    case .playing, .paused: return pictureIsUp || !needsPicture ? .ready : waiting
    case .idle, .loading, .seeking, .rebuffering, .stalled, .ended, .error: return waiting
    }
  }

  /// mpv has no phase of its own, only these properties.
  public struct MpvProperties: Sendable, Equatable {
    /// Between `FILE_LOADED` and `END_FILE`.
    public var isLoaded: Bool
    public var isSeeking: Bool
    /// `paused-for-cache`
    public var isWaitingForData: Bool
    /// `pause`
    public var isPaused: Bool
    /// `core-idle`
    public var isCoreIdle: Bool

    public init(
      isLoaded: Bool, isSeeking: Bool = false, isWaitingForData: Bool = false, isPaused: Bool = false,
      isCoreIdle: Bool = false
    ) {
      self.isLoaded = isLoaded
      self.isSeeking = isSeeking
      self.isWaitingForData = isWaitingForData
      self.isPaused = isPaused
      self.isCoreIdle = isCoreIdle
    }
  }

  /// Never `ended` and never `error`: mpv calls a broken connection the end too. `MpvBreak` and `EndVerdict` say which
  /// it is.
  public static func phase(_ mpv: MpvProperties) -> Phase {
    if !mpv.isLoaded { return .loading }
    if mpv.isSeeking { return .seeking }
    if mpv.isWaitingForData { return .rebuffering }
    if mpv.isPaused { return .paused }
    return mpv.isCoreIdle ? .rebuffering : .playing
  }
}
