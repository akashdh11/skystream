import Foundation

/// What it means that an engine has nothing more to play. `ended` starts the next episode, so on every route it is the
/// real end and nothing else.
public enum EndVerdict: Sendable, Equatable {
  case ended
  /// The stream broke off. `RecoveryPolicy` decides what comes next.
  case broken(FailureMapper.Finding)
  /// The source has no more than this. Another mirror may have it whole.
  case failed(FailureMapper.Finding)

  /// `place` and `why`: where something was missing, and what `MpvBreak` found there. An engine's own clock says the
  /// length then. `hasPlaylist`: HLS and DASH say by themselves when a live stream is over.
  public static func judge(
    _ reading: SkyReading, at place: Double? = nil, hasPlaylist: Bool = false, isLiveHint: Bool? = nil,
    why: FailureMapper.Finding? = nil
  ) -> EndVerdict {
    guard reading.hasBeenReady else { return why.map(EndVerdict.broken) ?? .failed(empty) }
    guard let duration = reading.duration else {
      if let why { return .broken(why) }
      let isLive = isLiveHint ?? reading.shown.isLive
      return isLive && !hasPlaylist ? .broken(FailureMapper.lostConnection) : .ended
    }
    let missing = duration - (place ?? reading.position)
    // Lengths are never exact, and a tenth is mostly the credits. But a server that comes back has those as well.
    if missing <= 5 || why == nil && missing <= duration / 10 { return .ended }
    return why.map(EndVerdict.broken) ?? .failed(cutOff)
  }

  /// Asked when a server has said no to what comes next, and trying again hasn't helped. Often enough it is the last
  /// fragment alone that was never uploaded. Then the film is over: another mirror would bring some seconds of credits.
  public static func onlyTheTailIsMissing(_ reading: SkyReading, at place: Double? = nil) -> Bool {
    guard reading.hasBeenReady, let duration = reading.duration else { return false }
    return duration - (place ?? reading.position) <= min(30, duration / 10)
  }

  private static let empty = FailureMapper.Finding(
    failure: SkyFailure(kind: .source, message: "It ended before it began"), cause: .lasting)
  private static let cutOff = FailureMapper.Finding(
    failure: SkyFailure(kind: .source, message: "It ended long before its length"), cause: .lasting)
}
