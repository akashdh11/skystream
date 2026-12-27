import XCTest

@testable import SkyPlayerCore

final class FilmRelayTests: XCTestCase {
  /// 300 KB, and each place says which one it is.
  private static let film = Data((0..<75_000).flatMap { n in (0..<4).map { UInt8(truncatingIfNeeded: n >> ($0 * 8)) } })

  private func part(from first: Int, _ count: Int? = nil) -> TestServer.Step {
    let rest = Self.film[first...]
    return .answer(
      206, headers: ["Content-Range": "bytes \(first)-\(Self.film.count - 1)/\(Self.film.count)", "ETag": "\"a\""],
      body: Data(rest.prefix(count ?? rest.count)), length: rest.count)
  }

  private func first(of request: TestServer.Request) -> Int {
    request.headers["range"].flatMap { Int($0.dropFirst(6).prefix { $0 != "-" }) } ?? 0
  }

  private func relay(
    to film: URL, patience: Double = 0.4, isAfterOne: Bool = false, onSilence: @escaping @Sendable () -> Void = {},
    onPlaylist: @escaping @Sendable () -> Void = {}
  ) throws -> FilmRelay {
    let relay = try XCTUnwrap(
      FilmRelay(
        to: film, patience: patience, isAfterOne: isAfterOne, onSilence: onSilence, onPlaylist: onPlaylist))
    addTeardownBlock { relay.stop() }
    return relay
  }

  private func get(
    _ url: URL, _ headers: [String: String] = [:], timeout: Double = 20
  ) async throws -> (Data, HTTPURLResponse) {
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
    let (data, answer) = try await URLSession(configuration: .ephemeral).data(for: request)
    return (data, try XCTUnwrap(answer as? HTTPURLResponse))
  }

  func testAFilmComesAsItsServerSendsIt() async throws {
    let server = try await TestServer { [self] in [part(from: first(of: $0))] }
    defer { server.stop() }
    let relay = try relay(to: server.url("/a%20b/film.mkv?x=1"))
    XCTAssertTrue(relay.address.absoluteString.hasSuffix("/film.mkv"))
    XCTAssertEqual(relay.address.host(), "127.0.0.1")
    let (data, answer) = try await get(
      relay.address, ["Range": "bytes=100000-", "Referer": "r", "User-Agent": "u", "Authorization": "a"])
    XCTAssertEqual(data, Self.film[100_000...])
    XCTAssertEqual(answer.statusCode, 206)
    XCTAssertEqual(answer.value(forHTTPHeaderField: "Content-Range"), "bytes 100000-299999/300000")
    XCTAssertEqual(answer.expectedContentLength, 200_000)
    XCTAssertEqual(answer.value(forHTTPHeaderField: "ETag"), "\"a\"")
    let seen = server.requests
    XCTAssertEqual(seen.map(\.path), ["/a%20b/film.mkv?x=1"])
    XCTAssertEqual(seen.first?.headers["range"], "bytes=100000-")
    XCTAssertEqual(seen.first?.headers["referer"], "r")
    XCTAssertEqual(seen.first?.headers["user-agent"], "u")
    XCTAssertEqual(seen.first?.headers["authorization"], "a")
    XCTAssertEqual(seen.first?.headers["accept-encoding"], "identity")
  }

  func testASilentLineIsDroppedAndTheRestComesOnAnother() async throws {
    let server = try await TestServer { [self] in
      let first = first(of: $0)
      // As a host that serves so much on each line, and then nothing more.
      return first < 200_000 ? [part(from: first, 100_000), .wait] : [part(from: first)]
    }
    defer { server.stop() }
    let silences = Counter()
    let relay = try relay(to: server.url("/film.mp4"), onSilence: { silences.count() })
    let (data, _) = try await get(relay.address, ["Range": "bytes=0-"])
    XCTAssertEqual(data, Self.film)
    XCTAssertEqual(server.requests.map { $0.headers["range"] }, ["bytes=0-", "bytes=100000-", "bytes=200000-"])
    XCTAssertEqual(silences.number, 2)
  }

  func testAPartEndsWhereItWasToEnd() async throws {
    let server = try await TestServer { [self] in
      first(of: $0) == 0 ? [part(from: 0, 1000), .wait] : [.hangUp]
    }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"))
    _ = try? await get(relay.address, ["Range": "bytes=0-9999"])
    XCTAssertEqual(server.requests.map { $0.headers["range"] }.prefix(2), ["bytes=0-9999", "bytes=1000-9999"])
  }

  /// A film that is paused, or that has enough.
  func testWhoTakesNothingIsNotTakenForASilentServer() async throws {
    let large = Data(count: 24 << 20)
    let server = try await TestServer { _ in
      [.answer(206, headers: ["Content-Range": "bytes 0-\(large.count - 1)/\(large.count)"], body: large)]
    }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"), patience: 0.3)
    let caller = Caller(relay.address)
    XCTAssertEqual(caller.read(1000).count, 1000)
    try await Task.sleep(for: .seconds(1.5))
    XCTAssertEqual(server.requests.count, 1)
    XCTAssertEqual(caller.readAll(), large.count - 1000)
    XCTAssertEqual(server.requests.count, 1)
  }

  func testWhoGoesTakesTheRequestAlong() async throws {
    let server = try await TestServer { _ in [.answer(206, body: Data(count: 1000), length: 1 << 30), .goOn] }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"))
    let caller = Caller(relay.address)
    XCTAssertEqual(caller.read(100).count, 100)
    XCTAssertEqual(server.openConnections, 1)
    caller.leave()
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(server.openConnections, 0)
    let other = Caller(relay.address)
    XCTAssertEqual(other.read(100).count, 100)
    relay.stop()
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(server.openConnections, 0)
  }

  func testARefusalComesThrough() async throws {
    for status in [403, 404, 429, 503] {
      let server = try await TestServer { _ in [.answer(status, headers: ["Retry-After": "7"])] }
      defer { server.stop() }
      let (_, answer) = try await get(try relay(to: server.url("/film.mp4")).address)
      XCTAssertEqual(answer.statusCode, status)
      XCTAssertEqual(answer.value(forHTTPHeaderField: "Retry-After"), "7")
      XCTAssertEqual(server.requests.count, 1)
    }
  }

  /// A server that takes one line at a time still counts one for a moment that is over.
  func testATakerOfOneLineIsAskedAgainBehindOneThatWasDropped() async throws {
    for status in [403, 503] {
      let asked = Counter()
      let server = try await TestServer { [self] in
        asked.count()
        switch asked.number {
        case 1: return [part(from: 0, 100_000), .wait]
        case 2, 3: return [.answer(status)]
        default: return [part(from: first(of: $0))]
        }
      }
      defer { server.stop() }
      let (data, answer) = try await get(try relay(to: server.url("/film.mp4")).address, ["Range": "bytes=0-"])
      XCTAssertEqual(answer.statusCode, 206)
      XCTAssertEqual(data, Self.film, "\(status)")
      XCTAssertEqual(
        server.requests.map { $0.headers["range"] }, ["bytes=0-", "bytes=100000-", "bytes=100000-", "bytes=100000-"])
    }
  }

  func testATakerOfOneLineIsAskedAgainBehindAJump() async throws {
    for status in [403, 429, 503, 509] {
      let asked = Counter()
      let server = try await TestServer { [self] in
        asked.count()
        switch asked.number {
        case 1: return [part(from: 0, 1000), .wait]
        case 2, 3: return [.answer(status)]
        default: return [part(from: first(of: $0))]
        }
      }
      defer { server.stop() }
      let relay = try relay(to: server.url("/film.mp4"), patience: 5, isAfterOne: status == 403)
      let caller = Caller(relay.address)
      XCTAssertEqual(caller.read(100).count, 100)
      caller.leave()
      let (data, answer) = try await get(relay.address, ["Range": "bytes=200000-"])
      XCTAssertEqual(answer.statusCode, 206, "\(status)")
      XCTAssertEqual(data, Self.film[200_000...])
    }
  }

  /// With a 403 most servers mean the link. The engine asks again by itself, and the app looks for a new one meanwhile.
  func testA403ComesThroughAtOnceWhereNoLineHasDied() async throws {
    let asked = Counter()
    let server = try await TestServer { [self] _ in
      asked.count()
      return asked.number == 1 ? [part(from: 0, 1000), .wait] : [.answer(403)]
    }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"), patience: 5)
    let caller = Caller(relay.address)
    XCTAssertEqual(caller.read(100).count, 100)
    caller.leave()
    let (_, answer) = try await get(relay.address, ["Range": "bytes=200000-"])
    XCTAssertEqual(answer.statusCode, 403)
    XCTAssertEqual(asked.number, 2)
  }

  /// The engine's own line was dropped for this relay.
  func testItMayBeginBehindALineThatIsOver() async throws {
    let asked = Counter()
    let server = try await TestServer { [self] in
      asked.count()
      return asked.number < 3 ? [.answer(503)] : [part(from: first(of: $0))]
    }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"), isAfterOne: true)
    let (data, _) = try await get(relay.address, ["Range": "bytes=0-"])
    XCTAssertEqual(data, Self.film)
  }

  func testARefusalThatStaysComesThroughBehindADroppedLineToo() async throws {
    let server = try await TestServer { _ in [.answer(503, headers: ["Retry-After": "2"])] }
    defer { server.stop() }
    let begun = Date()
    let (_, answer) = try await get(try relay(to: server.url("/film.mp4"), isAfterOne: true).address)
    XCTAssertEqual(answer.statusCode, 503)
    XCTAssertEqual(answer.value(forHTTPHeaderField: "Retry-After"), "2")
    // It has said when to come again.
    XCTAssertGreaterThan(Date().timeIntervalSince(begun), 2)
    XCTAssertLessThan(server.requests.count, 4)
  }

  func testAServerThatHasHadEnoughIsAskedLessOften() async throws {
    for (status, most) in [(503, 6), (429, 4)] {
      let server = try await TestServer { _ in [.answer(status)] }
      defer { server.stop() }
      let (_, answer) = try await get(try relay(to: server.url("/film.mp4"), isAfterOne: true).address)
      XCTAssertEqual(answer.statusCode, status)
      XCTAssertLessThanOrEqual(server.requests.count, most, "\(status)")
    }
  }

  /// Only the line that was silent is one that a server may still count, not a request that it has refused.
  func testARefusalIsHeldBackOnceAndNotAgainForItself() async throws {
    let asked = Counter()
    let server = try await TestServer { [self] _ in
      asked.count()
      return asked.number == 1 ? [part(from: 0, 1000), .wait] : [.answer(503)]
    }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"))
    // Its body breaks off, and then the engine asks again.
    _ = try? await get(relay.address, ["Range": "bytes=0-"])
    let before = server.requests.count
    let (_, answer) = try await get(relay.address, ["Range": "bytes=1000-"])
    XCTAssertEqual(answer.statusCode, 503)
    XCTAssertEqual(server.requests.count, before + 1)
  }

  func testWhoHangsUpOnARefusalHasDroppedNoLine() async throws {
    let server = try await TestServer { _ in [.answer(503, body: Data(count: 1000), length: 100_000), .wait] }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"), patience: 5)
    let caller = Caller(relay.address)
    caller.leave()
    let other = Caller(relay.address)
    other.leave()
    XCTAssertEqual(server.requests.count, 2)
  }

  /// Whoever has got all of it may be gone before `URLSession` says that this was all.
  func testAnAnswerThatIsThroughIsNoDroppedLine() async throws {
    let asked = Counter()
    let server = try await TestServer { [self] _ in
      asked.count()
      return asked.number % 2 == 1 ? [part(from: Self.film.count - 1000)] : [.answer(503)]
    }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"))
    for time in 1...60 {
      let caller = Caller(relay.address)
      XCTAssertEqual(caller.read(1000).count, 1000)
      caller.leave()
      let (_, answer) = try await get(relay.address)
      XCTAssertEqual(answer.statusCode, 503)
      XCTAssertEqual(asked.number, 2 * time)
      if asked.number != 2 * time { break }
    }
  }

  /// A server behind a redirect that has had enough of us says so for good, and the film's own address leads to another.
  func testBehindARedirectTheFilmsOwnAddressIsAskedBeforeLong() async throws {
    let asked = Counter()
    let old = try await TestServer { [self] in
      asked.count()
      return asked.number == 1 ? [part(from: first(of: $0), 1000), .wait] : [.answer(509)]
    }
    defer { old.stop() }
    let new = try await TestServer { [self] in [part(from: first(of: $0))] }
    defer { new.stop() }
    let places = [old.url("/a"), new.url("/b")].map(\.absoluteString)
    let led = Counter()
    let home = try await TestServer { _ in
      led.count()
      return [.answer(302, headers: ["Location": places[min(led.number, 2) - 1]])]
    }
    defer { home.stop() }
    let relay = try relay(to: home.url("/film.mp4"), patience: 5)
    let caller = Caller(relay.address)
    XCTAssertEqual(caller.read(100).count, 100)
    caller.leave()
    let (data, answer) = try await get(relay.address, ["Range": "bytes=200000-"])
    XCTAssertEqual(answer.statusCode, 206)
    XCTAssertEqual(data, Self.film[200_000...])
    XCTAssertLessThanOrEqual(asked.number, 5)
  }

  /// Where a line has died before, the next one that falls silent is dead too, and nobody waits so long for it.
  func testOnceALineHasDiedTheNextOneIsGivenUpSooner() async throws {
    let server = try await TestServer { [self] in
      let first = first(of: $0)
      return first < 200_000 ? [part(from: first, 100_000), .wait] : [part(from: first)]
    }
    defer { server.stop() }
    // Two lines die. That takes 6 and 3.5 seconds, and would take 8.5 if nobody had learned from the first.
    for (isAfterOne, most) in [(false, 8.0), (true, 5.5)] {
      let relay = try relay(to: server.url("/film.mp4"), patience: 4, isAfterOne: isAfterOne)
      let begun = Date()
      let (data, _) = try await get(relay.address, ["Range": "bytes=0-"])
      XCTAssertEqual(data, Self.film)
      XCTAssertLessThan(Date().timeIntervalSince(begun), most, "\(isAfterOne)")
    }
  }

  /// It may need seconds before it begins at another place.
  func testALineThatHasNotBegunGetsItsTimeThereToo() async throws {
    let server = try await TestServer { [self] in [.pause(milliseconds: 2200), part(from: first(of: $0))] }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"), patience: 3, isAfterOne: true)
    let (data, _) = try await get(relay.address, ["Range": "bytes=0-"])
    XCTAssertEqual(data, Self.film)
    XCTAssertEqual(server.requests.count, 1)
  }

  /// A film that is gone, and a server that says itself for how long nobody needs to come.
  func testWhatHasNothingToDoWithADroppedLineComesThroughAtOnce() async throws {
    for (status, later) in [(404, nil), (410, nil), (500, nil), (429, "60")] as [(Int, String?)] {
      let headers = later.map { ["Retry-After": $0] } ?? [:]
      let server = try await TestServer { _ in [.answer(status, headers: headers)] }
      defer { server.stop() }
      let (_, answer) = try await get(try relay(to: server.url("/film.mp4"), isAfterOne: true).address)
      XCTAssertEqual(answer.statusCode, status)
      XCTAssertEqual(server.requests.count, 1, "\(status)")
    }
  }

  func testARedirectIsFollowedOnceAndTheOwnServersKeyStaysThere() async throws {
    let isGood = Counter()
    let far = try await TestServer { [self] in isGood.number == 0 ? [part(from: first(of: $0))] : [.answer(403)] }
    defer { far.stop() }
    let there = far.url("/there.mp4", host: "localhost").absoluteString
    let home = try await TestServer { _ in [.answer(302, headers: ["Location": there])] }
    defer { home.stop() }
    let relay = try relay(to: home.url("/film.mp4"))
    let headers = ["Authorization": "a", "Cookie": "c", "Referer": "r"]
    for _ in 0..<2 {
      let (data, _) = try await get(relay.address, headers)
      XCTAssertEqual(data, Self.film)
    }
    XCTAssertEqual(home.requests.map { $0.headers["authorization"] }, ["a"], "the second goes straight there")
    XCTAssertEqual(far.requests.map { $0.headers["authorization"] }, [nil, nil])
    XCTAssertEqual(far.requests.map { $0.headers["cookie"] }, ["c", "c"])
    XCTAssertEqual(far.requests.map { $0.headers["referer"] }, ["r", "r"])
    // The link behind it is over: the film's own address is asked again.
    isGood.count()
    let (_, answer) = try await get(relay.address, headers)
    XCTAssertEqual(answer.statusCode, 403)
    XCTAssertEqual(home.requests.map { $0.headers["authorization"] }, ["a", "a"])
  }

  /// Behind the film's own address stands one server after the other. The first of them sends the film once.
  private func movingFilm(then gone: [TestServer.Step]?) async throws -> (relay: FilmRelay, home: TestServer) {
    let asked = Counter()
    let old = try await TestServer { [self] in
      asked.count()
      return asked.number == 1 ? [part(from: first(of: $0))] : gone ?? []
    }
    let new = try await TestServer { [self] in [part(from: first(of: $0))] }
    let places = [old, new].map { $0.url("/there.mp4").absoluteString }
    let led = Counter()
    let home = try await TestServer { _ in
      led.count()
      return [.answer(302, headers: ["Location": places[min(led.number, 2) - 1]])]
    }
    addTeardownBlock { for server in [old, new, home] { server.stop() } }
    let relay = try relay(to: home.url("/film.mp4"))
    let (data, _) = try await get(relay.address)
    XCTAssertEqual(data, Self.film)
    XCTAssertEqual(home.requests.count, 1)
    if gone == nil { old.stop() }
    return (relay, home)
  }

  func testAServerBehindARedirectThatIsGoneIsForgotten() async throws {
    let (relay, home) = try await movingFilm(then: nil)
    let (data, _) = try await get(relay.address, ["Range": "bytes=100000-"])
    XCTAssertEqual(data, Self.film[100_000...])
    XCTAssertEqual(home.requests.map { $0.headers["range"] }, [nil, "bytes=100000-"])
  }

  func testOneThatSaysNothingAtAllIsForgottenByTheNextRequest() async throws {
    let (relay, home) = try await movingFilm(then: [.wait])
    // A caller that goes at once, as for a jump behind another, hasn't found that out.
    for time in [0.1, 1] {
      XCTAssertEqual(home.requests.count, 1)
      let nothing = try? await get(relay.address, timeout: time)
      XCTAssertNil(nothing)
    }
    let (data, _) = try await get(relay.address)
    XCTAssertEqual(data, Self.film)
    XCTAssertEqual(home.requests.count, 2)
  }

  func testOneThatFallsSilentForGoodIsForgottenInTheMiddle() async throws {
    let asked = Counter()
    let old = try await TestServer { [self] in
      asked.count()
      return asked.number == 1 ? [part(from: first(of: $0), 1000), .wait] : [.wait]
    }
    defer { old.stop() }
    let new = try await TestServer { [self] in [part(from: first(of: $0))] }
    defer { new.stop() }
    let places = [old, new].map { $0.url("/there.mp4").absoluteString }
    let led = Counter()
    let home = try await TestServer { _ in
      led.count()
      return [.answer(302, headers: ["Location": places[min(led.number, 2) - 1]])]
    }
    defer { home.stop() }
    let (data, _) = try await get(try relay(to: home.url("/film.mp4")).address, ["Range": "bytes=0-"])
    XCTAssertEqual(data, Self.film)
    XCTAssertEqual(old.requests.count, 2, "it may only have been the line")
    XCTAssertEqual(home.requests.map { $0.headers["range"] }, ["bytes=0-", "bytes=1000-"])
  }

  func testTheEndOfAFilmIsAskedForAnewByItsPlace() async throws {
    let server = try await TestServer { [self] in
      $0.headers["range"] == "bytes=-5000" ? [part(from: 295_000, 1000), .wait] : [part(from: first(of: $0))]
    }
    defer { server.stop() }
    let (data, _) = try await get(try relay(to: server.url("/film.mp4")).address, ["Range": "bytes=-5000"])
    XCTAssertEqual(data, Self.film[295_000...])
    XCTAssertEqual(server.requests.map { $0.headers["range"] }, ["bytes=-5000", "bytes=296000-"])
  }

  /// Its names lead to places beside it, and here there is nothing beside it.
  func testAPlaylistIsNotHandedOn() async throws {
    let server = try await TestServer { _ in
      [.answer(200, headers: ["Content-Type": "video/mp4"], body: Data("#EXTM3U\n#EXTINF:4,\na.ts\n".utf8))]
    }
    defer { server.stop() }
    let playlists = Counter()
    let relay = try relay(to: server.url("/film"), onPlaylist: { playlists.count() })
    for headers in [[:], ["Range": "bytes=0-"]] {
      let (data, answer) = try await get(relay.address, headers)
      XCTAssertEqual(answer.statusCode, 415)
      XCTAssertEqual(data.count, 0)
    }
    XCTAssertEqual(playlists.number, 2)
  }

  /// The server hasn't said how long it is, so the end itself has to tell.
  func testABodyThatBreaksOffDoesNotLookWhole() async throws {
    let isWhole = Counter()
    let server = try await TestServer { _ in
      let begun = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n"
      return isWhole.number == 0
        ? [.more(Data(begun.utf8)), .pause(milliseconds: 100), .breakOff] : [.more(Data((begun + "0\r\n\r\n").utf8))]
    }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"))
    do {
      let (data, _) = try await get(relay.address)
      XCTFail("whole with \(data.count) bytes")
    } catch {}
    isWhole.count()
    let (data, _) = try await get(relay.address)
    XCTAssertEqual(data, Data("hello".utf8))
  }

  func testAServerThatGoesOnElsewhereIsCutOff() async throws {
    let server = try await TestServer { [self] in
      first(of: $0) == 0 ? [part(from: 0, 1000), .wait] : [.answer(200, body: Self.film)]
    }
    defer { server.stop() }
    let caller = Caller(try relay(to: server.url("/film.mp4")).address)
    XCTAssertEqual(caller.readAll(), 1000)
  }

  func testOnlyTheOneAddressLeadsAnywhere() async throws {
    let server = try await TestServer { _ in [.answer(200)] }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"))
    var parts = try XCTUnwrap(URLComponents(url: relay.address, resolvingAgainstBaseURL: false))
    for path in ["/", "/film.mp4", parts.path + "x"] {
      parts.path = path
      XCTAssertEqual(Caller(try XCTUnwrap(parts.url)).readAll(), 0)
    }
    XCTAssertEqual(server.requests.count, 0)
    XCTAssertNil(FilmRelay(to: URL(fileURLWithPath: "/etc/hosts"), onSilence: {}, onPlaylist: {}))
  }

  func testItIsThereAgainAfterTheSystemHasTakenItsSocket() async throws {
    let server = try await TestServer { [self] in [part(from: first(of: $0))] }
    defer { server.stop() }
    let relay = try relay(to: server.url("/film.mp4"))
    relay.losesItsSocket()
    try await Task.sleep(for: .seconds(1.3))
    let (data, _) = try await get(relay.address)
    XCTAssertEqual(data, Self.film)
  }
}

private final class Counter: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0
  var number: Int { lock.withLock { value } }
  func count() { lock.withLock { value += 1 } }
}

/// Reads only when it is told to.
private final class Caller {
  private let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
  private var isOpen = true
  private var before = Data()

  init(_ url: URL) {
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = UInt16(url.port!).bigEndian
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    let isThere = withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        connect(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
      }
    }
    XCTAssertTrue(isThere)
    let head = "GET \(url.path) HTTP/1.1\r\nHost: x\r\nRange: bytes=0-\r\n\r\n"
    send(socket, head, head.utf8.count, 0)
    // The answer's head is no part of the film.
    while isOpen, !before.suffix(4).elementsEqual(Data("\r\n\r\n".utf8)) { before.append(next(1)) }
    before = Data()
  }

  deinit { leave() }

  func leave() {
    if isOpen { close(socket) }
    isOpen = false
  }

  func read(_ count: Int) -> Data {
    var data = Data()
    while data.count < count, isOpen {
      let more = next(count - data.count)
      if more.isEmpty { break }
      data.append(more)
    }
    return data
  }

  func readAll() -> Int {
    var count = 0
    while isOpen, case let more = next(1 << 20), !more.isEmpty { count += more.count }
    return count
  }

  private func next(_ count: Int) -> Data {
    var some = [UInt8](repeating: 0, count: count)
    let read = recv(socket, &some, count, 0)
    if read <= 0 { leave() }
    return Data(some.prefix(max(read, 0)))
  }
}
