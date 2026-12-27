import AVFoundation
@_spi(Diagnostics) import AetherEngine
import Combine
import SkyPlayerCore

#if canImport(UIKit)
  import UIKit
#endif

/// Plays on AetherEngine: files on a server or on this device, and HLS. It holds the engine, the number of the load,
/// the wish to play, and the seeks. Everything else belongs to one of its `parts`.
///
/// The engine publishes a change before its properties have it, and often several in one breath. So nothing is acted on
/// there: one look on the next turn of the main queue sees them all, and it is the only place where the player hears of
/// them.
@MainActor
final class AetherBackend: PlayerBackend {
  private enum Stage {
    case empty
    /// Our load is on its way. All that the engine says is still about what was there before.
    case asked
    /// The engine opens the source.
    case loading
    case loaded
  }

  weak var delegate: (any PlayerBackendDelegate)?
  let engine: AetherEngine
  private(set) lazy var tracks = AetherTracks(self)
  private(set) lazy var live = AetherLive(self)
  private(set) lazy var hls = AetherHls(self)
  private(set) lazy var numbers = AetherStats(self)
  private lazy var buffer = AetherBuffer(self)
  private(set) lazy var gap = AetherGap(self)
  private lazy var card = AetherCard(self)
  private lazy var outside = AetherOutside(self)
  private lazy var pictures = AetherPictures(self)
  private lazy var lastWord = AetherLastWord(self)
  private lazy var refused = AetherRefusal(self)
  private lazy var server = AetherServer(self)
  private lazy var skips = AetherSkips(self)
  private var parts: [any AetherPart] {
    [tracks, live, hls, numbers, buffer, card, outside, pictures, lastWord, refused, server, skips]
  }
  private let next = AetherPreload()

  private(set) var settings = SkySettings()
  private var options = LoadOptions()
  /// Nil where nobody may take the source for a channel.
  private var channelBudget: SkyBudget?
  /// Somebody has said where in it to begin, at 0:00 too, or its title is a known film. Nobody does that with a channel.
  private var isAskedForAsAFilm = false
  /// What the engine has worked into the film.
  private var built = AetherBuild(SkySettings(), on: .thisOne)
  /// Counts the changes of a setting that means a new `built`. A slider says many on its way.
  private var changes = 0
  /// The last of them has rested for a moment.
  private var isChangeDue = false
  private var areFontsDue = false
  private var late = LateClock()
  private var stage = Stage.empty
  /// Each load and each stop raises it. Whatever comes back later compares it first.
  private(set) var number = 0
  /// How often a source was opened another way. What the way before it still says is over.
  private var ways = 0
  /// For all players of the app: what one has learnt of a server the next one needn't.
  private static var oneRequest = OneRequest()
  /// Of this load, as the app has it.
  private(set) var source: SkySource?
  /// How it would be opened if nothing were known of its server.
  private var planned = LoadOptions()
  /// When the engine was last asked to open it.
  private var askedAt = 0.0
  /// The server hasn't answered yet. What the engine says later is about other readers: for subtitles, or behind a lost
  /// line.
  private var awaitsAnswer = false
  /// And nothing has come yet of the film that opens, not even a refusal.
  private var isSilent = false
  /// It is asked for once behind bytes that were there already.
  private var isOnTrust = false
  private var trust = TrustWatch()
  /// How it is asked for, and through what.
  private var way = OneRequest.Way()
  private var relay: FilmRelay?
  private var line = SilentLine()
  /// The `number` that opens the film again because the engine's line has fallen silent. Its server may count that line
  /// a while longer.
  private var afterALine: Int?
  /// In bytes, by that answer.
  private(set) var size: Int64?
  /// Where this load begins, until the engine says so too: a film that replaces another in a pause stands there, and
  /// the engine says 0:00 until it plays.
  private var start: Double?
  /// The length as the file says it. In a pause the engine may have its own only a second later.
  private var probedLength = 0.0
  /// The engine has failed or ended, and has nothing more to say about this load.
  private(set) var isOver = false
  private var isRebuilding = false
  private var held = HeldPlayer()
  private var firstPicture = FirstPicture()
  /// Only for a film from a server without ranges that AVPlayer plays.
  private var beginning: BeginningWatch? {
    // Behind a film that was still on its way there, the picture stays hidden until the next one is there.
    didSet { if beginning != nil { frame.isClear = !isAtItsBeginning } }
  }

  private(set) var wantsPlay = false
  /// `play` came while a seek away from the last picture was on its way.
  private var owesPlay = false
  private var pauses = PauseWatch()
  private var isAskedAgain = false

  private var seeks = SeekLedger()
  private var endedSeeks: [Int] = []
  /// Counts the player's seeks. What an older one brings doesn't count.
  private var goes = 0
  /// The software route's.
  private var loose = LooseClock()
  private var madeUp = MadeUpRanges()
  private var asking = AskingLoop()
  /// The others'.
  private var ticks = TickClock()
  /// AVPlayer's own clock. To read it asks nobody, and never waits. Nil until the film plays.
  private var timebase: CMTimebase?

  private var cutFile = CutFile()
  /// Where this source last moved, in seconds. It outlives a load.
  private var lastMoved: Double?
  /// FFmpeg's name for the format of this load's file. The engine still has the last film's while it opens the next.
  private var fileFormat: String?
  private(set) var url: URL?
  /// The engine's reader waited for its source, the last time it wasn't an error.
  private var sourceIsAway = false
  private var isLookDue = false
  private var isItemNew = false
  private var sinks: Set<AnyCancellable> = []

  private let log = AetherLogGuard()
  /// The engine puts its layers in here.
  private lazy var view = AetherPlayerView()
  /// Around it, for the container, which shows and hides what it is given. Whether `view` may show is ours to say.
  private lazy var frame = PictureFrame(around: view)
  private weak var container: PlayerContainerView?

  init(_ engine: AetherEngine) {
    self.engine = engine
    listen()
    AetherHost.shared.onLine = { [weak self] line in
      // What still comes then is about the film before.
      if let self, stage != .asked { cutFile.hear(line) }
    }
    AetherHost.shared.onMadeUpRanges = { [weak self] in
      // The film before may still say something while the engine turns to this one, which has no format until then.
      if let self, stage != .asked, fileFormat != nil { madeUp.isFoundOut() }
    }
    AetherHost.shared.onRequest = { [weak self] in
      if let self, stage != .asked { madeUp.asks(compares: $0) }
    }
    AetherHost.shared.onWord = { [weak self] in self?.isSilent = false }
    AetherHost.shared.onEnd = { [weak self] in self?.hearsOfTheEnd() }
    AetherHost.shared.onAnswer = { [weak self] in self?.hears($0, size: $1) }
    AetherHost.shared.onAsking = { [weak self] in self?.hears($0) }
  }

  // MARK: - loads

  func load(_ load: SkyLoad) {
    let isFirst = stage == .empty
    if isOnTrust, let url, load.hasPlayed, url == load.request.source.url {
      Self.oneRequest.beginsAnew(url, after: numbers.fetched, now: now)
    }
    begin(.asked)
    let mine = number
    wantsPlay = load.request.autoPlay
    log.hide(load.request.source, and: load.picks.added)
    apply(load.settings)
    let plan = AetherLoadPlan(load, on: .thisOne)
    channelBudget = load.request.source.isLiveHint == false ? nil : load.request.budget
    // The place of a later load is only where the picture was.
    if !load.hasPlayed {
      let isOne = load.request.startMs != nil || load.request.source.isKnownFilm
      isAskedForAsAFilm = isOne && load.request.source.isLiveHint != true
    }
    options = LoadOptions(plan)
    for part in parts { part.willLoad(load, &options) }
    planned = options

    if isFirst { engine.prepareForItemReplacement() } else { makesRoom() }
    // A film's place says nothing in what has turned out to be a channel.
    let (url, start) = (load.request.source.url, load.hasPlayed && live.isChannel ? nil : plan.start)
    if url != self.url { lastMoved = nil }
    (self.url, self.start, source) = (url, start, load.request.source)
    madeUp = MadeUpRanges(at: start)
    next.isUsed(by: url)
    Task { [weak self] in await self?.open(url, at: start, mine) }
  }

  /// The engine is about to open something else in the place of what it has.
  ///
  /// The old sound would play on until that is there. In the background the system lets nobody start who has stopped, so
  /// there it does play on.
  private func makesRoom() {
    if !isAway { engine.pause() }
    engine.prepareForItemReplacement()
  }

  /// Never cancel the `Task` this runs in: the engine would end the whole session, and picture-in-picture with it. A
  /// newer load or a stop ends the engine's `load` by itself, with a `CancellationError`.
  private func open(_ url: URL, at start: Double?, _ mine: Int) async {
    guard mine == number else { return }
    // Until the engine is asked, all that it says is about the film before.
    await hls.looksAhead()
    guard mine == number else { return }
    if let refusal = hls.refusal {
      // First on which route, for what comes of it.
      delegate?.backendDidChange(self)
      guard mine == number else { return }
      stage = .loading
      return fail(refusal)
    }
    stage = .loading
    card.name()
    // A setting may have come right behind the `open`.
    built = AetherBuild(settings, on: .thisOne)
    options.take(built)
    let address = hls.address(&options)
    let before = relay
    way = address == nil ? wayOfAsking : OneRequest.Way()
    relay = way.isRelayed ? next.relay(to: url) ?? Self.relay(to: url, isAfterOne: afterALine == mine) : nil
    // Without one the engine goes through a proxy only where it asks in parts.
    if way.isRelayed, relay == nil { way = OneRequest.Way() }
    let isOnce = way.isOnce
    options.heldSourceConnection = isOnce
    options.sourceOpenPolicy =
      isOnce ? SourceOpenPolicy(firstByteTimeout: OneRequest.patience) : planned.sourceOpenPolicy
    // The engine would read the fonts before the first picture then: see `MatroskaFonts`.
    options.skipsContainerAttachments = isOnce || planned.skipsContainerAttachments
    askedAt = now
    let isBegun = next.has(url, relayed: way.isRelayed)
    (awaitsAnswer, isOnTrust, size) = (!isBegun, isOnce && isBegun, nil)
    isSilent = awaitsAnswer
    (trust, line) = (TrustWatch(), SilentLine())
    let url = address ?? relay?.address ?? url
    log.hide(url)
    looksForThePart(of: url, isTheFilms: address == nil && relay == nil)
    await attempt(mine) { [weak self, engine, options, sound = tracks.firstSound] in
      let probe = try await engine.load(
        url: url, startPosition: start, options: options, audioSourceStreamIndex: sound)
      await self?.hls.knowsItsItem()
      await self?.beginsWhereItShould(start, mine)
      return { backend in backend.isOpen(probe) }
    }
    // The film before may have played on until now.
    if before !== relay { before?.stop() }
  }

  /// Whether the engine keeps what it loads of this film for the next time, and may have kept some of the last. See
  /// `LastFilm`. It doesn't know an address of ours again. A torrent isn't asked about once it is closed: that would
  /// begin it anew.
  private func looksForThePart(of url: URL, isTheFilms: Bool) {
    options.retainsSessionCacheAfterStop = isTheFilms && source?.kind == .remote && !options.isLive
    guard options.retainsSessionCacheAfterStop else { return LastFilm.ofThisApp.forget() }
    let room = LastFilm.ofThisApp.opens(url, headers: options.httpHeaders, room: LastFilm.Room(options))
    (options.sessionCacheByteBudget, options.forwardBufferSegments) = (room.bytes, room.segments)
  }

  /// Opened at its last picture, or behind it where this copy is shorter than the one before, a film would be over
  /// before anybody has seen it. `start`: where it was to begin.
  private func beginsWhereItShould(_ start: Double?, _ mine: Int) async {
    guard mine == number else { return }
    if engine.isLive { return await live.begins(at: start) }
    guard PauseWatch.isAtTheEnd(engine.currentTime, of: ownLength) else { return }
    self.start = nil
    await engine.seek(to: max(ownLength - 3, 0), exact: false)
  }

  /// `work` opens a source, and says what comes after it. Nothing does if the source is opened another way meanwhile.
  private func attempt(_ mine: Int, _ work: () async throws -> (AetherBackend) -> Void) async {
    let way = ways
    do {
      let next = try await work()
      if mine == number, way == ways, !isOver { next(self) }
    } catch is CancellationError {
    } catch {
      if mine == number, way == ways { fail(error) }
    }
  }

  private var wayOfAsking: OneRequest.Way {
    guard let source, hls.plan == nil, !options.isLive else { return OneRequest.Way() }
    return way(for: source, isBegun: next.has(source.url, relayed: false))
  }

  private func way(for source: SkySource, isBegun: Bool = false) -> OneRequest.Way {
    var hasProxy = SystemProxy.liesBefore(source.url)
    #if DEBUG
      hasProxy = hasProxy || Self.relaysAll
    #endif
    return Self.oneRequest.way(for: source, hasProxy: hasProxy, isBegun: isBegun, now: now)
  }

  #if DEBUG
    /// For the device tests: as if a proxy lay before every server.
    static var relaysAll = false
  #endif

  private static func relay(to film: URL, isAfterOne: Bool = false) -> FilmRelay? {
    FilmRelay(
      to: film, isAfterOne: isAfterOne,
      onSilence: { DispatchQueue.main.async { MainActor.assumeIsolated { isSilent(film) } } },
      // The engine hears of it later, by a refusal: see `isWorthTheOtherWay`.
      onPlaylist: { DispatchQueue.main.async { MainActor.assumeIsolated { oneRequest.isPlaylist(film) } } })
  }

  private static func isSilent(_ film: URL) {
    oneRequest.isSilent(film, now: ProcessInfo.processInfo.systemUptime)
  }

  private func isOpen(_ probe: SourceProbe?) {
    if isStillAFilm {
      if hls.isAChannelAfterAll() { return opensAsChannel() }
      if let probe, probe.isLive { return hasNoLength(probe) }
    }
    probedLength = engine.isLive ? 0 : probe?.durationSeconds ?? 0
    isThrough { $0.didLoad(probe) }
  }

  /// It may be a channel, but the engine calls everything one that doesn't say how long it is.
  private func hasNoLength(_ probe: SourceProbe) {
    if isInAFilmsContainer { return fail(FailureMapper.noLength) }
    let isPlain = probe.videoWidth > 0 || !mayBeNoise
    // No channel has a size, or parts that one can ask for. As one, a film would begin with the last that has come.
    let isAFilm = engine.isSourceSeekable == true
    guard isAFilm || isAskedForAsAFilm && isPlain else { return opensAsChannel() }
    fail(!isPlain ? FailureMapper.noFilm : isAFilm ? FailureMapper.noLength : FailureMapper.saysNoLength)
  }

  /// FFmpeg finds these in the bytes of any file, by a few that are alike.
  private var mayBeNoise: Bool {
    ["mp3", "aac", "loas", "ac3", "eac3", "ac4", "dts", "mlp", "truehd"].contains(engine.sourceContainerFormat)
  }

  /// Hardly anybody sends a channel in such a one, and mpv plays that one too.
  private var isInAFilmsContainer: Bool {
    ["matroska", "mov,", "avi"].contains { engine.sourceContainerFormat?.contains($0) == true }
  }

  /// Nobody has said yet whether the source is a channel.
  private var isStillAFilm: Bool { !options.isLive && channelBudget != nil }

  /// It has shown itself as a channel only now. As a film it would end with what was there at the start.
  private func opensAsChannel() {
    guard let channelBudget else { return }
    options.goLive(live.plan(channelBudget))
    if hls.plan == nil { live.comesInOneFile() }
    openAnotherWay(at: nil)
  }

  /// The server sends the film only from its start. A channel is no film: it has no start.
  private var comesOnlyFromItsStart: Bool { engine.isSourceSeekable == false && !engine.isLive }

  /// And there it stands now.
  private var missesItsPlace: Bool { comesOnlyFromItsStart && BeginningWatch.isMissed(start) }

  /// Opened anew, it would begin at 0:00, and what the viewer has seen of it lies before them again.
  var wouldBeginAgain: Bool { comesOnlyFromItsStart && BeginningWatch.isMissed(place) }

  /// `tell`: what each part hears of it.
  private func isThrough(_ tell: (any AetherPart) -> Void) {
    if isHandedOver() { return }
    awaitsAnswer = false
    // It has refused every place, and sent the whole film to whoever names none. Asked in parts it may do better.
    if options.heldSourceConnection, comesOnlyFromItsStart { return cantBeAskedForOnce() }
    if missesItsPlace { return fail(FailureMapper.wholeFileOnly) }
    // mpv begins it at its start.
    if live.losesItsStart { return fail(FailureMapper.notForAVPlayer) }
    let mine = number
    stage = .loaded
    isRebuilding = false
    // On another route the engine would leave it lying there.
    LastFilm.ofThisApp.forget()
    // From a server without ranges it plays from its beginning.
    if engine.isSourceSeekable == false { start = nil }
    // While it stands and nobody sees it, the engine lets go of a film and opens it anew later. This one would be lost.
    engine.retainsVideoPipelineWhenBackgrounded = comesOnlyFromItsStart
    if comesOnlyFromItsStart, engine.videoRoute == .loopback {
      beginning = BeginningWatch()
    } else {
      showsAnyPlace()
    }
    log.forgetTheOlder()
    // It keeps the old speed where it opens the same address again, and may have been told another one meanwhile.
    engine.setRate(Float(settings.rate))
    for part in parts { tell(part) }
    guard mine == number else { return }
    // Only now: a pause that came during the load is the last word.
    if wantsPlay { startPlaying() }
    delegate?.backendDidLoad(self)
    lookSoon()
  }

  // MARK: - loads inside a load

  /// The engine opens the same source anew, without a new `load` of the player's. `place`: nil at the live edge. A seek
  /// that was under way the player sends again once the film is there.
  private func begins(at place: Double?) {
    stage = .loading
    start = place
    madeUp = MadeUpRanges(at: place)
    pauses = PauseWatch()
    late = LateClock()
    owesPlay = false
    seeks.forget()
    delegate?.backend(self, didBeginLoadAt: place.map { Int64(milliseconds: $0) })
  }

  /// The engine opens the same source once more, with other `options`: what it made of it the first time was wrong.
  ///
  /// `finding`: what AVPlayer has ended the film with. Then the server is asked first, for so many `seconds`, and only
  /// where it refuses the text alone the film goes on, without it.
  private func openAnotherWay(
    at place: Double?, after finding: FailureMapper.Finding? = nil, asking seconds: Double = 8
  ) {
    guard let url else { return }
    ways += 1
    gap.leaves()
    // What it still says is about the first time.
    number += 1
    let mine = number
    begins(at: place)
    tracks.opensAnotherWay()
    stage = .asked
    makesRoom()
    Task { [weak self, hls] in
      guard let finding else {
        await self?.open(url, at: place, mine)
        return
      }
      let text = hls.textInQuestion
      let missing = await hls.missing(at: place ?? 0, seconds: seconds)
      guard let self, mine == number else { return }
      switch missing {
      case .film(let finding): givesUp(finding, at: place)
      case .text:
        if let text { hls.loses(text) }
        await open(url, at: place, mine)
      // It is something else that AVPlayer didn't get, a key say.
      case .nothing: givesUp(finding, at: place)
      // What AVPlayer said was from before the server fell silent.
      case .unknown: givesUp(finding.cause == .refused ? FailureMapper.lostConnection : finding, at: place)
      }
    }
  }

  /// `work` has the engine open the film anew at its place: for a setting, or for another track. The player shows the
  /// place and the length as they were until it is through, and keeps every seek until then.
  func reopen(_ work: @escaping @MainActor (AetherEngine) async throws -> Void) {
    guard stage == .loaded, !isOver else { return }
    // Its own length is gone until it is through.
    probedLength = length
    gap.leaves()
    begins(at: placeToKeep)
    tracks.opensAnew()
    let (mine, start) = (number, start)
    Task { [weak self, engine] in
      await self?.attempt(mine) {
        try await work(engine)
        await self?.hls.knowsItsItem()
        // The engine has led it to its edge, and a film would be over there.
        if self?.live.mayBeFilm == true { await self?.beginsWhereItShould(start, mine) }
        return { backend in backend.isThrough { $0.didReload() } }
      }
    }
  }

  /// The engine opens the film anew without being asked: for a picture that AVPlayer refuses in the middle, for AirPlay,
  /// or after a sleep. Its route is gone then, and its clock says 0:00.
  private func watchForRebuilds() {
    if stage == .loaded, engine.videoRoute == .none, engine.state == .loading {
      isRebuilding = true
      begins(at: placeToKeep)
    } else if isRebuilding, engine.videoRoute != .none, engine.state == .playing || engine.state == .paused {
      guard live.mayBeFilm else { return isThrough { $0.didReload() } }
      isRebuilding = false
      let (mine, start) = (number, start)
      Task { [weak self] in
        await self?.beginsWhereItShould(start, mine)
        if let self, mine == number, !isOver { isThrough { $0.didReload() } }
      }
    }
  }

  /// Where the engine opens the same source anew. Nil: at the live edge.
  private var placeToKeep: Double? { engine.isLive && !live.mayBeFilm ? nil : place }

  /// Whether a setting may have the film opened anew. The engine refuses it for a channel that it reads by itself, and a
  /// film from a server without ranges would begin again at 0:00. There the setting waits for the next load.
  private var keepsItsPlace: Bool {
    engine.sessionReloadRefusal == nil && (engine.isLive || engine.isSourceSeekable != false)
  }

  /// Whether the engine can open the film anew now, and not only once its clock is back: see `LateClock`. `lookNow` asks
  /// again then.
  func mayOpenAnew() -> Bool {
    let (mine, place) = (number, place)
    switch late.step(time: engine.currentTime, place: place) {
    case .openAnew: return true
    case .wait: return false
    case .seek:
      Task { [weak self, engine] in
        if self?.number == mine { await engine.seek(to: place, exact: true) }
      }
      return false
    }
  }

  private var isWaitedFor: Bool { isChangeDue || areFontsDue || tracks.isSoundDue }

  /// Nobody wanted the subtitles of this Matroska file when it was opened.
  var hasSkippedFonts: Bool {
    options.skipsContainerAttachments && engine.sourceContainerFormat?.contains("matroska") == true
  }

  /// The engine has one request for the film, and keeps none beside it, for pictures or for fonts.
  var readsOnce: Bool { options.heldSourceConnection }
  var headers: [String: String] { options.httpHeaders }

  func readFonts() {
    options.skipsContainerAttachments = false
    guard keepsItsPlace else { return }
    areFontsDue = !mayOpenAnew()
    if areFontsDue { return }
    reopen { try await $0.reloadAtCurrentPosition { $0.skipsContainerAttachments = false } }
  }

  /// A setting that the engine works into the film has changed.
  private func changeSoon() {
    changes += 1
    let mine = changes
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, mine == self.changes else { return }
        self.isChangeDue = true
        self.lookSoon()
      }
    }
  }

  private func change() {
    let (new, old) = (AetherBuild(settings, on: .thisOne), built)
    guard new.needsReload(from: old, on: SkyRoute(engine.videoRoute)), keepsItsPlace else { return }
    isChangeDue = !mayOpenAnew()
    if isChangeDue { return }
    built = new
    let hasFonts = tracks.cues.drawing.hasFonts(of: url)
    reopen { [weak self] engine in
      do {
        try await engine.reloadAtCurrentPosition {
          $0.take(new)
          if hasFonts { $0.skipsContainerAttachments = true }
        }
      } catch AetherEngineError.sessionNotReloadable where new.decodesItself != old.decodesItself {
        // The engine's own decoders can't play this film, and it plays on as it was. The rest still counts.
        var rest = new
        rest.decodesItself = old.decodesItself
        self?.built = rest
        if rest != old { try await engine.reloadAtCurrentPosition { $0.take(rest) } }
      }
    }
  }

  func stop(forNext: Bool, then done: @escaping @MainActor () -> Void) {
    // What is loaded may be why a film has failed.
    let isWell = stage == .loaded && !isOver && engine.videoRoute == .loopback
    let isKept = !forNext && isWell && options.retainsSessionCacheAfterStop
    begin(.empty)
    for part in parts { part.end() }
    next.drop()
    engine.stop(resetDisplayCriteria: !forNext)
    if isKept, let url {
      LastFilm.ofThisApp.isClosed(url, headers: options.httpHeaders, room: LastFilm.Room(options), size: size)
    } else {
      LastFilm.ofThisApp.forget()
    }
    relay?.stop()
    relay = nil
    var wait = 0.0
    #if os(iOS)
      // After a stop for good the engine gives the sound session back on a queue of its own, and tells nobody when it
      // is through. It takes half a second at most.
      if !forNext { wait = 0.5 }
    #endif
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { MainActor.assumeIsolated(done) }
  }

  /// Nothing of what was under way counts any more.
  private func begin(_ stage: Stage) {
    number += 1
    self.stage = stage
    (start, probedLength, beginning) = (nil, 0, nil)
    engine.retainsVideoPipelineWhenBackgrounded = false
    isOver = false
    isRebuilding = false
    owesPlay = false
    pauses = PauseWatch()
    late = LateClock()
    seeks.forget()
    loose = LooseClock()
    ticks.forget()
    endedSeeks = []
    cutFile = CutFile()
    sourceIsAway = false
    (isChangeDue, areFontsDue) = (false, false)
    fileFormat = nil
  }

  func preload(_ source: SkySource, budget: SkyBudget) {
    next.begin(source, budget: budget) { way(for: source).isRelayed ? Self.relay(to: source.url) : nil }
  }

  // MARK: - transport

  func play() {
    wantsPlay = true
    if stage == .loaded, !isOver, !comesBack() { startPlaying() }
  }

  /// Also where the engine has failed or was given up: it may find its server again before the next load. And while
  /// somebody looks at the next address: behind the app the film before plays on until then.
  func pause() {
    wantsPlay = false
    owesPlay = false
    guard isUp || stage == .asked else { return }
    engine.pause()
    looksForItsPicture()
  }

  /// On the engine's software route a picture shows when it is due. Paused right after the start its clock stands just
  /// before the first one, and nothing shows for as long as the pause lasts. A seek takes the clock to it.
  private func looksForItsPicture() {
    let mine = number
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, mine == self.number, self.isLoaded, !self.wantsPlay, !self.isSeeking,
          self.engine.videoRoute == .software, self.engine.state == .paused, !self.engine.hasFirstFrameReadyForDisplay
        else { return }
        Task { await self.engine.seek(to: self.engine.currentTime, exact: true) }
      }
    }
  }

  /// Told to play at the last picture, the engine starts the film again from 0:00.
  private func startPlaying() {
    beginning?.starts(now: now)
    guard PauseWatch.isAtTheEnd(engine.currentTime, of: ownLength) else {
      engine.play()
      // Where nobody has told it of a call's end, its own decoders take the first word for one too early, and stand.
      if hasOwnClock, engine.state == .paused { engine.play() }
      return
    }
    if seeks.isSeeking {
      owesPlay = true
    } else if engine.state != .playing {
      end()
    }
  }

  /// The engine plays the sound itself. On the other routes AVPlayer does.
  private var hasOwnClock: Bool { [.software, .audio].contains(engine.videoRoute) }

  /// While a film stands and nobody sees it, the engine lets go of it after 15 seconds. True: it opens it anew, and
  /// whatever was asked for comes behind that.
  private func comesBack() -> Bool {
    guard engine.needsForegroundVideoRestore, stage == .loaded, !isOver else { return false }
    // What the engine has let go of takes no seek.
    if engine.sessionReloadRefusal == nil, mayOpenAnew() {
      reopen { try await $0.reloadAtCurrentPosition { _ in } }
    } else {
      openAnotherWay(at: placeToKeep)
    }
    return true
  }

  /// The picture of a film that stands should be there too when somebody looks again. The engine may let go of it until
  /// the app is really back, which is a moment later.
  func setOutOfSight(_ isOutOfSight: Bool) {
    guard !isOutOfSight, !comesBack() else { return }
    let mine = number
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
      MainActor.assumeIsolated { if self?.number == mine { _ = self?.comesBack() } }
    }
  }

  func seek(toMs position: Int64, keyframe: Bool, number seek: Int) {
    // The player keeps the seek while the film opens.
    if comesBack() { return }
    go(to: live.time(of: Double(position) / 1000), exact: !keyframe, number: seek)
  }

  /// A new load begins there too, where nothing else leads to it.
  func seekToLiveEdge(number seek: Int) {
    if comesBack() { return }
    guard let edge = live.edge else { return openAnotherWay(at: nil) }
    live.goesToTheEdge()
    go(to: edge, exact: false, number: seek)
  }

  /// `place`: on the engine's clock, in seconds.
  private func go(to place: Double, exact: Bool, number seek: Int) {
    start = nil
    cutFile.seekBegins()
    if let old = seeks.take(seek) { seekIsOver(old) }
    gap.seeks(to: place)
    tracks.cues.leaves()
    live.goes(to: place)
    goes += 1
    loose = LooseClock()
    // The server gets its time for each place.
    line = SilentLine()
    if engine.videoRoute == .software { loose.seeks(to: place) }
    madeUp.seeks(to: place)
    // It takes no jump any more: see `playsOn`. The player opens the film anew there.
    if isUp, hasLetGo { return fail() }
    let (mine, turn, stood) = (number, goes, hasRunOut)
    Task { [weak self] in
      // Only the last of several goes to the engine.
      guard let self, mine == number, seeks.asks(seek) else { return }
      if await !live.goesBehindTheWindow(to: place) { await engine.seek(to: place, exact: exact) }
      guard mine == number else { return }
      if turn == goes { loose.landed(at: engine.currentTime) }
      // AVPlayer has paused at the end by itself, and the engine keeps it so.
      if stood, wantsPlay { engine.play() }
      if let over = seeks.returned(seek) { seekIsOver(over) }
    }
  }

  /// The player hears of it at the next look.
  func seekIsOver(_ seek: Int) {
    live.hasArrived()
    buffer.forget()
    endedSeeks.append(seek)
    lookSoon()
  }

  // The engine shows what it has while the viewer drags, and steps no single pictures.
  func setScrubbing(_ active: Bool) {}
  func frameStep(backward: Bool) {}

  // MARK: - settings

  func apply(_ settings: SkySettings) {
    let old = self.settings
    self.settings = settings
    container?.apply(settings)
    engine.volume = Float(min(max(settings.volume, 0), 1))
    if settings.rate != old.rate, stage == .loaded { engine.setRate(Float(settings.rate)) }
    if AetherBuild(settings, on: .thisOne) != AetherBuild(old, on: .thisOne) { changeSoon() }
    for part in parts { part.apply(settings, insteadOf: old) }
  }

  /// For another sound the engine opens the film anew by itself, and the player hears of it.
  func playsSound(_ number: Int) {
    if isUp, hasLetGo { return fail() }
    engine.selectAudioTrack(index: number)
  }

  func selectTrack(_ type: SkyTrackType, id: String) { tracks.select(type, id: id) }
  func selectSecondarySubtitle(id: String?) { tracks.selectSecond(id: id) }

  func addSubtitle(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) {
    tracks.add(subtitle, then: answer)
  }

  /// The engine writes the rest of it by itself.
  func show(_ card: SkyCard) {}

  /// A button on the system's controls.
  func press(_ press: SkyPress) { delegate?.backend(self, didPress: press) }

  /// Its next load makes a new player, and the engine hears of it by itself.
  func soundIsLost() {}

  /// What lies ahead is on the disk here. Of the last film the subtitles are not.
  func memoryIsShort() { LastFilm.ofThisApp.forget() }

  func seekPreview(atMs position: Int64, maxWidth: Int, then answer: @escaping @MainActor (Data?) -> Void) {
    pictures.ask(at: Double(position) / 1000, maxWidth: maxWidth, then: answer)
  }

  func enterPictureInPicture(then answer: @escaping @MainActor (Bool) -> Void) { outside.enter(then: answer) }
  func callPictureInPictureOff() { outside.callOff() }

  // MARK: - the picture

  func attach(to surface: (any PlayerSurface)?) {
    guard let new = surface as? PlayerContainerView else {
      container?.show(nil)
      container = nil
      // The engine pulls its layer out at once, and until then nobody may see it any more.
      DispatchQueue.main.asyncAfter(deadline: .now() + PlayerContainerView.hiddenBeforeItLeaves) {
        [weak self, engine, view] in
        MainActor.assumeIsolated { if self?.container == nil { engine.unbind(view: view) } }
      }
      return
    }
    container = new
    #if os(macOS)
      // While a film opens the engine may have a layer for it before it says on which route.
      if stage != .loaded { hidePicture(true) }
    #endif
    engine.bind(view: view)
    new.show(PlayerPicture(view: frame) { [engine] in engine.videoGravity = $0 }, subtitles: tracks.cues.drawing.view)
    new.apply(settings)
  }

  func still() -> (any PictureStill)? {
    guard container?.window != nil, !isAway, !view.isHidden, !frame.isClear else { return nil }
    engine.pause()
    if let layer = engine.nativePlayerLayer { return LayerStill(of: layer) }
    return sampleLayer.flatMap { LayerStill(of: $0, size: shownSize) }
  }

  /// On macOS nobody may see the engine's software route, see `RouteVerdict`: the view hides before that route's layer can
  /// come into it. Here it shows again, or the film goes to mpv. True: it has gone.
  private func isHandedOver() -> Bool {
    #if os(macOS)
      switch RouteVerdict(SkyRoute(engine.videoRoute), on: .macOS) {
      case .wait: break
      case .show: hidePicture(false)
      case .handOver:
        // The engine also picks it for a film without a way back, and that may be a channel, which AVPlayer carries.
        // Nobody asks for a place in one. A film would begin near its end as a channel.
        let isMissed = missesItsPlace
        let mayBeChannel =
          stage == .loading && engine.isSourceSeekable == false && isStillAFilm && !isMissed
          && !isInAFilmsContainer && !isAskedForAsAFilm
        if !mayBeChannel {
          begin(.empty)
          for part in parts { part.end() }
        }
        engine.stop(resetDisplayCriteria: false)
        // The layer goes while the view is hidden, and not with the next film.
        engine.unbind(view: view)
        if container != nil { engine.bind(view: view) }
        if mayBeChannel {
          opensAsChannel()
        } else {
          let failure = isMissed ? FailureMapper.wholeFileOnly : FailureMapper.notForAVPlayer
          delegate?.backend(self, didFail: failure)
        }
        return true
      }
    #endif
    return false
  }

  #if os(macOS)
    private func hidePicture(_ isHidden: Bool) {
      guard view.isHidden != isHidden else { return }
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      view.isHidden = isHidden
      CATransaction.commit()
    }
  #endif

  // MARK: - how things stand

  func reading() -> BackendReading {
    var reading = BackendReading(
      snapshot: SkySnapshot(paused: !wantsPlay), phase: .loading,
      bytes: SourceReaderByteLedger.shared.totalNetworkBytes)
    reading.isAsking = stage == .asked
    if hls.refusal != nil {
      reading.snapshot.route = hls.isAway ? SkyRoute(engine.videoRoute) ?? .aetherBypass : .aetherBypass
      // What the engine still has is another film, or none.
      if !hls.isAway {
        reading.snapshot.positionMs = Int64(milliseconds: start ?? 0)
        return reading
      }
    }
    guard isUp else { return reading }
    let route = SkyRoute(engine.videoRoute)
    reading.snapshot.route = route
    held.look(
      isRebuffering: engine.playbackPhase == .rebuffering,
      holds: engine.currentAVPlayer?.timeControlStatus == .waitingToPlayAtSpecifiedRate, now: now)
    let phase = phase
    if phase == .playing, place == engine.currentTime { start = nil }
    looksForItsBeginning()
    reading.snapshot.positionMs = Int64(milliseconds: placeByNow)
    reading.snapshot.durationMs = Int64(milliseconds: length)
    reading.snapshot.bufferedMs = Int64(milliseconds: engine.bufferedPosition)
    // Nil where AVPlayer reads the source itself.
    reading.snapshot.isSeekable = length > 0 && engine.isSourceSeekable != false
    reading.phase = StateMapper.Phase(phase)
    if let size = shownSize {
      (reading.snapshot.videoWidth, reading.snapshot.videoHeight) = (Int(size.width), Int(size.height))
    }
    let isThere = firstPicture.isUp(
      load: number, engineSays: engine.hasFirstFrameReadyForDisplay, isReady: engine.isSessionReady,
      layerHasOne: shownSize != nil && engine.nativePlayerLayer?.isReadyForDisplay == true, now: now)
    reading.pictureIsUp = isThere && !view.isHidden && isAtItsBeginning
    reading.needsPicture = route != .aetherAudio
    reading.isInWindow = container?.window != nil
    for part in parts { part.complete(&reading) }
    return reading
  }

  func look(at reading: SkyReading, now: Double) {
    guard isUp else { return }
    if hasLetGo, !playsOn { return fail() }
    let phase = phase
    if phase == .playing, !seeks.isSeeking, isAtItsBeginning { lastMoved = engine.currentTime }
    if let over = seeks.look(isSettled: phase == .playing || phase == .paused, now: now) { seekIsOver(over) }
    if engine.videoRoute == .software, stage == .loaded, !seeks.isSeeking,
      let place = loose.look(at: engine.currentTime, isFed: isFed, isStalled: isStalled || isUnheard)
    {
      goesBack(to: place)
    }
    looksForAPicture()
    if isTrustLost { return cantBeAskedForOnce() }
    looksAtTheLine()
    let isWaiting = phase == .seeking || phase == .rebuffering || phase == .loading
    if cutFile.look(isWaiting: isWaiting, now: now), !engine.isLive { return endsEarly() }
    for part in parts { part.look(at: reading, now: now) }
  }

  func stats() -> SkyStats { isUp ? numbers.read(SkyRoute(engine.videoRoute)) : SkyStats() }

  /// How high a picture gets in its view. Nil while nobody looks at that: in Picture in Picture, on a TV, away.
  var linesInView: Int? { isAway || tracks.isOutside ? nil : container?.lines }

  /// With the shape of its pixels worked in.
  var shownSize: CGSize? {
    let size = engine.softwareDisplaySize ?? engine.currentAVPlayerItem?.presentationSize
    return size.flatMap { $0.width >= 1 && $0.height >= 1 ? $0 : nil }
  }

  /// The engine's software route draws into it.
  var sampleLayer: AVSampleBufferDisplayLayer? {
    #if canImport(UIKit)
      let layers = view.layer.sublayers
    #else
      let layers = view.layer?.sublayers
    #endif
    return layers?.lazy.compactMap { $0 as? AVSampleBufferDisplayLayer }.first
  }

  var phase: PlaybackPhase {
    let phase = engine.playbackPhase
    switch phase {
    case .playing where held.isWaiting || loose.waitsAt != nil: return .rebuffering
    case .playing where hasRunOut, .paused where hasRunOut, .stalled where hasRunOut: return .rebuffering
    // The engine only sends its reader elsewhere, ahead of a picture that plays on.
    case .seeking where !seeks.isSeeking && avPlays: return .playing
    // Its server is away. What it has of the film plays all the same, also while the engine reads the film anew: it
    // calls that a seek of its own.
    case .stalled
    where (!engine.isSeeking || !seeks.isSeeking && avPlays) && !engine.isBuffering && loose.waitsAt == nil:
      if engine.state == .paused { return .paused }
      return avPlays || engine.videoRoute == .software && isFed ? .playing : phase
    case .error where playsOn: return avPlays ? .playing : avStands ? .paused : .rebuffering
    default: return phase
    }
  }

  /// The engine has given the film up.
  private var hasLetGo: Bool {
    if case .error = engine.playbackPhase { return true }
    return false
  }

  /// Because its server refuses it, and the film plays on: AVPlayer has it from the engine's own server, and that has all
  /// that is loaded. By its end the film's server may have changed its mind, or the app has a new link. For that the player
  /// hears of it a moment before, unless the film ends there. A jump or another sound the engine drops without a word
  /// then, so each of them ends this.
  private var playsOn: Bool {
    guard stage == .loaded, isRefused, engine.videoRoute == .loopback, engine.errorInfo?.kind == .sourceRefused,
      !seeks.isSeeking
    else { return false }
    let loaded = engine.bufferedPosition
    return loaded > engine.currentTime + 3 || length > 0 && loaded > length - 1
  }

  private var isStalled: Bool {
    if case .stalled = engine.playbackPhase { return true }
    return false
  }

  /// See `LooseClock`. In a pause its clock stands.
  private var isUnheard: Bool {
    wantsPlay
      && LooseClock.isUnheard(isFed: isFed, silentFor: numbers.silentFor, left: length - engine.currentTime)
  }

  private var avPlays: Bool { engine.currentAVPlayer?.timeControlStatus == .playing }
  private var avStands: Bool { engine.currentAVPlayer?.timeControlStatus == .paused }

  /// AVPlayer stands at the end of all that was loaded of a channel, and more is wanted. The engine calls that a pause.
  private var hasRunOut: Bool { wantsPlay && avStands && live.hasPlayedOut }

  /// On the software route: there is something behind the place to play. The engine says the place itself where it has
  /// nothing, and its clock goes on then: see `LooseClock`.
  private var isFed: Bool { engine.bufferedPosition > engine.currentTime + 0.01 }

  /// See `MadeUpRanges`.
  private func looksForAPicture() {
    guard wantsPlay, isLoaded, let goal = madeUp.goal else { return }
    if engine.videoRoute == .loopback { return looksAtAVPlayersPicture(goal) }
    guard engine.videoRoute == .software, !isSeeking, let sampleLayer else { return }
    asksForItsRanges(madeUp.isToBeAsked(isFed: isFed, now: now))
    let (mine, turn) = (number, goes)
    PictureCount.ask(sampleLayer) { [weak self] shown in
      guard let self, mine == number, turn == goes, isLoaded, !isSeeking, let place = madeUp.look(shown: shown) else {
        return
      }
      givesUp(FailureMapper.aether(kind: "sourceFabricatesRanges", container: fileFormat), at: place)
    }
  }

  /// AVPlayer doesn't count its pictures, and it may play on without one. So the server is asked as soon as that does no
  /// harm: when enough is loaded, or when nothing comes of all that it sends.
  private func looksAtAVPlayersPicture(_ goal: Double) {
    let isThere = !isSeeking && phase == .playing
    if isThere { madeUp.plays(at: engine.currentTime) }
    let isFed = !isThere || engine.bufferedPosition > engine.currentTime + 10
    asksForItsRanges(madeUp.isToBeAsked(isFed: isFed, after: isThere ? MadeUpRanges.patience : 8, now: now))
    if madeUp.isCaught {
      givesUp(FailureMapper.aether(kind: "sourceFabricatesRanges", container: fileFormat), at: goal)
    }
  }

  private func asksForItsRanges(_ isDue: Bool) {
    // Through AVPlayer a film in parts is compared soon enough. The software route may have all that is left of a film
    // with one part, and compares nothing then.
    guard isDue, readsOnce || engine.videoRoute == .software, let film = url else { return }
    if Self.oneRequest.isKnownToBeHonest(film) { return madeUp.isCleared() }
    let (mine, headers, size) = (number, headers, size)
    Task { [weak self] in
      guard let isMadeUp = await MadeUpRanges.areMadeUp(by: film, headers: headers, size: size) else { return }
      guard isMadeUp else {
        Self.oneRequest.isHonest(film)
        if let self, mine == number { madeUp.isCleared() }
        return
      }
      // In parts the engine finds out by itself, and earlier.
      Self.oneRequest.isUnfit(for: film, now: ProcessInfo.processInfo.systemUptime)
      if let self, mine == number { madeUp.isFoundOut() }
    }
  }

  /// What the clock has run over without a picture comes now.
  private func goesBack(to place: Double) {
    tracks.cues.leaves()
    let (mine, turn) = (number, goes)
    Task { [weak self] in
      guard let self, mine == number, turn == goes else { return }
      await engine.seek(to: place, exact: true)
      guard mine == number, turn == goes else { return }
      loose.landed(at: engine.currentTime)
      lookSoon()
    }
  }

  var isAtItsBeginning: Bool { beginning?.isThere != false }

  private func showsAnyPlace() {
    beginning = nil
    frame.isClear = false
  }

  private func looksForItsBeginning() {
    guard beginning != nil else { return }
    // It may have changed the route by itself.
    if engine.videoRoute != .loopback, engine.videoRoute != .none { return showsAnyPlace() }
    // The engine's own clock says 0:00 until the film plays, wherever AVPlayer has begun.
    let place = engine.currentAVPlayer?.currentTime().seconds ?? .nan
    let isOpen = stage == .loaded && engine.isSessionReady && engine.playbackPhase != .loading && place.isFinite
    guard
      beginning?.look(
        at: place, isOpen: isOpen, isPlaying: avPlays, isSeeking: engine.isSeeking, rate: settings.rate, now: now)
        == true
    else { return }
    tracks.cues.leaves()
    let mine = number
    Task { [weak self] in
      guard let self, mine == number else { return }
      await engine.seek(to: 0, exact: true)
      guard mine == number else { return }
      beginning?.returned()
      lookSoon()
      // Nobody looks at a film that stands.
      try? await Task.sleep(nanoseconds: 100_000_000)
      if mine == number, !isAtItsBeginning { lookSoon() }
    }
  }

  var length: Double { ownLength > 0 ? ownLength : probedLength }

  private var ownLength: Double { hls.length ?? engine.duration }

  /// In seconds.
  var place: Double {
    if let place = loose.waitsAt { return place }
    if !isAtItsBeginning { return 0 }
    guard let start else { return engine.currentTime }
    // While the engine opens a source, its clock is still the last film's.
    let isThere = stage == .loaded && engine.currentTime >= (length > 0 ? min(start, length) : start) - 1
    return isThere ? engine.currentTime : start
  }

  /// The clock that the film really runs by: AVPlayer's, or the one that the engine shows its own pictures by.
  private var runsBy: CMTimebase? {
    engine.videoRoute == .software ? engine.softwarePresentationTimebase : timebase
  }

  private var placeByNow: Double {
    let place = place
    // Whatever else it is, the engine's clock doesn't know it.
    return place == engine.currentTime ? timeByNow : place
  }

  /// The engine's clock without the way from it to us. See `TickClock`.
  var timeByNow: Double {
    // On a TV nobody has seen how AVPlayer's own behaves.
    guard let runsBy, isLoaded, !isSeeking, !engine.isSeeking, !tracks.isOnTv else { return engine.currentTime }
    return ticks.place(
      engine.currentTime, player: runsBy.time.seconds, isOne: engine.videoRoute == .remoteBypass,
      length: ownLength)
  }

  private func hears(_ time: Double) {
    // In a seek of the engine's own, past a damaged piece, it says the goal before AVPlayer is there.
    guard isLoaded, !isSeeking, !engine.isSeeking, phase == .playing else { return ticks.forget() }
    if timebase == nil { timebase = engine.currentAVPlayerItem?.timebase }
    guard let runsBy else { return }
    // The engine's property still says the place before this one.
    ticks.hear(
      time, player: runsBy.time.seconds, before: engine.videoRoute == .software ? engine.currentTime : nil)
  }

  /// The engine has the film, and isn't at opening it anew.
  var isLoaded: Bool { stage == .loaded && !isOver }
  var isSeeking: Bool { seeks.isSeeking }
  /// See `AetherRefusal`.
  var isRefused: Bool { refused.isOn }

  /// What the engine says is about our load.
  private var isUp: Bool { stage == .loading || stage == .loaded }

  private var isAway: Bool {
    #if canImport(UIKit)
      UIApplication.shared.applicationState == .background
    #else
      false
    #endif
  }

  // MARK: - what the engine says

  /// Hands `word` to the player, unless what the engine says is about an older load, or this one is over.
  func tell(_ word: (any PlayerBackendDelegate) -> Void) {
    if isUp, !isOver, let delegate { word(delegate) }
  }

  /// Does `work` once the engine's properties have what they have just published, unless a load or a stop comes first.
  func onNextTurn(_ work: @escaping @MainActor () -> Void) {
    let mine = number
    DispatchQueue.main.async { [weak self] in
      MainActor.assumeIsolated { if self?.number == mine { work() } }
    }
  }

  private func listen() {
    engine.$playbackPhase.sink { [weak self] phase in
      switch phase {
      case .error: break
      case .stalled: self?.sourceIsAway = true
      default: self?.sourceIsAway = false
      }
      self?.lookSoon()
    }.store(in: &sinks)
    engine.clock.$bufferedPosition.sink { [weak self] _ in
      if self?.loose.waitsAt != nil { self?.lookSoon() }
    }.store(in: &sinks)
    engine.clock.$currentTime.sink { [weak self] in
      self?.hears($0)
      if self?.isWaitedFor == true { self?.lookSoon() }
    }.store(in: &sinks)
    // It counts AVPlayer's time otherwise from here on.
    engine.$playlistShiftSeconds.removeDuplicates().sink { [weak self] _ in self?.ticks.forget() }.store(in: &sinks)
    engine.$currentAVPlayerItem.sink { [weak self] _ in
      self?.isItemNew = true
      self?.timebase = nil
      self?.ticks.forget()
      self?.lookSoon()
    }.store(in: &sinks)
    engine.$sourceContainerFormat.sink { [weak self] in self?.fileFormat = $0 }.store(in: &sinks)
    engine.seekEvents.sink { [weak self] event in
      if let over = self?.seeks.hear(event) { self?.seekIsOver(over) }
    }.store(in: &sinks)
    engine.$videoRoute.sink { [weak self] route in
      // It lets go of what played, and its clock still has the place.
      if let self, route == .none, stage == .loaded, !isOver { start = place }
      #if os(macOS)
        // It attaches that route's layer right behind this, in the same turn: also where it rebuilds a film that shows.
        if route == .software { self?.hidePicture(true) }
      #endif
      self?.lookSoon()
    }.store(in: &sinks)
    let others: [AnyPublisher<Void, Never>] = [
      engine.$state.map { _ in }.eraseToAnyPublisher(),
      engine.$duration.map { _ in }.eraseToAnyPublisher(),
      engine.$isSourceSeekable.map { _ in }.eraseToAnyPublisher(),
      engine.$hasFirstFrameReadyForDisplay.map { _ in }.eraseToAnyPublisher(),
      engine.$audioDelivery.map { _ in }.eraseToAnyPublisher(),
    ]
    Publishers.MergeMany(others).sink { [weak self] in self?.lookSoon() }.store(in: &sinks)
  }

  func lookSoon() {
    guard !isLookDue else { return }
    isLookDue = true
    DispatchQueue.main.async { [weak self] in
      MainActor.assumeIsolated {
        self?.isLookDue = false
        self?.lookNow()
      }
    }
  }

  private func lookNow() {
    guard isUp else { return }
    let mine = number
    if isItemNew {
      isItemNew = false
      for part in parts { part.itemDidChange(engine.currentAVPlayerItem) }
    }
    // The button of the small window starts the film before, which only stands there for the next one.
    if hls.refusal != nil, !hls.isAway, engine.state == .playing { engine.pause() }
    guard !isOver, !isHandedOver() else { return }
    watchForRebuilds()
    guard mine == number else { return }

    let ended = endedSeeks
    endedSeeks = []
    for seek in ended {
      delegate?.backend(self, didEndSeek: seek)
      guard mine == number else { return }
    }
    if owesPlay, !seeks.isSeeking {
      owesPlay = false
      startPlaying()
    }
    if isChangeDue, stage == .loaded, !seeks.isSeeking {
      isChangeDue = false
      change()
    }
    if stage == .loaded, areFontsDue {
      areFontsDue = false
      readFonts()
    }
    if stage == .loaded, tracks.isSoundDue { tracks.refresh() }

    switch engine.playbackPhase {
    case .error where !playsOn: return fail()
    case .ended: return end()
    default: break
    }
    if stage == .loaded {
      if engine.audioDelivery == .droppedNoPipeline { return fail(FailureMapper.droppedSound) }
      if !seeks.isSeeking { watchThePause() }
    }
    if !isOver, mine == number {
      tracks.cues.look()
      delegate?.backendDidChange(self)
    }
  }

  /// The wish belongs to whoever pressed last, and that may be the button of a window.
  private func watchThePause() {
    // Waiting for its source it is neither.
    guard engine.state == .playing || engine.state == .paused || playsOn else { return }
    let finding = pauses.look(
      wantsPlay: wantsPlay, enginePlays: playsOn ? !avStands : engine.state == .playing || hasRunOut,
      place: engine.currentTime, length: ownLength, now: now)
    switch finding {
    case .nothing: break
    case .atTheEnd: end()
    case .somebodyElse: othersSet(paused: wantsPlay)
    case .askAgain:
      guard !isAskedAgain else { return }
      isAskedAgain = true
      DispatchQueue.main.asyncAfter(deadline: .now() + PauseWatch.patience) { [weak self] in
        MainActor.assumeIsolated {
          self?.isAskedAgain = false
          self?.lookNow()
        }
      }
    }
  }

  private func othersSet(paused: Bool) {
    wantsPlay = !paused
    owesPlay = false
    delegate?.backend(self, didSetPaused: paused)
  }

  private var now: Double { ProcessInfo.processInfo.systemUptime }

  // MARK: - when it is over

  /// The engine's clock says the length by now, or stands where the source has nothing more.
  private func end(at place: Double? = nil) {
    guard !isOver else { return }
    isOver = true
    tracks.cues.leaves()
    delegate?.backend(self, didEndAt: live.position(of: place ?? engine.currentTime), why: nil)
  }

  /// One of the parts knows that nothing more comes. The engine would wait for it, and play on by itself.
  func isAtItsEnd() {
    guard isUp, !isOver else { return }
    end()
    engine.pause()
  }

  private func endsEarly() {
    end(at: CutFile.place(wanted: place, lastMoved: lastMoved, length: length))
  }

  /// It both throws and publishes: whichever comes first counts, and once.
  private func fail(_ thrown: (any Error)? = nil) {
    guard isUp, !isOver else { return }
    if hls.hasAnotherWay(after: engine.errorInfo) { return openAnotherWay(at: start) }
    if engine.errorInfo?.kind == .vodSourceFailed, cutFile.hasFoundNothing { return endsEarly() }
    if let reason = lastWord.reason(for: engine.errorInfo) { return fail(reason) }
    let finding = AetherErrorAdapter.finding(
      engine.errorInfo, thrown: thrown, container: fileFormat, sourceIsAway: sourceIsAway)
    if let finding {
      if isWorthTheOtherWay(after: finding) { return openAnotherWay(at: start) }
      fail(finding)
    }
  }

  /// The film didn't open, and the server may only not like how it was asked. See `OneRequest`.
  private func isWorthTheOtherWay(after finding: FailureMapper.Finding) -> Bool {
    guard stage == .loading, probedLength == 0, let url, hls.plan == nil, !options.isLive else { return false }
    return Self.oneRequest.failed(
      on: url, way, finding, after: now - askedAt, now: now)
  }

  /// See `AskingLoop`. The engine would never end it by itself, so it loses the film.
  private func hears(_ line: AskingLoop.Line) {
    guard isUp, !isOver, !engine.isLive, asking.hear(line, now: now) else { return }
    givesUp(FailureMapper.endlessAsking, at: nil)
  }

  /// The server's first answer.
  private func hears(_ answer: OneRequest.Answer, size: Int64?) {
    guard awaitsAnswer, stage == .loading, let url else { return }
    (awaitsAnswer, self.size) = (false, size)
    if !way.isOnce {
      if answer == .taken { Self.oneRequest.takesParts(url) }
    } else if answer == .taken {
      Self.oneRequest.isFit(for: url)
    } else {
      cantBeAskedForOnce(isRefusal: answer == .refused)
    }
  }

  /// The film's last bytes are there, and the first ones were asked for in the same moment.
  private func hearsOfTheEnd() {
    guard isSilent, stage == .loading, way.isOnce else { return }
    let (mine, way) = (number, ways)
    let rest = OneRequest.patienceWithTheEnd - (now - askedAt)
    DispatchQueue.main.asyncAfter(deadline: .now() + max(rest, 0)) { [weak self] in
      guard let self, mine == number, way == ways, !isOver, isSilent, stage == .loading else { return }
      awaitsAnswer = false
      cantBeAskedForOnce()
    }
  }

  private func cantBeAskedForOnce(isRefusal: Bool = false) {
    guard let url else { return }
    Self.oneRequest.isUnfit(for: url, isRefusal: isRefusal, isRelayed: way.isRelayed, now: now)
    openAnotherWay(at: stage == .loaded ? placeToKeep : start)
  }

  /// See `SilentLine`. The engine's reader can't be told to ask anew, so the film is opened again, through the relay.
  private func looksAtTheLine() {
    guard isLoaded, relay == nil, let source, OneRequest.canBeRelayed(source), engine.isSourceSeekable != false,
      // Also what has shown only later that it is a channel, or a playlist. Those never go through the relay.
      hls.plan == nil, !options.isLive, !engine.isLive, engine.videoRoute != .remoteBypass,
      line.look(silentFor: numbers.silentFor, isStanding: isStarving, isJump: isSeeking, now: now)
    else { return }
    let mine = number
    Task { [weak self] in
      let refusal = await SkyFetcher.refusal(of: source)
      // Where it lets nobody in, or isn't there, another line wouldn't help.
      guard let self, mine == number, isLoaded, isStarving, numbers.silentFor >= FilmRelay.patience,
        line.mayGoOn(after: refusal, isOurs: !hasLostItsServer, isJump: isSeeking, now: now)
      else { return }
      Self.isSilent(source.url)
      openAnotherWay(at: placeToKeep)
      afterALine = number
    }
  }

  /// The viewer waits for something that isn't loaded.
  private var isStarving: Bool {
    if isSeeking { return true }
    let loaded = engine.bufferedPosition
    return wantsPlay && phase != .playing && loaded < engine.currentTime + 1 && (length <= 0 || loaded < length - 1)
  }

  /// See `TrustWatch`.
  private var isTrustLost: Bool {
    guard isOnTrust, isLoaded else { return false }
    return trust.look(
      fetched: numbers.fetched, isCut: isStalled && server.isThere, silentFor: numbers.silentFor,
      isStanding: isSeeking || wantsPlay && phase != .playing, now: now)
  }

  /// One of the parts has heard of it before the engine says so, or in its place. `isTheFilm`: the server was asked, and
  /// it isn't the text.
  func isGivenUp(_ finding: FailureMapper.Finding, isTheFilm: Bool = false) {
    if isUp { fail(finding, isTheFilm: isTheFilm) }
  }

  private func fail(_ finding: FailureMapper.Finding, isTheFilm: Bool = false) {
    guard !isOver else { return }
    let gap = gap.place(behind: place)
    // Where AVPlayer finds no quality that it could play, it doesn't say what was refused, not even that anything was.
    let text = hls.textInQuestion
    if !isTheFilm, hls.isAFilm,
      let seconds = FailureMapper.question(about: finding, hasText: text != nil, isTextOn: hls.isOn(text))
    {
      return openAnotherWay(at: stage == .loaded ? gap ?? place : start, after: finding, asking: seconds)
    }
    givesUp(finding, at: gap)
  }

  private func givesUp(_ finding: FailureMapper.Finding, at place: Double?) {
    if stage == .asked { stage = .loading }
    isOver = true
    tracks.cues.leaves()
    delegate?.backend(self, didFail: finding, at: place)
  }

  /// The server hasn't got it. AVPlayer may already have ended the film for it, so it is opened without.
  func opens(without text: String) {
    guard isUp, !isOver else { return }
    let place = stage == .loaded ? gap.place(behind: place) ?? place : start
    hls.loses(text)
    openAnotherWay(at: place)
  }
}

extension SeekLedger {
  fileprivate mutating func hear(_ event: SeekEvent) -> Int? {
    let what: Event =
      switch event.outcome {
      case .began: .began
      case .landed: .landed
      case .stalled: .stalled
      case .superseded: .superseded
      case .rejected: .rejected
      }
    return hear(what, id: event.id, isDeferred: event.origin == .deferred)
  }
}

extension SkyPlatform {
  static var thisOne: SkyPlatform {
    #if os(macOS)
      .macOS
    #else
      .iOS
    #endif
  }
}

extension SkyRoute {
  /// Nil until the engine has picked one.
  init?(_ route: VideoRoute) {
    switch route {
    case .none: return nil
    case .loopback: self = .aetherLoopback
    case .remoteBypass: self = .aetherBypass
    case .software: self = .aetherSoftware
    case .audio: self = .aetherAudio
    }
  }
}

extension StateMapper.Phase {
  init(_ phase: PlaybackPhase) {
    switch phase {
    case .idle: self = .idle
    case .loading: self = .loading
    case .playing: self = .playing
    case .paused: self = .paused
    case .seeking: self = .seeking
    case .rebuffering: self = .rebuffering
    case .stalled: self = .stalled
    case .ended: self = .ended
    case .error: self = .error
    }
  }
}
