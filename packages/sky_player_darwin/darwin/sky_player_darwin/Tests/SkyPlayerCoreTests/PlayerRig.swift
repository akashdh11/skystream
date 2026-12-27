import XCTest

@testable import SkyPlayerCore

/// Players without a device: two engines that do what the test says, a clock that it turns, and everything that Dart
/// would have heard.
@MainActor
final class PlayerRig {
  let clock = HandClock()
  let outbox: RecordingOutbox
  let aether: ScriptedBackend
  let mpv: ScriptedBackend
  let registry: PlayerRegistry
  private let factory: Factory
  private var opens: Int64 = 0

  init(platform: SkyPlatform = .macOS, facts: SkyBuildFacts = .planned) {
    outbox = RecordingOutbox(clock)
    aether = ScriptedBackend("aether", clock)
    mpv = ScriptedBackend("mpv", clock)
    factory = Factory(aether: aether, mpv: mpv)
    registry = PlayerRegistry(platform: platform, facts: facts, factory: factory, outbox: outbox, system: clock)
    clock.mayBeStopped = { [unowned registry, clock, aether, mpv] in
      registry.isAway && !clock.staysAwake && aether.phase != .playing && mpv.phase != .playing
    }
  }

  /// The engines that were woken, in their order.
  var made: [String] { factory.made }

  func player() -> DarwinPlayer { registry.player(registry.create())! }

  /// Opens `request` as Dart does, with the next number. Answers it.
  @discardableResult
  func open(_ player: DarwinPlayer, _ request: SkyOpenRequest?) -> Int64 {
    opens += 1
    outbox.didOpen(opens, by: player.id)
    player.open(request, openId: opens)
    return opens
  }

  func run(_ seconds: Double) { clock.run(seconds) }

  /// Every story ends here. It runs on for as long as the last word about an outage may take.
  func check(file: StaticString = #filePath, line: UInt = #line) {
    clock.run(190)
    XCTAssertEqual(outbox.problems(), [], file: file, line: line)
  }

  @MainActor
  private final class Factory: BackendFactory {
    let engines: (aether: ScriptedBackend, mpv: ScriptedBackend)
    init(aether: ScriptedBackend, mpv: ScriptedBackend) { engines = (aether, mpv) }
    private(set) var made: [String] = []
    func aether() -> (any PlayerBackend)? { make(engines.aether, "aether") }
    func mpv() -> (any PlayerBackend)? { make(engines.mpv, "mpv") }
    private func make(_ engine: ScriptedBackend, _ name: String) -> (any PlayerBackend)? {
      made.append(name)
      return engine.isMissing ? nil : engine
    }
  }
}

extension SkyOpenRequest {
  static func film(
    _ name: String = "film.mkv", type: SkySource.MediaType = .progressive, kind: SkySource.Kind = .remote,
    headers: [String: String] = [:], drm: SkySource.Drm = .none, start: Int64? = nil, autoPlay: Bool = true
  ) -> SkyOpenRequest {
    let source = SkySource(
      kind: kind, url: URL(string: "https://films.example/\(name)")!, mediaType: type, headers: headers, drm: drm)
    let budget = SkyBudget(
      maxBytes: 1, minBufferMs: 1, maxBufferMs: 1, startBufferMs: 1, afterRebufferMs: 1, backBufferMs: 1,
      diskCacheBytes: 1)
    return SkyOpenRequest(source: source, autoPlay: autoPlay, budget: budget, startMs: start)
  }

  static func hls(start: Int64? = nil) -> SkyOpenRequest { film("main.m3u8", type: .hls, start: start) }
  static func dash(start: Int64? = nil, autoPlay: Bool = true) -> SkyOpenRequest {
    film("main.mpd", type: .dash, start: start, autoPlay: autoPlay)
  }
}

// MARK: - the clock

@MainActor
final class HandClock: PlayerSystem {
  private(set) var now: Double
  var hasNetwork = true
  var staysAwake = false
  var refusesSound = false
  /// The system lets an app play into a call all the same.
  var isInCall = false
  /// Or the test says when, with `givesSound`.
  var givesSoundAtOnce = true
  private(set) var soundsAsked = 0
  private var soundAnswers: [@MainActor (Bool) -> Void] = []
  private var timers: [Alarm] = []
  /// The app is away, isn't heard and hasn't asked for time. The system stops it soon, and its alarms go off at the
  /// return.
  var mayBeStopped: () -> Bool = { false }
  private var stopsAt: Double?

  init(now: Double = 1000) { self.now = now }

  /// How many are waiting, and how many have gone off.
  var alarms: Int { timers.count }
  private(set) var rings = 0

  func takeSound(then answer: @escaping @MainActor (Bool) -> Void) {
    soundsAsked += 1
    if givesSoundAtOnce { answer(!refusesSound) } else { soundAnswers.append(answer) }
  }

  func givesSound() {
    let all = soundAnswers
    soundAnswers = []
    for answer in all { answer(!refusesSound) }
  }

  /// Only the oldest question gets its answer.
  func answersSound(_ isOurs: Bool) {
    if !soundAnswers.isEmpty { soundAnswers.removeFirst()(isOurs) }
  }

  /// What the server says to a question for one byte. Nil: it lets us in.
  var refusal: FailureMapper.Finding?
  /// When it was asked.
  private(set) var knocks: [Double] = []

  func ask(_ source: SkySource, then answer: @escaping @MainActor (FailureMapper.Finding?) -> Void) {
    knocks.append(now)
    _ = after(0.1) { [unowned self] in answer(refusal) }
  }

  func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) -> any PlayerTimer {
    let alarm = Alarm(due: now + seconds, work: work, clock: self)
    timers.append(alarm)
    return alarm
  }

  /// Turns the clock on. Whatever is due on the way goes off at its time.
  func run(_ seconds: Double) {
    let end = now + seconds
    while now < end { runToNextAlarm(before: end) }
  }

  func runToNextAlarm(before end: Double) {
    stopsAt = mayBeStopped() ? stopsAt ?? now + 0.9 : nil
    guard let next = timers.min(by: { $0.due < $1.due }), next.due <= min(end, stopsAt ?? end) else {
      now = end
      return
    }
    now = max(now, next.due)
    timers.removeAll { $0 === next }
    rings += 1
    next.work()
  }

  /// The system has stopped the app: nothing goes off until it is back.
  func sleep(_ seconds: Double) { now += seconds }

  private final class Alarm: PlayerTimer {
    let due: Double
    let work: @MainActor () -> Void
    private weak var clock: HandClock?

    init(due: Double, work: @escaping @MainActor () -> Void, clock: HandClock) {
      self.due = due
      self.work = work
      self.clock = clock
    }

    func cancel() { clock?.timers.removeAll { $0 === self } }
  }
}

// MARK: - the engine

/// An engine that writes down what it is asked, and does only what the test tells it to. What it reads out is raw: each
/// load begins at 0:00, without a length and without seeks.
@MainActor
final class ScriptedBackend: PlayerBackend {
  weak var delegate: (any PlayerBackendDelegate)?
  let name: String
  private let clock: HandClock

  // What the test sets.
  var isMissing = false
  var route: SkyRoute?
  var length = 600.0
  var isLive = false
  /// Its server sends the film only from its start.
  var comesFromItsStart = false
  /// The seekable part of a live stream, in seconds.
  var window: ClosedRange<Double>?
  /// It only plays it as one.
  var doubt: LiveProof.Doubt?
  var isFarFromItsEdge = false
  /// What it has loaded of a stream in doubt.
  var held: ClosedRange<Double>?
  var size: (width: Int, height: Int)? = (1920, 1080)
  var tracks: [SkyTrack] = []
  var needsPicture = true
  var hasWindow = true
  /// Its `stop` says `done` inside the call.
  var stopsAtOnce = true
  /// Its seeks land inside the call.
  var landsAtOnce = false
  /// Done inside `load`, at its end.
  var atLoad: (() -> Void)?
  /// Done inside `look`.
  var atLook: (() -> Void)?

  // What it was asked, in order.
  private(set) var asked: [String] = []
  private(set) var loads: [SkyLoad] = []
  private(set) var settings: SkySettings?
  private(set) var surface: (any PlayerSurface)?
  private(set) var looks: [SkyReading] = []
  /// The answers and the ends of a stop that are out.
  private(set) var dones: [@MainActor () -> Void] = []
  private(set) var fileAnswers: [@MainActor (Bool) -> Void] = []
  private(set) var pictureAnswers: [@MainActor (Data?) -> Void] = []
  private(set) var pipAnswers: [@MainActor (Bool) -> Void] = []
  private(set) var seeks: [(place: Int64?, number: Int)] = []

  // How things stand.
  private(set) var phase = StateMapper.Phase.idle
  private var isLoaded = false
  private var isUp = false
  /// Its layer has a picture, be it of the film before: that one goes only when the next has one.
  private var layerShows = false
  private(set) var wantsPlay = false
  private var place = 0.0
  private var since = 0.0
  var bytes: Int64 = 0
  var hasPictures: Bool?
  private var (isInWindow, isOnTv) = (false, false)
  /// Its clock runs on, and nothing more comes.
  var isPlayedOut = false
  /// Where the stream's edge is, for whoever wants to be live.
  var timeline: LiveTimeline?

  init(_ name: String, _ clock: HandClock) {
    self.name = name
    self.clock = clock
  }

  /// Forgets what it was asked until now.
  func forget() { asked = [] }

  var position: Double {
    phase == .playing ? place + (clock.now - since) * (settings?.rate ?? 1) : place
  }

  private func turn(to phase: StateMapper.Phase, at place: Double? = nil) {
    let here = place ?? position
    self.phase = phase
    self.place = here
    since = clock.now
  }

  private var rest: StateMapper.Phase { wantsPlay ? .playing : .paused }

  // MARK: what the test makes it do

  /// It knows its source.
  func know() {
    isLoaded = true
    delegate?.backend(self, didListTracks: tracks)
    delegate?.backendDidLoad(self)
  }

  func list(_ tracks: [SkyTrack]) {
    self.tracks = tracks
    delegate?.backend(self, didListTracks: tracks)
  }

  /// Its clock says something, and there is no picture yet.
  func stand(at place: Double) { turn(to: phase, at: place) }

  /// The picture is there, at the place where the load began or at `place`.
  func show(at place: Double? = nil) {
    (isUp, layerShows) = (true, true)
    turn(to: rest, at: place ?? Double(loads.last?.request.startMs ?? 0) / 1000)
    delegate?.backendDidChange(self)
  }

  func comeUp(at place: Double? = nil) {
    know()
    show(at: place)
  }

  func stall() {
    turn(to: .rebuffering)
    delegate?.backendDidChange(self)
  }

  func goOn() {
    turn(to: rest)
    delegate?.backendDidChange(self)
  }

  /// Somebody has sent it there and has told nobody.
  func jump(to place: Double) {
    turn(to: phase, at: place)
    delegate?.backendDidChange(self)
  }

  func land(_ number: Int? = nil) {
    guard let last = seeks.last(where: { number == nil || $0.number == number }) else { return }
    turn(to: rest, at: last.place.map { Double($0) / 1000 } ?? window?.upperBound ?? position)
    delegate?.backend(self, didEndSeek: last.number)
  }

  func fail(_ finding: FailureMapper.Finding, at place: Double? = nil) {
    if !finding.failure.recoverable { turn(to: .error) }
    delegate?.backend(self, didFail: finding, at: place)
  }

  /// As mpv does where a film breaks off: why, it says later.
  @discardableResult
  func losesPicture() -> any PictureStill {
    let still = Still()
    delegate?.backend(self, losesPicture: still)
    (isUp, layerShows) = (false, false)
    return still
  }

  func playToTheEnd() {
    turn(to: rest, at: length - 0.5)
    delegate?.backendDidChange(self)
    end()
  }

  /// Nothing more comes, wherever it is.
  func end(at place: Double? = nil, why: FailureMapper.Finding? = nil) {
    turn(to: .ended)
    delegate?.backend(self, didEndAt: place, why: why)
  }

  /// It loads again by itself.
  func beginOwnLoad(at place: Double?) {
    isLoaded = false
    isUp = false
    turn(to: .loading, at: 0)
    delegate?.backend(self, didBeginLoadAt: place.map { Int64($0 * 1000) })
  }

  /// The button of its window was pressed.
  func isPausedByTheSystem() {
    wantsPlay = false
    if phase == .playing { turn(to: .paused) }
    delegate?.backend(self, didSetPaused: true)
  }

  func playsOnByItself() {
    wantsPlay = true
    if isUp, phase == .paused { turn(to: .playing) }
    delegate?.backend(self, didSetPaused: false)
  }

  /// Its sound, and no picture: nobody could see one.
  func playsWithoutAPicture() {
    turn(to: rest)
    delegate?.backendDidChange(self)
  }

  /// A button on the lock screen.
  func press(_ press: SkyPress) { delegate?.backend(self, didPress: press) }

  /// In a window of its own, or on a TV.
  func shows(on tv: Bool, _ isThere: Bool) {
    if tv { isOnTv = isThere } else { isInWindow = isThere }
    if tv { delegate?.backend(self, didChangeTv: isThere) } else { delegate?.backend(self, didChangePip: isThere) }
  }

  /// It has broken down, and says why a moment later.
  func breakDown() {
    turn(to: .error)
    delegate?.backendDidChange(self)
  }

  /// It has let go, as each `stop` wanted, or as the first `count` of them did.
  func isDone(_ count: Int = .max) {
    let through = dones.prefix(count)
    dones.removeFirst(through.count)
    for done in through { done() }
  }

  func answerFiles(_ value: Bool) {
    let all = fileAnswers
    fileAnswers = []
    for answer in all { answer(value) }
  }

  func say(_ word: (any PlayerBackendDelegate) -> Void) { if let delegate { word(delegate) } }

  // MARK: PlayerBackend

  func attach(to surface: (any PlayerSurface)?) {
    asked.append(surface == nil ? "attach nothing" : "attach")
    self.surface = surface
  }

  func load(_ load: SkyLoad) {
    asked.append("load")
    loads.append(load)
    settings = load.settings
    isLoaded = false
    isUp = false
    wantsPlay = load.request.autoPlay
    turn(to: .loading, at: 0)
    atLoad?()
  }

  func stop(forNext: Bool, then done: @escaping @MainActor () -> Void) {
    asked.append(forNext ? "stop for the next" : "stop")
    isLoaded = false
    (isUp, layerShows) = (false, false)
    turn(to: .idle, at: 0)
    // As both engines do it: the window closes in the middle of the call, and says so.
    for tv in [false, true] where tv ? isOnTv : isInWindow { shows(on: tv, false) }
    if stopsAtOnce { done() } else { dones.append(done) }
  }

  func preload(_ source: SkySource, budget: SkyBudget) { asked.append("preload \(source.url.lastPathComponent)") }

  func reading() -> BackendReading {
    var snapshot = SkySnapshot(paused: !wantsPlay, positionMs: Int64((position * 1000).rounded()))
    if isLoaded {
      snapshot.durationMs = isLive ? 0 : Int64(length * 1000)
      // Behind the end of its list there is nothing.
      let ahead = min(position + 30, max(doubt?.end ?? .infinity, position))
      snapshot.bufferedMs = Int64((ahead * 1000).rounded())
      snapshot.isLive = isLive
      snapshot.isSeekable = isLive ? window != nil : !comesFromItsStart
      snapshot.seekableStartMs = window.map { Int64($0.lowerBound * 1000) }
      snapshot.seekableEndMs = window.map { Int64($0.upperBound * 1000) }
      snapshot.route = route
    }
    if isUp {
      snapshot.videoWidth = size?.width
      snapshot.videoHeight = size?.height
    }
    var reading = BackendReading(
      snapshot: snapshot, phase: phase, pictureIsUp: isUp && needsPicture, needsPicture: needsPicture, bytes: bytes,
      hasPictures: hasPictures)
    reading.isInWindow = hasWindow
    reading.isPlayedOut = isPlayedOut
    if isLoaded, isLive { (reading.doubt, reading.isFarFromItsEdge) = (doubt, isFarFromItsEdge) }
    if isLoaded { reading.held = held }
    if isLoaded, let timeline {
      let offset = timeline.offsetFromTheEdge(of: position, now: clock.now)
      reading.snapshot.liveOffsetMs = offset.map { Int64(milliseconds: $0) }
      reading.snapshot.atLiveEdge = timeline.isAtTheEdge(position, now: clock.now) ?? false
      reading.leavesTheEdgeIn = timeline.leavesTheEdge(at: position, now: clock.now)
    }
    return reading
  }

  func look(at reading: SkyReading, now: Double) {
    looks.append(reading)
    atLook?()
  }

  func play() {
    asked.append("play")
    wantsPlay = true
    if isUp, phase == .paused { turn(to: .playing) }
  }

  func pause() {
    asked.append("pause")
    wantsPlay = false
    if phase == .playing { turn(to: .paused) }
  }

  func seek(toMs position: Int64, keyframe: Bool, number: Int) {
    asked.append("seek \(position)\(keyframe ? " roughly" : "")")
    begin(position, number)
  }

  func seekToLiveEdge(number: Int) {
    asked.append("seek to the edge")
    begin(nil, number)
  }

  private func begin(_ place: Int64?, _ number: Int) {
    seeks.append((place, number))
    turn(to: .seeking)
    if landsAtOnce { land() }
  }

  private(set) var isOutOfSight = false
  func setOutOfSight(_ isOutOfSight: Bool) {
    self.isOutOfSight = isOutOfSight
    asked.append(isOutOfSight ? "out of sight" : "in sight")
  }

  private(set) var cards: [SkyCard] = []
  func show(_ card: SkyCard) { cards.append(card) }

  func setScrubbing(_ active: Bool) { asked.append("scrubbing \(active)") }
  func frameStep(backward: Bool) { asked.append("step \(backward ? "back" : "on")") }

  func apply(_ settings: SkySettings) {
    asked.append("apply")
    if phase == .playing { turn(to: .playing) }
    self.settings = settings
  }

  func selectTrack(_ type: SkyTrackType, id: String) { asked.append("select \(type) \(id)") }
  func selectSecondarySubtitle(id: String?) { asked.append("select second \(id ?? "none")") }

  func addSubtitle(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) {
    asked.append("add \(subtitle.url.lastPathComponent)")
    fileAnswers.append(answer)
  }

  func soundIsLost() { asked.append("sound is lost") }
  func memoryIsShort() { asked.append("memory is short") }
  func seekPreview(atMs position: Int64, maxWidth: Int, then answer: @escaping @MainActor (Data?) -> Void) {
    asked.append("preview \(position)")
    pictureAnswers.append(answer)
  }

  func enterPictureInPicture(then answer: @escaping @MainActor (Bool) -> Void) {
    asked.append("pip")
    pipAnswers.append(answer)
  }
  func callPictureInPictureOff() {
    asked.append("no pip")
    let all = pipAnswers
    pipAnswers = []
    for answer in all { answer(false) }
  }

  func stats() -> SkyStats { SkyStats(route: route, droppedFrames: 7) }

  private final class Still: PictureStill {}
  /// How many it has given away.
  private(set) var stills = 0
  func still() -> (any PictureStill)? {
    guard layerShows, needsPicture else { return nil }
    stills += 1
    return Still()
  }
}

@MainActor
final class TestSurface: PlayerSurface {
  private(set) var still: (any PictureStill)?
  func show(still: (any PictureStill)?) { self.still = still }
}

// MARK: - what Dart hears

@MainActor
final class RecordingOutbox: PlayerOutbox {
  enum Message: Equatable {
    case snapshot(SkySnapshot)
    case event(SkyEvent)
  }

  struct Entry {
    var at: Double
    var player: Int64
    var openId: Int64
    var seekId: Int64?
    var message: Message
    /// The last open Dart had asked this player for by then.
    var asked: Int64
  }

  private let clock: HandClock
  private(set) var all: [Entry] = []
  private var forgotten = 0
  private var asked: [Int64: Int64] = [:]

  init(_ clock: HandClock) { self.clock = clock }

  func didOpen(_ openId: Int64, by player: Int64) { asked[player] = openId }

  func show(_ snapshot: SkySnapshot, openId: Int64, seekId: Int64, of player: Int64) {
    add(.snapshot(snapshot), player, openId, seekId)
  }

  func tell(_ event: SkyEvent, openId: Int64, of player: Int64) { add(.event(event), player, openId, nil) }

  private func add(_ message: Message, _ player: Int64, _ openId: Int64, _ seekId: Int64?) {
    all.append(
      Entry(
        at: clock.now, player: player, openId: openId, seekId: seekId, message: message, asked: asked[player] ?? 0))
  }

  // MARK: what the tests ask for

  /// Since `forget`.
  var entries: [Entry] { Array(all.dropFirst(forgotten)) }
  func forget() { forgotten = all.count }

  func snapshots(of player: DarwinPlayer? = nil) -> [SkySnapshot] {
    entries.compactMap {
      guard player == nil || $0.player == player?.id, case .snapshot(let snapshot) = $0.message else { return nil }
      return snapshot
    }
  }

  func events(of player: DarwinPlayer? = nil) -> [SkyEvent] {
    entries.compactMap {
      guard player == nil || $0.player == player?.id, case .event(let event) = $0.message else { return nil }
      return event
    }
  }

  func failures(of player: DarwinPlayer? = nil) -> [SkyFailure] {
    events(of: player).compactMap { if case .failed(let failure) = $0 { failure } else { nil } }
  }

  var last: SkySnapshot { snapshots().last ?? .idle }
  var lastSeekId: Int64 { entries.last { $0.seekId != nil }?.seekId ?? 0 }

  /// The states in their order, each once in a row.
  func states(of player: DarwinPlayer? = nil) -> [SkyPlaybackState] {
    snapshots(of: player).map(\.state).reduce(into: []) { if $0.last != $1 { $0.append($1) } }
  }

  /// In words, in the order in which it came: a snapshot by its state.
  var story: [String] {
    entries.map {
      switch $0.message {
      case .snapshot(let snapshot): return snapshot.state.rawValue
      case .event(.failed(let failure)): return "failed \(failure.kind)\(failure.recoverable ? ", still trying" : "")"
      case .event(.tracks(let tracks)): return "tracks \(tracks.count)"
      case .event(.videoSize): return "size"
      case .event(.cues(let cues, _)): return "cues \(cues.count)"
      case .event(.decoder): return "decoder"
      case .event(.pip(let isActive)): return "pip \(isActive)"
      case .event(.remote(let command)): return "remote \(command.action)"
      case .event(.capabilities(let can)): return "can \(can.name)"
      }
    }
  }

  // MARK: what may never be

  /// The rules that hold in every story, from its beginning.
  func problems() -> [String] {
    Dictionary(grouping: all, by: \.player).sorted { $0.key < $1.key }.flatMap { problems(of: $0.value) }
  }

  private func problems(of entries: [Entry]) -> [String] {
    var problems: [String] = []
    var openId: Int64 = 0
    var seekId: Int64 = 0
    var last = SkySnapshot.idle
    var wasReady = false
    var isOver = false
    /// Told that the engine tries again, and nothing has moved since.
    var promise: (at: Double, place: Int64)?
    var hasFailed = false

    for entry in entries {
      func problem(_ text: String) { problems.append("\(entry.at): \(text)") }
      if entry.openId < openId || entry.openId < entry.asked { problem("open \(entry.openId) after \(entry.asked)") }
      if entry.openId != openId {
        (openId, last, wasReady, isOver, promise, hasFailed) = (entry.openId, .idle, false, false, nil, false)
      }
      switch entry.message {
      case .snapshot(let now):
        if let id = entry.seekId {
          if id < seekId { problem("seek \(id) after \(seekId)") }
          seekId = id
        }
        if now.state == .opening, wasReady { problem("opening again") }
        if now.state == .buffering, !wasReady { problem("buffering before the first picture") }
        if now.playing, now.state != .ready { problem("it plays, and is \(now.state)") }
        if isOver, now.state != last.state, now.state != .idle { problem("\(now.state) after the end") }
        if wasReady, now.state == .buffering || now.state == .ready {
          if last.durationMs > 0, now.durationMs == 0 { problem("the length is gone") }
          if last.isSeekable, !now.isSeekable { problem("the seeks are gone") }
        }
        if now.state == .ready { wasReady = true }
        if now.state == .ended || now.state == .failed { isOver = true }
        if let old = promise,
          now.playing && now.positionMs != old.place || now.paused || now.state == .idle
            || now.state == .ended
        {
          promise = nil
        }
        last = now
      case .event(let event):
        switch event {
        case .failed(let failure) where failure.recoverable:
          if last.playing || last.state == .ready || isOver { problem("a failure while it is \(last.state)") }
          if !last.paused { promise = (entry.at, last.positionMs) }
        case .failed:
          if last.state != .failed { problem("failed, and the snapshot says \(last.state)") }
          if hasFailed { problem("a second last word") }
          hasFailed = true
          promise = nil
        case .videoSize(let width, let height):
          if last.videoWidth != width || last.videoHeight != height { problem("a size before its snapshot") }
        default: break
        }
      }
    }
    if let promise { problems.append("no last word since \(promise.at)") }
    return problems
  }
}
