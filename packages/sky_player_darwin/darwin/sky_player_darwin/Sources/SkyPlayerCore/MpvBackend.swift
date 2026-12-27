import Foundation

/// The screen, the sound session and the system's controls, as far as a film on mpv needs them.
@MainActor
public protocol MpvStage: AnyObject {
  /// While its card shows, see `show`.
  var onPress: (@MainActor (SkyPress) -> Void)? { get set }
  func attach(to surface: (any PlayerSurface)?)
  /// The fit and the zoom are the screen's part.
  func apply(_ settings: SkySettings)
  /// `ready` once a film may begin: the sound session is ours. On the spot where it is already.
  func prepare(then ready: @escaping @MainActor () -> Void)
  func hidePicture(_ isHidden: Bool)
  /// As in `PlayerBackend`. Only asked while the picture isn't hidden. `size`: as the film shows it.
  func still(size: CGSize?) -> (any PictureStill)?
  /// On the system's controls, whose buttons work from then on. Nil takes both off, and it is done when this returns: a
  /// press must not count for two engines.
  func show(_ card: SkyCard?)
  /// Picture-in-picture, as in `PlayerBackendDelegate`.
  var onPip: (@MainActor (Bool) -> Void)? { get set }
  /// Answers exactly once.
  func enterPip(then answer: @escaping @MainActor (Bool) -> Void)
  func callPipOff()
  func closePip()
  /// How things stand, at each look, for the window's bar. Cheap where there is none.
  func follow(_ shown: SkySnapshot)
  /// The sound goes to another device over AirPlay. The picture never does.
  var playsElsewhere: Bool { get }
  /// Whether VideoToolbox decodes for mpv at all. In the simulator it doesn't.
  var hasHardwareDecoder: Bool { get }
  /// Whether seconds of sound wait in the system's queue, made for the speed that was. On a Mac mpv holds back.
  var queuesSound: Bool { get }
  /// Whether the device has a decoder of its own for a codec, by FFmpeg's name.
  func decodes(_ codec: String) -> Bool
  /// How high a picture gets on the largest screen, as `ScreenCover` counts it. Nil: nobody knows.
  var screenLines: Int? { get }
  /// How many pictures have come to the screen. It counts on from film to film. Nil: that isn't known.
  var picturesShown: Int? { get }
  /// mpv has let go of the screen and the sound. `done` once the session is free as well. `forNext`: somebody takes it
  /// over right away.
  func leave(forNext: Bool, then done: @escaping @MainActor () -> Void)
}

/// Plays on mpv: DASH, what is locked with a ClearKey, and what AetherEngine can't. One mpv serves for the life of the
/// app.
///
/// It runs on threads of its own, and nobody waits for it. So how things stand is what it has said last, and every look
/// begins by listening to all of that. The player hears of it only when the last word is taken in.
@MainActor
public final class MpvBackend: PlayerBackend {
  /// The properties that mpv has to tell of by itself. `isUrgent`: at once. The others change with every picture, and are
  /// there for whoever looks.
  public nonisolated static let watched: [(name: String, isUrgent: Bool)] = [
    ("pause", true), ("core-idle", true), ("paused-for-cache", true), ("seeking", true), ("eof-reached", true),
    ("seekable", true), ("track-list", true), ("sub-text/ass", true), ("secondary-sub-text/ass", true),
    ("hwdec-current", true), ("video-params/dw", true), ("video-params/dh", true), ("video-params/rotate", true),
    ("video-params/gamma", true), ("time-pos", false), ("duration", false), ("demuxer-cache-state", false),
    ("frame-drop-count", false), ("decoder-frame-drop-count", false),
  ]

  private enum Life {
    case empty
    /// `loadfile` is on its way. mpv still speaks of the film before.
    case asked
    case opening
    case loaded
    /// mpv has given it up, or the player knows that it is over.
    case over
  }

  /// The player's. It goes to `aim`.
  private struct Seek {
    let number: Int
    /// While the viewer drags, it waits until the one before has shown its picture.
    var isSent = false
  }

  /// What mpv is at.
  private struct Way {
    let number: Int
    /// When mpv took it. A picture that comes before it goes there is still one of the old place.
    var takenAt: Double?
    var isUnderWay = false
  }

  /// What a snapshot shows of the film. It stays when mpv has let go of it.
  private struct Numbers {
    var place = 0.0
    var length: Double?
    var bufferEnd: Double?
    var bufferStart: Double?
    var bytes = 0.0
    var isIdle = false
    var isSeekable = false
    var size: (width: Int, height: Int)?
  }

  /// A stop that isn't through.
  private struct Leaving {
    var forNext: Bool
    var dones: [@MainActor () -> Void]
    var limit: (any PlayerTimer)?
  }

  /// Answers exactly once. Nil: nobody has looked.
  public typealias ListLook = @MainActor (SkySource, @escaping @MainActor (HlsProbe.Answer?) -> Void) -> Void

  public weak var delegate: (any PlayerBackendDelegate)?
  private let talk: MpvTalk
  private let tracks: MpvFilmTracks
  private let stage: any MpvStage
  private let system: any PlayerSystem
  private let lists: ListLook

  // The load.
  private var life = Life.empty
  /// Each load and each stop raises it.
  private var number = 0
  private var source: SkySource?
  /// What `loadfile` calls it.
  private var film: Int64?
  private var budget: SkyBudget?
  /// When the system last said that memory is short.
  private var shortSince: Double?
  private var picks = SkyPicks()
  private var plan: MpvBufferPlan?
  private var breaks = MpvBreak()
  private var pictureIsUp = false
  /// Of a film that broke. mpv has taken its screen down since.
  private var lastPicture: (any PictureStill)?
  private var isLive = false
  /// What mpv calls the length is one, and not only how far it has read.
  private var lengthIsSure = false
  private var isUnsureOfItsLength: Bool { !lengthIsSure && growsAsItLoads }
  private var liveLook: (any PlayerTimer)?
  /// For a playlist without a last line. Nil: it may be a channel's, and one that stands still isn't over.
  private var listEnd: ListEnd?
  /// See `SkyReading.isAtItsListsEnd`.
  private var isPlayedOut = false
  private var endLook: (any PlayerTimer)?
  private var seek: Seek?
  private var way: Way?
  private var ways = 0
  /// When a new speed last sent mpv back to where it was, for the sound alone.
  private var soundSince: Double?
  private var isScrubbing = false
  /// While that goes on, seeks go to key frames. The last of them has to be made exactly in the end.
  private var isInexact = false
  private var rate = SkySettings().rate
  /// As the viewer and the app want it.
  private var settings = SkySettings()
  private var isInWindow = false
  /// Where the load began, or the last seek went.
  private var aim = 0.0
  private var numbers = Numbers()
  private var isAtEnd = false
  /// `cache-pause-wait` as it stands.
  private var wait = ""

  /// The player's wish. mpv's own `pause` comes a moment later, and would pass for a new one.
  private var wantsPlay = false
  /// As the film's own options have it.
  private var beginsPaused = false
  /// A step came last. mpv counts them, and pauses by itself behind the last one.
  private var hasStepped = false
  private var isOutOfSight = false
  /// Where the film stands while nobody can see it, and until it is back there. mpv goes by the sound then, and in a
  /// pause its place creeps on by all that the output still holds.
  private var rest: Double?
  /// Its first picture came while nobody could see it.
  private var owesPicture = false

  // mpv.
  /// The film it speaks of.
  private var current: Int64?
  private var isIdle = true
  private var hasDeadSound = false
  /// The number of the last `loadfile`, until mpv has taken it.
  private var asked: Int?
  /// As the stage begins.
  private var isHidden = true
  private var leaving: Leaving?
  /// For the player, once everything is taken in.
  private var news: [@MainActor (any PlayerBackendDelegate) -> Void] = []

  /// `subtitles` fetches the files beside a film, and `lists` looks at its playlist anew.
  public init(
    port: any MpvPort, stage: any MpvStage, subtitles: any SubtitleFetching, system: any PlayerSystem,
    lists: @escaping ListLook = { source, answer in Task { answer(await HlsProbe.look(at: source)) } }
  ) {
    self.lists = lists
    talk = MpvTalk(port, standing: MpvOptions.atTheStart(hardware: stage.hasHardwareDecoder))
    tracks = MpvFilmTracks(
      talk, store: subtitles, screen: { stage.screenLines }, decodes: { stage.decodes($0) })
    self.stage = stage
    self.system = system
    tracks.tell = { [weak self] in self?.pass(on: $0) }
    tracks.hasToldLate = { [weak self] in self?.tellAll() }
    stage.onPress = { [weak self] press in
      if let self, life != .empty { delegate?.backend(self, didPress: press) }
    }
    stage.onPip = { [weak self] isActive in
      guard let self else { return }
      isInWindow = isActive
      keepClear()
      delegate?.backend(self, didChangePip: isActive)
    }
    port.onNews = { [weak self] in
      guard let self else { return }
      listen()
      delegate?.backendDidChange(self)
    }
  }

  public func attach(to surface: (any PlayerSurface)?) { stage.attach(to: surface) }

  // MARK: - loads

  public func load(_ load: SkyLoad) {
    let left = leaving
    left?.limit?.cancel()
    begin(.asked, load)
    let (request, source) = (load.request, load.request.source)
    self.source = source
    wantsPlay = request.autoPlay
    beginsPaused = !request.autoPlay
    isLive = source.isLiveHint == true
    lengthIsSure = source.isLiveHint != nil
    listEnd = source.format == .hls && !isLive && load.isPlaced ? ListEnd(isKnownFilm: source.isKnownFilm) : nil
    aim = Double(request.startMs ?? 0) / 1000
    numbers.place = aim
    if isOutOfSight, !wantsPlay { rest = aim }
    breaks = MpvBreak(
      hasKeys: !source.clearKeys.isEmpty, isDash: source.format == .dash, isLocal: source.kind == .local,
      isTorrent: source.kind == .torrent)
    var allowed = request.budget
    // The film goes on in what `memoryIsShort` has left it.
    if load.hasPlayed, let budget { allowed.maxBytes = min(allowed.maxBytes, budget.maxBytes) }
    let plan = MpvBufferPlan(allowed, isDash: source.format == .dash, isLive: isLive)
    (budget, self.plan, wait, picks) = (allowed, plan, plan.startWait, load.picks)
    apply(load.settings)

    var options = MpvOptions(request, headers: RequestHeaders.fields(for: source)).values.merging(plan.options) { $1 }
    options.merge(MpvOptions.asking(for: source, hasPlayed: load.hasPlayed)) { $1 }
    let mine = number
    stage.prepare { [weak self] in
      if let self, mine == number { open(source.url, options) }
    }
    // The session stays. Whoever waited for it has gone on.
    for done in left?.dones ?? [] { done() }
  }

  /// It hears of it only where it opens the next film: it keeps its output for one with the same sound.
  public func soundIsLost() { hasDeadSound = true }

  private func open(_ url: URL, _ options: [String: String]) {
    isIdle = false
    if hasDeadSound { talk.send(["ao-reload"]) }
    hasDeadSound = false
    asked = talk.send(["loadfile", url.absoluteString, "replace", "-1"], options: options) { [self] error, film in
      self.film = film
      guard let error else { return beginsIfItIsOurs() }
      // The film before may still play.
      talk.send(["stop"])
      gaveUp(error)
    }
  }

  /// `forNext`: no difference to mpv.
  public func stop(forNext: Bool, then done: @escaping @MainActor () -> Void) {
    let dones = leaving?.dones ?? []
    leaving?.limit?.cancel()
    begin(.empty)
    budget = nil
    stage.show(nil)
    stage.closePip()
    // It may take its layers down now, and none may go while it shows.
    hidePicture(true)
    leaving = Leaving(forNext: forNext, dones: dones + [done])
    guard !isIdle else { return letGo() }
    talk.send(["stop"])
    // It says "idle" by itself, unless it had never begun the film.
    talk.ask("idle-active") { [self] in if talk.isOn("idle-active") { letGo() } }
    leaving?.limit = system.after(1) { [weak self] in self?.letGo() }
  }

  /// Nothing of what was under way counts any more.
  private func begin(_ life: Life, _ load: SkyLoad? = nil) {
    number += 1
    self.life = life
    (source, film, leaving, seek) = (nil, nil, nil, nil)
    (way, isScrubbing, isInexact) = (nil, false, false)
    (rest, hasStepped, shortSince, soundSince) = (nil, false, nil, nil)
    talk.forget()
    news = []
    tracks.begin(load)
    liveLook?.cancel()
    endLook?.cancel()
    pictureIsUp = false
    lastPicture = nil
    owesPicture = false
    isAtEnd = false
    numbers = Numbers()
  }

  private func letGo() {
    guard let leaving else { return }
    leaving.limit?.cancel()
    self.leaving = nil
    stage.leave(forNext: leaving.forNext) { for done in leaving.dones { done() } }
  }

  // MARK: - what the player asks for

  public func play() { wish(toPlay: true) }

  /// Also where mpv has nothing any more, or is given up for its silence: it may find its server again.
  public func pause() { wish(toPlay: false) }

  private func wish(toPlay: Bool) {
    wantsPlay = toPlay
    if toPlay, isOutOfSight { rest = nil }
    // Else it would still pause behind the step.
    if toPlay, hasStepped { talk.set("pause", to: "yes") }
    hasStepped = false
    talk.set("pause", to: toPlay ? "no" : "yes")
  }

  public func seek(toMs position: Int64, keyframe: Bool, number: Int) {
    // What mpv has said until now is about the old place.
    listen()
    guard life == .loaded else { return tell { $0.backend($1, didEndSeek: number) } }
    if let seek { tell { $0.backend($1, didEndSeek: seek.number) } }
    seek = Seek(number: number)
    soundSince = nil
    aim = max(Double(position) / 1000, 0)
    // At the very end HLS never lands.
    if let length = numbers.length, !isLive, !isUnsureOfItsLength { aim = min(aim, max(length - 0.1, 0)) }
    if rest != nil { rest = aim }
    breaks.seek(to: aim)
    noticeEnd()
    if let plan { waitForData(plan.startWait) }
    isInexact = isScrubbing
    // Whoever drags sees one picture after another, and not only the last one.
    if !isScrubbing || way == nil { go(keyframe: keyframe || isScrubbing) }
    tellAll()
  }

  /// Goes to `aim`, whatever mpv is at.
  private func go(keyframe: Bool) {
    ways += 1
    let mine = ways
    way = Way(number: mine)
    seek?.isSent = true
    go(to: aim, keyframe: keyframe) { [self] error in
      guard way?.number == mine else { return }
      if error == nil { way?.takenAt = system.now } else { hasLanded() }
    }
  }

  /// mpv is through with a seek, or won't make it.
  private func hasLanded() {
    way = nil
    if !isOutOfSight || wantsPlay { rest = nil }
    if seek?.isSent == false { go(keyframe: isScrubbing) } else { seekIsOver() }
  }

  public func setScrubbing(_ active: Bool) {
    isScrubbing = active
    guard !active, isInexact else { return }
    isInexact = false
    if life == .loaded, !isAtEnd { go(keyframe: false) }
  }

  /// mpv plays or goes back for that one picture, and stands again.
  public func frameStep(backward: Bool) {
    guard life == .loaded else { return }
    if wantsPlay { pause() }
    hasStepped = true
    talk.send([backward ? "frame-back-step" : "frame-step"])
  }

  /// All that is loaded lies in memory here. The system asks for some of it back, or ends the app: half has to do for
  /// the rest of this film.
  public func memoryIsShort() {
    guard let source, var budget, life == .opening || life == .loaded else { return }
    // Words that come together are one.
    if let shortSince, system.now - shortSince < 5 { return }
    shortSince = system.now
    let half = max(budget.maxBytes / 2, MpvBufferPlan.leastBytes)
    guard half < budget.maxBytes else { return }
    budget.maxBytes = half
    self.budget = budget
    let plan = MpvBufferPlan(budget, isDash: source.format == .dash, isLive: isLive)
    for name in ["demuxer-max-back-bytes", "demuxer-max-bytes"] {
      if let value = plan.options[name] { talk.set(name, to: value) }
    }
  }

  public func setOutOfSight(_ isOutOfSight: Bool) {
    let hadNoPicture = tracks.hasNoPicture
    self.isOutOfSight = isOutOfSight
    if isOutOfSight, !wantsPlay { rest = way == nil ? numbers.place : aim }
    tracks.isOutOfSight = isOutOfSight
    if !isOutOfSight { comesBack(hadNoPicture) }
    tellAll()
  }

  /// The picture would begin where the sound has crept to.
  private func comesBack(_ hadNoPicture: Bool) {
    guard let rest, hadNoPicture, life == .loaded, !isLive, !isAtEnd else {
      self.rest = nil
      return
    }
    aim = rest
    go(keyframe: false)
  }

  /// Behind a stop the player may still have a word: that its window has closed. Nobody would take that card off again.
  public func show(_ card: SkyCard) {
    if life != .empty { stage.show(card) }
  }

  private func go(to place: Double, keyframe: Bool = false, then answer: @escaping @MainActor (Int?) -> Void = { _ in })
  {
    let way = keyframe ? "absolute+keyframes" : "absolute+exact"
    talk.send(["seek", String(format: "%.3f", place), way]) { error, _ in answer(error) }
  }

  /// mpv doesn't move in a live stream.
  public func seekToLiveEdge(number: Int) { tell { $0.backend($1, didEndSeek: number) } }

  public func apply(_ settings: SkySettings) {
    let isLate = life == .loaded && settings.rate != rate && stage.queuesSound
    rate = settings.rate
    // Behind the change mpv says a wrong place.
    if isLate { listen() }
    stage.apply(settings)
    self.settings = settings
    for setting in MpvOptions.settings(settings, hardware: stage.hasHardwareDecoder, inWindow: isInWindow) {
      talk.keep(setting.name, at: setting.value)
    }
    tracks.apply(settings)
    if isLate { throwSoundAway() }
    tellAll()
  }

  private func keepClear() {
    for setting in MpvOptions.room(settings, inWindow: isInWindow) { talk.keep(setting.name, at: setting.value) }
  }

  /// mpv counts the sound that waits at the new speed: its place would be wrong and the picture would stand until all of
  /// it is through. A seek to where it is, or is going, empties the queue.
  private func throwSoundAway() {
    guard life == .loaded, pictureIsUp, !isAtEnd, !isLive, numbers.isSeekable else { return }
    let isOnItsWay = way != nil
    if !isOnItsWay {
      aim = rest ?? numbers.place
      soundSince = system.now
    }
    go(keyframe: isOnItsWay && isScrubbing)
  }

  /// A seek alone finds all but the new track in what mpv holds, and goes without that one. So it lets go of it first, and
  /// then goes to where the film was, or is going.
  private func fetchTracks(at place: Double) {
    guard life == .loaded, !isLive, !isAtEnd, numbers.isSeekable else { return }
    let isOnItsWay = way != nil
    if !isOnItsWay { aim = rest ?? place }
    // Until it goes there mpv says where the seek before went.
    rest = aim
    talk.send(["drop-buffers"])
    go(keyframe: isOnItsWay && isScrubbing)
  }

  public func selectTrack(_ type: SkyTrackType, id: String) {
    listen()
    tracks.select(type, id: id)
    tellAll()
  }

  public func selectSecondarySubtitle(id: String?) {
    listen()
    tracks.selectSecond(id: id)
    tellAll()
  }

  public func addSubtitle(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) {
    tracks.add(subtitle, then: answer)
    tellAll()
  }

  // MARK: - what mpv says

  private func listen() {
    for word in talk.listen() { hear(word) }
    if life == .loaded {
      read()
      tracks.look()
    }
    tellAll()
  }

  private func hear(_ word: MpvWord) {
    let isOurs = film != nil && film == current
    switch word {
    case .answered(let number, let error, let film):
      if number == asked { asked = nil }
      talk.answered(number, error: error, film: film)
    case .started(let film):
      current = film
      isIdle = false
      beginsIfItIsOurs()
    case .loaded:
      // Its values come a moment later than this word, but not later than an answer.
      guard isOurs, life == .opening else { break }
      talk.ask("seekable") {}
      tracks.open(with: picks) { [self] in isLoaded() }
    case .seeks:
      if isOurs, way?.takenAt != nil { way?.isUnderWay = true }
    case .shows:
      if isOurs {
        breaks.lands()
        shows()
      }
    case .ended(let film, let error):
      current = nil
      // It may have been a list, and mpv would go on with what stands in it. A film that is on its way has taken the
      // list's place, and would be stopped with it.
      if error != nil, asked == nil, self.film == nil || self.film == film { talk.send(["stop"]) }
      if film == self.film { gaveUp(error) }
    case .waits:
      // Whoever's film it was: mpv stands until it gets its answer.
      if pictureIsUp { losesPicture() }
      hidePicture(true)
      talk.goOn()
    case .idle:
      // Else that was about the film before: the new one is still to come.
      guard asked == nil else { break }
      isIdle = true
      letGo()
    case .line(let prefix, let level, let text, let bufferEnd):
      guard isOurs || film != nil && life == .over else { return }
      breaks.line(
        prefix: prefix, level: level, text: text, bufferEnd: bufferEnd ?? aim, isGuess: bufferEnd == nil,
        now: system.now)
    }
  }

  /// Our film has broken off: behind a stop, and once the next one loads, no picture of it is up. mpv says why when it
  /// has taken its screen down, which takes it a quarter of a second.
  private func losesPicture() {
    lastPicture = still()
    pictureIsUp = false
    if let lastPicture { delegate?.backend(self, losesPicture: lastPicture) }
  }

  private func beginsIfItIsOurs() {
    guard life == .asked, let film, film == current else { return }
    life = .opening
    breaks.loadBegan(at: aim)
    // From here on its own options stand, and what was wished in the meantime is lost.
    if wantsPlay == beginsPaused { wish(toPlay: wantsPlay) }
  }

  private func isLoaded() {
    guard life == .opening else { return }
    life = .loaded
    read()
    if comesOnlyFromItsStart, BeginningWatch.isMissed(aim) {
      isOver()
      return tell { $0.backend($1, didFail: FailureMapper.wholeFileOnly) }
    }
    tell { $0.backendDidLoad($1) }
  }

  /// The server sends the film only from its start, and mpv plays it from there. Of a playlist it says the same where
  /// that still grows.
  private var comesOnlyFromItsStart: Bool {
    !isLive && source?.format == .progressive && talk.values["seekable"]?.flag == false
  }

  private func shows() {
    if !pictureIsUp {
      pictureIsUp = true
      if isOutOfSight { owesPicture = true } else { hidePicture(false) }
      if source?.isLiveHint == nil { lookWhetherItIsLive { [self] in lookAgain() } }
    }
    if way?.isUnderWay == true { hasLanded() }
  }

  /// mpv has let go of the film. Whether that was its end, only `look` can say.
  private func gaveUp(_ error: Int?) {
    guard life != .over else { return }
    life = .over
    breaks.ended(error: error, now: system.now)
  }

  private func seekIsOver() {
    way = nil
    if let seek { tell { $0.backend($1, didEndSeek: seek.number) } }
    seek = nil
    noticeEnd()
  }

  /// Takes in how the film stands.
  private func read() {
    let place = talk.values["time-pos"]?.number
    if isOutOfSight, !wantsPlay, rest == nil { rest = way == nil ? place : aim }
    if let place = rest ?? place { numbers.place = place }
    if let length = talk.values["duration"]?.number { numbers.length = length > 0 ? length : nil }
    let cache = talk.values["demuxer-cache-state"]
    numbers.bufferEnd = cache?["cache-end"]?.number
    breaks.hears(
      clock: numbers.place, length: isLive || isUnsureOfItsLength ? nil : numbers.length, bufferEnd: numbers.bufferEnd,
      pictures: talk.pictures, readerSeeks: cache?["debug-low-level-seeks"]?.number)
    numbers.isSeekable = talk.isOn("seekable")
    numbers.bufferStart = cache?["seekable-ranges"]?.list?.compactMap { piece in
      guard let start = piece["start"]?.number, let end = piece["end"]?.number else { return nil }
      return start <= numbers.place && end >= numbers.place ? start : nil
    }.min()
    // The first of the two counts whatever came. The other one, of an older mpv, what it holds.
    numbers.bytes = (cache?["raw-input-bytes"] ?? cache?["total-bytes"])?.number ?? numbers.bytes
    numbers.isIdle = cache?["idle"]?.flag ?? false
    if let width = whole("video-params/dw"), let height = whole("video-params/dh") {
      let isTurned = (whole("video-params/rotate") ?? 0) % 180 != 0
      numbers.size = isTurned ? (height, width) : (width, height)
      if owesPicture, !isOutOfSight {
        owesPicture = false
        hidePicture(false)
      }
    }
    noticeEnd()
    if let plan, phase == .playing, pictureIsUp { waitForData(plan.stallWait) }
  }

  private func whole(_ property: String) -> Int? { talk.values[property]?.number.flatMap(Int.init(exactly:)) }

  /// At the end mpv keeps the film, with its last picture. A seek takes it on from there.
  private func noticeEnd() {
    guard life == .loaded else { return }
    let isAtEnd = talk.isOn("eof-reached") && seek == nil
    guard isAtEnd != self.isAtEnd else { return }
    self.isAtEnd = isAtEnd
    guard isAtEnd else { return breaks.goesOn() }
    breaks.ended(now: system.now)
    endLook = system.after(0.25) { [weak self] in
      if let self { delegate?.backendWantsLook(self) }
    }
  }

  private func waitForData(_ seconds: String) {
    guard wait != seconds else { return }
    wait = seconds
    talk.set("cache-pause-wait", to: seconds)
  }

  // MARK: live

  /// mpv says of no stream that it is live. But there the length is the end of what is loaded, for longer than it takes a
  /// film's last piece to come.
  private func lookWhetherItIsLive(then answer: @escaping @MainActor () -> Void) {
    // Of one moment: by themselves they come at different times.
    talk.ask("demuxer-cache-state") {}
    talk.ask("file-format") {}
    talk.ask("duration") { [self] in
      if growsAsItLoads { answer() } else { lengthIsSure = true }
    }
  }

  /// Its length is the end of what is loaded, and more is to come.
  private var growsAsItLoads: Bool {
    let cache = talk.values["demuxer-cache-state"]
    guard cache?["eof"]?.flag == false, let end = cache?["cache-end"]?.number,
      let length = talk.values["duration"]?.number
    else { return false }
    return length - end < 0.5
  }

  /// Hardly anybody sends a channel in such a one, and a film ends: as a channel it would be opened anew there.
  private var isInAFilmsContainer: Bool {
    guard source?.format == .progressive, let name = talk.values["file-format"]?.text else { return false }
    return ["mkv", "matroska", "mov,", "avi"].contains(where: name.contains)
  }

  private func lookAgain() {
    liveLook = system.after(0.3) { [weak self] in
      self?.lookWhetherItIsLive { [weak self] in self?.isFoundToBeLive() }
    }
  }

  private func isFoundToBeLive() {
    guard let source, let budget, !isLive, !isInAFilmsContainer else { return }
    isLive = true
    tracks.isLive = true
    let plan = MpvBufferPlan(budget, isDash: source.format == .dash, isLive: true)
    self.plan = plan
    for (name, value) in plan.options.sorted(by: { $0.key < $1.key }) { talk.set(name, to: value) }
    wait = plan.startWait
  }

  // MARK: - how things stand

  /// It is over in a moment, and nobody has asked for it. Whoever hears of a wait takes the speed back: a watch party
  /// would never come into step.
  private var isOnlyForSound: Bool { soundSince.map { system.now - $0 < 1 } ?? false }

  private var phase: StateMapper.Phase {
    switch life {
    case .empty: return .idle
    case .asked, .opening: return .loading
    case .over: return .rebuffering
    case .loaded:
      // Both words count for a pause: until mpv has heard of a `play` it stands, and doesn't wait for data.
      return StateMapper.phase(
        .init(
          isLoaded: true, isSeeking: talk.isOn("seeking") && !isOnlyForSound,
          isWaitingForData: talk.isOn("paused-for-cache"), isPaused: !wantsPlay || talk.isOn("pause"),
          isCoreIdle: talk.isOn("core-idle") && !isAtEnd && !isOnlyForSound))
    }
  }

  public func reading() -> BackendReading {
    listen()
    let said = breaks.trusted(numbers.place, hasBuffer: numbers.bufferEnd != nil)
    let place = said == numbers.place ? placeByNow : said
    let snapshot = SkySnapshot(
      paused: !wantsPlay, positionMs: Int64(milliseconds: place),
      durationMs: isLive || isUnsureOfItsLength ? 0 : Int64(milliseconds: numbers.length ?? 0),
      bufferedMs: Int64(milliseconds: numbers.bufferEnd ?? said), isSeekable: numbers.isSeekable && !isLive,
      isLive: isLive, route: .mpv, videoWidth: numbers.size?.width, videoHeight: numbers.size?.height,
      bufferedFromMs: numbers.bufferStart.map { Int64(milliseconds: $0) })
    var reading = BackendReading(
      snapshot: snapshot, phase: phase, pictureIsUp: pictureIsUp, bytes: Int64(numbers.bytes),
      readerIsIdle: numbers.isIdle, hasPlaylist: source.map { $0.format != .progressive } ?? false)
    reading.aheadMs = snapshot.positionMs - Int64(milliseconds: said)
    // Of DASH the manifest says it. Of all else mpv knows as little, and `lookWhetherItIsLive` finds a film as well that
    // comes without a size.
    if source?.format != .dash {
      reading.doubt = LiveProof.Doubt(
        end: numbers.isIdle ? nil : numbers.bufferEnd, segment: listEnd?.segment, isListed: source?.format == .hls)
    }
    if listEnd?.isChannel == true { reading.doubt = nil }
    if reading.doubt != nil, isLive || isUnsureOfItsLength, let start = numbers.bufferStart, let end = numbers.bufferEnd,
      end - Self.leastAhead > start
    {
      reading.held = start...end - Self.leastAhead
    }
    return reading
  }

  /// Where no picture comes out the sound goes on, and mpv says the place of its last picture until the next one. A
  /// report counts from now, so the viewer's bar would go back. See `MpvMailbox`.
  private var placeByNow: Double {
    let place = numbers.place
    guard phase == .playing, pictureIsUp, way == nil, rest == nil, !isAtEnd else { return place }
    let now = place + min(talk.age, Self.latest) * rate
    return max(place, min(now, numbers.length ?? now, numbers.bufferEnd ?? now))
  }

  /// The main thread is never busy for longer. If mpv is silent for longer, it stands.
  private static let latest = 2.0

  /// So many seconds stay to be played behind the last place in `held`.
  private static let leastAhead = 3.0

  public func enterPictureInPicture(then answer: @escaping @MainActor (Bool) -> Void) { stage.enterPip(then: answer) }
  public func callPictureInPictureOff() { stage.callPipOff() }

  public func look(at reading: SkyReading, now: Double) {
    stage.follow(reading.shown)
    listen()
    // It says yes to a seek that it can't make, and nothing comes of it.
    if let way, !way.isUnderWay, let since = way.takenAt, now - since >= 1 { hasLanded() }
    lookAtItsList(reading, now)
    if life != .empty {
      switch breaks.look(at: reading, now: now) {
      case .nothing: break
      case .skip(let place): if way == nil { go(to: place) }
      case .failed(let finding):
        isOver()
        tell { $0.backend($1, didFail: finding) }
      case .over(let place, let why):
        isOver()
        tell { $0.backend($1, didEndAt: place, why: why) }
      }
    }
    tellAll()
  }

  /// mpv takes a playlist without a last line for a channel's, and never calls its end one.
  private func lookAtItsList(_ reading: SkyReading, _ now: Double) {
    isPlayedOut = reading.isAtItsListsEnd
    let isInDoubt = life == .loaded && reading.isUnfinished
    let end = numbers.isIdle ? nil : numbers.bufferEnd
    if isInDoubt, reading.wantsPlay, reading.hasNetwork, let source,
      listEnd?.look(end: end, isPlayedOut: isPlayedOut, now: now) == true
    {
      let mine = number
      lists(source) { [weak self] answer in if let self, mine == number { hasLooked(answer) } }
    }
    breaks.waitsForItsList = isInDoubt && listEnd?.isWaiting == true
  }

  private func hasLooked(_ answer: HlsProbe.Answer?) {
    // mpv seemed to know its length, and that was only how far it had read.
    if life == .loaded, answer?.isLive == true { isFoundToBeLive() }
    guard life == .loaded,
      let step = listEnd?.answered(answer, isPlayedOut: isPlayedOut, now: system.now), step != .nothing
    else { return }
    let place = numbers.place
    isOver()
    if case .failed(let finding) = step {
      tell { $0.backend($1, didFail: finding) }
    } else {
      tell { $0.backend($1, didEndAt: place, why: nil) }
    }
    // Only a look brings that out.
    delegate?.backendWantsLook(self)
  }

  /// Nothing runs on behind the last picture.
  private func isOver() {
    life = .over
    if film != nil, film == current { talk.set("pause", to: "yes") }
  }

  // MARK: - small things

  public func still() -> (any PictureStill)? {
    isHidden ? lastPicture : stage.still(size: numbers.size.map { CGSize(width: $0.width, height: $0.height) })
  }

  private func hidePicture(_ isHidden: Bool) {
    guard isHidden != self.isHidden else { return }
    self.isHidden = isHidden
    stage.hidePicture(isHidden)
  }

  private func tell(_ word: @escaping @MainActor (any PlayerBackendDelegate, MpvBackend) -> Void) {
    news.append { [unowned self] in word($0, self) }
  }

  private func pass(on news: MpvFilmTracks.News) {
    switch news {
    case .tracks(let tracks): tell { $0.backend($1, didListTracks: tracks) }
    case .cues(let cues, let second): tell { $0.backend($1, didShowCues: cues, second: second) }
    case .decoder(let name, let type, let isHardware):
      tell { $0.backend($1, didSelectDecoder: name, for: type, isHardware: isHardware) }
    case .unplayable:
      guard life != .over else { break }
      isOver()
      tell { $0.backend($1, didFail: FailureMapper.mpv(-16, missesDecoder: true)) }
    case .farOff(let place): fetchTracks(at: place)
    case .answer(let isTaken, let answer): tell { _, _ in answer(isTaken) }
    }
  }

  /// What the player does about one of them may take back the others: a new load does.
  private func tellAll() {
    while !news.isEmpty {
      let word = news.removeFirst()
      if let delegate { word(delegate) }
    }
  }

  public func stats() -> SkyStats {
    // These change with every picture, so mpv says them only when somebody looks. They are there for the next look.
    if life == .loaded { for name in MpvStats.asked { talk.ask(name) {} } }
    var stats = MpvStats.read(talk.values, decoders: tracks.decoders, picturesShown: stage.picturesShown)
    if stage.playsElsewhere { stats.extra["airPlay"] = "sound" }
    return stats
  }

  // MARK: - not here

  /// What mpv reads ahead belongs to the film that plays.
  public func preload(_ source: SkySource, budget: SkyBudget) {}

  /// The pictures on the seek bar are Task 17's.
  public func seekPreview(atMs position: Int64, maxWidth: Int, then answer: @escaping @MainActor (Data?) -> Void) {
    answer(nil)
  }
}
