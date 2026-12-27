import XCTest
import os

@testable import SkyPlayerCore

@MainActor
final class LastFilmTests: XCTestCase {
  private let film = URL(string: "https://media.test/film.mkv")!
  private let other = URL(string: "https://media.test/other.mkv")!
  private let headers = ["User-Agent": "Player/1"]
  private let room = LastFilm.Room(bytes: 300 << 20, segments: 30)
  private let marks = FilmMarks(size: 5000, tag: "\"a\"", date: "Mon, 28 Dec 2026 10:00:00 GMT", age: 86_400)

  private let isAsked = "[AVIOReader] pump conn start gen=1 offset=0 open-ended reader=1 slot_ms=0 held"
  private let isRead =
    "[HLSVideoEngine] video codecpar: codec=27 1920x1080 profile=100 level=40 fieldOrder=1 extradata=31B head=01640028"

  /// The engine, the server, the disk and the clock.
  private final class Stage: Sendable {
    struct State {
      var discards = 0
      var questions = 0
      var answer: FilmMarks?
      /// The server keeps its answers to these questions to itself, the first one being 1.
      var slow: Set<Int> = []
      var onDiscard: (@Sendable () -> Void)?
      var free: Int64? = 50 << 30
      var now = 1000.0
      /// True: each rest is over at once, and the clock has run on.
      var timePasses = false
      var rested = 0.0
    }

    let state: OSAllocatedUnfairLock<State>

    init(_ answer: FilmMarks) { state = OSAllocatedUnfairLock(initialState: State(answer: answer)) }

    func set(_ change: @Sendable (inout State) -> Void) { state.withLock { change(&$0) } }
    var discards: Int { state.withLock { $0.discards } }
    var questions: Int { state.withLock { $0.questions } }

    var world: LastFilm.World {
      LastFilm.World(
        discard: { [state] in
          let then = state.withLock { state in
            state.discards += 1
            defer { state.onDiscard = nil }
            return state.onDiscard
          }
          then?()
        },
        ask: { [state] _, _ in
          let (number, answer) = state.withLock { state in
            state.questions += 1
            return (state.questions, state.answer)
          }
          while state.withLock({ $0.slow.contains(number) }) { try? await Task.sleep(for: .milliseconds(1)) }
          return answer
        },
        freeBytes: { [state] in state.withLock { $0.free } },
        now: { [state] in state.withLock { $0.now } },
        rest: { [state] seconds in
          // The head start of the engine's requests.
          if seconds < 1 { return }
          while !Task.isCancelled {
            let isOver = state.withLock { state in
              guard state.timePasses else { return false }
              state.now += seconds
              state.rested += seconds
              return true
            }
            if isOver { return }
            try? await Task.sleep(for: .milliseconds(1))
          }
        })
    }
  }

  private func eventually(_ what: String, _ isTrue: () -> Bool) async {
    for _ in 0..<2000 where !isTrue() { try? await Task.sleep(for: .milliseconds(1)) }
    XCTAssertTrue(isTrue(), what)
  }

  /// What has been asked for by now is through.
  private func settle() async { try? await Task.sleep(for: .milliseconds(30)) }

  /// `film` has played for ten minutes and is closed, and its marks are known.
  private func closed(_ stage: Stage, size: Int64? = 5000) async -> LastFilm {
    let last = LastFilm(stage.world)
    XCTAssertEqual(last.opens(film, headers: headers, room: room), room)
    last.forget()
    stage.set { ($0.discards, $0.now) = (0, $0.now + 600) }
    last.isClosed(film, headers: headers, room: room, size: size)
    await eventually("the server is asked") { stage.questions == 1 }
    await settle()
    return last
  }

  /// Opens `film` again, or `url`, with other bytes than before. True: it gets those that it had, and may find its part.
  private func opensAgain(_ last: LastFilm, _ url: URL? = nil, headers: [String: String]? = nil, segments: Int = 30)
    -> Bool
  {
    let now = LastFilm.Room(bytes: 90 << 20, segments: segments)
    let given = last.opens(url ?? film, headers: headers ?? self.headers, room: now)
    XCTAssertTrue(given == now || given == room)
    return given == room
  }

  /// The engine opens it, as its log tells it. True: it has found the part.
  private func finds(_ last: LastFilm, _ stage: Stage) async -> Bool {
    let before = stage.discards
    last.hears(isAsked)
    await settle()
    last.hears(isRead)
    return stage.discards == before
  }

  func testAFilmThatIsOpenedAgainFindsItsPartAndTheRoomItHad() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    XCTAssertTrue(opensAgain(last))
    let isFound = await finds(last, stage)
    XCTAssertTrue(isFound)
    XCTAssertEqual(stage.discards, 0)
    XCTAssertEqual(stage.questions, 2)
  }

  func testTheServerIsAskedOnlyBehindTheEnginesOwnRequest() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    _ = opensAgain(last)
    last.hears("[AVIOReader] pump tail prefetch issued bytes=-65536")
    await settle()
    XCTAssertEqual(stage.questions, 1)
    for _ in 0..<2 { last.hears(isAsked) }
    await settle()
    XCTAssertEqual(stage.questions, 2, "once for each opening")
  }

  func testAnotherFileAtTheAddressIsLoadedAnew() async {
    let others = [
      FilmMarks(size: 5001, tag: marks.tag, date: marks.date), FilmMarks(size: 5000, tag: "\"b\"", date: marks.date),
      FilmMarks(size: 5000, tag: marks.tag, date: "Tue, 29 Dec 2026 10:00:00 GMT", age: 1), nil,
    ]
    for (index, now) in others.enumerated() {
      let stage = Stage(marks)
      let last = await closed(stage)
      stage.set { $0.answer = now }
      XCTAssertTrue(opensAgain(last))
      let isFound = await finds(last, stage)
      XCTAssertFalse(isFound, "\(index)")
    }
  }

  func testNobodyWaitsForAnAnswerThatIsLate() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    stage.set { $0.slow = [2] }
    _ = opensAgain(last)
    let isFound = await finds(last, stage)
    XCTAssertFalse(isFound)
    // It plays, and is closed and opened once more. What comes now is about the opening before.
    last.isClosed(film, headers: headers, room: room, size: 5000)
    await settle()
    XCTAssertTrue(opensAgain(last))
    stage.set { ($0.slow, $0.answer) = ([], nil) }
    let isFoundLater = await finds(last, stage)
    XCTAssertFalse(isFoundLater)
  }

  /// The log hides a film's name in each word of a line.
  func testAFilmMayHaveTheNameOfAnyWord() async {
    for name in ["video", "codecpar", "fieldOrder", "HLSVideoEngine", "codec"] {
      let stage = Stage(marks)
      let last = await closed(stage)
      stage.set { $0.answer = nil }
      _ = opensAgain(last)
      last.hears(isAsked)
      await settle()
      last.hears(isRead.replacingOccurrences(of: name, with: "<redacted>"))
      XCTAssertEqual(stage.discards, 1, name)
    }
  }

  func testAFilmThatIsOpenedOnceMoreBeforeItWasReadIsLoadedAnew() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    stage.set { $0.slow = [2] }
    _ = opensAgain(last)
    last.hears(isAsked)
    await eventually("it is asked") { stage.questions == 2 }
    XCTAssertFalse(opensAgain(last))
    XCTAssertEqual(stage.discards, 1)
    stage.set { $0.slow = [] }
    await settle()
    last.hears(isRead)
    XCTAssertEqual(stage.discards, 1)
  }

  func testAnotherLengthToLoadEndsIt() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    XCTAssertFalse(opensAgain(last, segments: 75))
    XCTAssertEqual(stage.discards, 1)
  }

  func testAServerThatCountsIsLeftAlone() async {
    let stage = Stage(marks)
    let last = LastFilm(stage.world)
    let refusal = "[OriginBudget] media.test:443 answered 503; concurrency budget uncapped -> 1 (peak was 2)"
    _ = last.opens(film, headers: headers, room: room)
    last.hears(refusal)
    last.isClosed(film, headers: headers, room: room, size: 5000)
    await settle()
    XCTAssertEqual(stage.questions, 0)
    // Another film of it too, of which the engine says nothing new.
    _ = last.opens(other, headers: headers, room: room)
    last.isClosed(other, headers: headers, room: room, size: 5000)
    await settle()
    XCTAssertEqual(stage.questions, 0)
    let elsewhere = URL(string: "https://more.test/film.mkv")!
    _ = last.opens(elsewhere, headers: headers, room: room)
    stage.set { $0.now += 600 }
    last.isClosed(elsewhere, headers: headers, room: room, size: 5000)
    await eventually("it is asked") { stage.questions == 1 }
  }

  func testAFilmThatWasReplacedWhileItPlayedIsntKept() async {
    // It has played for 600 seconds, and the server says when its file was put there.
    for (age, size, isKept) in [
      (598.0, Int64(5000), false), (603, 5000, true), (0, 5000, false), (nil, 5000, true), (603, nil, true),
      (598, nil, false), (nil, nil, false),
    ] as [(Double?, Int64?, Bool)] {
      let stage = Stage(FilmMarks(size: 5000, tag: "\"b\"", age: age))
      _ = await closed(stage, size: size)
      XCTAssertEqual(stage.discards, isKept ? 0 : 1, "\(age as Any), \(size as Any)")
    }
  }

  func testAnotherFilmOrOtherHeadersEndIt() async {
    for (url, headers) in [(other, headers), (film, ["User-Agent": "Player/2"])] {
      let stage = Stage(marks)
      let last = await closed(stage)
      XCTAssertFalse(opensAgain(last, url, headers: headers))
      XCTAssertEqual(stage.discards, 1)
      XCTAssertFalse(opensAgain(last), "it is gone for good")
    }
  }

  func testItGoesAfterTenMinutes() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    XCTAssertEqual(stage.discards, 0)
    stage.set { $0.timePasses = true }
    await eventually("it is gone") { stage.discards == 1 }
    XCTAssertEqual(stage.state.withLock { $0.rested }, 600)
    XCTAssertFalse(opensAgain(last))
  }

  func testAnAppThatWasAsleepFindsItNoLonger() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    stage.set { $0.now += 600 }
    XCTAssertFalse(opensAgain(last))
    XCTAssertEqual(stage.discards, 1)
  }

  func testItGoesWhereTheDiskIsShort() async {
    for free in [Int64(2 << 30) - 1, nil] {
      let atOnce = Stage(marks)
      atOnce.set { $0.free = free }
      LastFilm(atOnce.world).isClosed(film, headers: headers, room: room, size: 5000)
      XCTAssertEqual(atOnce.discards, 1)
      await settle()
      XCTAssertEqual(atOnce.questions, 0)

      let later = Stage(marks)
      let last = await closed(later)
      later.set { ($0.free, $0.timePasses) = (free, true) }
      await eventually("it is gone") { later.discards == 1 }
      XCTAssertEqual(later.state.withLock { $0.rested }, 30, "looked at every half minute")
      XCTAssertFalse(opensAgain(last))
    }
    let enough = Stage(marks)
    enough.set { $0.free = 2 << 30 }
    _ = await closed(enough)
    XCTAssertEqual(enough.discards, 0)
  }

  func testASlowAnswerHidesNoOtherFile() async {
    // Replaced three seconds after it was opened, and the server takes five for its answer.
    let stage = Stage(FilmMarks(size: 5000, age: 602))
    stage.set { $0.slow = [1] }
    let last = LastFilm(stage.world)
    _ = last.opens(film, headers: headers, room: room)
    stage.set { ($0.discards, $0.now) = (0, $0.now + 600) }
    last.isClosed(film, headers: headers, room: room, size: 5000)
    await eventually("the server is asked") { stage.questions == 1 }
    stage.set { ($0.slow, $0.now) = ([], $0.now + 5) }
    await eventually("it is gone") { stage.discards == 1 }
  }

  func testAFilmOfWhichTheServerSaysNothingIsntKept() async {
    let silent = Stage(marks)
    silent.set { $0.answer = nil }
    _ = await closed(silent)
    XCTAssertEqual(silent.discards, 1)
    // It was replaced while it played.
    let replaced = Stage(marks)
    _ = await closed(replaced, size: 4999)
    XCTAssertEqual(replaced.discards, 1)
  }

  func testAFilmOpenedAgainBeforeItsMarksAreKnownIsLoadedAnew() async {
    let stage = Stage(marks)
    stage.set { ($0.slow, $0.answer) = ([1], nil) }
    let last = LastFilm(stage.world)
    last.isClosed(film, headers: headers, room: room, size: 5000)
    await eventually("the server is asked") { stage.questions == 1 }
    XCTAssertFalse(opensAgain(last))
    XCTAssertEqual(stage.discards, 1)
    stage.set { $0.slow = [] }
    await settle()
    XCTAssertEqual(stage.discards, 1, "what plays now is left alone")
  }

  func testItIsForgottenAtAWord() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    last.forget()
    XCTAssertEqual(stage.discards, 1)
    XCTAssertFalse(opensAgain(last))
  }

  func testAnOpeningUnderWayFindsNothingThatIsForgotten() async {
    let stage = Stage(marks)
    let last = await closed(stage)
    stage.set { $0.answer = nil }
    _ = opensAgain(last)
    // The engine comes to the part in that very moment, and may not find it without a doubt before it is gone.
    stage.set { [isRead] in $0.onDiscard = { last.hears(isRead) } }
    last.forget()
    XCTAssertEqual(stage.discards, 2)
  }

  func testAFilmThatIsReadWithoutADoubtIsLeftAlone() {
    let stage = Stage(marks)
    let last = LastFilm(stage.world)
    for line in [isAsked, isRead] { last.hears(line) }
    XCTAssertEqual(stage.discards, 0)
    XCTAssertEqual(stage.questions, 0)
  }

  // What tells two files apart.

  func testAMarkThatOnlyOneHasSaysNothing() {
    XCTAssertTrue(marks.isSame(as: marks))
    XCTAssertTrue(marks.isSame(as: FilmMarks(size: 5000)))
    XCTAssertTrue(FilmMarks(size: 5000).isSame(as: marks))
    XCTAssertFalse(FilmMarks(size: 5000).isSame(as: FilmMarks(size: 5001)))
  }

  func testTheMarksAreAskedForWithTwoBytes() async throws {
    let named = ["ETag": "\"a\"", "Last-Modified": "Mon, 28 Dec 2026 10:00:00 GMT"]
    let server = try await TestServer { request in
      switch request.path {
      case "/parts":
        let part = named.merging(["Content-Range": "bytes 0-1/5000"]) { $1 }
        return [.answer(206, headers: part, body: Data(count: 2))]
      case "/whole": return [.answer(200, headers: named, body: Data(count: 100), length: 5000), .goOn]
      case "/weak":
        let part = named.merging(["Content-Range": "bytes 0-1/5000", "ETag": "W/\"a\""]) { $1 }
        return [.answer(206, headers: part, body: Data(count: 2))]
      case "/new":
        let part = ["Content-Range": "bytes 0-1/5000", "Date": "Mon, 28 Dec 2026 10:01:00 GMT"]
        return [.answer(206, headers: named.merging(part) { $1 }, body: Data(count: 2))]
      case "/unknown": return [.answer(206, headers: ["Content-Range": "bytes 0-1/*"], body: Data(count: 2))]
      default: return [.answer(404)]
      }
    }
    defer { server.stop() }
    for path in ["/parts", "/whole", "/weak"] {
      let answer = await SkyFetcher.marks(of: server.url(path), headers: headers)
      XCTAssertEqual(answer, FilmMarks(size: 5000, tag: marks.tag, date: marks.date), path)
    }
    let new = await SkyFetcher.marks(of: server.url("/new"), headers: headers)
    XCTAssertEqual(new?.age, 60)
    for path in ["/unknown", "/none"] {
      let answer = await SkyFetcher.marks(of: server.url(path), headers: headers)
      XCTAssertNil(answer, path)
    }
    XCTAssertEqual(Set(server.requests.map { $0.headers["range"] }), ["bytes=0-1"])
    XCTAssertEqual(Set(server.requests.map { $0.headers["user-agent"] }), ["Player/1"])
  }
}
