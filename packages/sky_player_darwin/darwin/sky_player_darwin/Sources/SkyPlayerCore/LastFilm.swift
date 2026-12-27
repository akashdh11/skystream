import Foundation
import os

/// The part of the last film that is on the disk. AetherEngine keeps it when the film is closed, and whoever opens that
/// one again goes on from there. Without it the film would be loaded all anew.
///
/// The engine gives it up for any other film, and has no other end for it. It also takes it up without a look at the
/// file: only the times of the pictures have to be the same, and another file at that address may have those too. So
/// the rest is here. What can't be decided in time counts as another file, and nobody waits for it.
@MainActor
public final class LastFilm {
  /// What the engine may use for a film. It takes the part up only where that is as before.
  public struct Room: Sendable, Equatable {
    /// The app gives others once the film has played: by then it knows more of its size and length.
    public var bytes: Int?
    /// By the length that the viewer wants loaded, and by the network.
    public var segments: Int?

    public init(bytes: Int?, segments: Int?) { (self.bytes, self.segments) = (bytes, segments) }
  }

  public struct World: Sendable {
    /// Has the engine let go of the part.
    var discard: @Sendable () -> Void
    var ask: @Sendable (URL, [String: String]) async -> FilmMarks?
    /// Nil: nobody knows.
    var freeBytes: @Sendable () -> Int64?
    /// In seconds, on a clock that runs on while the device sleeps.
    var now: @Sendable () -> Double
    var rest: @Sendable (Double) async -> Void

    public init(
      discard: @escaping @Sendable () -> Void, ask: @escaping @Sendable (URL, [String: String]) async -> FilmMarks?,
      freeBytes: @escaping @Sendable () -> Int64?, now: @escaping @Sendable () -> Double,
      rest: @escaping @Sendable (Double) async -> Void
    ) {
      (self.discard, self.ask, self.freeBytes, self.now, self.rest) = (discard, ask, freeBytes, now, rest)
    }
  }

  private struct Film {
    let url: URL
    let headers: [String: String]
    let room: Room
    let end: Double
    var marks: FilmMarks?
  }

  /// The file may be another one than the part is of.
  private struct Doubt {
    let opening: Int
    let url: URL
    let headers: [String: String]
    let marks: FilmMarks
    var isAsked = false
  }

  /// What the engine's thread needs too.
  private struct Shared {
    var doubt: Doubt?
    /// Of the film that was opened last.
    var server: String?
    /// The servers that have refused the engine because it asked too often. It waits then, and mustn't have to for us.
    var counting: Set<String> = []
  }

  static let lasts = 600.0
  /// With less of the disk free nothing is kept, as on Android. The system clears away what others have there, when it
  /// is full.
  static let leastFree: Int64 = 2 << 30
  private static let betweenLooks = 30.0
  /// Our question is to reach the server behind the engine's own, and each comes by a connection of its own. By itself
  /// it is 3 ms behind. Of a server close by the engine has read enough 25 ms after it has asked.
  private static let headStart = 0.01

  private let world: World
  private var film: Film?
  /// Asks for the marks, and then waits for the end.
  private var watch: Task<Void, Never>?
  private var openings = 0
  /// When the last of them was.
  private var openedAt = 0.0
  private let shared = OSAllocatedUnfairLock(initialState: Shared())

  public nonisolated init(_ world: World) { self.world = world }

  /// Right after the engine's `stop`. `size`: what the server has said when the film was opened, if anything.
  public func isClosed(_ url: URL, headers: [String: String], room: Room, size: Int64?) {
    leave()
    let isCounting = shared.withLock { $0.counting.contains(Self.server(of: url)) }
    guard hasRoom, !isCounting else { return forget() }
    let (end, openedAt) = (world.now() + Self.lasts, openedAt)
    film = Film(url: url, headers: headers, room: room, end: end)
    watch = Task { [weak self, world] in
      let marks = await world.ask(url, headers)
      guard !Task.isCancelled else { return }
      guard let marks, marks.areStill(size, after: world.now() - openedAt) else {
        self?.forget()
        return
      }
      self?.film?.marks = marks
      while world.now() < end, self?.hasRoom == true {
        await world.rest(min(Self.betweenLooks, end - world.now()))
        guard !Task.isCancelled else { return }
      }
      self?.forget()
    }
  }

  /// Right before the engine's `load` of a film that may be kept later. `room`: what the app gives it. Answers with
  /// what it has to get: the one that was closed last gets as many bytes as before.
  public func opens(_ url: URL, headers: [String: String], room: Room) -> Room {
    openings += 1
    openedAt = world.now()
    shared.withLock { $0.server = Self.server(of: url) }
    // An app that was asleep comes here before `watch` does.
    guard let film, let marks = film.marks, film.url == url, film.headers == headers,
      film.room.segments == room.segments, openedAt < film.end
    else {
      forget()
      return room
    }
    leave()
    let mine = Doubt(opening: openings, url: url, headers: headers, marks: marks)
    shared.withLock { $0.doubt = mine }
    return film.room
  }

  /// `line`: one of the engine's log, on the thread that says it.
  public nonisolated func hears(_ line: String) {
    if line.hasPrefix("[OriginBudget] "), line.contains(" answered ") {
      return shared.withLock { shared in shared.server.map { _ = shared.counting.insert($0) } }
    }
    guard shared.withLock({ $0.doubt != nil }) else { return }
    if line.hasPrefix("[AVIOReader] pump conn start ") {
      asks()
    } else if Self.isRead.contains(where: line.contains) {
      let isLeft = shared.withLock { shared in
        defer { shared.doubt = nil }
        return shared.doubt != nil
      }
      if isLeft { world.discard() }
    }
  }

  /// Of the line that says that the engine has read the film's beginning. It takes the part up next. One would do, but
  /// the log hides the film's name in every word, and a film may have the name of one of these.
  private nonisolated static let isRead = [" codecpar: ", " fieldOrder="]

  /// Only now that the engine's own requests are on their way: a server may take only so many at a time. Once the first
  /// of them has its answer it can be too late, as the engine may need no more than that to take the part up.
  private nonisolated func asks() {
    let mine = shared.withLock { shared -> Doubt? in
      guard shared.doubt?.isAsked == false else { return nil }
      shared.doubt?.isAsked = true
      return shared.doubt
    }
    guard let mine else { return }
    Task.detached(priority: .userInitiated) { [world, shared] in
      await world.rest(Self.headStart)
      guard await world.ask(mine.url, mine.headers)?.isSame(as: mine.marks) == true else { return }
      shared.withLock { if $0.doubt?.opening == mine.opening { $0.doubt = nil } }
    }
  }

  /// For when nobody is to find it any more, whenever something else needs the room, and once a film is open: then it
  /// has what it could get. It does nothing to a film that plays.
  public func forget() {
    // In this order: without the doubt an opening that is under way would take the part up.
    world.discard()
    leave()
  }

  private func leave() {
    watch?.cancel()
    (film, watch) = (nil, nil)
    shared.withLock { $0.doubt = nil }
  }

  private nonisolated static func server(of url: URL) -> String { "\(url.host() ?? ""):\(url.port ?? 0)" }

  private var hasRoom: Bool { world.freeBytes().map { $0 >= Self.leastFree } ?? false }
}
