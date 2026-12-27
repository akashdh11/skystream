/// What belongs to one `open` and ends with it: how far the load is, what the viewer has chosen, and what there is to
/// do when it breaks. It speaks to nobody; `DarwinPlayer` does.
@MainActor
final class PlayerSession {
  enum Stage {
    /// No engine is at it: the other one hasn't let go yet, or the last load has failed and the next isn't due.
    case waiting
    /// The engine doesn't know its source yet. It takes a pause and a setting, but no seek and no track.
    case loading
    case loaded
  }

  struct Seek {
    enum Way: Equatable {
      /// The engine has it, by this number.
      case sent(Int)
      /// The engine can't take it yet.
      case held
      /// The load begins at its target.
      case byLoad
    }

    /// Nil: the live edge.
    var place: Int64?
    var keyframe: Bool
    var way: Way
  }

  /// A side-car file that nobody has answered for.
  final class File {
    let subtitle: SkySubtitle
    let answer: @MainActor (Bool) -> Void
    /// The one of `ownLoads` in which the engine got it.
    var load = 0

    init(_ subtitle: SkySubtitle, _ answer: @escaping @MainActor (Bool) -> Void) {
      self.subtitle = subtitle
      self.answer = answer
    }
  }

  let request: SkyOpenRequest
  private(set) var backend: any PlayerBackend
  /// Until the engine has picked one.
  private(set) var expected: SkyRoute
  /// The last one it picked in this open.
  private(set) var route: SkyRoute?
  /// The one of this load.
  private(set) var loadRoute: SkyRoute?

  private(set) var stage = Stage.waiting
  private(set) var loads = 0
  /// Without those that the engine began by itself.
  private(set) var ownLoads = 0
  /// This load has been `ready`.
  private var hasShown = false
  /// This open has.
  private(set) var hasBeenReady = false
  /// The wish. Mostly the engine's word, since the lock screen speaks to it as well.
  private(set) var isPaused: Bool
  /// It should play, and is paused until this is over or somebody presses.
  private(set) var wait: Wait?
  /// The question for the sound that has no answer yet. Until then the engine says "paused", and that is nobody's word.
  var question: Int?
  /// The question to the server that has no answer yet.
  var knock: Int?
  /// How often in a row the system has said no.
  private(set) var refusals = 0
  /// The app is away, and what should play waits for its return.
  private(set) var isHeld = false
  /// Until when it plays by itself at the return. Nil: not at all.
  private var playsAtReturn: Double?
  /// Behind a night nobody expects a sound from it.
  private static let longestAway = 600.0
  var isScrubbing = false

  private var keeper: SnapshotKeeper
  private var proof: LiveProof
  private(set) var seek: Seek?
  /// A seek was taken or has landed, and no snapshot has said so yet.
  var seekChanged = false

  var budget = FallbackBudget()
  var policy: RecoveryPolicy
  var watch: StandstillWatch
  /// How things stood at the last look.
  private(set) var reading: SkyReading
  private(set) var hasPlaylist = false
  /// Its server has sent parts of the film in this open.
  private(set) var hasBeenSeekable = false
  /// As in `BackendReading`, also while the next load doesn't know it yet.
  private var held: ClosedRange<Double>?
  private var hasBeenLive = false
  /// An engine has given it up for that: as a film it has no length.
  private var isFoundToBeAFilm = false
  /// It has played all that a playlist without a last line lists, and waits for more. Whether more comes is known soon:
  /// see `LiveProof` and `SkyReading.isAtItsListsEnd`.
  private(set) var waitsForItsList = false
  private var isUnfinished = false
  private var hasLeftForItsEdge = false

  private var picks = SkyPicks()
  /// Those the engine knows of.
  private var known = SkyPicks()
  /// What Dart was told last, and what the engine lists now.
  private(set) var tracks: [SkyTrack] = []
  var listed: [SkyTrack]?
  private(set) var files: [File] = []

  init(_ request: SkyOpenRequest, on backend: any PlayerBackend, _ expected: SkyRoute) {
    self.request = request
    self.backend = backend
    self.expected = expected
    route = expected == .mpv ? .mpv : nil
    isPaused = !request.autoPlay
    keeper = SnapshotKeeper(startMs: request.startMs)
    proof = LiveProof(isLive: request.source.isLiveHint == true, isKnownFilm: request.source.isKnownFilm)
    policy = Self.policy(for: request.source)
    watch = StandstillWatch(isTorrent: request.source.kind == .torrent)
    reading = SkyReading(shown: SkySnapshot(state: .opening), hasBeenReady: false, pictureIsUp: false)
  }

  private static func policy(for source: SkySource) -> RecoveryPolicy {
    RecoveryPolicy(isTorrent: source.kind == .torrent, hasParts: source.format != .progressive)
  }

  /// The route it plays on, or most likely will.
  var likelyRoute: SkyRoute { route ?? expected }

  // MARK: play and pause

  enum Wait {
    /// The system has taken the sound, and says when it may come back.
    case system
    /// Somebody is on the line. Its end is always told, so this one stays, whatever the system says beside it.
    case call
    /// The system keeps the sound from us, and nobody is on the line.
    case sound
  }

  /// Whoever has pressed last is right. While it is held they say how it goes on at the return.
  func wishes(isPaused: Bool, at now: Double) {
    (wait, refusals) = (nil, 0)
    if isHeld { playsAtReturn = isPaused ? nil : now + Self.longestAway }
    self.isPaused = isPaused || isHeld
  }

  /// It pauses what would play. While it is held nothing does, and at the return the system says whether the call goes on.
  func waits(for reason: Wait) {
    if wait == .call { return }
    if !isPaused || wait != nil { (isPaused, wait) = (true, reason) }
  }

  func waitIsOver(mayPlay: Bool = true) {
    if wait != nil { (isPaused, wait) = (!mayPlay, nil) }
  }

  func hasSound() {
    refusals = 0
    if wait == .sound { waitIsOver() }
  }

  func isRefusedSound(inCall: Bool) {
    refusals += 1
    waits(for: inCall ? .call : .sound)
  }

  /// The sound may come back, and somebody is still on the line. Behind a call both end together, in no certain order:
  /// one more look says whether it was only an alarm.
  func waitsForTheLine() {
    if wait != nil { (wait, refusals) = (.sound, Self.questions) }
  }

  /// Another question for the sound is on its way.
  var asksAgain: Bool { wait == .sound && refusals <= Self.questions }

  /// So often in a row, behind the first one.
  private static let questions = 3

  func hold(at now: Double) {
    playsAtReturn = !isPaused || wait != nil ? now + Self.longestAway : nil
    (isHeld, isPaused, wait) = (true, true, nil)
  }

  func letGo(at now: Double) {
    (isHeld, isPaused, playsAtReturn) = (false, playsAtReturn.map { now > $0 } ?? true, nil)
  }

  // MARK: loads

  /// The next load goes to the other engine.
  func move(to backend: any PlayerBackend, _ expected: SkyRoute, after finding: FailureMapper.Finding) {
    if finding == FailureMapper.noLength { isFoundToBeAFilm = true }
    self.backend = backend
    self.expected = expected
    route = expected == .mpv ? .mpv : nil
    // It gets its own time for a first picture. Once there was one, a single minute has to do for both.
    if !hasBeenReady { policy = Self.policy(for: request.source) }
    guard isLive else { return }
    // No place in the stream means anything on its clock.
    if seek != nil { land() }
    keeper.loadBegan(atMs: 0)
    policy.clockIsNew()
  }

  /// The server has said no, and may still do. A playlist says nothing of the parts that it lists. The last tries go
  /// without the question: a server may answer the engine and nobody else.
  var asksFirst: Bool {
    hasBeenReady && policy.wasTurnedAway && policy.timeToAsk > 0 && request.source.kind == .remote
      && request.source.format == .progressive
  }

  /// Whether it is live, for whoever has to know what its end means. mpv takes any stream without a size for a channel
  /// that comes about as fast as it plays. Nobody asks for a place in a channel. That the app begins it at 0:00 says
  /// nothing: some extensions hand over a channel as a film.
  var isLiveHint: Bool? {
    let source = request.source
    guard source.isLiveHint == nil, source.format == .progressive, !proof.isLive else { return source.isLiveHint }
    return isFoundToBeAFilm || source.isKnownFilm || (request.startMs ?? 0) > 0 ? false : nil
  }

  /// No engine is at it any more. What the last one said of its clock and its length counts for nothing. `place`: where
  /// the film can't go on, if the last snapshot has another place.
  func isOut(atMs place: Int64? = nil) {
    stage = .waiting
    hasShown = false
    keeper.loadBegan(atMs: place)
  }

  /// We load: a film where the viewer is or wants to be, a live stream at its edge.
  func loadBegins() {
    ownLoads += 1
    begin(at: isLive ? nil : keeper.placeMs)
    known = picks
  }

  /// The engine loads by itself, with the picks it knows of. `place`: nil at the live edge.
  func loadBegan(at place: Int64?) {
    keeper.loadBegan(atMs: place)
    begin(at: place)
  }

  private func begin(at place: Int64?) {
    isOut()
    stage = .loading
    loads += 1
    loadRoute = expected == .mpv ? .mpv : nil
    listed = nil
    watch.restart()
    proof.loadBegan()
    if let seek { self.seek?.way = seek.place == place ? .byLoad : .held }
  }

  /// The load that has begun: the same source, with how things stand now.
  func load(with settings: SkySettings) -> SkyLoad {
    var load = SkyLoad(
      request: request, settings: settings, picks: picks, hasPlayed: hasBeenReady, timeToAsk: policy.timeToAsk,
      isPlaced: request.startMs != nil)
    load.request.autoPlay = !isPaused
    // A channel in one endless file is only found out behind its picture. A place in it means nothing to its server.
    if loads > 1, isLive || hasBeenLive && request.source.format == .progressive {
      load.request.startMs = nil
    } else if keeper.placeMs != request.startMs ?? 0 || loads > 1 && request.source.format == .hls {
      // Said in so many words, or a playlist without a last line begins near its end.
      load.request.startMs = keeper.placeMs
    }
    return load
  }

  func loadIsThrough() {
    stage = .loaded
    keeper.loadIsThrough()
  }

  // MARK: seeks

  func takeSeek(to place: Int64?, keyframe: Bool) {
    keeper.seekTaken(toMs: place)
    seek = Seek(place: place, keyframe: keyframe, way: .held)
    seekChanged = true
  }

  /// The seek that the engine can take now. Its end comes back with `number`.
  func seekToSend(_ number: Int) -> Seek? {
    guard stage == .loaded, let seek, seek.way == .held else { return nil }
    self.seek?.way = .sent(number)
    return seek
  }

  func seekEnded(_ number: Int) {
    if seek?.way == .sent(number) { land() }
  }

  /// The engine's end may have been on its way already when a seek led away from it.
  var isSeekSent: Bool { if case .sent = seek?.way { true } else { false } }

  /// By so much that it wouldn't be the end there.
  var isSentBack: Bool {
    guard isSeekSent, let place = seek?.place, let duration = reading.duration else { return false }
    return Double(place) / 1000 < duration - 5
  }

  private func land() {
    keeper.seekLanded()
    seek = nil
    seekChanged = true
  }

  // MARK: how things stand

  private var isLive: Bool { reading.shown.isLive }

  /// The engine has picked its route.
  func picked(_ route: SkyRoute) {
    self.route = route
    loadRoute = route
  }

  /// Makes `reading` from the engine's word. Nil: no engine is at it.
  func read(_ word: BackendReading?, _ settings: SkySettings, isAway: Bool, hasNetwork: Bool, now: Double) {
    // An engine that has stopped by itself says "paused", and nobody has paused it.
    if question == nil, let word, ![.idle, .ended, .error].contains(word.phase) { isPaused = word.snapshot.paused }
    let phase = stage == .loaded ? word?.phase ?? .loading : .loading
    let state = StateMapper.state(
      phase, hasBeenReady: hasBeenReady, pictureIsUp: word?.pictureIsUp ?? false,
      needsPicture: !isAway && (word?.needsPicture ?? true))
    let doubt = stage == .loaded && word?.snapshot.isLive == true ? word?.doubt : nil
    if stage == .loaded, let word { isUnfinished = word.doubt?.isListed == true && !proof.isLive }
    if stage == .loaded, let word, word.snapshot.isLive {
      // Without a network AVPlayer reads the playlist as little as in a pause.
      let isRead = !isPaused && (hasNetwork || request.source.kind == .local)
      if word.doubt == nil { proof.isCertain() } else { proof.look(at: isRead ? doubt : nil, now: now) }
    }
    var shown = word.map(listedAsAFilm) ?? SkySnapshot()
    shown.state = state
    shown.paused = isPaused
    shown.playing = phase == .playing && state == .ready
    // An engine forgets them with every load.
    shown.rate = settings.rate
    shown.volume = settings.volume
    shown.route = route
    if state == .ready, !hasShown { showsFirst(shown) }
    // Before its picture an engine's clock says anything. A live stream has no place until it has begun once.
    let hasClock = hasShown || !hasBeenReady && shown.isLive

    let ahead = word?.aheadMs ?? 0
    let seen = keeper.show(shown, hasClock: hasClock, aheadMs: ahead)
    reading = SkyReading(
      shown: seen, hasBeenReady: hasBeenReady, pictureIsUp: hasShown,
      isSeeking: keeper.isSeeking, bytes: word?.bytes ?? 0, targetDuration: word?.targetDuration,
      readerIsIdle: word?.readerIsIdle ?? false, hasNetwork: hasNetwork || request.source.kind == .local,
      isPlayedOut: seen.isLive && word?.isPlayedOut == true, leavesTheEdgeIn: word?.leavesTheEdgeIn,
      unseenAt: isAway ? nil : word.flatMap(unseenPlace))
    reading.isAsking = word?.isAsking ?? false
    reading.isUnfinished = isUnfinished
    // A seek's target is nobody's reckoning.
    if seen.positionMs == shown.positionMs { reading.aheadMs = ahead }
    if stage == .loaded, reading.shown.isLive { hasBeenLive = true }
    if stage == .loaded, reading.shown.isSeekable, !reading.shown.isLive { hasBeenSeekable = true }
    if let word { hasPlaylist = word.hasPlaylist }
    if stage == .loaded { held = word?.held }
    // mpv only says how far it has read, and in any stall the picture stands there. Many playlists round the lengths of
    // their segments, so over a long film the picture may end before the list does.
    let isFoundOut = doubt?.isListed == true && doubt?.segment != nil && !proof.isLive
    let end = isFoundOut ? proof.length ?? doubt?.end : nil
    // Behind a skip back AVPlayer stands for a moment too, with more to play. The server isn't asked then.
    let hasMore = reading.bufferEnd >= reading.position + 3
    waitsForItsList =
      state == .buffering && reading.wantsPlay && !reading.isSeeking && reading.hasNetwork && !hasMore
      && end.map { reading.position > $0 - max(3, $0 / 100) } == true
    reading.isAtItsListsEnd = waitsForItsList && proof.length != nil
    if stage == .loaded, word?.isFarFromItsEdge == true, reading.shown.isLive { leavesForItsEdge() }
  }

  /// It began as a film, and is a channel. Once, and not where the viewer has paused it or goes somewhere else. Where
  /// it only waits for the app's return, or for the end of a call, it leaves after that.
  private func leavesForItsEdge() {
    guard !hasLeftForItsEdge, !isHeld, wait == nil else { return }
    hasLeftForItsEdge = true
    if !isPaused, seek == nil, !reading.shown.atLiveEdge { takeSeek(to: nil, keyframe: true) }
  }

  /// What the viewer gets to see of it: `reading` is for whoever has to know how the engine plays it. Of a stream that
  /// may still be a film it says that nobody knows its length, and what there is of it by now.
  var shown: SkySnapshot {
    var shown = asFarAsKnown(reading.shown)
    guard let held, !shown.isLive, shown.durationMs == 0, shown.seekableEndMs == nil,
      ![.ended, .failed].contains(shown.state)
    else { return shown }
    shown.isSeekable = true
    shown.seekableStartMs = Int64(milliseconds: held.lowerBound)
    shown.seekableEndMs = Int64(milliseconds: held.upperBound)
    return shown
  }

  /// What a playlist lists from its beginning on is a film for everybody here, until it is known to be none: it keeps
  /// its place in every new load, waits as long as one, and has an end. At a channel's edge the film would be lost.
  private func listedAsAFilm(_ word: BackendReading) -> SkySnapshot {
    word.doubt?.isListed == true ? asFarAsKnown(word.snapshot) : word.snapshot
  }

  private func asFarAsKnown(_ snapshot: SkySnapshot) -> SkySnapshot {
    guard snapshot.isLive, !proof.isLive else { return snapshot }
    var film = snapshot
    (film.isLive, film.atLiveEdge, film.liveOffsetMs) = (false, false, nil)
    film.durationMs = proof.length.map { Int64(milliseconds: $0) } ?? 0
    // With a length one can go everywhere in it.
    if proof.length != nil { (film.seekableStartMs, film.seekableEndMs) = (nil, nil) }
    return film
  }

  private func unseenPlace(_ word: BackendReading) -> Double? {
    guard stage == .loaded, word.needsPicture, word.isInWindow, !word.pictureIsUp else { return nil }
    return Double(word.snapshot.positionMs) / 1000
  }

  private func showsFirst(_ now: SkySnapshot) {
    let hasPlace = hasBeenReady
    hasShown = true
    hasBeenReady = true
    if seek?.way == .byLoad { return land() }
    // A channel that is loaded again begins a few segments before the place where it stood. Where that place is the
    // last there is, the picture waits there for what is new.
    guard hasPlace, now.isLive, now.isSeekable, seek == nil, now.positionMs < keeper.placeMs else { return }
    takeSeek(to: keeper.placeMs, keyframe: false)
  }

  /// The last snapshot of this open.
  func last(_ state: SkyPlaybackState, _ word: BackendReading?, _ settings: SkySettings) -> SkySnapshot {
    var last = word.map(listedAsAFilm) ?? SkySnapshot()
    last.state = state
    last.paused = isPaused
    last.rate = settings.rate
    last.volume = settings.volume
    last.route = route
    return asFarAsKnown(keeper.show(last))
  }

  // MARK: tracks

  /// True where the engine can hear of it now. Else `picksToTell` says it once the load is through.
  func pick(_ type: SkyTrackType, id: String) -> Bool {
    let pick: SkyPicks.Pick
    switch id {
    case SkyTrack.autoId: pick = .auto
    case SkyTrack.offId: pick = .off
    default:
      guard let track = tracks.first(where: { $0.type == type && $0.id == id }) else { return false }
      pick = .track(track)
    }
    picks[type] = pick
    return tellsNow()
  }

  func pickSecond(id: String?) -> Bool {
    let track = tracks.first { $0.type == .text && $0.id == id }
    guard id == nil || track != nil else { return false }
    picks.secondText = track
    return tellsNow()
  }

  private func tellsNow() -> Bool {
    if stage == .loaded { known = picks }
    return stage == .loaded
  }

  /// The tracks, if they are others than Dart knows.
  func tracksToTell() -> [SkyTrack]? {
    guard stage == .loaded, let listed, listed != tracks else { return nil }
    tracks = listed
    return tracks
  }

  /// What the viewer has chosen while the engine was loading.
  func picksToTell() -> (tracks: [(type: SkyTrackType, id: String)], isSecondNew: Bool) {
    defer { known = picks }
    let changed = SkyTrackType.allCases.filter { picks[$0] != known[$0] }
    return (changed.map { ($0, picks[$0].id(in: tracks)) }, picks.secondText != known.secondText)
  }

  var secondId: String? { picks.secondText.flatMap { TrackChoice.find($0, in: tracks)?.id } }

  // MARK: files

  func add(_ file: File) { files.append(file) }

  /// False: somebody has answered already, for a load or an open that is over.
  func answered(_ file: File, isTaken: Bool) -> Bool {
    guard let place = files.firstIndex(where: { $0 === file }) else { return false }
    files.remove(at: place)
    if isTaken {
      picks.added.append(file.subtitle)
      // Whoever brings a file wants to read it: from now on it is their choice.
      if let track = tracks.first(where: { $0.type == .text && $0.selected }) { picks.text = .track(track) }
      known = picks
    }
    return true
  }

  func takeFiles() -> [File] {
    defer { files = [] }
    return files
  }
}
