import Foundation

/// Which of AetherEngine's seek events ends which seek of the player. The engine counts by itself, seeks by itself as
/// well, and doesn't always say how a seek ended; the player waits for each of its own. Every answer here is the number
/// of a seek that is over.
public struct SeekLedger: Sendable {
  /// The outcomes of its `SeekEvent`.
  public enum Event: Sendable { case began, landed, stalled, superseded, rejected }

  /// The player's last seek.
  private var number: Int?
  /// The engine's id for it.
  private var id: UInt64?
  /// What the engine says next, a beginning or a refusal, is about it.
  private var isAsked = false
  /// The engine's call has come back.
  private var isReturned = false
  private var settledSince: Double?

  public init() {}

  public var isSeeking: Bool { number != nil }

  /// The player seeks. That ends the seek before.
  public mutating func take(_ number: Int) -> Int? {
    defer {
      forget()
      self.number = number
    }
    return self.number
  }

  /// Call it right before the engine's own `seek`. False: a newer one or a load has come, so don't.
  public mutating func asks(_ number: Int) -> Bool {
    guard number == self.number else { return false }
    isAsked = true
    return true
  }

  public mutating func hear(_ event: Event, id: UInt64, isDeferred: Bool = false) -> Int? {
    let isOurs = id == self.id
    switch event {
    case .began:
      if isAsked { (self.id, isAsked) = (id, false) }
    case .rejected:
      if isOurs || isAsked { return end() }
    case .landed:
      if isOurs { return end() }
    case .superseded where isOurs:
      // One that came before the film was ready was put off. It begins now, under another id.
      guard isDeferred else { return end() }
      (self.id, isAsked) = (nil, true)
    // It can still land, a minute later too.
    case .stalled, .superseded: break
    }
    return nil
  }

  /// The engine's `seek` has come back, with or without a word.
  public mutating func returned(_ number: Int) -> Int? {
    guard number == self.number else { return nil }
    isReturned = true
    return id == nil && isAsked ? end() : nil
  }

  /// `isSettled`: the engine plays or stands paused, and seeks no more. After three seconds of that a seek of which
  /// nothing was heard is over, wherever it went.
  public mutating func look(isSettled: Bool, now: Double) -> Int? {
    guard number != nil, isReturned, isSettled else {
      settledSince = nil
      return nil
    }
    let since = settledSince ?? now
    settledSince = since
    return now - since >= 3 ? end() : nil
  }

  /// A load or a stop has taken it back. The player knows.
  public mutating func forget() { self = SeekLedger() }

  private mutating func end() -> Int? {
    defer { forget() }
    return number
  }
}
