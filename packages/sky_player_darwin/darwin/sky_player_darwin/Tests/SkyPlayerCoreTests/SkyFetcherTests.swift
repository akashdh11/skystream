import XCTest

@testable import SkyPlayerCore

/// A failure here names headers, never what is in them.
final class SkyFetcherTests: XCTestCase {
  private let headers = [
    "Authorization": "Bearer one", "Cookie": "a=1; b=2", "Referer": "https://film.example/", "User-Agent": "Player/1",
    "X-Any": "x, y",
  ]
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

  private func get(_ url: URL, _ headers: [String: String] = [:], seconds: Double = 10, bytes: Int = 1000) async
    -> SkyFetcher.Outcome
  {
    await SkyFetcher.get(url, headers: headers, seconds: seconds, bytes: bytes)
  }

  /// The names of `headers` that `request` has just as they are.
  private func kept(_ request: TestServer.Request) -> Set<String> {
    Set(headers.filter { request.headers[$0.key.lowercased()] == $0.value }.keys)
  }

  private func eventually(_ what: String, _ isTrue: () -> Bool) async {
    for _ in 0..<500 where !isTrue() { try? await Task.sleep(for: .milliseconds(10)) }
    XCTAssertTrue(isTrue(), what)
  }

  // What comes back.

  func testTheAnswerIsWhatTheServerSent() async throws {
    let body = Data("1\n00:00:01,000 --> 00:00:02,000\nGr\u{00FC}\u{00DF}e\n".utf8)
    let server = try await server { _ in [.answer(200, body: body)] }
    let url = server.url("/a%20b.srt?c=%2F")
    guard case .answer(let answer) = await get(url, headers) else { return XCTFail("no answer") }
    XCTAssertEqual(answer.data, body)
    XCTAssertTrue(answer.isWhole)
    XCTAssertEqual(answer.url, url)
    XCTAssertTrue(answer.headers == headers, "headers changed without a redirect")
    XCTAssertEqual(server.requests.map(\.path), ["/a%20b.srt?c=%2F"])
    XCTAssertEqual(kept(server.requests[0]), Set(headers.keys))
  }

  // For its first bytes, whether it lets us in.

  private func refusal(_ url: URL) async -> FailureMapper.Finding? {
    await SkyFetcher.refusal(of: SkySource(kind: .remote, url: url, mediaType: .progressive, headers: headers))
  }

  func testAServerIsAskedForItsFirstBytesWithTheFilmsHeaders() async throws {
    // One that knows no ranges sends all of it, and nobody waits for that.
    for status in [206, 200] {
      let server = try await server { _ in [.answer(status, body: Data(count: status == 206 ? 512 : 100_000))] }
      let no = await refusal(server.url("/film.mkv"))
      XCTAssertNil(no)
      XCTAssertEqual(server.requests.map { $0.headers["range"] }, ["bytes=0-511"])
      XCTAssertEqual(kept(server.requests[0]), Set(headers.keys))
    }
  }

  func testOnlyANoThatIsMeantForUsCounts() async throws {
    let server = try await server { [.answer(Int($0.path.dropFirst())!)] }
    for status in [401, 403, 404, 408, 410, 429, 500, 503] {
      let no = await refusal(server.url("/\(status)"))
      XCTAssertEqual(no, FailureMapper.http(status))
    }
    for status in [400, 405, 416] {
      let no = await refusal(server.url("/\(status)"))
      XCTAssertNil(no, "\(status): the engine asks in its own way")
    }
  }

  /// With status 200, as many a site says that a link has run out.
  func testAWebPageInTheFilmsPlaceIsANo() async throws {
    let page = "<!DOCTYPE html><html><head><title>Not here</title></head><body>Gone.</body></html>"
    let table: [(body: String, isPage: Bool)] = [
      (page, true), ("\u{FEFF}\r\n  <html lang=\"en\">", true), ("<HEAD>", true),
      (page + String(repeating: " ", count: 9000), true),
      ("<!-- old --><html>", true), ("<body\nclass=\"x\">", true), ("<script>location = '/'</script>", true),
      // Films that begin with a sign like that, or say nothing.
      ("<?xml version=\"1.0\"?><MPD xmlns=\"urn:mpeg:dash:schema:mpd:2011\">", false), ("<MPD>", false), ("<", false),
      ("<headline>", false), ("#EXTM3U", false), ("", false), ("\u{1A}E\u{DF}\u{A3}<html>", false),
    ]
    for (body, isPage) in table {
      for status in [200, 206] {
        let server = try await server { _ in [.answer(status, body: Data(body.utf8))] }
        let no = await refusal(server.url("/film.mkv"))
        XCTAssertEqual(no, isPage ? FailureMapper.pageInstead : nil, "\(status), \(body.prefix(30))")
      }
    }
    XCTAssertEqual(FailureMapper.pageInstead.failure.kind, .expired)
    XCTAssertEqual(FailureMapper.pageInstead.cause, .refused)
  }

  func testHowLongAServerWantsToBeLeftAlone() async throws {
    let server = try await server { _ in [.answer(503, headers: ["Retry-After": "12"])] }
    let no = await refusal(server.url("/film.mkv"))
    XCTAssertEqual(no?.retryAfter, 12)

    let now = Date(timeIntervalSince1970: 1_445_412_470)
    for (word, seconds) in [
      ("0", 0), (" 7 ", 7), ("Wed, 21 Oct 2015 07:28:00 GMT", 10), ("Wed, 21 Oct 2015 07:00:00 GMT", 0), ("-3", nil),
      ("soon", nil), ("", nil), ("inf", nil),
    ] as [(String, Double?)] {
      XCTAssertEqual(SkyFetcher.seconds(word, now: now), seconds, word)
    }
  }

  func testAnEmptyAnswerIsOne() async throws {
    let server = try await server { _ in [.answer(204)] }
    guard case .answer(let answer) = await get(server.url("/")) else { return XCTFail("no answer") }
    XCTAssertEqual(answer.data, Data())
    XCTAssertTrue(answer.isWhole)
  }

  func testAServerThatSaysNoIsHeard() async throws {
    let server = try await server { [.answer(Int($0.path.dropFirst())!, body: Data("sorry".utf8))] }
    for status in [400, 401, 403, 404, 410, 429, 500, 503] {
      let outcome = await get(server.url("/\(status)"), headers)
      XCTAssertEqual(outcome, .failed(FailureMapper.http(status)))
    }
  }

  // Redirects.

  func testAuthorizationStaysWithTheFirstOriginAndTheOthersGoEverywhere() async throws {
    let film = Data("film".utf8)
    let other = try await server { request in
      let back = request.headers["x-back"]
      return [back.map { .answer(302, headers: ["Location": $0]) } ?? .answer(200, body: film)]
    }
    let first = try await server { [other] request in
      switch request.path {
      case "/here": return [.answer(302, headers: ["Location": "/film"])]
      case "/away": return [.answer(302, headers: ["Location": other.url("/film").absoluteString])]
      default: return [.answer(200, body: film)]
      }
    }
    let all = Set(headers.keys)
    let without = all.subtracting(["Authorization"])

    guard case .answer(let here) = await get(first.url("/here"), headers) else { return XCTFail("no answer") }
    XCTAssertEqual(first.requests.map(kept), [all, all], "a redirect within the origin")
    XCTAssertEqual(here.url, first.url("/film"))
    XCTAssertTrue(here.headers == headers, "nothing is lost within the origin")

    guard case .answer(let away) = await get(first.url("/away"), headers) else { return XCTFail("no answer") }
    XCTAssertEqual(first.requests.dropFirst(2).map(kept), [all])
    XCTAssertEqual(other.requests.map(kept), [without], "a redirect to another port")
    XCTAssertEqual(away.url, other.url("/film"))
    XCTAssertEqual(Set(away.headers.keys), without, "what the answer names is asked for without it too")

    var round = headers
    round["X-Back"] = first.url("/film").absoluteString
    guard case .answer(let back) = await get(first.url("/away"), round) else { return XCTFail("no answer") }
    XCTAssertEqual(first.requests.dropFirst(3).map(kept), [all, without], "away and back again")
    XCTAssertNil(back.headers["Authorization"])
  }

  func testAnotherNameOfTheSameServerIsAnotherOrigin() async throws {
    nonisolated(unsafe) var there = ""
    let server = try await server { request in
      request.path == "/film" ? [.answer(200)] : [.answer(307, headers: ["Location": there])]
    }
    there = server.url("/film", host: "localhost").absoluteString
    _ = await get(server.url("/"), ["authorization": "Bearer one", "X-Any": "1"])
    XCTAssertEqual(server.requests.map { $0.headers["authorization"] != nil }, [true, false])
    XCTAssertEqual(server.requests.map { $0.headers["x-any"] }, ["1", "1"])
  }

  func testARedirectOfAnyKindIsFollowed() async throws {
    let server = try await server { request in
      let status = Int(request.path.dropFirst())
      return [status.map { .answer($0, headers: ["Location": "film?from=\($0)"]) } ?? .answer(200)]
    }
    for status in [301, 302, 303, 307, 308] {
      guard case .answer(let answer) = await get(server.url("/\(status)")) else { return XCTFail("\(status)") }
      XCTAssertEqual(answer.url, server.url("/film?from=\(status)"))
    }
  }

  func testARedirectInACircleEnds() async throws {
    let server = try await server { _ in [.answer(302, headers: ["Location": "/again"])] }
    let outcome = await get(server.url("/"))
    XCTAssertEqual(outcome, .failed(FailureMapper.url(NSURLErrorHTTPTooManyRedirects)))
  }

  func testNoServerCanMakeUsReadAFileHere() async throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try Data("mine".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    for address in [file.absoluteString, "data:,film", "ftp://127.0.0.1/film", "about:blank", "film.example:film"] {
      let server = try await server { _ in [.answer(302, headers: ["Location": address], body: Data("moved".utf8))] }
      for url in [URL(string: address)!, server.url("/")] {
        let outcome = await get(url)
        XCTAssertEqual(
          outcome, .failed(FailureMapper.url(NSURLErrorUnsupportedURL)),
          "\(url.scheme ?? "") to \(address.prefix { $0 != ":" })")
      }
    }
  }

  // Limits.

  func testOnlyTheBeginningOfALongAnswerIsTaken() async throws {
    let server = try await server { request in
      request.path == "/endless"
        ? [.answer(200, length: 1 << 40), .goOn] : [.answer(200, body: Data(repeating: 98, count: 1000))]
    }
    guard case .answer(let whole) = await get(server.url("/"), bytes: 1000) else { return XCTFail("no answer") }
    XCTAssertEqual(whole.data.count, 1000)
    XCTAssertTrue(whole.isWhole, "as long as the limit is not too long")
    guard case .answer(let cut) = await get(server.url("/"), bytes: 999) else { return XCTFail("no answer") }
    XCTAssertEqual(cut.data, Data(repeating: 98, count: 999))
    XCTAssertFalse(cut.isWhole)
    guard case .answer(let begun) = await get(server.url("/endless"), bytes: 5000) else { return XCTFail("no answer") }
    XCTAssertEqual(begun.data.count, 5000)
    XCTAssertFalse(begun.isWhole)
    await eventually("somebody goes on loading") { server.openConnections == 0 }
  }

  func testTheTimeLimitHoldsForAllOfIt() async throws {
    let server = try await server { request in
      switch request.path {
      case "/silent": return [.wait]
      case "/stops": return [.answer(200, body: Data("a".utf8), length: 9), .wait]
      case "/endless": return [.answer(200, length: 1 << 40), .goOn]
      default: return [.answer(302, headers: ["Location": "/silent"])]
      }
    }
    for path in ["/silent", "/stops", "/endless", "/elsewhere"] {
      let clock = ContinuousClock()
      let start = clock.now
      let outcome = await get(server.url(path), seconds: 0.5, bytes: 1 << 30)
      XCTAssertEqual(outcome, .failed(FailureMapper.url(NSURLErrorTimedOut)), path)
      XCTAssertLessThan(clock.now - start, .seconds(5), path)
    }
    await eventually("somebody goes on loading") { server.openConnections == 0 }
  }

  func testAnAnswerThatBreaksOffIsNone() async throws {
    let server = try await server { request in
      request.path == "/early" ? [.hangUp] : [.answer(200, body: Data("a".utf8), length: 9), .hangUp]
    }
    for path in ["/early", "/late"] {
      guard case .failed(let finding) = await get(server.url(path)) else { return XCTFail(path) }
      XCTAssertEqual(finding, FailureMapper.url(NSURLErrorNetworkConnectionLost), path)
    }
    server.stop()
    let outcome = await get(server.url("/"))
    XCTAssertEqual(outcome, .failed(FailureMapper.url(NSURLErrorCannotConnectToHost)))
  }

  // Whoever asked goes away.

  func testNothingGoesOnWhenItIsCancelled() async throws {
    let server = try await server { _ in [.answer(200, length: 1 << 40), .goOn] }
    let url = server.url("/")
    let fetch = Task { await SkyFetcher.get(url, headers: [:], seconds: 60, bytes: 1 << 30) }
    await eventually("it never began") { !server.requests.isEmpty }
    fetch.cancel()
    let outcome = await fetch.value
    XCTAssertEqual(outcome, .cancelled)
    await eventually("somebody goes on loading") { server.openConnections == 0 }

    let late = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return await SkyFetcher.get(url, headers: [:], seconds: 60, bytes: 1 << 30)
    }
    let second = await late.value
    XCTAssertEqual(second, .cancelled)
    XCTAssertEqual(server.requests.count, 1, "cancelled before it began, and yet it asked")
  }

  // Nothing is remembered.

  func testNoCookieAndNoAnswerIsKept() async throws {
    let server = try await server { request in
      let kept = ["Set-Cookie": "c=3; Path=/", "Cache-Control": "max-age=3600"]
      return request.path == "/film"
        ? [.answer(200, headers: kept)] : [.answer(302, headers: kept.merging(["Location": "/film"]) { a, _ in a })]
    }
    _ = await get(server.url("/"))
    _ = await get(server.url("/"), headers)
    XCTAssertEqual(server.requests.map(\.path), ["/", "/film", "/", "/film"])
    XCTAssertEqual(server.requests.prefix(2).filter { $0.headers["cookie"] != nil }.count, 0, "a server's cookie")
    XCTAssertEqual(server.requests.suffix(2).filter { kept($0).contains("Cookie") }.count, 2, "the source's own")
  }

  func testEachHasItsOwnLimits() async throws {
    let server = try await server { request in
      let size = Int(request.path.dropFirst())!
      return size == 0 ? [.wait] : [.answer(200, body: Data(repeating: 97, count: size))]
    }
    async let silent = get(server.url("/0"), seconds: 0.5)
    async let cut = get(server.url("/900"), bytes: 100)
    async let whole = get(server.url("/900"), bytes: 900)
    let outcomes = await [silent, cut, whole]
    XCTAssertEqual(outcomes[0], .failed(FailureMapper.url(NSURLErrorTimedOut)))
    guard case .answer(let first) = outcomes[1], case .answer(let second) = outcomes[2] else {
      return XCTFail("no answer")
    }
    XCTAssertEqual([first.data.count, second.data.count], [100, 900])
    XCTAssertEqual([first.isWhole, second.isWhole], [false, true])
  }

  func testAnAnswerPrintsNoAddressAndNoHeader() async throws {
    let server = try await server { _ in [.answer(200, body: Data("film".utf8))] }
    let outcome = await get(server.url("/one-link"), headers)
    var printed = "\(outcome)" + String(reflecting: outcome)
    dump(outcome, to: &printed)
    for secret in ["one-link", "Bearer", "Authorization", "a=1", "film.example"] {
      XCTAssertFalse(printed.contains(secret))
    }
  }
}
