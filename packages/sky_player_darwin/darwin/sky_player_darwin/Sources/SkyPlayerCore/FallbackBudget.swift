/// Whether a source one engine can't play is opened on the other: once per open, whichever way it goes. Every open
/// begins with a new one.
public struct FallbackBudget: Equatable, Sendable {
  private var isSpent = false

  public init() {}

  /// Where the source goes next. Nil: the failure stands, and the budget stays as it was.
  ///
  /// - Parameters:
  ///   - route: The one that failed. Nil while AetherEngine hadn't picked one; until then it fetches by itself.
  ///   - hasBeenReady: A picture, or sound where there is none, has been up in this open.
  ///   - onlyAetherMinds: The failure's kind can't say it.
  public mutating func take(
    after failure: SkyFailure, of source: SkySource, on route: SkyRoute?, hasBeenReady: Bool, onlyAetherMinds: Bool
  ) -> RouteDecision? {
    // What the router refuses no engine may see, whoever asks.
    guard !isSpent, Router.decide(source, facts: .planned).route != nil else { return nil }
    if route == .mpv {
      guard !hasBeenReady, failure.kind == .source, mayBeWronglyTyped(source) else { return nil }
      isSpent = true
      return .aether(hls: source.mediaType == .hls)
    }
    guard onlyAetherMinds || mpvMayPlay(source, after: failure, on: route, hasBeenReady: hasBeenReady) else {
      return nil
    }
    isSpent = true
    return .mpv(.fallback)
  }

  private func mpvMayPlay(
    _ source: SkySource, after failure: SkyFailure, on route: SkyRoute?, hasBeenReady: Bool
  ) -> Bool {
    switch failure.kind {
    case .decoder, .unsupported:
      return true
    case .source:
      // Once it was up, this is a file that is cut off, or a server that sends the wrong bytes. mpv would get no
      // further, and another mirror may have it whole.
      return !hasBeenReady
    case .network, .expired:
      // A host that wanted the credential AetherEngine keeps from all but the source's own. mpv sends it everywhere,
      // and so did AVPlayer on the bypass. `Authorization` ends at a redirect on mpv too, so that try may be in vain.
      return !hasBeenReady && route != .aetherBypass && [401, 403].contains(failure.httpStatus)
        && RequestHeaders.holdCredentials(for: source)
    case .wholeFileOnly, .drm, .unknown:
      return false
    }
  }

  /// Its type or its name sent it to mpv as DASH, and extensions get both wrong. With a key only mpv can play it,
  /// whatever it is.
  private func mayBeWronglyTyped(_ source: SkySource) -> Bool {
    // Without a key the facts change nothing.
    source.clearKeys.isEmpty && Router.decide(source, facts: .planned) == .mpv(.dash)
  }
}
