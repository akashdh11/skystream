import XCTest

@testable import SkyPlayerCore

/// Files beside a film, for an engine that is handed each of them.
@MainActor
final class SideFilesTests: XCTestCase {
  private let store = ScriptedFiles()
  private let engine = ScriptedReader()
  private lazy var files = SideFiles(store: store, reader: engine)
  private var chosen: [String?] = []

  private func film(_ name: String, _ languages: [String], added: [SkySubtitle] = []) -> SkyLoad {
    var request = SkyOpenRequest.film(name)
    request.source.subtitles = languages.map(Self.file)
    var picks = SkyPicks()
    picks.added = added
    return SkyLoad(request: request, picks: picks)
  }

  private static func file(_ language: String) -> SkySubtitle {
    SkySubtitle(url: URL(string: "https://subtitles.example/\(language).srt")!, language: language, label: language)
  }

  private func open(_ languages: [String] = ["en", "de"], added: [SkySubtitle] = []) {
    files.onChange = { [weak self] in self?.chosen.append($0) }
    files.begin(film("film.mkv", languages, added: added))
    files.open()
  }

  private var playing: [String] { files.tracks.filter(\.selected).map(\.id) }

  func testTheyAreListedWithoutBeingFetched() {
    open()
    XCTAssertEqual(files.tracks.map(\.id), ["x:0", "x:1"])
    XCTAssertTrue(files.tracks.allSatisfy(\.external))
    XCTAssertEqual(store.asked, [])
  }

  func testAFileIsFetchedReadAndShownWhenItIsChosen() {
    open()
    files.want("x:1", asSecond: false)
    XCTAssertEqual(store.asked, ["de"])
    XCTAssertEqual(playing, ["x:1"], "it is on its way")
    store.brings("1.srt")
    XCTAssertEqual(engine.asked, ["read 1.srt"])
    engine.answers()
    XCTAssertEqual(engine.shown[false], 1)
    XCTAssertEqual(chosen, [nil])
    files.want("x:1", asSecond: false)
    XCTAssertEqual(engine.asked, ["read 1.srt"], "it shows already")
  }

  func testAFileIsWantedForAsLongAsItIsChosen() {
    open()
    files.want("x:1", asSecond: false)
    files.want("x:0", asSecond: true)
    XCTAssertEqual(store.wanted, [true, true])
    files.want(nil, asSecond: false)
    XCTAssertEqual(store.wanted, [false, true])
    files.want("x:1", asSecond: true)
    XCTAssertEqual(store.wanted, [true, false])
    files.begin(film("other.mkv", ["en", "de"]))
    XCTAssertEqual(store.wanted, [false, false], "another film")
  }

  func testAFileThatSomebodyBringsIsWantedUntilTheyChooseAnother() {
    open()
    files.add(Self.file("fr")) { _ in }
    XCTAssertEqual(store.wanted, [true])
    files.isChosen("x:0", asSecond: false)
    XCTAssertEqual(store.wanted, [false])
  }

  func testOneThatWasReadIsShownAgainWithoutBeingRead() {
    open()
    files.want("x:0", asSecond: false)
    store.brings("0.srt")
    engine.answers()
    files.want("t:3", asSecond: false)
    XCTAssertEqual(playing, [])
    files.want("x:0", asSecond: false)
    XCTAssertEqual(store.asked, ["en"])
    XCTAssertEqual(engine.asked, ["read 0.srt", "show 1"])
  }

  /// It opens a film from nothing after a long time out of sight, and a channel in another way.
  func testAnEngineThatHasForgottenThemReadsThemAgain() {
    open()
    files.want("x:0", asSecond: false)
    files.want("x:1", asSecond: true)
    store.brings("0.srt")
    engine.answers()
    store.brings("1.srt")
    files.areForgotten()
    engine.answers(false)
    XCTAssertEqual(files.lost, [], "that was the end of the old film")
    XCTAssertEqual(playing, ["x:0"], "it stays the choice")
    XCTAssertEqual(store.asked, ["en", "de"], "not before the film is there")
    files.open()
    XCTAssertEqual(store.asked, ["en", "de", "en", "de"])
    let old = engine.shown[false]
    store.brings("0.srt")
    engine.answers()
    store.brings("1.srt")
    engine.answers()
    XCTAssertNotEqual(engine.shown[false], old)
    XCTAssertNotNil(engine.shown[true])
    XCTAssertFalse(engine.asked.contains { $0.hasPrefix("show") }, "it doesn't know the old numbers")
  }

  func testAFileThatIsBeingBroughtSurvivesThatToo() {
    open([])
    var answers: [Bool] = []
    files.add(Self.file("fr")) { answers.append($0) }
    store.brings("0.srt")
    files.areForgotten()
    engine.answers(false)
    XCTAssertEqual(answers, [])
    files.open()
    store.brings("0.srt")
    engine.answers()
    XCTAssertEqual(answers, [true])
    XCTAssertEqual(chosen, ["x:0"])
  }

  func testOfTwoInARowOnlyTheLastShows() {
    open()
    files.want("x:0", asSecond: false)
    files.want("x:1", asSecond: false)
    store.brings("0.srt")
    store.brings("1.srt")
    engine.answers()
    XCTAssertNil(engine.shown[false], "nobody wants the first any more")
    engine.answers()
    XCTAssertEqual(engine.shown[false], 2)
    XCTAssertEqual(playing, ["x:1"])
  }

  func testAFilmsOwnSubtitleMeanwhile() {
    open()
    files.want("x:0", asSecond: false)
    store.brings("0.srt")
    files.want("t:2", asSecond: false)
    engine.answers()
    XCTAssertNil(engine.shown[false])
    XCTAssertEqual(playing, [])
  }

  func testTwoAtOnce() {
    open()
    files.want("x:0", asSecond: false)
    files.want("x:1", asSecond: true)
    store.brings("0.srt")
    store.brings("1.srt")
    engine.answers()
    engine.answers()
    XCTAssertEqual(engine.shown, [false: 1, true: 2])
    XCTAssertEqual(playing, ["x:0"], "a second one doesn't count")
    files.want("x:1", asSecond: false)
    files.want(nil, asSecond: true)
    XCTAssertEqual(engine.shown[false], 2)
  }

  func testWhatCantBeHadOrReadIsLost() {
    for comes in [false, true] {
      open()
      files.want("x:0", asSecond: false)
      store.brings(comes ? "0.srt" : nil)
      if comes { engine.answers(false) }
      XCTAssertEqual(files.lost, ["x:0"])
      XCTAssertEqual(playing, [])
      XCTAssertEqual(chosen.last, .some(nil), "somebody chooses anew")
      let before = store.asked.count
      files.want("x:0", asSecond: false)
      XCTAssertEqual(store.asked.count, before, "not by itself, or it would go on for ever")
      files.isChosen("x:0", asSecond: false)
      files.want("x:0", asSecond: false)
      XCTAssertEqual(store.asked.count, before + 1)
      store.brings(nil)
    }
  }

  // MARK: a file that somebody brings

  func testABroughtFileIsInTheListBeforeTheYes() {
    open()
    var told: [String] = []
    files.onChange = { [files] in told.append("\($0 ?? "-") of \(files.tracks.count)") }
    files.add(Self.file("fr")) { told.append("\($0)") }
    XCTAssertEqual(files.tracks.count, 2, "nobody knows yet whether it is one")
    store.brings("2.srt")
    engine.answers()
    XCTAssertEqual(told, ["x:2 of 3", "true"])
    XCTAssertEqual(engine.shown[false], 1)
    XCTAssertEqual(playing, ["x:2"])
  }

  func testABroughtFileThatIsNoneIsGone() {
    for comes in [false, true] {
      open()
      files.want("x:0", asSecond: false)
      store.brings("0.srt")
      engine.answers()
      var answers: [Bool] = []
      files.add(Self.file("fr")) { answers.append($0) }
      store.brings(comes ? "2.srt" : nil)
      if comes { engine.answers(false) }
      XCTAssertEqual(answers, [false])
      XCTAssertEqual(files.tracks.map(\.id), ["x:0", "x:1"])
      XCTAssertEqual(playing, ["x:0"], "what showed before still does")
    }
  }

  func testALaterChoiceWinsAndTheAnswerIsStillYes() {
    open()
    var answers: [Bool] = []
    files.add(Self.file("fr")) { answers.append($0) }
    files.isChosen("off", asSecond: false)
    files.want("off", asSecond: false)
    store.brings("2.srt")
    engine.answers()
    XCTAssertEqual(answers, [true])
    XCTAssertEqual(chosen, [nil])
    XCTAssertNil(engine.shown[false])
    XCTAssertEqual(files.tracks.count, 3)
    XCTAssertEqual(playing, [])
  }

  func testNobodyWaitsForEver() {
    open()
    var answers: [Bool] = []
    files.add(Self.file("fr")) { answers.append($0) }
    files.begin(nil)
    XCTAssertEqual(answers, [false])
    store.brings("2.srt")
    XCTAssertEqual(engine.asked, [])
    files.add(Self.file("fr")) { answers.append($0) }
    XCTAssertEqual(answers, [false, false], "nothing is open")
  }

  // MARK: another load, another encoding

  func testAFilmLoadedOnceMoreKeepsItsFiles() {
    open()
    XCTAssertEqual(store.clears, 1)
    files.want("x:0", asSecond: false)
    store.brings("0.srt")
    files.begin(film("film.mkv", ["en", "de"], added: [Self.file("fr")]))
    XCTAssertEqual(store.clears, 1)
    engine.answers()
    XCTAssertEqual(files.tracks.map(\.id), ["x:0", "x:1", "x:2"])
    files.want("x:2", asSecond: false)
    XCTAssertEqual(store.asked, ["en"], "the engine can't take one yet")
    files.open()
    XCTAssertEqual(store.asked, ["en", "fr"])
    files.begin(film("other.mkv", ["en"]))
    XCTAssertEqual(store.clears, 2)
  }

  func testWithAnotherEncodingItIsReadOnceMore() {
    open()
    files.want("x:0", asSecond: false)
    store.brings("0.srt")
    engine.answers()
    files.apply(charset: "windows-1251")
    XCTAssertEqual(store.asked, ["en", "en as windows-1251"])
    XCTAssertEqual(playing, ["x:0"])
    store.brings("1.srt")
    engine.answers()
    XCTAssertEqual(engine.asked, ["read 0.srt", "forget 1", "read 1.srt"])
    XCTAssertEqual(engine.shown[false], 2)
    files.apply(charset: "windows-1251")
    XCTAssertEqual(store.asked.count, 2)
  }

  func testAnotherEncodingWhileItIsOnItsWay() {
    open()
    files.want("x:0", asSecond: false)
    files.apply(charset: "koi8-r")
    store.brings("0.srt")
    XCTAssertEqual(engine.asked, [], "it is in the wrong one")
    store.brings("1.srt")
    files.apply(charset: "windows-1251")
    engine.answers()
    XCTAssertNil(engine.shown[false])
    XCTAssertEqual(engine.asked, ["read 1.srt", "forget 1"])
    store.brings("2.srt")
    engine.answers()
    XCTAssertEqual(engine.shown[false], 2)
    XCTAssertEqual(store.asked, ["en", "en as koi8-r", "en as windows-1251"])
  }
}

/// Reads what it is given when the test says so.
@MainActor
private final class ScriptedReader: SideFileReader {
  private(set) var asked: [String] = []
  /// Its number of what shows in the first place, and in the second.
  private(set) var shown: [Bool: Int] = [:]
  private var number = 0
  private var waiting:
    [(isSecond: Bool, shows: @MainActor () -> Bool, answer: @MainActor (SideFiles.Reading) -> Void)] = []

  func read(
    _ file: URL, _ subtitle: SkySubtitle, asSecond: Bool, shows: @escaping @MainActor () -> Bool,
    then answer: @escaping @MainActor (SideFiles.Reading) -> Void
  ) {
    asked.append("read \(file.lastPathComponent)")
    waiting.append((asSecond, shows, answer))
  }

  func show(_ number: Int, asSecond: Bool) {
    asked.append("show \(number)")
    shown[asSecond] = number
  }

  func forget(_ number: Int) { asked.append("forget \(number)") }

  func answers(_ isGood: Bool = true, line: UInt = #line) {
    guard !waiting.isEmpty else { return XCTFail("nobody asked", line: line) }
    let (isSecond, shows, answer) = waiting.removeFirst()
    guard isGood else { return answer(.failed) }
    number += 1
    guard shows() else { return answer(.isRead(number)) }
    shown[isSecond] = number
    answer(.isShown(number))
  }
}
