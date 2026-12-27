import XCTest

@testable import SkyPlayerCore

@MainActor
final class SubtitleStoreTests: XCTestCase {
  private let parent = FileManager.default.temporaryDirectory.appending(path: "SubtitleStoreTests-\(UUID().uuidString)")
  /// Long enough to tell its encoding by its letters.
  private let srt = (1...9).map {
    "\($0)\r\n00:00:0\($0),000 --> 00:00:0\($0),900\r\nПривет, как у тебя дела? Я давно хотел тебе это сказать.\r\n"
  }.joined(separator: "\r\n")

  override func tearDown() async throws { try? FileManager.default.removeItem(at: parent) }

  /// What a server would answer, and how often it was asked.
  private final class Host: @unchecked Sendable {
    private let lock = NSLock()
    private let isWhole: Bool
    private var answers: [Data?]
    private var asked: [[String: String]] = []

    init(_ answers: Data?..., isWhole: Bool = true) { (self.answers, self.isWhole) = (answers, isWhole) }

    var requests: [[String: String]] { lock.withLock { asked } }

    func get(_ url: URL, _ headers: [String: String]) async -> SkyFetcher.Outcome {
      let data = lock.withLock {
        asked.append(headers)
        return answers.count > 1 ? answers.removeFirst() : answers[0]
      }
      // The answer to a second question must not come before this one is written down.
      try? await Task.sleep(for: .milliseconds(20))
      guard let data else { return .failed(FailureMapper.http(404)) }
      return .answer(.init(data: data, isWhole: isWhole, url: url, headers: headers))
    }
  }

  private func store(_ host: Host) -> SubtitleStore { SubtitleStore(in: parent) { await host.get($0, $1) } }

  private func subtitle(_ name: String = "a.srt", charset: String? = nil) -> SkySubtitle {
    SkySubtitle(url: URL(string: "https://film.example/\(name)")!, headers: ["Referer": "x"], charset: charset)
  }

  private func file(
    _ store: SubtitleStore, _ subtitle: SkySubtitle, charset: String? = nil,
    isWanted: @escaping @MainActor @Sendable () -> Bool = { true }
  ) async -> URL? {
    await withCheckedContinuation { done in
      store.file(for: subtitle, charset: charset, isWanted: isWanted) { done.resume(returning: $0) }
    }
  }

  private func left() -> [String] {
    (FileManager.default.enumerator(atPath: parent.path())?.allObjects as? [String] ?? []).sorted()
  }

  // What a file is.

  func testWhatIsInItTellsWhatAFileIs() {
    let table: [(String, SubtitleFormat?)] = [
      ("1\n00:00:01,000 --> 00:00:02,000\nHello", .srt),
      ("\n\n1\r\n0:00:01.5 --> 0:00:02.5\r\nHello", .srt),
      ("WEBVTT\n\n00:01.000 --> 00:02.000\nHello", .vtt),
      ("\u{FEFF}WEBVTT - a title\n\n00:01.000 --> 00:02.000\nHello", .vtt),
      ("[Script Info]\nTitle: a\n\n[Events]\nDialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,Hello", .ass),
      ("; made by hand\n[V4+ Styles]\n[Events]\nDialogue: 0,0:00:01.00,0:00:02.00,,,0,0,0,,Hello", .ass),
      ("[events]\nDialogue: 0,0:00:01.00,0:00:02.00,,,0,0,0,,Hello", .ass),
      ("{1}{1}25.000\n{25}{50}Hello", .sub),
      ("{DEFAULT}{}{C:$0000ff}\n{25}{50}Hello", .sub),
      ("00:00:01,000 --> 00:00:02,000\nHello", .srt),
      ("<SAMI>\n<BODY><SYNC Start=1000><P>Hello", .smi),
      // Lists of other files, and what a server says instead of a file.
      ("#EXTM3U\n#EXTINF:6,\na.vtt", nil),
      ("ffconcat version 1.0\nfile /etc/passwd", nil),
      ("<?xml version=\"1.0\"?><MPD></MPD>", nil),
      // Those too that have a line of a subtitle in them.
      ("ffconcat version 1.0\nfile /etc/passwd\n# 0:00:01.5 --> 0:00:02.5", nil),
      ("#EXTM3U\n# 0:00:01.5 --> 0:00:02.5\nhttp://a.example/b", nil),
      ("<?xml version=\"1.0\"?><MPD>\n0:00:01.5 --> 0:00:02.5\n<!--<SAMI>--></MPD>", nil),
      ("# mpv EDL v0\n/etc/passwd\nDialogue: 0,0:00:01.00", nil),
      ("[playlist]\nFile1=/etc/passwd\nDialogue: 0,0:00:01.00", nil),
      ("FILE \"a.wav\" WAVE\n{1}{1}25.000", nil),
      ("<!DOCTYPE html><html><body>Not found</body></html>", nil),
      ("{\"error\": 404}", nil),
      ("", nil),
    ]
    for (text, format) in table {
      XCTAssertEqual(SubtitleFormat.of(Data(text.utf8)), format, String(text.prefix(30)))
    }
    let pictures = Data([0x50, 0x47, 0, 0, 0, 1, 0, 0, 0, 0, 0x16, 0, 19])
    XCTAssertEqual(SubtitleFormat.of(pictures), .sup)
    XCTAssertNil(SubtitleFormat.of(Data("PG-13 and nothing else".utf8)))
  }

  // What an engine gets.

  func testAFileIsHandedOnInUtf8UnderTheEndingOfWhatItIs() async throws {
    let host = Host(srt.data(using: .windowsCP1251))
    let file = await file(store(host), subtitle("download.php?id=7"))
    XCTAssertEqual(file?.pathExtension, "srt")
    XCTAssertEqual(try file.map { try String(contentsOf: $0, encoding: .utf8) }, srt)
    XCTAssertEqual(host.requests, [["Referer": "x"]])
  }

  func testAnotherEncodingMakesANewFileWithoutAskingAgain() async throws {
    let host = Host(srt.data(using: .windowsCP1251))
    let store = store(host)
    let first = await file(store, subtitle(charset: "windows-1251"))
    let second = await file(store, subtitle(charset: "windows-1251"), charset: "windows-1253")
    XCTAssertNotNil(second)
    // Under its old name an engine would take it for the one it has.
    XCTAssertNotEqual(first, second)
    XCTAssertEqual(try first.map { try String(contentsOf: $0, encoding: .utf8) }, srt)
    XCTAssertNotEqual(try second.map { try String(contentsOf: $0, encoding: .utf8) }, srt)
    XCTAssertEqual(host.requests.count, 1)
  }

  func testTwoWhoWantTheSameFileAtOnceAskForItOnce() async {
    let host = Host(Data(srt.utf8))
    let store = store(host)
    async let first = file(store, subtitle())
    async let second = file(store, subtitle())
    let files = await [first, second]
    XCTAssertEqual(files.compactMap { $0 }.count, 2)
    XCTAssertEqual(host.requests.count, 1)
  }

  func testWhatFailedIsAskedForAgain() async {
    // The second time it is there, but says something else.
    let host = Host(nil, Data("<html>Too many downloads</html>".utf8), Data(srt.utf8))
    let store = store(host)
    var files: [URL?] = []
    for _ in 1...3 { files.append(await file(store, subtitle())) }
    XCTAssertEqual(files.map { $0 != nil }, [false, false, true])
    XCTAssertEqual(host.requests.count, 3)
  }

  /// What a server says, one answer after the other, and the last one from then on.
  private final class Server: @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [SkyFetcher.Outcome]
    private var asked = 0

    init(_ answers: [SkyFetcher.Outcome]) { self.answers = answers }

    var requests: Int { lock.withLock { asked } }

    func get() -> SkyFetcher.Outcome {
      lock.withLock {
        asked += 1
        return answers.count > 1 ? answers.removeFirst() : answers[0]
      }
    }
  }

  func testAServerInTroubleIsAskedTwiceMore() async {
    let there = SkyFetcher.Outcome.answer(
      .init(data: Data(srt.utf8), isWhole: true, url: URL(string: "https://film.example/a.srt")!, headers: [:]))
    let (busy, broken) = (FailureMapper.http(503), FailureMapper.url(NSURLErrorNetworkConnectionLost))
    let table: [(says: [SkyFetcher.Outcome], isThere: Bool, requests: Int)] = [
      ([there], true, 1),
      ([.failed(busy), there], true, 2),
      ([.failed(broken), .failed(busy), there], true, 3),
      ([.failed(busy), .failed(busy), .failed(busy), there], false, 3),
      // It has answered, or will say the same the next time.
      ([.failed(FailureMapper.http(404)), there], false, 1),
      ([.failed(FailureMapper.http(403)), there], false, 1),
      ([.failed(FailureMapper.url(NSURLErrorServerCertificateUntrusted)), there], false, 1),
      ([.failed(busy), .failed(FailureMapper.http(404)), there], false, 2),
    ]
    for (number, (says, isThere, requests)) in table.enumerated() {
      let server = Server(says)
      let store = SubtitleStore(in: parent, waits: [0.01, 0.01]) { _, _ in server.get() }
      let file = await file(store, subtitle())
      XCTAssertEqual(file != nil, isThere, "\(number)")
      XCTAssertEqual(server.requests, requests, "\(number)")
    }
  }

  func testWhoHasWaitedLongForAServerDoesNotWaitAgain() async {
    let server = Server([.failed(FailureMapper.url(NSURLErrorTimedOut))])
    let store = SubtitleStore(in: parent, waits: [0.01, 0.01], patience: 0.05) { _, _ in
      try? await Task.sleep(for: .milliseconds(60))
      return server.get()
    }
    let file = await file(store, subtitle())
    XCTAssertNil(file)
    XCTAssertEqual(server.requests, 1)
  }

  private var words: [Bool] = []

  func testNobodyIsAskedAgainForWhatNobodyWantsAnyMore() async {
    for (wanted, requests) in [([false], 1), ([true, false], 2), ([true, true], 3)] {
      let server = Server([.failed(FailureMapper.http(503))])
      let store = SubtitleStore(in: parent, waits: [0.01, 0.01]) { _, _ in server.get() }
      words = wanted
      let file = await file(store, subtitle()) { self.words.removeFirst() }
      XCTAssertNil(file)
      XCTAssertEqual(server.requests, requests)
      XCTAssertEqual(words, [])
    }
  }

  func testAFilmThatIsOverAsksForNothingMore() async {
    let server = Server([.failed(FailureMapper.http(503))])
    let store = SubtitleStore(in: parent, waits: [0.1, 0.1]) { _, _ in server.get() }
    async let late = file(store, subtitle())
    while server.requests < 1 { await Task.yield() }
    store.clear()
    let answer = await late
    XCTAssertNil(answer)
    try? await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(server.requests, 1)
  }

  func testAFileThatIsCutOffOrFarTooLongIsNone() async throws {
    let cut = await file(store(Host(Data(srt.utf8), isWhole: false)), subtitle())
    XCTAssertNil(cut)

    let long = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).srt")
    try (Data(srt.utf8) + Data(repeating: 0x20, count: SubtitleStore.limit)).write(to: long)
    defer { try? FileManager.default.removeItem(at: long) }
    let file = await file(store(Host(nil)), SkySubtitle(url: long))
    XCTAssertNil(file)
  }

  func testAPlaylistIsNoSubtitle() async {
    let store = store(Host(Data("#EXTM3U\n#EXTINF:6,\na.vtt".utf8)))
    let file = await file(store, subtitle("a.m3u8"))
    XCTAssertNil(file)
  }

  func testPicturesGoThroughAsTheyAre() async throws {
    let pictures = Data([0x50, 0x47, 0, 0, 0, 1, 0, 0, 0, 0, 0x16, 0, 19] + Array(repeating: 0xE9, count: 5000))
    let file = await file(store(Host(pictures)), subtitle("a.srt"), charset: "windows-1251")
    XCTAssertEqual(file?.pathExtension, "sup")
    XCTAssertEqual(try file.map { try Data(contentsOf: $0) }, pictures)
  }

  func testAFileOnThisDeviceStaysWhereItIs() async throws {
    let mine = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
    try Data(srt.utf8).write(to: mine)
    defer { try? FileManager.default.removeItem(at: mine) }
    let host = Host(nil)
    let store = store(host)
    let file = await file(store, SkySubtitle(url: mine))
    XCTAssertEqual(file?.pathExtension, "srt")
    XCTAssertEqual(host.requests.count, 0)
    store.clear()
    XCTAssertTrue(FileManager.default.fileExists(atPath: mine.path()))
  }

  // Nothing stays.

  func testNothingIsLeftOfAFilmThatIsOver() async {
    let host = Host(Data(srt.utf8))
    let store = store(host)
    _ = await file(store, subtitle())
    XCTAssertFalse(left().isEmpty)

    // One is still on its way.
    async let late = file(store, subtitle("b.srt"))
    while host.requests.count < 2 { await Task.yield() }
    store.clear()
    let answer = await late
    XCTAssertNil(answer)
    XCTAssertEqual(left(), [])

    // The next film finds the store as good as new.
    let next = await file(store, subtitle())
    XCTAssertNotNil(next)
    XCTAssertEqual(host.requests.count, 3)
  }

  func testClearingTheDiskLeavesTheFilesOfTheFilmThatPlays() async throws {
    var store: SubtitleStore? = store(Host(Data(srt.utf8)))
    let file = await file(store!, subtitle())
    let folders = FilmFolders(in: [parent])
    try folders.clear()
    XCTAssertEqual(file.map { FileManager.default.fileExists(atPath: $0.path()) }, true)

    // As when the app ends: nobody plays it any more, and nobody has tidied up.
    store = nil
    XCTAssertFalse(left().isEmpty)
    try folders.clear()
    XCTAssertEqual(left(), [])
  }

  func testWhatACrashHasLeftGoes() throws {
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
    try Data("old".utf8).write(to: parent.appending(path: "old.srt"))
    _ = store(Host(nil))
    XCTAssertEqual(left(), [])
  }
}
