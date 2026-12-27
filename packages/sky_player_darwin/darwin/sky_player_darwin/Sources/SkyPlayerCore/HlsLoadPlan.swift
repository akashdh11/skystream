import Foundation

/// How a source that counts as HLS is opened. AVPlayer reads it by itself, from the origin's own playlist.
public struct HlsLoadPlan: Equatable, Sendable {
  /// Where to begin, and what goes along with every request from there on.
  public let url: URL
  public let headers: [String: String]
  public let isLive: Bool
  /// AVPlayer gets the address at once. False: the engine reads the beginning first and finds out what it is. That costs
  /// a film some requests more, but plays a file under a wrong type, and a playlist under one.
  public let goesToAVPlayer: Bool
  public let buffers: BypassBufferPlan
  /// Nil where nobody had to look.
  public let answer: HlsProbe.Answer?

  /// Whether `HlsProbe` has to look before the engine: nobody has said whether it is live, or it has a secret for one
  /// server alone. That counts for a file too: the engine may find a playlist in it, and hands it to AVPlayer then.
  ///
  /// `isAgain`: it has played, and is opened once more behind a failure. See `isAway`.
  /// `isOutside`: the picture is in the small window or on a TV, whichever film it is.
  public static func needsALook(_ source: SkySource, isAgain: Bool = false, isOutside: Bool = false) -> Bool {
    guard ["http", "https"].contains(source.url.scheme?.lowercased()) else { return false }
    return source.format == .hls && (source.isLiveHint == nil || isAgain || isOutside)
      || hasAuthorization(RequestHeaders.fields(for: source))
  }

  /// Why what has played isn't opened again yet: its server is still away. AVPlayer keeps its old item until then, and
  /// the picture with it. One that can't be reached in its place closes the small window (iOS 27.3). What a server
  /// refuses AVPlayer hears itself: it may be answered in another way than we are. Not where the same question of ours was
  /// answered before in this film (`wasLetIn`): AVPlayer would only ask more often. Nor while the picture is outside: then
  /// the window counts for more, and the app's next address plays in it. But only a refusal of the address itself: a
  /// master that is there may have more variants than were asked, or may have set a cookie for them.
  public static func isAway(
    _ answer: HlsProbe.Answer?, isOutside: Bool = false, wasLetIn: Bool = false
  ) -> FailureMapper.Finding? {
    guard let failure = answer?.failure,
      failure.cause == .connection
        || (isOutside || wasLetIn) && failure.cause == .refused && answer?.isPlaylist == nil
    else { return nil }
    return failure
  }

  /// What a look has come to.
  public enum Verdict: Equatable, Sendable {
    case plan(HlsLoadPlan)
    /// It doesn't count as HLS. The engine opens it as it is.
    case somethingElse
    /// Nobody may open it now. `isAway`: as `isAway` says it, and what the engine still has is this same film.
    case refused(FailureMapper.Finding, isAway: Bool)
  }

  /// `isAgain` and `isOutside`: as for `needsALook`. `wasLetIn`: as for `isAway`.
  public static func verdict(
    on source: SkySource, budget: SkyBudget, answer: HlsProbe.Answer?, isAgain: Bool, isOutside: Bool = false,
    wasLetIn: Bool = false
  ) -> Verdict {
    if source.format != .hls, answer?.isPlaylist == false { return .somethingElse }
    if isAgain || isOutside, let finding = isAway(answer, isOutside: isOutside, wasLetIn: wasLetIn && isAgain) {
      return .refused(finding, isAway: isAgain)
    }
    // Where nobody had to look the first time, it is opened as it was then.
    let answer = needsALook(source) ? answer : nil
    if let plan = HlsLoadPlan(source, budget: budget, answer: answer) { return .plan(plan) }
    return .refused(answer?.failure ?? FailureMapper.lostConnection, isAway: false)
  }

  /// Nil: the source has a secret for one server alone, and nobody has seen where that one leads. Whoever opens it all the
  /// same gives the secret away.
  public init?(_ source: SkySource, budget: SkyBudget, answer: HlsProbe.Answer? = nil) {
    let own = RequestHeaders.fields(for: source)
    if Self.hasAuthorization(own), answer?.isPlaylist == nil { return nil }
    // AVPlayer drops `Authorization` behind a redirect to another origin, but puts it on everything that is relative to
    // the address it came to. So it begins there, without it. Everything else begins at the source's own address:
    // where a redirect leads may be good for one time only.
    let hasLeft = answer.map { Self.hasAuthorization(own) && !Self.hasAuthorization($0.headers) } ?? false
    url = hasLeft ? answer?.url ?? source.url : source.url
    headers = hasLeft ? answer?.headers ?? own : own
    isLive = source.isLiveHint ?? answer?.isLive ?? false
    goesToAVPlayer = answer?.isPlaylist != false
    buffers = BypassBufferPlan(budget, isLive: isLive)
    self.answer = answer
  }

  private init(_ plan: HlsLoadPlan, _ budget: SkyBudget, isLive: Bool, goesToAVPlayer: Bool) {
    (url, headers, answer) = (plan.url, plan.headers, plan.answer)
    self.isLive = isLive
    self.goesToAVPlayer = goesToAVPlayer
    buffers = BypassBufferPlan(budget, isLive: isLive)
  }

  /// The one other way, once AVPlayer has failed. Nil: that wouldn't help, or it was this one.
  ///
  /// AVPlayer goes by the end of an address and by the type that the server names, never by the bytes. The engine reads
  /// them, and tells AVPlayer the right type. (-11850: under a file's type AVPlayer wants parts, and this server has none.)
  public func otherWay(afterDomain domain: String?, code: Int?, budget: SkyBudget) -> HlsLoadPlan? {
    guard goesToAVPlayer, domain == "AVFoundationErrorDomain", let code, [-11828, -11829, -11850].contains(code)
    else { return nil }
    return HlsLoadPlan(self, budget, isLive: isLive, goesToAVPlayer: false)
  }

  private static func hasAuthorization(_ headers: [String: String]) -> Bool {
    headers.keys.contains { $0.lowercased() == "authorization" }
  }
}

// However a line prints it, the address and the headers stay out of it.
extension HlsLoadPlan: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
  public var description: String { "HlsLoadPlan(live: \(isLive), at once to AVPlayer: \(goesToAVPlayer))" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: []) }
}
