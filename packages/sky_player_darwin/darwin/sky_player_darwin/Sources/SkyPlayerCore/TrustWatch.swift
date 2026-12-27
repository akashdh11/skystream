import Foundation

/// A film whose first bytes were there before it was opened, and that is asked for once behind them: see `OneRequest`.
/// Nobody hears what the server says to that request, only that the reader is in trouble, or that nothing comes. The
/// engine would ask the same way for half a minute.
public struct TrustWatch: Sendable, Equatable {
  /// The engine's reader has asked twice by then.
  private static let patience = 1.5
  /// So long nothing may come while the viewer waits. It is less than `OneRequest.patience`, for the first bytes have
  /// played before that.
  static let silence = 8.0

  private var cutSince: Double?
  private var standsSince: Double?
  /// Something has come behind the first bytes, so the server does take it.
  private var isProven = false

  public init() {}

  /// `fetched`: the bytes of this load, without the first ones. `isCut`: the reader has lost its source, and the server is
  /// there all the same. `silentFor`: so long nothing has come, in seconds. `isStanding`: the viewer waits. True: ask the
  /// other way.
  public mutating func look(fetched: Int64, isCut: Bool, silentFor: Double, isStanding: Bool, now: Double) -> Bool {
    isProven = isProven || fetched >= OneRequest.proof
    guard !isProven, isStanding else {
      (cutSince, standsSince) = (nil, nil)
      return false
    }
    cutSince = isCut ? cutSince ?? now : nil
    let stands = standsSince ?? now
    standsSince = stands
    // Of a short film all may be there, and nothing comes any more. No jump in it takes so long.
    return min(silentFor, now - stands) >= Self.silence || cutSince.map { now - $0 >= Self.patience } == true
  }
}
