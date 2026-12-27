import Foundation

// mpv as `MpvBackend` sees it. It is steered with text, so nothing here needs its framework: `MpvCore` in the shell makes
// the calls, and the tests have one of their own.

/// What mpv has said. The words stand in mpv's order: whatever comes behind a `started` is about that film, the lines of
/// the log too.
public enum MpvWord: Equatable, Sendable {
  /// The answer to a command or a question. `error`: mpv's code where it said no. `film`: what `loadfile` calls it.
  case answered(Int, error: Int?, film: Int64?)
  case started(Int64)
  /// It has opened the source. Its values may come a moment later.
  case loaded
  /// It has begun a seek, one of its own at the start of a film among them.
  case seeks
  /// The first picture of a load or a seek is there.
  case shows
  /// It has let go of the film. `error`: its code, nil after a `stop`.
  case ended(Int64, error: Int?)
  /// It has let go of a film that failed or was a list, and does nothing more until `goOn`: a picture that still shows
  /// has to be hidden before it takes its screen down.
  case waits
  /// It has nothing left to play, and has given back the sound device.
  case idle
  /// `bufferEnd`: how far the film was loaded when the line was read, in seconds.
  case line(prefix: String, level: String, text: String, bufferEnd: Double?)
}

/// The value of a property.
public enum MpvValue: Equatable, Sendable {
  case flag(Bool)
  case number(Double)
  case text(String)
  case list([MpvValue])
  case map([String: MpvValue])

  public var flag: Bool? { if case .flag(let value) = self { value } else { nil } }
  public var number: Double? { if case .number(let value) = self { value } else { nil } }
  public var text: String? { if case .text(let value) = self { value } else { nil } }
  public var list: [MpvValue]? { if case .list(let value) = self { value } else { nil } }
  public subscript(name: String) -> MpvValue? { if case .map(let value) = self { value[name] } else { nil } }
}

/// Everything since somebody listened last.
public struct MpvNews: Equatable, Sendable {
  public var words: [MpvWord]
  /// How the properties stand behind the last word. One that has no value now is missing.
  public var values: [String: MpvValue]
  /// How long ago mpv said its place, or began to move from there, in seconds.
  public var age: Double
  /// How many places mpv has said since the picture came up: about one for each picture.
  public var pictures: Int

  public init(words: [MpvWord] = [], values: [String: MpvValue] = [:], age: Double = 0, pictures: Int = 0) {
    self.words = words
    self.values = values
    self.age = age
    self.pictures = pictures
  }
}

/// No call waits for mpv: while it sets up its picture, mpv waits for the main thread.
@MainActor
public protocol MpvPort: AnyObject {
  /// Called when there is something to listen to.
  var onNews: (@MainActor () -> Void)? { get set }
  func listen() -> MpvNews

  /// `options` go along with a `loadfile`. `number` comes back with `answered`.
  func send(_ command: [String], options: [String: String], number: Int)
  func set(_ property: String, to value: String)
  /// Reads the property anew. The value is there together with `answered`.
  func ask(_ property: String, number: Int)
  /// The answer to each `waits`. Whatever was sent before it counts first.
  func goOn()
}

extension MpvPort {
  /// For one that never says `waits`.
  public func goOn() {}
}

/// Between the queue that reads mpv's events and the main actor. mpv may say a lot in one breath, and its position
/// changes with every picture: the main actor is called once for all of it, and for a mere number not at all.
///
/// mpv's place is that of its last picture. Where the main thread is busy no picture comes out, the sound goes on, and
/// the place that mpv says stays where it is. So the box also knows how old it is.
public final class MpvMailbox: @unchecked Sendable {
  /// The place counts from the last of these.
  private static let movers: Set = ["time-pos", "core-idle", "pause", "seeking", "paused-for-cache"]

  private let lock = NSLock()
  private let clock: @Sendable () -> Double
  private var news = MpvNews()
  private var saidAt: Double
  private var isCalled = false

  /// `clock`: in seconds.
  public init(clock: @escaping @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }) {
    self.clock = clock
    saidAt = clock()
  }

  /// What came in one go. A value of nil: the property has none any more. True: call the main actor.
  public func put(_ words: [MpvWord], _ values: [(name: String, value: MpvValue?)], isUrgent: Bool) -> Bool {
    lock.withLock {
      news.words += words
      for (name, value) in values { news.values[name] = value }
      if words.contains(.shows) { news.pictures = 0 }
      news.pictures += values.count { $0.name == "time-pos" }
      if words.contains(.shows) || values.contains(where: { Self.movers.contains($0.name) }) { saidAt = clock() }
      guard isUrgent, !isCalled else { return false }
      isCalled = true
      return true
    }
  }

  /// The call has come through: whatever is put in from now on needs another one.
  public func isAnswered() { lock.withLock { isCalled = false } }

  public func take() -> MpvNews {
    lock.withLock {
      defer { news.words = [] }
      // Behind a start and a seek the first one may wait for a sound that comes late, as on AirPlay. So nothing counts
      // on before the second.
      news.age = news.pictures < 2 ? 0 : clock() - saidAt
      return news
    }
  }
}
