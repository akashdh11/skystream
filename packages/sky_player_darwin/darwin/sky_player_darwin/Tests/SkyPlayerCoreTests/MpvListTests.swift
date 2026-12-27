import XCTest

@testable import SkyPlayerCore

/// Films on mpv whose playlist lacks its last line, with the real player around it. The other engine couldn't show them.
@MainActor
final class MpvListTests: XCTestCase {
  func testSuchAFilmBeginsAtItsPlaceAndEnds() {
    let rig = ListRig(start: 30_000)
    XCTAssertEqual(rig.port.starts, [30])
    rig.run(28)
    XCTAssertEqual(rig.shown.state, .ready)
    rig.run(3)
    XCTAssertEqual(rig.shown.state, .ended)
    XCTAssertEqual(rig.shown.durationMs, 59_900)
    XCTAssertFalse(rig.shown.isLive)
    XCTAssertEqual(rig.port.starts.count, 1, "nothing was loaded anew")
    XCTAssertEqual(rig.outbox.events().filter(\.isFailure).count, 1, "only the first engine's")
    XCTAssertEqual(rig.asks, 2, "once where nothing more came, and once at the end")
  }

  func testOneThatIsOpenedCloseToItsEndEndsSoon() {
    let rig = ListRig(start: 57_000)
    rig.run(12)
    XCTAssertEqual(rig.shown.state, .buffering)
    rig.run(5)
    XCTAssertEqual(rig.shown.state, .ended)
    XCTAssertEqual(rig.port.starts.count, 1)
  }

  func testAPartThatHangsIsNotItsEnd() {
    let rig = ListRig(start: 0)
    rig.port.hangsAt = 32
    rig.run(60)
    XCTAssertGreaterThan(rig.port.starts.count, 1, "it is loaded anew, as any film")
    XCTAssertEqual(rig.port.starts.last ?? 0, 31.3, accuracy: 0.1)
    XCTAssertEqual(rig.shown.durationMs, 0)
    rig.port.hangsAt = nil
    rig.run(20)
    XCTAssertEqual(rig.shown.state, .ready)
  }

  /// What mpv calls the length is where it has read to, and the picture may be read far ahead of the sound.
  func testNorIsItWhereMpvSeemsToKnowTheLength() {
    for (lead, hint) in [(0.8, nil), (0, false)] as [(Double, Bool?)] {
      let rig = ListRig(start: 0, isLive: hint, lead: lead)
      rig.port.hangsAt = 32
      rig.run(50)
      XCTAssertNotEqual(rig.shown.state, .ended)
      XCTAssertGreaterThan(rig.port.starts.count, 1)

      let whole = ListRig(start: 0, isLive: hint, lead: lead)
      whole.run(62)
      XCTAssertEqual(whole.shown.state, .ended)
      XCTAssertEqual(whole.port.starts.count, 1)
    }
  }

  func testAFilmInTheMakingGoesOn() {
    let rig = ListRig(start: 0)
    rig.run(58)
    rig.isAsked = { rig.port.listed = 90 }
    rig.run(20)
    XCTAssertEqual(rig.shown.state, .ready)
    XCTAssertEqual(rig.port.starts.count, 1)
    rig.isAsked = {}
    rig.run(20)
    XCTAssertEqual(rig.shown.state, .ended)
    XCTAssertGreaterThan(rig.shown.positionMs, 88_000)
  }

  func testWhereNobodyAnswersItIsNoEnd() {
    let rig = ListRig(start: 0)
    rig.run(40)
    rig.failure = FailureMapper.lostConnection
    rig.run(25)
    XCTAssertNotEqual(rig.shown.state, .ended)
    XCTAssertGreaterThan(rig.port.starts.count, 1)
  }

  /// Its link was good for the whole of it.
  func testALinkThatHasRunOutAtTheEndIsNoFailure() {
    let rig = ListRig(start: 0)
    rig.run(40)
    rig.failure = FailureMapper.http(403)
    rig.run(25)
    XCTAssertEqual(rig.shown.state, .ended)
  }

  func testAChannelIsNotOverByIt() {
    // It has let go of its first parts by the time that it stands still.
    let rig = ListRig(start: 0)
    rig.run(58)
    rig.firstNumber = 4
    rig.run(5)
    XCTAssertTrue(rig.shown.isLive)
    XCTAssertNotEqual(rig.shown.state, .ended)

    // The list is shorter than what mpv has had of it.
    let later = ListRig(start: 0)
    later.missing = 30
    later.run(70)
    XCTAssertNotEqual(later.shown.state, .ended)
  }

  /// Whoever makes the list of a film may begin it anew too, and a cache may send an old one.
  func testAKnownFilmStaysOneAndEnds() {
    for (missing, first) in [(30.0, 7), (0, 3)] {
      let rig = ListRig(start: 0, isKnownFilm: true)
      rig.firstNumber = 7
      rig.run(58)
      (rig.missing, rig.firstNumber) = (missing, first)
      rig.run(30)
      XCTAssertFalse(rig.shown.isLive)
      XCTAssertEqual(rig.shown.state, .ended)
      XCTAssertEqual(rig.port.starts, [0])
    }
  }

  /// Only the sum of whole seconds is off by much. Else what is missing is a part that hangs.
  func testAPartThatHangsCloseToTheEndOfALongFilmIsNotItsEnd() {
    let rig = ListRig(start: 7_100_000, listed: 7200)
    rig.port.hangsAt = 7135
    rig.run(60)
    XCTAssertNotEqual(rig.shown.state, .ended)
    XCTAssertGreaterThan(rig.port.starts.count, 1)

    let rounded = ListRig(start: 7_100_000, listed: 7200)
    rounded.isRounded = true
    rounded.port.hangsAt = 7135
    rounded.run(60)
    XCTAssertEqual(rounded.shown.state, .ended)
    XCTAssertEqual(rounded.port.starts.count, 1)
  }

  func testWhoNamesNoPlaceOrAChannelIsNotAskedAbout() {
    for (start, hint) in [(nil, nil), (0, true)] as [(Int64?, Bool?)] {
      let rig = ListRig(start: start, isLive: hint, first: "mpv")
      rig.run(70)
      XCTAssertEqual(rig.asks, 0)
      XCTAssertNotEqual(rig.shown.state, .ended)
    }
  }

  func testNobodyIsAskedInAPause() {
    let rig = ListRig(start: 0)
    rig.run(1)
    rig.player.pause()
    rig.run(100)
    XCTAssertEqual(rig.asks, 0)
    rig.player.play()
    rig.run(62)
    XCTAssertEqual(rig.shown.state, .ended)
  }
}

extension SkyEvent {
  fileprivate var isFailure: Bool { if case .failed = self { true } else { false } }
}

@MainActor
private final class ListRig: BackendFactory {
  let clock = HandClock()
  let outbox: RecordingOutbox
  let port: ListMpv
  private(set) var player: DarwinPlayer!
  private(set) var asks = 0
  /// What becomes of the list when somebody asks for it.
  var isAsked: () -> Void = {}
  var failure: FailureMapper.Finding?
  var firstNumber = 0
  /// So much of its beginning the list has let go of.
  var missing = 0.0
  /// It names whole seconds alone.
  var isRounded = false
  private let engine: ScriptedBackend
  private var registry: PlayerRegistry?

  init(
    start: Int64?, isLive: Bool? = nil, isKnownFilm: Bool = false, first: String = "aether", lead: Double = 0,
    listed: Double = 60
  ) {
    outbox = RecordingOutbox(clock)
    port = ListMpv(clock)
    (port.lead, port.listed) = (lead, listed)
    engine = ScriptedBackend("aether", clock)
    let registry = PlayerRegistry(platform: .macOS, facts: .planned, factory: self, outbox: outbox, system: clock)
    self.registry = registry
    player = registry.player(registry.create())!
    var request = SkyOpenRequest.hls(start: start)
    (request.source.isLiveHint, request.source.isKnownFilm) = (isLive, isKnownFilm)
    // So many bytes that the reader never has enough.
    request.budget.maxBytes = 200 << 20
    outbox.didOpen(1, by: player.id)
    if first == "mpv" { request.source.url = URL(string: "rtmp://films.example/main.m3u8")! }
    player.open(request, openId: 1)
    if first == "aether" { engine.fail(FailureMapper.notForAVPlayer) }
    clock.run(1)
  }

  var shown: SkySnapshot { outbox.last }
  func run(_ seconds: Double) { clock.run(seconds) }

  func aether() -> (any PlayerBackend)? { engine }
  func mpv() -> (any PlayerBackend)? {
    MpvBackend(port: port, stage: ScriptedStage(), subtitles: ScriptedFiles(), system: clock) {
      [unowned self] source, answer in
      asks += 1
      isAsked()
      var word = HlsProbe.Answer(url: source.url, headers: [:])
      if let failure {
        word.failure = failure
      } else {
        (word.isPlaylist, word.isLive, word.targetDuration) = (true, true, 4)
        (word.length, word.isRounded) = (port.listed - missing, isRounded)
        word.list = HlsProbe.List(url: source.url, headers: [:], firstNumber: firstNumber)
      }
      answer(word)
    }
  }
}

/// An mpv that reads such a list at once, as far as its server lets it, and then waits for more.
@MainActor
private final class ListMpv: MpvPort {
  var onNews: (@MainActor () -> Void)?
  var listed = 60.0
  var hangsAt: Double?
  /// By so much more it has of the picture than of the sound.
  var lead = 0.0
  /// Where the films were to begin that it was given.
  private(set) var starts: [Double] = []
  private let clock: HandClock
  private var words: [MpvWord] = []
  private var place = 0.0
  private var film: Int64 = 0
  private var isPaused = false
  private var lookedAt = 0.0
  private var wasDry = false

  init(_ clock: HandClock) {
    self.clock = clock
    calls()
  }

  /// The real one calls whenever it has a word.
  private func calls() {
    _ = clock.after(0.1) { [weak self] in
      guard let self else { return }
      if !words.isEmpty || isDry != wasDry { onNews?() }
      calls()
    }
  }

  // Sound and picture end a moment before the list says.
  private var end: Double { min(listed, hangsAt ?? .infinity) - 0.1 }
  private var isDry: Bool { place >= end - 0.6 }

  func listen() -> MpvNews {
    defer { (words, lookedAt, wasDry) = ([], clock.now, isDry) }
    guard film > 0 else { return MpvNews(values: ["idle-active": .flag(true)]) }
    if !isPaused, !isDry { place = min(place + clock.now - lookedAt, end - 0.6) }
    return MpvNews(
      words: words,
      values: [
        "idle-active": .flag(false), "seekable": .flag(true), "seeking": .flag(false), "eof-reached": .flag(false),
        "pause": .flag(isPaused), "core-idle": .flag(isPaused || isDry), "paused-for-cache": .flag(isDry),
        "time-pos": .number(place), "duration": .number(end + lead),
        "demuxer-cache-state": .map([
          "cache-end": .number(end), "idle": .flag(false), "eof": .flag(false), "raw-input-bytes": .number(end * 1000),
        ]),
      ])
  }

  func send(_ command: [String], options: [String: String], number: Int) {
    if command[0] == "loadfile" {
      film += 1
      (place, lookedAt) = (Double(options["start"] ?? "0") ?? 0, clock.now)
      starts.append(place)
      isPaused = options["pause"] == "yes"
      words += [.answered(number, error: nil, film: film), .started(film), .loaded, .shows]
    } else {
      words.append(.answered(number, error: nil, film: nil))
    }
  }

  func set(_ property: String, to value: String) { if property == "pause" { isPaused = value == "yes" } }
  func ask(_ property: String, number: Int) { words.append(.answered(number, error: nil, film: nil)) }
}
