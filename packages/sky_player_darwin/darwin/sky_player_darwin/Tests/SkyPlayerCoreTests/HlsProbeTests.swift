import XCTest

@testable import SkyPlayerCore

/// A failure here names headers, never what is in them.
final class HlsProbeTests: XCTestCase {
  private let film = "#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\na.ts\n#EXT-X-ENDLIST\n"
  private let channel = "#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXTINF:4,\na.ts\n"
  private var servers: [TestServer] = []

  override func tearDown() {
    servers.forEach { $0.stop() }
    servers = []
  }

  private func server(
    _ script: @escaping @Sendable (TestServer.Request) -> [TestServer.Step]
  ) async throws -> TestServer {
    let server = try await TestServer(script)
    servers.append(server)
    return server
  }

  /// How often each path was asked for.
  private final class Asked: @unchecked Sendable {
    private let lock = NSLock()
    private var times: [String: Int] = [:]
    func again(_ path: String) -> Int {
      lock.withLock {
        times[path, default: 0] += 1
        return times[path] ?? 0
      }
    }
  }

  private func text(_ text: String) -> TestServer.Step { .answer(200, body: Data(text.utf8)) }

  private func look(_ url: URL, _ headers: [String: String] = [:], seconds: Double = 5, bytes: Int = 4000) async
    -> HlsProbe.Answer?
  {
    await HlsProbe.look(at: SkySource(url: url, mediaType: .hls, headers: headers), seconds: seconds, bytes: bytes)
  }

  private func eventually(_ what: String, _ isTrue: () -> Bool) async {
    for _ in 0..<500 where !isTrue() { try? await Task.sleep(for: .milliseconds(10)) }
    XCTAssertTrue(isTrue(), what)
  }

  func testItTellsAChannelFromAFilm() async throws {
    let event = channel + "#EXT-X-PLAYLIST-TYPE:EVENT\n"
    let moved = channel + "#EXT-X-MEDIA-SEQUENCE:12\n"
    let answers = ["/film": film, "/channel": channel, "/event": event, "/moved": moved]
    let server = try await server { [.answer(200, body: Data(answers[$0.path]!.utf8))] }
    for (path, isLive, isFromStart, duration) in [
      ("/film", false, false, 6.0), ("/channel", true, false, 4), ("/event", true, true, 4),
      ("/moved", true, false, 4),
    ] {
      let found = await look(server.url(path))
      XCTAssertEqual(found?.isPlaylist, true, path)
      XCTAssertEqual(found?.isLive, isLive, path)
      XCTAssertEqual(found?.windowFromStart, isFromStart, path)
      XCTAssertEqual(found?.list?.firstNumber, isLive ? (path == "/moved" ? 12 : 0) : nil, path)
      XCTAssertEqual(found?.targetDuration, duration, path)
    }
    XCTAssertEqual(server.requests.count, 4, "one request is enough")
  }

  /// A film may count from any number on. Only a channel's playlist comes back with a larger one, and each quality has
  /// its own.
  func testAPlaylistHasMovedOnWhereItsFirstNumberGrows() async throws {
    let master = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow\n#EXT-X-STREAM-INF:BANDWIDTH=2\nhigh\n"
    let asked = Asked()
    let server = try await server { [channel, film] request in
      let time = asked.again(request.path)
      func list(from number: Int) -> String { channel + "#EXT-X-MEDIA-SEQUENCE:\(number)\n" }
      let text: String? =
        switch request.path {
        case "/master": master
        case "/film": list(from: 5)
        case "/over" where time == 2: film
        case "/away" where time == 2: nil
        default: list(from: 4 + time)
        }
      return text.map { [.answer(200, body: Data($0.utf8))] } ?? [.answer(503)]
    }
    for (path, hasMovedOn) in [
      ("/channel", true), ("/master", true), ("/film", false), ("/over", false), ("/away", nil),
    ] {
      let found = await look(server.url(path))
      let list = try XCTUnwrap(found?.list, path)
      let new = await HlsProbe.look(at: list)
      XCTAssertEqual(new.map { $0.hasMovedOn(since: list) }, hasMovedOn, path)
    }
    XCTAssertEqual(server.requests.filter { $0.path == "/master" }.count, 1, "its variant is enough")
    let low = HlsProbe.List(url: server.url("/low"), headers: [:], place: 0, firstNumber: 5)
    let high = HlsProbe.List(url: server.url("/high"), headers: [:], place: 1, firstNumber: 9)
    XCTAssertFalse(high.hasMovedOn(since: low))
  }

  /// It is finished by now, and written anew for that. A channel that is over has let go of its beginning all the same.
  func testAPlaylistThatHasGotItsLastLineIsAFilms() async throws {
    let asked = Asked()
    let server = try await server { [film] request in
      let isFirst = asked.again(request.path) == 1
      let parts = "#EXTM3U\n" + (0..<9).map { "#EXTINF:6,\n\($0).ts\n" }.joined()
      let text =
        switch request.path {
        case "/film": isFirst ? parts : film
        default: parts + "#EXT-X-MEDIA-SEQUENCE:\(isFirst ? 3 : 9)\n" + (isFirst ? "" : "#EXT-X-ENDLIST\n")
        }
      return [.answer(200, body: Data(text.utf8))]
    }
    for (path, isNoFilm) in [("/film", false), ("/channel", true)] {
      let found = await look(server.url(path))
      let old = try XCTUnwrap(found?.list, path)
      let new = await HlsProbe.look(at: old)
      XCTAssertEqual(new?.isNoFilm(since: old, known: 54), isNoFilm, path)
    }
  }

  func testItSaysWhetherItsLengthIsASumOfWholeSeconds() async throws {
    let server = try await server { request in
      let parts = request.path == "/whole" ? "#EXTINF:6,\na\n#EXTINF:5,\nb\n" : "#EXTINF:6.0,\na\n#EXTINF:5,1.5\nb\n"
      return [.answer(200, body: Data("#EXTM3U\n\(parts)".utf8))]
    }
    for (path, isRounded) in [("/whole", true), ("/exact", false)] {
      let found = await look(server.url(path))
      XCTAssertEqual(found?.isRounded, isRounded, path)
    }
  }

  /// The addresses may come again with something else behind them. So only its numbers and its length tell.
  func testAPlaylistThatBeginsAnewIsNoFilms() async throws {
    let asked = Asked()
    @Sendable func list(_ parts: Int, from first: Int = 0) -> String {
      let head = "#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXT-X-MEDIA-SEQUENCE:\(first)\n"
      return head + (0..<parts).map { "#EXTINF:6,\n\(first + $0).ts\n" }.joined()
    }
    let server = try await server { request in
      let isFirst = asked.again(request.path) == 1
      let text =
        switch request.path {
        case "/numbers": isFirst ? list(5, from: 50) : list(5)
        case "/anew": list(isFirst ? 9 : 4)
        case "/short": list(isFirst ? 5 : 3)
        // What a cache has kept for a while.
        case "/older": list(isFirst ? 9 : 7)
        case "/last": list(isFirst ? 3 : 2)
        default: list(isFirst ? 2 : 3)
        }
      return [.answer(200, body: Data(text.utf8))]
    }
    for (path, known, startsAnew) in [
      ("/numbers", 0.0, true), ("/anew", 0, true), ("/short", 0, true), ("/older", 0, false), ("/last", 0, false),
      // It had two parts when it was opened, and AVPlayer has seen it grow since.
      ("/grown", 0, false), ("/grown", 60, true), ("/grown", 24, false),
    ] {
      let found = await look(server.url(path))
      let old = try XCTUnwrap(found?.list, path)
      let look = await HlsProbe.look(at: old)
      let new = try XCTUnwrap(look, path)
      XCTAssertEqual(new.startsAnew(since: old, known: known), startsAnew, "\(path) \(known)")
      XCTAssertFalse(old.startsAnew(since: old, known: 0), path)
      // Whoever is still making a film may begin its playlist anew too.
      XCTAssertEqual(new.isNoFilm(since: old, known: known), startsAnew, "\(path) \(known)")
      XCTAssertFalse(new.isNoFilm(since: old, known: known, isKnownFilm: true), "\(path) \(known)")
    }
    // It has another variant than the one before.
    let low = HlsProbe.List(url: server.url("/low"), headers: [:], place: 0, firstNumber: 5, length: 60)
    let high = HlsProbe.List(url: server.url("/high"), headers: [:], place: 1, firstNumber: 0, length: 6)
    XCTAssertFalse(high.startsAnew(since: low, known: 0))
  }

  func testItCountsWhatHasComeSince() {
    func list(_ first: Int, _ parts: Int, place: Int? = nil) -> HlsProbe.List {
      let url = URL(string: "http://made.up/list")!
      return HlsProbe.List(
        url: url, headers: [:], place: place, firstNumber: first, length: Double(parts) * 6, parts: parts)
    }
    for (new, grown) in [
      (list(4, 6), 0.0), (list(6, 6), 12), (list(4, 8), 12), (list(10, 6), 36),
      // Something in between is gone, it begins anew, a cache sends an older one, and another variant.
      (list(11, 6), nil), (list(0, 3), nil), (list(3, 6), nil), (list(6, 6, place: 1), nil),
    ] { XCTAssertEqual(new.grown(since: list(4, 6)), grown, "\(new.firstNumber)") }
  }

  /// AVPlayer has played all that it had, and only then somebody looks.
  func testAFilmThatHasLostItsPartsIsAChannel() async throws {
    let asked = Asked()
    let server = try await server { request in
      let parts = (0..<(asked.again(request.path) == 1 ? 9 : 4)).map { "#EXTINF:6,\n\($0).ts\n" }.joined()
      return [.answer(200, body: Data(("#EXTM3U\n#EXT-X-TARGETDURATION:6\n" + parts).utf8))]
    }
    let opened = await look(server.url("/channel"))
    let now = await look(server.url("/channel"))
    XCTAssertEqual(now?.rest(behind: 54, opened: opened), .channel)
    // It was that short when it was opened, and has grown since.
    XCTAssertEqual(now?.rest(behind: 54, opened: now, known: 54), .channel)
    // A playlist may name other lengths than its parts have.
    XCTAssertEqual(now?.rest(behind: 54, opened: now), .nothing)
    // Its title is known for a film's: no more comes of it.
    XCTAssertEqual(now?.rest(behind: 54, opened: opened, isKnownFilm: true), .nothing)
    var later = try XCTUnwrap(now?.list)
    later.firstNumber = 1
    XCTAssertTrue(later.isNoFilm(since: try XCTUnwrap(now?.list), known: 0, isKnownFilm: true))
  }

  /// Many a server leads each request somewhere else, or writes other addresses into each master. The next look goes to
  /// where the last one was sent from, and counts all the same.
  func testAPlaylistIsAskedForAgainWhereItsNameLeads() async throws {
    let asked = Asked()
    let other = try await server { [channel] request in
      let time = asked.again("any")
      return [.answer(200, body: Data((channel + "#EXT-X-MEDIA-SEQUENCE:\(4 + time)\n").utf8))]
    }
    let first = try await server { [other] request in
      let time = asked.again(request.path)
      if request.path == "/master" {
        let master = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow?session=\(time)\n"
        return [.answer(200, body: Data(master.utf8))]
      }
      return [.answer(302, headers: ["Location": other.url("/once/\(time)").absoluteString])]
    }
    for path in ["/channel", "/master"] {
      let headers = ["Authorization": "Bearer one", "X-Any": "1"]
      let look = await look(first.url(path), headers)
      let old = try XCTUnwrap(look?.list, path)
      let again = await HlsProbe.look(at: old)
      XCTAssertEqual(again?.hasMovedOn(since: old), true, path)
      let whole = await self.look(first.url(path), headers)
      XCTAssertEqual(whole?.list?.hasMovedOn(since: old), true, path)
      XCTAssertEqual(whole?.rest(behind: 4, opened: look), .channel, path)
    }
    XCTAssertTrue(first.requests.allSatisfy { $0.headers["authorization"] == "Bearer one" })
    XCTAssertEqual(first.requests.filter { $0.path == "/channel" }.count, 3)
    XCTAssertEqual(other.requests.count, 6)
    XCTAssertTrue(other.requests.allSatisfy { $0.headers["authorization"] == nil && $0.headers["x-any"] == "1" })
  }

  /// Where each master names addresses that are good for one time, the next one tells where the same variant is now.
  func testAVariantIsFoundAgainByItsPlaceInTheMaster() async throws {
    let asked = Asked()
    let server = try await server { [channel] request in
      let time = asked.again(request.path)
      if request.path == "/master" {
        let variants = ["dead", "low", "high"].map { "#EXT-X-STREAM-INF:BANDWIDTH=1\n\($0)?once=\(time)\n" }
        return [.answer(200, body: Data(("#EXTM3U\n" + variants.joined()).utf8))]
      }
      guard time == 1, request.path.hasPrefix("/low") else { return [.answer(403)] }
      return [.answer(200, body: Data((channel + "#EXT-X-MEDIA-SEQUENCE:\(4 + asked.again("low"))\n").utf8))]
    }
    let look = await look(server.url("/master"))
    var list = try XCTUnwrap(look?.list)
    XCTAssertEqual(list.place, 1)
    for _ in 0..<2 {
      let new = await HlsProbe.look(at: list)
      XCTAssertEqual(new?.hasMovedOn(since: list), true)
      list = try XCTUnwrap(new)
    }
    XCTAssertEqual(list.firstNumber, 7)
    XCTAssertEqual(server.requests.filter { $0.path == "/master" }.count, 3)
  }

  /// AVPlayer waits at the end of what it knows. An answer of the server says whether there is more.
  func testItKnowsWhetherAFilmWithoutALastLineIsOver() async throws {
    let twenty = "#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10,\na.ts\n#EXTINF:9.5,\nb.ts\n"
    let master = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nplain\n"
    let answers = [
      "/plain": twenty, "/master": master, "/moved": twenty + "#EXT-X-MEDIA-SEQUENCE:12\n",
      "/finished": twenty + "#EXT-X-ENDLIST\n",
    ]
    let server = try await server { request in
      answers[request.path].map { [.answer(200, body: Data($0.utf8))] } ?? [.answer(403)]
    }
    func opened(_ length: Double, _ path: String = "/plain") -> HlsProbe.Answer {
      var answer = HlsProbe.Answer(url: server.url(path), headers: [:])
      answer.length = length
      // The others count from their first part on.
      answer.list = HlsProbe.List(url: server.url(path), headers: [:], firstNumber: path == "/moved" ? 5 : 0)
      return answer
    }
    for (path, length, rest) in [
      ("/plain", 19.5, HlsProbe.Rest.nothing), ("/plain", 18.5, .nothing), ("/plain", 10, .more),
      ("/master", 19.5, .nothing), ("/master", 10, .more), ("/moved", 19.5, .channel), ("/finished", 19.5, .nothing),
      ("/finished", 10, .more),
      ("/gone", 19.5, .nothing),
    ] {
      let found = await look(server.url(path))
      XCTAssertEqual(found?.rest(behind: length, opened: opened(19.5, path)), rest, "\(path) \(length)")
    }
    // It has counted from there from the beginning on.
    let counted = await look(server.url("/moved"))
    XCTAssertEqual(counted?.rest(behind: 19.5, opened: counted), .nothing)
    // It has grown since it was opened, so there may be more of it, and a new link leads there.
    let gone = await look(server.url("/gone"))
    XCTAssertEqual(gone?.rest(behind: 19.5, opened: opened(10)), .unknown(FailureMapper.http(403)))
    // By a new load AVPlayer has found no more than that.
    let plain = await look(server.url("/plain"))
    XCTAssertEqual(plain?.rest(behind: 17, opened: opened(19.5), known: 19.5), .nothing)
    XCTAssertEqual(plain?.rest(behind: 17, opened: opened(10), known: 10), .more)
    let away = server.url("/plain")
    server.stop()
    let found = await look(away, seconds: 1)
    guard case .unknown(let finding) = found?.rest(behind: 19.5, opened: opened(19.5)) else {
      return XCTFail("nobody can say it")
    }
    XCTAssertEqual(finding.cause, .connection)
  }

  /// A master says nothing about it. Its first variant is asked for where the redirect led, and as the redirect left the
  /// headers.
  func testBehindAMasterItsFirstVariantTells() async throws {
    let master = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow/v.m3u8?t=1\n#EXT-X-STREAM-INF:BANDWIDTH=2\nhigh/v.m3u8\n"
    let other = try await server { [channel] request in
      [.answer(200, body: Data((request.path == "/b/master" ? master : channel).utf8))]
    }
    let first = try await server { [other] _ in
      [.answer(302, headers: ["Location": other.url("/b/master").absoluteString])]
    }
    let headers = ["Authorization": "Bearer one", "Cookie": "a=1", "Range": "bytes=5-", "X-Any": "1"]
    let found = await look(first.url("/a/master"), headers)
    XCTAssertEqual(found?.isPlaylist, true)
    XCTAssertEqual(found?.isLive, true)
    XCTAssertEqual(found?.targetDuration, 4)
    XCTAssertEqual(other.requests.map(\.path), ["/b/master", "/b/low/v.m3u8?t=1"])
    for request in other.requests {
      XCTAssertNil(request.headers["authorization"])
      XCTAssertNil(request.headers["range"])
      XCTAssertEqual(request.headers["cookie"] == "a=1", true)
      XCTAssertEqual(request.headers["x-any"], "1")
    }
    XCTAssertEqual(found?.url, other.url("/b/master"), "whoever opens it there needs the master")
    XCTAssertEqual(Set((found?.headers ?? [:]).keys), ["Cookie", "X-Any"])
  }

  /// A playlist may name another host, and that one gets every header: the engines do the same. Only a redirect to
  /// another origin drops `Authorization`.
  func testAVariantOnAnotherHostGetsAllHeaders() async throws {
    let other = try await server { [channel] _ in [.answer(200, body: Data(channel.utf8))] }
    let variant = other.url("/v.m3u8").absoluteString
    let first = try await server { _ in
      [.answer(200, body: Data("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\n\(variant)\n".utf8))]
    }
    let found = await look(first.url("/master"), ["Authorization": "Bearer one", "X-Any": "1"])
    XCTAssertEqual(found?.isLive, true)
    XCTAssertEqual(other.requests.map(\.path), ["/v.m3u8"])
    XCTAssertEqual(other.requests.first?.headers["authorization"] == "Bearer one", true)
    XCTAssertEqual(other.requests.first?.headers["x-any"], "1")
  }

  /// A server checks a token letter by letter. So of what the playlist says only what no address may have is escaped.
  func testAVariantIsAskedForAsItIsWritten() async throws {
    for (written, asked) in [
      ("v.m3u8?t=a%2Fb", "/v.m3u8?t=a%2Fb"), ("v.m3u8?t=a%2Fb&ids=[1]", "/v.m3u8?t=a%2Fb&ids=%5B1%5D"),
      ("v.m3u8?t=a%2Fb|c", "/v.m3u8?t=a%2Fb%7Cc"), ("a b%20c/v.m3u8", "/a%20b%20c/v.m3u8"),
      ("v.m3u8?t=50%", "/v.m3u8?t=50%25"), ("\u{444}.m3u8", "/%D1%84.m3u8"),
    ] {
      let server = try await server { [channel] request in
        [
          .answer(
            200,
            body: Data(
              (request.path == "/master" ? "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\n\(written)\n" : channel).utf8))
        ]
      }
      let found = await look(server.url("/master"))
      XCTAssertEqual(server.requests.map(\.path), ["/master", asked])
      XCTAssertEqual(found?.isLive, true, written)
    }
  }

  func testAMasterWhoseVariantCantBeReadIsStillAPlaylist() async throws {
    let master = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\n"
    for variant in ["gone.m3u8\n", "file:///etc/hosts\n", "http://[\n", ""] {
      let server = try await server { request in
        request.path == "/master" ? [.answer(200, body: Data((master + variant).utf8))] : [.answer(404)]
      }
      let found = await look(server.url("/master"))
      XCTAssertEqual(found?.isPlaylist, true, variant)
      XCTAssertEqual(found?.isLive, false, variant)
    }
  }

  /// A master may come from a cache while the server behind it is away. And where the first variant is dead, AVPlayer
  /// plays another one.
  func testAMasterIsAwayOnlyWithAllOfItsVariants() async throws {
    let cases: [(name: String, variants: [String], isLive: Bool, cause: FailureMapper.Cause?, asked: Int)] = [
      ("all are away", ["503", "503", "502"], false, .connection, 3),
      ("the first is dead", ["503", "late", "503"], true, nil, 3),
      ("the first says nothing", ["silent", "live"], true, nil, 2),
      ("the first is slow, and the others are dead", ["slow", "503"], true, nil, 2),
      ("nobody says anything", ["silent", "silent"], false, .connection, 2),
      ("the first is refused", ["403", "503"], false, .refused, 2),
      ("another one is refused", ["503", "502", "403"], false, .refused, 3),
      ("the first is there", ["live", "503"], true, nil, 1),
      ("a page in place of a variant", ["html", "503"], false, nil, 1),
      ("the only one is away", ["503"], false, .connection, 1),
    ]
    for (name, variants, isLive, cause, asked) in cases {
      let server = try await server { [channel] request in
        let lines = variants.enumerated().map { "#EXT-X-STREAM-INF:BANDWIDTH=1\n\($1)/\($0).m3u8\n" }
        switch request.path.split(separator: "/").first {
        case "master": return [.answer(200, body: Data(("#EXTM3U\n" + lines.joined()).utf8))]
        case "live": return [.answer(200, body: Data(channel.utf8))]
        case "html": return [.answer(200, body: Data("<html>".utf8))]
        case "silent": return [.wait]
        // All of them are asked by then, also on a busy machine.
        case "late": return [.pause(milliseconds: 200), .answer(200, body: Data(channel.utf8))]
        case "slow": return [.pause(milliseconds: 700), .answer(200, body: Data(channel.utf8))]
        case let status: return [.answer(Int(status ?? "") ?? 500)]
        }
      }
      let clock = ContinuousClock()
      let start = clock.now
      let found = await look(server.url("/master"), seconds: 1)
      XCTAssertEqual(found?.isPlaylist, true, name)
      XCTAssertEqual(found?.isLive, isLive, name)
      XCTAssertEqual(found?.failure?.cause, cause, name)
      XCTAssertEqual(server.requests.count, 1 + asked, name)
      XCTAssertLessThan(clock.now - start, .seconds(1.7), "\(name): all of them share the time")
    }
  }

  /// The spare ones stand behind all the others here, on another server.
  func testASpareServerIsAskedFirst() async throws {
    let spare = try await server { [channel] _ in [.answer(200, body: Data(channel.utf8))] }
    let away = try await server { [spare] request in
      guard request.path == "/master" else { return [.answer(503)] }
      // For the port alone it would be the same server.
      let other = spare.url("/").absoluteString.replacingOccurrences(of: "127.0.0.1", with: "localhost")
      let lines = ((1...6).map { "v\($0).m3u8" } + (1...2).map { "\(other)v\($0).m3u8" })
        .map { "#EXT-X-STREAM-INF:BANDWIDTH=1\n\($0)\n" }
      return [.answer(200, body: Data(("#EXTM3U\n" + lines.joined()).utf8))]
    }
    let found = await look(away.url("/master"))
    XCTAssertEqual(found?.isLive, true)
    XCTAssertNil(found?.failure)
  }

  /// A film under the wrong type. It can have gigabytes, and the viewer waits.
  func testWhatIsNoPlaylistIsLeftAfterItsFirstBytes() async throws {
    let server = try await server { request in
      switch request.path {
      case "/film": return [.answer(200, body: Data(repeating: 0, count: 64), length: 1 << 40), .goOn]
      case "/html": return [.answer(200, body: Data("<html>".utf8))]
      default: return [.answer(200)]
      }
    }
    for path in ["/film", "/html", "/nothing"] {
      let clock = ContinuousClock()
      let start = clock.now
      let found = await look(server.url(path), bytes: 1 << 40)
      XCTAssertEqual(found?.isPlaylist, false, path)
      XCTAssertEqual(found?.isLive, false, path)
      XCTAssertLessThan(clock.now - start, .seconds(2), path)
    }
    await eventually("somebody goes on loading") { server.openConnections == 0 }
  }

  /// The beginning can come in pieces of any size.
  func testAPlaylistThatTricklesInIsOne() async throws {
    let mark = "\u{FEFF}"
    for cut in [1, 5, 9] {
      let whole = Data((mark + channel).utf8)
      let server = try await server { _ in
        [
          .answer(200, body: whole.prefix(cut), length: whole.count), .pause(milliseconds: 60),
          .more(whole.dropFirst(cut)),
        ]
      }
      let found = await look(server.url("/"))
      XCTAssertEqual(found?.isPlaylist, true, "\(cut)")
      XCTAssertEqual(found?.isLive, true, "\(cut)")
    }
  }

  func testAPlaylistThatIsTooLongCountsAsAFilm() async throws {
    let long = channel + String(repeating: "#EXTINF:4,\na.ts\n", count: 1000)
    let server = try await server { _ in [.answer(200, body: Data(long.utf8))] }
    let found = await look(server.url("/"))
    XCTAssertEqual(found?.isPlaylist, true)
    XCTAssertEqual(found?.isLive, false)
  }

  /// The engine is asked all the same, and says what is wrong.
  func testWhereNobodyAnswersNothingIsKnown() async throws {
    let server = try await server { request in
      switch request.path {
      case "/403": return [.answer(403)]
      case "/silent": return [.wait]
      case "/slow":
        let master = Data("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nsilent\n".utf8)
        return [.pause(milliseconds: 1000), .answer(200, body: master)]
      default: return [.hangUp]
      }
    }
    let answers: [(String, Bool?, FailureMapper.Cause?)] = [
      ("/403", nil, .refused), ("/silent", nil, .connection), ("/gone", nil, .connection),
      ("/slow", true, .connection),
    ]
    for (path, isPlaylist, cause) in answers {
      let clock = ContinuousClock()
      let start = clock.now
      let found = await look(server.url(path), seconds: 1.5)
      XCTAssertEqual(found?.isPlaylist, isPlaylist, path)
      XCTAssertEqual(found?.failure?.cause, cause, path)
      XCTAssertEqual(found?.failure?.failure.httpStatus, path == "/403" ? 403 : nil, path)
      XCTAssertNotEqual(found?.isLive, true, path)
      XCTAssertLessThan(clock.now - start, .seconds(2.2), "\(path): both requests share the time")
    }
  }

  /// The first server leads to another one, which is away or takes too long. Whoever opened the source now would hand it
  /// the first one's secret.
  func testNobodyOpensASecretsSourceThatCouldntBeRead() async throws {
    let away = try await server { [.answer($0.path == "/503" ? 503 : 200), .wait] }
    let silent = try await server { _ in [.wait] }
    let first = try await server { [away, silent] request in
      let next = request.path == "/503" ? away : silent
      return [.answer(302, headers: ["Location": next.url(request.path).absoluteString])]
    }
    let budget = SkyBudget(
      maxBytes: 64 << 20, minBufferMs: 15_000, maxBufferMs: 60_000, startBufferMs: 1_000, afterRebufferMs: 3_000,
      backBufferMs: 60_000, diskCacheBytes: 0)
    for path in ["/503", "/silent"] {
      let source = SkySource(
        url: first.url(path), mediaType: .hls, headers: ["Authorization": "made-up"], isLiveHint: true)
      let found = await HlsProbe.look(at: source, seconds: 1)
      XCTAssertNil(HlsLoadPlan(source, budget: budget, answer: found), path)
      XCTAssertEqual(found?.failure?.cause, .connection, path)
      XCTAssertEqual(found?.failure?.failure.kind, .network, path)
    }
    XCTAssertEqual((away.requests + silent.requests).filter { $0.headers["authorization"] != nil }.count, 0)
    XCTAssertEqual(away.requests.count + silent.requests.count, 2)
  }

  // MARK: whether there is a picture in it

  private func hasPicture(_ url: URL, _ headers: [String: String] = [:], seconds: Double = 5) async -> Bool? {
    await HlsProbe.picture(at: url, headers: headers, seconds: seconds).map { $0 != .missing }
  }

  func testItLooksIntoTheFirstPart() async throws {
    let parts = [
      "/hevc.ts": HlsPartBytes.hevc, "/sound.ts": HlsPartBytes.sound, "/init.mp4": HlsPartBytes.av1Header,
      "/locked.ts": HlsPartBytes.locked,
    ]
    let server = try await server { request in
      switch request.path {
      case "/master": return [.answer(200, body: Data("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nhevc\n".utf8))]
      case "/mp4": return [.answer(200, body: Data("#EXTM3U\n#EXT-X-MAP:URI=\"init.mp4\"\n#EXTINF:6,\na.m4s\n".utf8))]
      case let path where parts[path] != nil: return [.answer(206, body: parts[path]!)]
      case let path where path.hasSuffix(".ts"): return [.answer(404)]
      case let path:
        return [.answer(200, body: Data("#EXTM3U\n#EXTINF:6,\n\(path.dropFirst()).ts\n#EXTINF:6,\nb.ts\n".utf8))]
      }
    }
    let answers: [(String, Bool?)] = [
      ("/hevc", true), ("/sound", false), ("/master", true), ("/mp4", true), ("/locked", nil), ("/gone", nil),
      ("/hevc.ts", nil),
    ]
    for (path, answer) in answers {
      let found = await hasPicture(server.url(path))
      XCTAssertEqual(found, answer, path)
    }
  }

  /// A part can have megabytes, and some servers know no `Range`.
  func testItReadsOnlyTheHeadOfAPart() async throws {
    let server = try await server { request in
      request.path == "/a.ts"
        ? [.answer(200, body: HlsPartBytes.sound, length: 1 << 30), .goOn]
        : [.answer(200, body: Data("#EXTM3U\n#EXTINF:6,\na.ts\n".utf8))]
    }
    let found = await hasPicture(server.url("/"))
    XCTAssertEqual(found, false)
    XCTAssertEqual(server.requests.map { $0.headers["range"] }, [nil, "bytes=0-65535"])
    await eventually("somebody goes on loading") { server.openConnections == 0 }
  }

  /// As with the playlists: every header, but no `Authorization` behind a redirect to another origin.
  func testAPartIsAskedForWithTheSourcesHeaders() async throws {
    let playlist = "#EXTM3U\n#EXTINF:6,\na.ts\n"
    let answer = { @Sendable (request: TestServer.Request) -> [TestServer.Step] in
      [.answer(200, body: request.path.hasSuffix(".ts") ? HlsPartBytes.mpeg2 : Data(playlist.utf8))]
    }
    let other = try await server(answer)
    let own = try await server { request in
      request.path == "/away"
        ? [.answer(302, headers: ["Location": other.url("/v.m3u8").absoluteString])] : answer(request)
    }
    let headers = ["Authorization": "Bearer one", "X-Any": "1"]
    for path in ["/v.m3u8", "/away"] {
      let found = await hasPicture(own.url(path), headers)
      XCTAssertEqual(found, true, path)
    }
    XCTAssertEqual(own.requests.map(\.path), ["/v.m3u8", "/a.ts", "/away"])
    XCTAssertEqual(own.requests.filter { $0.headers["authorization"] != "Bearer one" }.count, 0)
    XCTAssertEqual(other.requests.map(\.path), ["/v.m3u8", "/a.ts"])
    XCTAssertEqual(other.requests.filter { $0.headers["authorization"] != nil }.count, 0)
    XCTAssertEqual((own.requests + other.requests).filter { $0.headers["x-any"] != "1" }.count, 0)
  }

  func testAPartThatDoesNotComeKeepsNobodyWaiting() async throws {
    let server = try await server { request in
      request.path == "/a.ts" ? [.wait] : [.answer(200, body: Data("#EXTM3U\n#EXTINF:6,\na.ts\n".utf8))]
    }
    let clock = ContinuousClock()
    let start = clock.now
    let found = await hasPicture(server.url("/"), seconds: 1)
    XCTAssertNil(found)
    XCTAssertLessThan(clock.now - start, .seconds(2))
  }

  // MARK: a part that is missing

  /// A film of ten parts of six seconds, `0.ts` to `9.ts`.
  private func film(
    _ says: @escaping @Sendable (TestServer.Request) -> TestServer.Step?
  ) async throws -> TestServer {
    let list = "#EXTM3U\n" + (0..<10).map { "#EXTINF:6,\n\($0).ts\n" }.joined() + "#EXT-X-ENDLIST\n"
    return try await server { request in
      if let step = says(request) { return [step] }
      return [.answer(200, body: Data((request.path == "/film" ? list : "part").utf8))]
    }
  }

  private func missing(
    _ server: TestServer, at place: Double, _ headers: [String: String] = [:], sound: String? = nil,
    text: String? = nil, everywhere: Bool = false, seconds: Double = 2
  ) async -> HlsProbe.Missing {
    let (sound, text) = (sound.map { HlsStream.Rendition(name: $0) }, text.map { HlsStream.Rendition(name: $0) })
    return await HlsProbe.missing(
      at: place, of: server.url("/film"), headers: headers, sound: sound, text: text, everywhere: everywhere,
      seconds: seconds)
  }

  private func refusal(_ server: TestServer, at place: Double, _ headers: [String: String] = [:]) async -> Int? {
    guard case .film(let finding) = await missing(server, at: place, headers) else { return nil }
    return finding.failure.httpStatus
  }

  func testItAsksForThePartWhereAFilmStands() async throws {
    let server = try await film { $0.path == "/4.ts" ? .answer(403) : nil }
    for (place, status) in [(23.98, 403), (24.0, 403), (29.0, 403), (12.0, nil), (36.0, nil), (90.0, nil)] {
      let found = await refusal(server, at: place, ["Cookie": "made-up"])
      XCTAssertEqual(found, status, "\(place)")
    }
    XCTAssertTrue(server.requests.allSatisfy { $0.headers["cookie"] != nil && $0.headers["range"] == nil })
  }

  func testOnlyANoIsARefusal() async throws {
    for (status, isOne) in [(404, true), (410, true), (403, true), (429, false), (503, false)] {
      let server = try await film { $0.path == "/4.ts" ? .answer(status) : nil }
      let found = await refusal(server, at: 23.98)
      XCTAssertEqual(found, isOne ? status : nil, "\(status)")
    }
    let away = try await film { _ in .hangUp }
    let silent = await refusal(away, at: 23.98)
    XCTAssertNil(silent)
  }

  func testThePlaylistMayBeRefusedByThen() async throws {
    let server = try await film { _ in .answer(403) }
    let found = await refusal(server, at: 23.98)
    XCTAssertEqual(found, 403)
    XCTAssertEqual(server.requests.count, 1)
  }

  /// A master of two qualities and two sounds, each a film of ten parts: `/v1/4.ts`, `/jpn/4.ts`.
  private func master(
    _ says: @escaping @Sendable (TestServer.Request) -> TestServer.Step?
  ) async throws -> TestServer {
    let list = "#EXTM3U\n" + (0..<10).map { "#EXTINF:6,\n\($0).ts\n" }.joined() + "#EXT-X-ENDLIST\n"
    let master = """
      #EXTM3U
      #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="English",URI="eng/list"
      #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="Japanese",URI="jpn/list"
      #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",URI="sub/list"
      #EXT-X-STREAM-INF:BANDWIDTH=2,AUDIO="a",SUBTITLES="s"
      v1/list
      #EXT-X-STREAM-INF:BANDWIDTH=1,AUDIO="a",SUBTITLES="s"
      v2/list

      """
    return try await server { request in
      if let step = says(request) { return [step] }
      let text = request.path == "/film" ? master : request.path.hasSuffix("/list") ? list : "part"
      return [.answer(200, body: Data(text.utf8))]
    }
  }

  func testAMasterIsAskedForThePartsOfItsPicturesAndSounds() async throws {
    let table: [(no: String, status: Int, found: Int?)] = [
      ("/v1/4.ts", 403, 403), ("/v2/4.ts", 404, 404), ("/jpn/4.ts", 403, 403), ("/v1/9.ts", 403, nil),
      // AVPlayer plays on without a text.
      ("/sub/4.ts", 403, nil), ("/sub/list", 403, nil),
      // A quality that was never there, and a link that has run out.
      ("/v1/list", 404, nil), ("/v1/list", 403, 403), ("/eng/list", 410, 410),
    ]
    for (no, status, expected) in table {
      let server = try await master { $0.path == no ? .answer(status) : nil }
      let found = await refusal(server, at: 23.98, ["Cookie": "made-up"])
      XCTAssertEqual(found, expected, "\(no), \(status)")
      XCTAssertTrue(server.requests.allSatisfy { $0.headers["cookie"] != nil }, no)
      XCTAssertFalse(server.requests.contains { $0.path.hasPrefix("/sub") }, no)
    }
  }

  /// While a film opens AVPlayer may still be on its way to another quality.
  func testOnlyWhatNoQualityHasIsMissingEverywhere() async throws {
    let table: [(nos: Set<String>, isMissing: Bool)] = [
      (["/v1/4.ts"], false), (["/v2/4.ts"], false), (["/v1/4.ts", "/v2/4.ts"], true), (["/eng/4.ts"], false),
      (["/eng/4.ts", "/jpn/4.ts"], true), (["/v1/4.ts", "/v2/9.ts"], false), (["/v1/4.ts", "/v2/list"], false),
    ]
    for (nos, isMissing) in table {
      let server = try await master { nos.contains($0.path) ? .answer(404) : nil }
      let found = await missing(server, at: 23.98, everywhere: true)
      XCTAssertEqual(found, isMissing ? .film(FailureMapper.http(404)) : .nothing, "\(nos.sorted())")
    }
    // There is only one sound that is on.
    let server = try await master { $0.path == "/jpn/4.ts" ? .answer(404) : nil }
    let japanese = await missing(server, at: 23.98, sound: "Japanese", everywhere: true)
    XCTAssertEqual(japanese, .film(FailureMapper.http(404)))
    // Of one quality nobody knows.
    let slow = try await master { $0.path == "/v1/4.ts" ? .answer(404) : $0.path == "/v2/4.ts" ? .hangUp : nil }
    let unknown = await missing(slow, at: 23.98, everywhere: true)
    XCTAssertEqual(unknown, .unknown)
  }

  /// However many there are, and no more are asked than it takes.
  func testAllQualitiesCountAndNotOnlyTheFirst() async throws {
    let list = "#EXTM3U\n" + (0..<10).map { "#EXTINF:6,\n\($0).ts\n" }.joined() + "#EXT-X-ENDLIST\n"
    let master = "#EXTM3U\n" + (1...8).map { "#EXT-X-STREAM-INF:BANDWIDTH=\($0)\nv\($0)/list\n" }.joined()
    for (first, isMissing, asked) in [(1, false, 3), (5, false, 6), (8, false, 8), (9, true, 8)] {
      let server = try await server { request in
        let quality = Int(request.path.dropFirst(2).prefix(1)) ?? 0
        if request.path.hasSuffix("/4.ts"), quality < first { return [.answer(404)] }
        let text = request.path == "/film" ? master : request.path.hasSuffix("/list") ? list : "part"
        return [.answer(200, body: Data(text.utf8))]
      }
      let found = await missing(server, at: 23.98, everywhere: true)
      XCTAssertEqual(found, isMissing ? .film(FailureMapper.http(404)) : .nothing, "\(first)")
      XCTAssertEqual(server.requests.filter { $0.path.hasSuffix("/list") }.count, asked, "\(first)")
    }
  }

  func testOnlyTheTextThatIsOnMayBeMissing() async throws {
    let table: [(no: String, status: Int, found: HlsProbe.Missing)] = [
      ("/sub/4.ts", 404, .text), ("/sub/9.ts", 403, .text), ("/sub/list", 404, .text), ("/sub/list", 403, .text),
      // AVPlayer still asks for it half a minute later.
      ("/sub/2.ts", 404, .text),
      // The film is there, and would wait for it.
      ("/sub/4.ts", 503, .text), ("/sub/list", 503, .text), ("/none", 404, .nothing),
      // The nearest are, and the rest has time.
      ("/sub/9.ts", 503, .nothing),
    ]
    for (no, status, expected) in table {
      let server = try await master { $0.path == no ? .answer(status) : nil }
      let found = await missing(server, at: 23.98, ["Cookie": "made-up"], text: "English")
      XCTAssertEqual(found, expected, "\(no), \(status)")
      XCTAssertTrue(server.requests.allSatisfy { $0.headers["cookie"] != nil })
      let another = await missing(server, at: 23.98, text: "Hindi")
      XCTAssertEqual(another, .nothing, "\(no), \(status)")
    }
  }

  func testOnlyTheSoundThatIsOnIsAskedFor() async throws {
    let server = try await master { $0.path == "/jpn/4.ts" ? .answer(404) : nil }
    let english = await missing(server, at: 23.98, sound: "English")
    XCTAssertEqual(english, .nothing)
    XCTAssertFalse(server.requests.contains { $0.path.hasPrefix("/jpn") })
    let japanese = await missing(server, at: 23.98, sound: "Japanese")
    guard case .film(let finding) = japanese else { return XCTFail("\(japanese)") }
    XCTAssertEqual(finding.failure.httpStatus, 404)
  }

  func testWhoeverSaysNothingHasNotSaidThatItIsThere() async throws {
    let server = try await master { $0.path == "/v2/4.ts" ? .wait : nil }
    let found = await missing(server, at: 23.98, text: "English", seconds: 0.7)
    XCTAssertEqual(found, .unknown)
    // One no is enough all the same.
    let other = try await master { request in
      request.path == "/v2/4.ts" ? .wait : request.path == "/sub/4.ts" ? .answer(404) : nil
    }
    let text = await missing(other, at: 23.98, text: "English", seconds: 0.7)
    XCTAssertEqual(text, .text)
    let silent = try await master { $0.path == "/sub/4.ts" ? .wait : nil }
    let late = await missing(silent, at: 23.98, text: "English", seconds: 0.7)
    XCTAssertEqual(late, .text)
  }

  /// A slow server has no time for more than a few questions.
  func testThePartWhereItStandsIsAskedForFirst() async throws {
    let server = try await film { $0.path == "/4.ts" ? .answer(404) : nil }
    let found = await refusal(server, at: 23.98)
    XCTAssertEqual(found, 404)
    XCTAssertEqual(server.requests.map(\.path), ["/film", "/4.ts"])
  }

  /// Without the text it would stand there all the same.
  func testThePictureCountsBeforeTheText() async throws {
    let server = try await master { request in
      if request.path == "/sub/4.ts" { return .answer(404) }
      return request.path == "/v1/4.ts" ? .answer(403) : nil
    }
    let found = await missing(server, at: 23.98, text: "English")
    guard case .film(let finding) = found else { return XCTFail("\(found)") }
    XCTAssertEqual(finding.failure.httpStatus, 403)
  }

  func testAPieceOfAFileIsAskedForAsOne() async throws {
    let list = "#EXTM3U\n#EXTINF:6,\n#EXT-X-BYTERANGE:100@50\na.ts\n#EXTINF:6,\n#EXT-X-BYTERANGE:100\na.ts\n"
    let server = try await server { request in
      if request.path == "/film" { return [.answer(200, body: Data(list.utf8))] }
      return [request.headers["range"] == "bytes=150-249" ? .answer(404) : .answer(206, body: Data("part".utf8))]
    }
    let found = await refusal(server, at: 6)
    XCTAssertEqual(found, 404)
  }

  func testNothingGoesOnWhenItIsCancelled() async throws {
    let server = try await server { _ in [.wait] }
    let url = server.url("/")
    let probe = Task { await HlsProbe.look(at: SkySource(url: url, mediaType: .hls), seconds: 60, bytes: 4000) }
    await eventually("it never began") { !server.requests.isEmpty }
    probe.cancel()
    let found = await probe.value
    XCTAssertNil(found)
    await eventually("somebody goes on") { server.openConnections == 0 }
  }

  func testNothingItPrintsHoldsAnAddressOrAHeader() async throws {
    let server = try await server { [film] _ in [.answer(200, body: Data(film.utf8))] }
    let answer = await look(server.url("/private?token=private"), ["Cookie": "private"])
    let found = try XCTUnwrap(answer)
    var dumped = ""
    dump(found, to: &dumped)
    let master = HlsProbe.List.Master(url: server.url("/private"), headers: ["Cookie": "private"])
    let list = HlsProbe.List(url: master.url, headers: master.headers, place: 0, master: master, firstNumber: 5)
    dump(list, to: &dumped)
    var channel = found
    channel.list = list
    dump(channel, to: &dumped)
    let lists = ["\(list)", String(reflecting: list), String(describing: [list]), "\(channel)"]
    for printed in lists + ["\(found)", String(reflecting: found), String(describing: [found]), dumped] {
      XCTAssertFalse(printed.contains("private"))
      XCTAssertFalse(printed.contains("127.0.0.1"))
    }
  }
}
