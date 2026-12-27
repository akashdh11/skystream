import XCTest

@testable import SkyPlayerCore

/// The backend with an mpv that says what the test tells it to.
@MainActor
final class MpvRig {
  let clock = HandClock()
  let port = ScriptedMpv()
  let stage = ScriptedStage()
  let files = ScriptedFiles()
  let backend: MpvBackend
  private let ear: Ear

  init() {
    backend = MpvBackend(port: port, stage: stage, subtitles: files, system: clock)
    ear = Ear(backend)
    backend.delegate = ear
    ear.onWish = { [unowned self] in look() }
  }

  /// What the player has heard, but for mere changes.
  var told: [String] { ear.told }
  func forget() {
    ear.told = []
    port.forget()
  }
  /// The tracks that it was told last, and the lines that show.
  var tracks: [SkyTrack] { ear.tracks }
  var cues: [SkyCue] { ear.cues }
  var second: [SkyCue]? { ear.second }
  func onLoss(_ then: @escaping (any PictureStill) -> Void) { ear.onLoss = then }
  /// How things stood when it heard the last of it.
  var reading: BackendReading? { ear.reading }

  func load(_ request: SkyOpenRequest, _ settings: SkySettings = SkySettings(), _ picks: SkyPicks = SkyPicks()) {
    backend.load(SkyLoad(request: request, settings: settings, picks: picks))
  }

  /// Loads it, and brings up its picture. A film that shows at `place` has been opened there.
  func play(
    _ request: SkyOpenRequest, at place: Double? = nil, length: Double? = 600, picks: SkyPicks = SkyPicks()
  ) {
    var request = request
    if let place, request.startMs == nil { request.startMs = Int64((place * 1000).rounded()) }
    load(request, SkySettings(), picks)
    port.takes()
    port.starts()
    port.opens(length: length)
    port.shows(at: place ?? Double(request.startMs ?? 0) / 1000, isPaused: !request.autoPlay)
  }

  /// A look of the player's timer.
  func look() {
    let word = backend.reading()
    var shown = word.snapshot
    shown.state = StateMapper.state(word.phase, hasBeenReady: word.pictureIsUp, pictureIsUp: word.pictureIsUp)
    shown.playing = word.phase == .playing && shown.state == .ready
    // As `SnapshotKeeper` does it.
    shown.bufferedMs = max(shown.bufferedMs, shown.positionMs)
    var reading = SkyReading(
      shown: shown, hasBeenReady: word.pictureIsUp, pictureIsUp: word.pictureIsUp, isSeeking: ear.isSeeking,
      bytes: word.bytes, readerIsIdle: word.readerIsIdle)
    reading.aheadMs = word.aheadMs
    backend.look(at: reading, now: clock.now)
  }

  /// Lets `seconds` go by, with a look every `period`.
  func run(_ seconds: Double, every period: Double = 0.25) {
    for _ in 0..<Int((seconds / period).rounded()) {
      clock.run(period)
      look()
    }
  }

  func seek(to place: Double, keyframe: Bool = false, number: Int) {
    ear.isSeeking = true
    backend.seek(toMs: Int64((place * 1000).rounded()), keyframe: keyframe, number: number)
  }
}

/// An mpv that writes down what it is asked.
@MainActor
final class ScriptedMpv: MpvPort {
  var onNews: (@MainActor () -> Void)?
  /// In order: `loadfile`, `seek 12.000 absolute+exact`, `pause=yes`, `seekable?`.
  private(set) var asked: [String] = []
  private(set) var loads: [(command: [String], options: [String: String])] = []
  var values: [String: MpvValue] = ["idle-active": .flag(true)]
  /// So long ago it has said its place.
  var age = 0.0
  private var words: [MpvWord] = []
  private var open: [(what: String, number: Int)] = []
  /// What the film has, as in `track-list`. mpv selects of it what it is told to, at once.
  var tracks: [MpvValue] = []
  /// Those of `tracks` whose decoder it can't open: `audio 2`.
  var mute: Set<String> = []
  /// The number of the last film it has taken.
  private(set) var film: Int64 = 0

  func forget() { asked = [] }

  /// As the mailbox counts them, for a film of 25 a second.
  private var pictures = 0

  func listen() -> MpvNews {
    defer { words = [] }
    return MpvNews(words: words, values: values, age: age, pictures: pictures)
  }

  func send(_ command: [String], options: [String: String], number: Int) {
    let isLoad = command[0] == "loadfile"
    if isLoad { loads.append((command, options)) }
    if command[0] == "sub-add" { files.append(command) }
    if command[0] == "sub-remove" {
      tracks.removeAll { $0["type"]?.text == "sub" && $0["id"]?.number == Double(command[1]) }
      values["track-list"] = .list(tracks)
    }
    asked.append(isLoad ? "loadfile" : command.joined(separator: " "))
    open.append((command[0], number))
  }

  func set(_ property: String, to value: String) {
    asked.append("\(property)=\(value)")
    let orders = ["vid": ("video", 0.0), "aid": ("audio", 0), "sid": ("sub", 0), "secondary-sid": ("sub", 1)]
    if let (type, order) = orders[property] { select(type, order, value) }
  }

  private func select(_ type: String, _ order: Double, _ id: String) {
    let wanted = Double(id)
    // One that is selected already, in the other order, it leaves where it is.
    let isTaken = tracks.contains {
      $0["type"]?.text == type && $0["id"]?.number == wanted && $0["selected"]?.flag == true
    }
    guard !isTaken else { return }
    tracks = tracks.map { row in
      guard row["type"]?.text == type, case .map(var fields) = row else { return row }
      if fields["main-selection"]?.number == order { (fields["selected"], fields["main-selection"]) = (false, nil) }
      if fields["id"]?.number == wanted, !mute.contains("\(type) \(id)") {
        (fields["selected"], fields["main-selection"]) = (true, .number(order))
      }
      return .map(fields)
    }
    values["track-list"] = .list(tracks)
  }

  /// It has read the subtitle file it was given.
  func takesFile(line: UInt = #line) {
    guard let command = files.first, let word = answer("sub-add") else {
      return XCTFail("nobody brings a file", line: line)
    }
    files.removeFirst()
    let last = tracks.compactMap { $0["type"]?.text == "sub" ? $0["id"]?.number : nil }.max() ?? 0
    tracks.append(
      .row("sub", last + 1, ["external": true, "external-filename": .text(command[1]), "codec": "subrip"]))
    values["track-list"] = .list(tracks)
    say(word)
    answerAll()
  }

  private var files: [[String]] = []

  /// How the stage stands when mpv takes its screen down.
  var onGoOn: () -> Void = {}
  func goOn() {
    asked.append("go on")
    onGoOn()
  }

  func ask(_ property: String, number: Int) {
    asked.append("\(property)?")
    open.append((property, number))
  }

  // MARK: what the test makes it say

  /// In one breath.
  func say(_ words: MpvWord..., values new: [String: MpvValue?] = [:]) {
    for (name, value) in new { values[name] = value }
    self.words += words
    onNews?()
  }

  /// Lines of its log call nobody: they are heard with the next look, or with whatever is said next.
  func logs(_ words: MpvWord...) { self.words += words }

  /// Its answer to the oldest `command` that waits for one. Nil: there is none.
  func answer(_ command: String, error: Int? = nil, film: Int64? = nil) -> MpvWord? {
    guard let place = open.firstIndex(where: { $0.what == command }) else { return nil }
    return .answered(open.remove(at: place).number, error: error, film: film)
  }

  func answers(_ command: String, error: Int? = nil, line: UInt = #line) {
    guard let word = answer(command, error: error) else { return XCTFail("nobody asked for \(command)", line: line) }
    say(word)
  }

  /// It takes the oldest `loadfile` that waits.
  func takes(line: UInt = #line) {
    film += 1
    guard let word = answer("loadfile", film: film) else { return XCTFail("nothing was loaded", line: line) }
    say(word)
  }

  func starts() {
    say(.started(film), values: ["idle-active": .flag(false), "seeking": nil, "eof-reached": nil, "time-pos": nil])
  }

  /// It has opened the source, and answers what it is asked then.
  func opens(length: Double? = 600, isSeekable: Bool = true) {
    say(.loaded)
    values["duration"] = length.map { .number($0) }
    values["seekable"] = .flag(isSeekable)
    values["seeking"] = .flag(true)
    values["core-idle"] = .flag(true)
    if !tracks.isEmpty { values["track-list"] = .list(tracks) }
    answerAll()
  }

  /// All that it was asked, and what it is asked because of that.
  func answerAll() {
    while true {
      let all = open.filter { !["loadfile", "seek", "sub-add"].contains($0.what) }
      guard !all.isEmpty else { return }
      open.removeAll { entry in all.contains { $0.number == entry.number } }
      words += all.map { .answered($0.number, error: nil, film: nil) }
      onNews?()
    }
  }

  /// The picture is there. `ahead`: how much is loaded behind it.
  func shows(at place: Double, isPaused: Bool = false, ahead: Double = 30) {
    stands(at: place, ahead: ahead)
    // It may say the place that it was sent to once more, and holds up the second one until the sound is there.
    pictures = 3
    say(
      .shows,
      values: [
        "seeking": .flag(false), "pause": .flag(isPaused), "core-idle": .flag(isPaused), "eof-reached": .flag(false),
      ]
    )
  }

  /// Only its numbers change. That calls nobody.
  /// `pieces`: what it holds, as `seekable-ranges`. `seeks`: how often its reader has gone elsewhere, else as before.
  func stands(
    at place: Double, ahead: Double = 30, bytes: Double = 1000, isWhole: Bool = false,
    pieces: [ClosedRange<Double>] = [], seeks: Double? = nil
  ) {
    let seeks = seeks ?? values["demuxer-cache-state"]?["debug-low-level-seeks"]?.number ?? 0
    let way = place - (values["time-pos"]?.number ?? place)
    if way != 0 { pictures += max(1, Int(way * 25)) }
    values["time-pos"] = .number(place)
    values["demuxer-cache-state"] = .map([
      "cache-end": .number(place + ahead), "cache-duration": .number(ahead), "debug-low-level-seeks": .number(seeks),
      "eof": .flag(isWhole), "idle": .flag(isWhole), "total-bytes": .number(bytes),
      "seekable-ranges": .list(
        pieces.map { .map(["start": .number($0.lowerBound), "end": .number($0.upperBound)]) }),
    ])
  }

  /// It has taken the seek, and goes there.
  func seeksOff(line: UInt = #line) {
    guard let word = answer("seek") else { return XCTFail("nobody seeks", line: line) }
    say(word, .seeks, values: ["seeking": .flag(true), "core-idle": .flag(true)])
  }

  /// It has nothing more to play. Where it lost the rest of the film, its clock says the length all the same, but nothing
  /// was loaded there.
  func ends(at place: Double, loadedTo end: Double? = nil) {
    stands(at: place, ahead: (end ?? place) - place, isWhole: true)
    say(values: ["eof-reached": .flag(true), "core-idle": .flag(true)])
  }
}

@MainActor
final class ScriptedStage: MpvStage {
  private(set) var asked: [String] = []
  func forget() { asked = [] }
  /// The sound session is ours at once.
  var isReadyAtOnce = true
  /// How often a film has asked for it.
  private(set) var prepares = 0
  var leavesAtOnce = true
  private var ready: [@MainActor () -> Void] = []
  private var left: [@MainActor () -> Void] = []

  func attach(to surface: (any PlayerSurface)?) { asked.append(surface == nil ? "attach nothing" : "attach") }

  private(set) var settings: SkySettings?
  func apply(_ settings: SkySettings) { self.settings = settings }

  func prepare(then ready: @escaping @MainActor () -> Void) {
    prepares += 1
    if isReadyAtOnce { ready() } else { self.ready.append(ready) }
  }

  var hasHardwareDecoder = true
  var queuesSound = false
  /// The codecs that the device has a decoder for.
  var decoders: Set<String> = ["h264", "hevc"]
  func decodes(_ codec: String) -> Bool { decoders.contains(codec) }
  var screenLines: Int?
  var picturesShown: Int?

  var onPress: (@MainActor (SkyPress) -> Void)?
  private(set) var cards: [SkyCard?] = []
  func show(_ card: SkyCard?) { cards.append(card) }

  var onPip: (@MainActor (Bool) -> Void)?
  func enterPip(then answer: @escaping @MainActor (Bool) -> Void) {
    asked.append("pip")
    answer(true)
  }
  func callPipOff() { asked.append("pip off") }
  /// A window is there, and says so when it is closed.
  var hasWindow = false { didSet { if hasWindow != oldValue { onPip?(hasWindow) } } }
  func closePip() {
    asked.append("no pip")
    hasWindow = false
  }
  private(set) var followed: SkySnapshot?
  func follow(_ shown: SkySnapshot) { followed = shown }
  var playsElsewhere = false

  func hidePicture(_ isHidden: Bool) { asked.append(isHidden ? "hide" : "show") }
  /// What shows, if anything can be had of it.
  var picture: (any PictureStill)?
  func still(size: CGSize?) -> (any PictureStill)? { picture }

  func leave(forNext: Bool, then done: @escaping @MainActor () -> Void) {
    asked.append(forNext ? "leave for the next" : "leave")
    if leavesAtOnce { done() } else { left.append(done) }
  }

  func isReady() {
    let all = ready
    ready = []
    for work in all { work() }
  }

  func hasLeft() {
    let all = left
    left = []
    for work in all { work() }
  }
}

/// Brings the files that the test gives it.
@MainActor
final class ScriptedFiles: SubtitleFetching {
  /// `en`, or `en as windows-1251`.
  private(set) var asked: [String] = []
  private(set) var clears = 0
  private var waiting: [@MainActor (URL?) -> Void] = []
  /// Whether each of `asked` is still wanted. A server that was in trouble is asked again only then.
  var wanted: [Bool] { questions.map { $0() } }
  private var questions: [@MainActor () -> Bool] = []

  func file(
    for subtitle: SkySubtitle, charset: String?, isWanted: @escaping @MainActor @Sendable () -> Bool,
    then answer: @escaping @MainActor (URL?) -> Void
  ) {
    asked.append((subtitle.language ?? "-") + (charset.map { " as \($0)" } ?? ""))
    waiting.append(answer)
    questions.append(isWanted)
  }
  func clear() { clears += 1 }

  /// The one that was asked for first. Nil: it can't be had.
  func brings(_ name: String?, line: UInt = #line) {
    guard !waiting.isEmpty else { return XCTFail("nobody asked for a file", line: line) }
    waiting.removeFirst()(name.map { URL(fileURLWithPath: "/tmp/subtitles/" + $0) })
  }
}

/// Hears the backend as the player does: it looks how things stand at every word.
@MainActor
private final class Ear: PlayerBackendDelegate {
  var told: [String] = []
  private(set) var tracks: [SkyTrack] = []
  private(set) var cues: [SkyCue] = []
  private(set) var second: [SkyCue]?
  private(set) var reading: BackendReading?
  var isSeeking = false
  var onLoss: (any PictureStill) -> Void = { _ in }
  /// The backend wants a look.
  var onWish: () -> Void = {}
  private unowned let backend: MpvBackend

  init(_ backend: MpvBackend) { self.backend = backend }

  private func hear(_ word: String) {
    told.append(word)
    reading = backend.reading()
  }

  func backendDidChange(_ backend: any PlayerBackend) { reading = backend.reading() }
  func backendWantsLook(_ backend: any PlayerBackend) { onWish() }
  func backend(_ backend: any PlayerBackend, didBeginLoadAt place: Int64?) { hear("loads by itself") }
  func backendDidLoad(_ backend: any PlayerBackend) { hear("loaded") }
  func backend(_ backend: any PlayerBackend, didEndSeek number: Int) {
    isSeeking = false
    hear("seek \(number) is over")
  }
  func backend(_ backend: any PlayerBackend, didEndAt place: Double?, why: FailureMapper.Finding?) {
    hear("over at \(place ?? -1)" + (why.map { ": \($0.failure.message)" } ?? ""))
  }
  func backend(_ backend: any PlayerBackend, didFail finding: FailureMapper.Finding, at place: Double?) {
    hear("failed, \(finding.failure.kind): \(finding.failure.message)")
  }
  func backend(_ backend: any PlayerBackend, losesPicture picture: any PictureStill) {
    told.append("loses its picture")
    onLoss(picture)
  }
  func backend(_ backend: any PlayerBackend, didListTracks tracks: [SkyTrack]) {
    // Of a film without any track a test needs no word.
    guard tracks != self.tracks else { return }
    self.tracks = tracks
    hear("tracks: " + tracks.filter(\.selected).map(\.id).joined(separator: " "))
  }
  func backend(_ backend: any PlayerBackend, didShowCues cues: [SkyCue], second: [SkyCue]?) {
    (self.cues, self.second) = (cues, second)
    let lines = [cues] + (second.map { [$0] } ?? [])
    hear(
      "cues: "
        + lines.map { $0.map { $0.spans.map(\.text).joined() }.joined(separator: " / ") }.joined(separator: " | "))
  }
  func backend(
    _ backend: any PlayerBackend, didSelectDecoder name: String, for type: SkyTrackType, isHardware: Bool
  ) { hear("\(type) decoder: \(name)" + (isHardware ? ", hardware" : "")) }
  func backend(_ backend: any PlayerBackend, didSetPaused isPaused: Bool) {
    hear((isPaused ? "paused" : "played on") + " by somebody")
  }
  func backend(_ backend: any PlayerBackend, didChangePip isActive: Bool) { hear("pip \(isActive)") }
  func backend(_ backend: any PlayerBackend, didChangeTv isOnTv: Bool) { hear("tv \(isOnTv)") }
  func backend(_ backend: any PlayerBackend, didPress press: SkyPress) { hear("press \(press)") }
}
