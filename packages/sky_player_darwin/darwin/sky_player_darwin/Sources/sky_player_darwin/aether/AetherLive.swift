import AVFoundation
import AetherEngine
import Combine
import SkyPlayerCore
import os

/// What is special about a live stream: one clock for all of an open, the window that one can go back in, the way to its
/// edge, and a source that goes away and comes back.
///
/// On the routes where the engine reads the source it knows the window itself. What AVPlayer reads has to be asked of
/// its item, and not all that it says is true: see `ChannelWindow`.
@MainActor
final class AetherLive: AetherPart {
  private unowned let backend: AetherBackend
  private var timeline = LiveTimeline()
  /// Of AVPlayer's item, where it reads the source by itself.
  private var item = ChannelWindow()
  private var segment: Double?
  /// How far that window ends before the stream does.
  private var holdBack = 0.0
  /// Each item gets a new one: what comes back about an older one is dropped.
  private var looks = 0
  private var isAsking = false
  private var wait = NeedlessWait()
  /// It should play, has shown its picture, and stands.
  private var waitsSince: Double?
  private var pausedAt: Double?
  /// Where it is going, on a clock that is new to it.
  private var goal: Double?
  /// The last look has found a film before the place where it was.
  private var isInDoubt = false
  private var source = LostSource()
  /// Known for sure to be one.
  private(set) var isChannel = false
  /// By its playlist.
  private var isProven = false
  /// Where the viewer wants a film to begin that is opened as a channel. Nil: nobody has said it.
  private var start: Double?
  /// It has begun there, and not where a channel does.
  private var beganAsAFilm = false
  /// Where the item's window begins, as long as it may be a film.
  private var windowStart: Double?
  /// That was earlier in the stream once.
  private var hasLetGo = false
  /// Its playlist, as it was when somebody looked last. A later load of the same source goes on from there.
  private var list: HlsProbe.List?
  private var listLook: Task<Void, Never>?
  private var (listLookAt, logLookAt) = (-Double.infinity, -Double.infinity)
  /// Until its server is asked for the playlist again: longer each time that it says nothing.
  private var listPause = 5.0
  /// So often AVPlayer has found other addresses behind the numbers of its playlist.
  private var refusals = 0
  /// By that it reads its playlist no more, and nobody has asked the server about it yet, or it is a channel.
  private var isRefused = false
  /// The playlist of a channel that has stood, and where its window ended then, on the open's clock.
  private var stood: (list: HlsProbe.List, edge: Double)?
  private var standLook: Task<Void, Never>?
  /// So long the film has been already, by all that AVPlayer has said.
  private var knownLength = 0.0
  /// Of a stream in one file, as long as it may be a film.
  private var file: EndlessFile?
  /// AVPlayer's item, once it has played to its end, and where that was. See `hasPlayedOut`.
  private weak var playedOut: AVPlayerItem?
  private var playedTo = 0.0
  /// How often the engine has asked a server again where its answer was over.
  private let answers = OSAllocatedUnfairLock(initialState: 0)
  private var sinks: Set<AnyCancellable> = []

  /// Goes on while the device sleeps, as the stream does.
  private let begin = ContinuousClock.now
  private var now: Double { begin.duration(to: .now) / .seconds(1) }

  init(_ backend: AetherBackend) {
    self.backend = backend
    backend.engine.clock.$currentTime.sink { [weak self] in self?.plays(at: $0) }.store(in: &sinks)
    backend.engine.liveSourceReset.receive(on: DispatchQueue.main).sink { [weak self] in
      MainActor.assumeIsolated { self?.sourceIsGone() }
    }.store(in: &sinks)
    NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] note in
        MainActor.assumeIsolated { self?.hasEnded(note.object as? AVPlayerItem) }
      }.store(in: &sinks)
    // It wants an address, or none to take the same again.
    backend.engine.liveReopenURL = { [answers] _ in
      answers.withLock { $0 += 1 }
      return nil
    }
  }

  private var engine: AetherEngine { backend.engine }
  private var isBypass: Bool { engine.videoRoute == .remoteBypass }

  // MARK: - loads

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) {
    let request = load.request
    if !load.hasPlayed {
      (timeline, isChannel, list, stood) = (LiveTimeline(), request.source.isLiveHint == true, nil, nil)
    }
    forget()
    start = request.source.isLiveHint == true ? nil : request.startMs.map { Double($0) / 1000 }
    options.liveEdgeCushionSeconds = request.liveTargetOffsetMs.map { Double($0) / 1000 }
    if request.source.isLiveHint == true, request.source.format == .progressive { options.goLive(plan(request.budget)) }
  }

  /// As `SourceProbe.isLive` found it out. Opened as a film it would end where its first buffer does.
  func plan(_ budget: SkyBudget) -> AetherBufferPlan { AetherBufferPlan(budget, isLive: true) }

  func didLoad(_ probe: SourceProbe?) {
    // By the time that has passed it would be further on. An encoder that has stood has nothing new.
    hasNewClock(edge: stood.flatMap { stood in backend.hls.list?.grown(since: stood.list).map { stood.edge + $0 } })
  }

  /// The engine has opened it by itself, and nobody has looked at its playlist for that.
  func didReload() {
    file = nil
    hasNewClock(edge: nil)
  }

  func end() { forget() }

  /// Nobody has called it a channel, and nothing tells yet that it is a film.
  func comesInOneFile() { file = EndlessFile(answers: answers.withLock { $0 }, now: now) }

  private func forget() {
    timeline.itemChanged()
    itemIsNew()
    (segment, holdBack, pausedAt, start) = (nil, 0, nil, nil)
    listLook?.cancel()
    endsItsStand()
    (beganAsAFilm, isProven, listLook, knownLength, file) = (false, false, nil, 0, nil)
    source = LostSource()
  }

  /// Another item. Whoever opens such a film finds the same places in it. Only a channel's go on with the time.
  private func hasNewClock(edge: Double?) {
    if mayBeFilm {
      timeline = LiveTimeline()
    } else {
      timeline.itemChanged(edge: edge)
      if edge == nil { stood = nil }
    }
    itemIsNew()
    ask()
  }

  /// Its playlist has no last line, and nobody knows it for a channel. Many a film's hasn't either, and that of one that
  /// is still being made.
  var mayBeFilm: Bool { !isChannel && backend.hls.plan?.answer?.isLive == true }

  /// Then only what no film ever does makes a channel of it.
  private var isKnownFilm: Bool { backend.source?.isKnownFilm == true }

  /// Where AVPlayer can't play what such a playlist lists, the engine reads it by itself, as a channel: from its end on,
  /// and there is no way back in it.
  var losesItsStart: Bool { mayBeFilm && engine.isLive && !isBypass }

  /// AVPlayer begins what has no last line near its end. A film begins at `place`, or where the viewer has asked for it.
  func begins(at place: Double?) async {
    guard mayBeFilm, engine.isLive else { return }
    if let new = backend.hls.plan?.answer?.list {
      // By what an earlier load has seen of it.
      if let list, new.isNoFilm(since: list, known: 0, isKnownFilm: isKnownFilm) {
        beganAsAFilm = true
        return isFoundOut()
      }
      list = new
    }
    guard isBypass, let player = engine.currentAVPlayer else { return await waitsForItsNextPart() }
    let place = place ?? start ?? 0
    (start, beganAsAFilm) = (nil, true)
    // Behind its end nothing ever comes. One that is still being made has grown since somebody looked.
    let last = backend.hls.plan?.answer?.length.map { max($0, knownLength) - 3 }.map { max($0, 0) } ?? place
    // Sent to 0 itself AVPlayer asks for no part there, and its clock runs over a standing picture until it comes to
    // what it has loaded at the end (27.3).
    let time = max(min(place, last), 0.01)
    goes(to: time)
    _ = await player.seek(
      to: CMTime(seconds: time, preferredTimescale: 90_000), toleranceBefore: .zero, toleranceAfter: .zero)
    hasArrived()
  }

  private func itemIsNew() {
    item = ChannelWindow()
    (windowStart, hasLetGo, isRefused, refusals) = (nil, false, false, 0)
    wait = NeedlessWait()
    (goal, isInDoubt, listPause) = (nil, false, 5)
    asksAnew()
  }

  // MARK: - how things stand

  func look(at reading: SkyReading, now _: Double) {
    guard engine.isLive else { return }
    // mpv has an end for it. But that would take the picture out of its window, or from the TV. Of a playlist the window
    // says nothing: all of that is there at once.
    if backend.isLoaded, !isBypass, !backend.tracks.isOutside,
      file?.isAFilm(window: engine.seekableLiveRange, answers: answers.withLock { $0 }, now: now) == true
    {
      return backend.isGivenUp(FailureMapper.noLength)
    }
    // Of a stream without a playlist that says only how the engine plays it.
    isChannel = isChannel || mayBeFilm && reading.shown.isLive
    if !reading.shown.paused {
      if let pausedAt, now - pausedAt >= Self.longPause { item.wakes() }
      pausedAt = nil
    } else {
      pausedAt = pausedAt ?? now
    }
    // Within two parts of the end of a playlist without a last line AVPlayer never begins by itself, whatever it has
    // loaded: it keeps so far from a channel's end (measured on macOS 27.3).
    let hasBegun = reading.pictureIsUp || mayBeFilm && backend.isLoaded
    let isWaiting = !reading.shown.paused && !reading.shown.playing && hasBegun && !reading.isSeeking
    if isWaiting { waitsSince = waitsSince ?? now } else { endsItsStand() }
    looksWhileItStands()
    ask()
    if reading.shown.playing {
      source.plays(now: now)
      // It has gone on, and so has the time.
      if !timeline.isNew { stood = nil }
    }
  }

  /// It has played all that there is. AVPlayer gives up after a while, and its next item begins three parts before the
  /// end. Where nobody dates them only the numbers of its playlist say how far that is.
  private func looksWhileItStands() {
    guard isChannel, isBypass, standLook == nil, let waitsSince, now - waitsSince >= 4, let source = backend.source,
      source.format == .hls, let edge = timeline.window?.upperBound
    else { return }
    standLook = Task { [weak self] in
      guard let list = await HlsProbe.look(at: source)?.list, !Task.isCancelled else { return }
      self?.stood = (list, edge)
    }
  }

  /// Its next item may have to be led back to the place where it stood.
  var hasStood: Bool { stood != nil }

  private func endsItsStand() {
    standLook?.cancel()
    (waitsSince, standLook) = (nil, nil)
  }

  /// AVPlayer lets go of a stream after some minutes.
  private static let longPause = 60.0

  private func ask() {
    guard isBypass, engine.isLive, !isAsking, let current = engine.currentAVPlayerItem else { return }
    isAsking = true
    let (mine, place) = (looks, timeline.lastPosition)
    // Nobody gets a note of a refusal.
    let withRefusals = mayBeFilm && now - logLookAt >= 3
    if withRefusals { logLookAt = now }
    ItemLook.take(at: current, withRefusals: withRefusals) { [weak self] look in
      if let self, mine == looks { hear(look, since: place) }
    }
  }

  /// `place`: where it was when it was asked.
  private func hear(_ look: ItemLook, since place: Double) {
    isAsking = false
    (segment, holdBack) = (look.segment, look.holdBack ?? 0)
    // On its way somewhere else the item's clock is there already, or still here.
    guard !backend.isSeeking else { return }
    // At 0 with nothing there it is nowhere yet.
    if look.time != 0 || look.behind != nil {
      if let goal, abs(look.time - goal) > 10 { return backend.isGivenUp(FailureMapper.lostConnection) }
      goal = nil
      if timeline.hasGoneBack(to: look.time, since: place) {
        // Of a film nobody knows then where in it that is. That somebody has sent it there may be said a moment later.
        if mayBeFilm {
          if isInDoubt { backend.isGivenUp(FailureMapper.lostConnection) }
          isInDoubt = true
          return
        }
        timeline.startsOver()
        stood = nil
        itemIsNew()
      }
      isInDoubt = false
    }
    let (wasNew, wasPlayedOut) = (timeline.isNew, item.isPlayedOut(at: look.time))
    item.see(
      look.window, loaded: look.loaded, time: look.time, holdBack: look.holdBack, isWaiting: waitsSince != nil,
      mayBeFilm: mayBeFilm, isKnownFilm: isKnownFilm, now: now)
    if mayBeFilm {
      if let window = item.window { knownLength = max(knownLength, window.upperBound + holdBack) }
      looksAtItsBeginning(look.window)
      if item.isNoFilm { isFoundOut() }
      if look.refusals > refusals { (refusals, isRefused, listLookAt) = (look.refusals, true, -.infinity) }
      // Where the server says nothing it is asked again.
      if item.isInDoubt || isRefused, now - listLookAt >= listPause { asksItsList() }
    }
    if item.isOver {
      timeline.playsOn(time: look.time, date: look.date, loaded: look.loaded, now: now)
    } else {
      timeline.see(
        time: look.time, window: item.window, date: look.date, isLoaded: look.behind != nil, loaded: look.loaded,
        now: now)
    }
    if wasNew != timeline.isNew || wasPlayedOut != item.isPlayedOut(at: look.time) { backend.lookSoon() }
    let endOfList = mayBeFilm && knownLength > 0 ? knownLength : nil
    if wait.look(
      isWaiting: waitsSince != nil, at: look.time, pieces: look.pieces, segment: segment, endOfList: endOfList,
      now: now)
    {
      engine.currentAVPlayer?.playImmediately(atRate: Float(backend.settings.rate))
    }
  }

  /// Where the window begins later than before its playlist may have let go of its first segments, and no film's does.
  /// The playlist itself says whether it has.
  private func looksAtItsBeginning(_ window: ClosedRange<Double>?) {
    guard let window else { return }
    // Of a silent server AVPlayer knows no more than the end for a while.
    guard let old = windowStart, window.lowerBound >= old else {
      windowStart = window.lowerBound
      return
    }
    guard window.lowerBound > old + 0.5 else { return }
    hasLetGo = true
    if asksItsList() { windowStart = window.lowerBound }
  }

  /// False: somebody is asking it already.
  @discardableResult
  private func asksItsList() -> Bool {
    guard listLook == nil else { return false }
    listLookAt = now
    listLook = Task { [weak self] in
      guard let self else { return }
      let isNoFilm = await looksAtItsList(seconds: 5)
      guard !Task.isCancelled else { return }
      listLook = nil
      listPause = isNoFilm == nil ? min(listPause * 2, 60) : 5
      guard let isNoFilm else { return }
      if isNoFilm { return isFoundOut() }
      isRefused = false
      item.isAFilm()
    }
    return true
  }

  /// Whether its playlist counts from another number than at the last look, or has lost much of what it had. Nil: nobody
  /// can say.
  private func looksAtItsList(seconds: Double) async -> Bool? {
    let mine = backend.number
    guard let old = list ?? backend.hls.plan?.answer?.list, let new = await HlsProbe.look(at: old, seconds: seconds),
      mine == backend.number, !Task.isCancelled
    else { return nil }
    list = new
    return new.isNoFilm(since: old, known: knownLength, isKnownFilm: isKnownFilm)
  }

  /// Somebody knows for sure that it is a channel.
  func isFoundOut() {
    isProven = true
    guard !isChannel else { return }
    isChannel = true
    backend.lookSoon()
  }

  /// The engine reads it by itself and is at its end already. A film has to begin somewhere else, and only mpv can do
  /// that. A channel is right there, and soon lets go of a part: so it gets the time for it. What counts from its first
  /// part on hasn't let go of any.
  private func waitsForItsNextPart() async {
    guard let answer = backend.hls.plan?.answer, let list = answer.list, list.firstNumber > 1 else { return }
    let mine = backend.number
    for _ in 0..<3 {
      try? await Task.sleep(for: .seconds(min(answer.targetDuration ?? 6, 10) / 2))
      guard mine == backend.number, mayBeFilm else { return }
      if await looksAtItsList(seconds: 3) == true { return isFoundOut() }
    }
  }

  func complete(_ reading: inout BackendReading) {
    guard engine.isLive else { return }
    if !isBypass, backend.isLoaded, reading.pictureIsUp || !reading.needsPicture {
      timeline.see(time: engine.currentTime, window: engine.seekableLiveRange, now: now)
    }
    reading.snapshot.isLive = true
    reading.snapshot.durationMs = 0
    if !isChannel {
      reading.doubt = LiveProof.Doubt(
        end: timeline.window.map { $0.upperBound + holdBack }, segment: segment,
        isListed: backend.hls.plan?.answer?.isLive == true)
    }
    // Where its encoder has begun again it plays what it has first: the new stream may be too short to begin in.
    let goesOn = !isBypass || item.isWhole && !isRefused
    reading.isFarFromItsEdge = isChannel && beganAsAFilm && (hasLetGo || isProven) && goesOn
    reading.targetDuration = segment
    reading.isPlayedOut = isBypass && item.isPlayedOut(at: engine.currentTime)

    let isLost = timeline.isNew || isBypass && timeline.hasGoneBack(to: engine.currentTime)
    let position = isLost ? timeline.lastPosition : timeline.position(of: engine.currentTime)
    let loaded = isLost ? position : timeline.position(of: engine.bufferedPosition)
    reading.snapshot.positionMs = Int64(milliseconds: position)
    reading.snapshot.bufferedMs = Int64(milliseconds: loaded)
    // Nobody can say yet where in the stream that picture is.
    if timeline.isNew { (reading.pictureIsUp, reading.needsPicture) = (false, true) }

    let (window, now) = (timeline.window, now)
    reading.snapshot.isSeekable = window != nil
    reading.snapshot.seekableStartMs = window.map { Int64(milliseconds: $0.lowerBound) }
    // The end moves on by whole segments, and the picture plays into what comes behind it.
    reading.snapshot.seekableEndMs = window.map { Int64(milliseconds: max($0.upperBound, position)) }
    reading.snapshot.liveOffsetMs = timeline.offsetFromTheEdge(of: position, now: now).map { Int64(milliseconds: $0) }
    reading.snapshot.atLiveEdge = timeline.isAtTheEdge(position, now: now) ?? engine.isAtLiveEdge
    reading.leavesTheEdgeIn = timeline.leavesTheEdge(at: position, now: now)
  }

  /// The end of the open's clock, for a channel that is over.
  func position(of time: Double) -> Double { engine.isLive ? timeline.position(of: time) : time }

  // MARK: - seeks

  /// Where the engine has to go.
  func time(of position: Double) -> Double { engine.isLive ? timeline.itemTime(of: position) : position }

  /// The engine goes no further than to the window's end, and AVPlayer goes on to the last that the channel has. After a
  /// new load that may be the place where the viewer was. True: it was sent there.
  func goesBehindTheWindow(to time: Double) async -> Bool {
    guard isBypass, engine.isLive, let edge = item.edge, time > edge, let player = engine.currentAVPlayer else {
      return false
    }
    let time = CMTime(seconds: time, preferredTimescale: 90_000)
    // False where another seek came: that one counts then.
    _ = await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
    return true
  }

  private func plays(at time: Double) {
    if isBypass, engine.isLive { timeline.goesOn(to: time, now: now) }
  }

  /// Where a channel's server falls silent, the engine ends the playlist that AVPlayer has of it. All that was loaded
  /// plays to that end, and there AVPlayer pauses. The engine gives it another item once the server sends again. Until
  /// then one can go back in this one, and whoever pauses it there means it.
  var hasPlayedOut: Bool {
    guard let playedOut, engine.isLive, !isBypass, playedOut === engine.currentAVPlayerItem else { return false }
    return engine.currentTime > playedTo - 1
  }

  private func hasEnded(_ item: AVPlayerItem?) {
    guard let item, item === engine.currentAVPlayerItem else { return }
    (playedOut, playedTo) = (item, engine.currentTime)
    backend.lookSoon()
  }

  /// The engine goes to `time` now.
  func goes(to time: Double) {
    timeline.goesElsewhere(to: time)
    asksAnew()
  }

  /// See `AetherSkips`.
  func isSoughtByOthers() { if mayBeFilm { timeline.isSoughtByOthers() } }

  /// What the item says next is where it is. What it was asked on its way may still be about the place before.
  func hasArrived() { asksAnew() }

  private func asksAnew() {
    looks += 1
    isAsking = false
  }

  /// Where going live leads. Nil: only a new load does.
  var edge: Double? { isBypass ? item.edge : engine.seekableLiveRange?.upperBound }

  /// It goes to the edge now. Where its clock was another one by then, all of it begins anew there.
  func goesToTheEdge() {
    guard isBypass, item.isOver else { return }
    let edge = item.edge
    timeline.jumps(from: engine.currentTime, now: now)
    stood = nil
    itemIsNew()
    goal = edge
  }

  // MARK: - a source that has gone

  /// The engine has tried what it can and leaves the rest to us.
  private func sourceIsGone() {
    guard engine.isLive, backend.isLoaded else { return }
    guard let wait = source.isGone(now: now) else { return backend.isGivenUp(FailureMapper.lostConnection) }
    let mine = backend.number
    if engine.state != .playing { backend.tell { $0.backend(backend, didFail: Self.lost) } }
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, mine == self.backend.number, self.backend.isLoaded else { return }
        // It keeps what it has, and its clock. If it can't, all has to begin anew.
        if !self.engine.retryLiveSourceRecovery() { self.backend.isGivenUp(FailureMapper.lostConnection) }
      }
    }
  }

  private static let lost = FailureMapper.lostConnection.whileTheEngineTries
}
