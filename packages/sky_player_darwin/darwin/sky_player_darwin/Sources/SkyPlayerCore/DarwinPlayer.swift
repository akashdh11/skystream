import Foundation

/// The native half of one Dart engine. It has no engine of its own: it picks the backend for each source, remembers
/// what the viewer has set and chosen, and turns what a backend says into the contract's snapshots and events.
///
/// Its calls are those of the bridge, in the core's types, and none of them waits for anything.
@MainActor
public final class DarwinPlayer {
  public let id: Int64
  private unowned let registry: PlayerRegistry

  private var settings = SkySettings()
  private var surface: (any PlayerSurface)?
  /// The last picture, while the same film opens again.
  private var still: (any PictureStill)? {
    didSet { if still !== oldValue { surface?.show(still: still) } }
  }
  /// This film has had a picture, in this open or in one before it. Until then the engine still has that of another one.
  private var hasPictureOfItsOwn = false
  /// The one that has our picture. It stays after an end and a failure: picture-in-picture and the lock screen do too.
  private var engine: (any PlayerBackend)?
  /// The one before, while it stops and the new one waits for that. Its buttons work until then.
  private var leaving: (any PlayerBackend)?
  /// Nil: nothing is open, or it has ended or failed.
  private var session: PlayerSession?

  // What Dart knows of us.
  private var openId: Int64 = 0
  private var seekId: Int64 = 0
  private var shown = SkySnapshot.idle
  private var scheduler = SnapshotScheduler()
  /// What the system's controls show, and since when.
  private var card: (shown: SkyCard, at: Double)?
  /// The last `videoSize`.
  private var size: SkyEvent?
  private var showsCues = false
  /// The engine's last word. It isn't told while the picture is elsewhere.
  private var lines: (cues: [SkyCue], second: [SkyCue]?) = ([], nil)
  private var isInPip = false
  private var isOnTv = false
  /// Then what Flutter draws isn't where the picture is, and the app may be away.
  private var isElsewhere: Bool { isInPip || isOnTv }
  /// Nil until Dart has called for the first time: nobody would hear it.
  private var told: SkyCapabilities?
  /// The route that `capabilities` stand for.
  private var column: SkyRoute?
  /// Not every source of a route has pictures for the seek bar.
  private var hasPictures = true

  /// What goes out behind the next snapshot.
  private var events: [SkyEvent] = []
  /// Whoever waits for an answer, with the "no" they get if none comes.
  private var owed: [Int: @MainActor () -> Void] = [:]
  private var lastNumber = 0
  /// How often it has asked for the sound.
  private var questions = 0

  // One thing at a time.
  private var inbox: [@MainActor () -> Void] = []
  private var isBusy = false
  private var isDue = false
  private var isGone = false
  private var timer: (due: Double, alarm: any PlayerTimer)?

  init(id: Int64, registry: PlayerRegistry) {
    self.id = id
    self.registry = registry
    // Dart begins with this one by itself.
    _ = scheduler.offer(shown, now: registry.system.now)
  }

  private var now: Double { registry.system.now }

  // MARK: - what Dart asks for

  /// Of the route that plays, or the general answer.
  public var capabilities: SkyCapabilities {
    let can = abilities
    if told == nil { told = can }
    return can
  }

  private var abilities: SkyCapabilities {
    var can = registry.capabilities(of: column, for: session?.request.source)
    can.seekPreviews = can.seekPreviews && hasPictures
    return can
  }

  /// Of the route that would play `source`. Nil is an address that can't be read.
  public func capabilities(for source: SkySource?) -> SkyCapabilities {
    registry.capabilities(of: source.flatMap { registry.decide($0).route }, for: source)
  }

  /// `request` is nil where its address can't be read. That is refused like any other the player can't open.
  public func open(_ request: SkyOpenRequest?, openId: Int64) {
    take { [self] in
      end()
      registry.makeOwner(self)
      self.openId = openId
      scheduler = SnapshotScheduler()
      if let metadata = request?.metadata { settings.metadata = metadata }

      let decision = request.map { registry.decide($0.source) }
      guard let request, let decision, let route = decision.route, let backend = registry.backend(for: decision) else {
        var failure = SkyFailure(kind: .unsupported, message: "The player has no engine for it")
        if case .refused(let reason) = decision { failure = reason }
        shown = SkySnapshot(state: .failed)
        events.append(.failed(failure))
        forgetsPicture()
        return registry.retire()
      }
      if !request.keepsPicture { forgetsPicture() }
      let session = PlayerSession(request, on: backend, route)
      self.session = session
      if hasToWait { session.hold(at: now) }
      begin(session)
    }
  }

  public func stop() {
    take { [self] in
      end()
      forgetsPicture()
      losesItsWindow()
      if registry.isOwner(self) { registry.letGo() }
    }
  }

  public func play() { wish(isPaused: false) }
  public func pause() { wish(isPaused: true) }

  private func wish(isPaused: Bool) {
    take { [self] in
      guard let session else { return }
      session.wishes(isPaused: isPaused, at: now)
      sendWish(session)
    }
  }

  public func seek(toMs position: Int64, keyframe: Bool, seekId: Int64) {
    take { [self] in
      guard let session else { return }
      // Dart waits for a word about it, and may not know yet that there is nothing to seek in.
      guard shown.isSeekable else {
        session.seekChanged = true
        return
      }
      self.seekId = seekId
      // Its number tells Dart that this one is through as well: the film stays where it is.
      guard let place = placeInTheMaking(position) else {
        session.seekChanged = true
        return
      }
      session.takeSeek(to: place, keyframe: keyframe)
      sendSeek(session)
      // In a pause the next try may be long away.
      if session.stage == .waiting { isDue = true }
    }
  }

  /// Of a film in the making only what there is by now can be gone to: the nearest to `place`. Nil: all of it that lies
  /// ahead is behind `place`, and a step on would lead back. Everywhere else it is `place`.
  private func placeInTheMaking(_ place: Int64) -> Int64? {
    guard !shown.isLive, shown.durationMs == 0, let first = shown.seekableStartMs, let last = shown.seekableEndMs
    else { return place }
    let nearest = min(max(place, first), last)
    return nearest < place && nearest <= shown.positionMs ? nil : nearest
  }

  public func seekToLiveEdge() {
    take { [self] in
      guard let session, shown.isLive, shown.isSeekable else { return }
      session.takeSeek(to: nil, keyframe: false)
      sendSeek(session)
      if session.stage == .waiting { isDue = true }
    }
  }

  public func setScrubbing(_ active: Bool) {
    take { [self] in
      guard let session else { return }
      session.isScrubbing = active
      if session.stage != .waiting { session.backend.setScrubbing(active) }
    }
  }

  public func frameStep(backward: Bool) {
    take { [self] in
      if let session, session.stage == .loaded { session.backend.frameStep(backward: backward) }
    }
  }

  /// Whatever outlives an `open` is set here: `change { $0.volume = 0.5 }`.
  public func change(_ edit: (inout SkySettings) -> Void) {
    let old = settings
    edit(&settings)
    guard settings != old else { return }
    take { [self] in
      _ = fitSettings()
      engine?.apply(settings)
      holdOrLetGo()
    }
  }

  public func selectTrack(_ type: SkyTrackType, id: String) {
    take { [self] in
      if let session, session.pick(type, id: id) { session.backend.selectTrack(type, id: id) }
    }
  }

  public func selectSecondarySubtitle(id: String?) {
    take { [self] in
      if let session, session.pickSecond(id: id) { session.backend.selectSecondarySubtitle(id: id) }
    }
  }

  public func preload(_ source: SkySource, budget: SkyBudget) {
    take { [self] in
      let decision = registry.decide(source)
      // Only for the engine that plays now. To wake the other one would cost more than it saves.
      guard let engine, registry.isMade(engine, for: decision),
        registry.capabilities(of: decision.route).preload
      else { return }
      engine.preload(source, budget: budget)
    }
  }

  /// Each of these three answers exactly once, also when `open`, `stop` or `dispose` comes first.
  public func addSubtitle(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void) {
    take { [self] in
      guard let session else { return answer(false) }
      let file = PlayerSession.File(subtitle, answer)
      session.add(file)
      if session.stage == .loaded { hand(file, to: session) }
    }
  }

  public func seekPreview(atMs position: Int64, maxWidth: Int, then answer: @escaping @MainActor (Data?) -> Void) {
    take { [self] in
      guard let session, session.stage == .loaded else { return answer(nil) }
      session.backend.seekPreview(atMs: position, maxWidth: maxWidth, then: owe({ nil }, answer))
    }
  }

  public func enterPictureInPicture(then answer: @escaping @MainActor (Bool) -> Void) {
    take { [self] in
      guard let session, session.stage == .loaded, registry.capabilities(of: session.likelyRoute).pip else {
        return answer(false)
      }
      // Another load may come between "it is on its way" and "it is there", and the window stays for it.
      session.backend.enterPictureInPicture(then: owe({ [weak self] in self?.isInPip ?? false }, answer))
    }
  }

  public func stats() -> SkyStats { engine?.stats() ?? SkyStats() }

  /// The view that shows this player's picture. The one before it is let go.
  public func attach(_ surface: any PlayerSurface) {
    if surface !== self.surface { self.surface?.show(still: nil) }
    self.surface = surface
    engine?.attach(to: surface)
    surface.show(still: still)
  }

  /// Does nothing for a view that isn't the one any more: when Flutter moves it, the new one comes before the old goes.
  public func detach(_ surface: any PlayerSurface) {
    guard surface === self.surface else { return }
    surface.show(still: nil)
    self.surface = nil
    engine?.attach(to: nil)
  }

  // MARK: - what the registry says

  /// `backend` is free for us.
  func load(on backend: any PlayerBackend) {
    take { [self] in
      guard let session, session.backend === backend else { return }
      if engine !== backend {
        forgetLeaving()
        engine = backend
        backend.delegate = self
        if let surface { backend.attach(to: surface) }
      }
      answerAll()
      clearCues()
      card = nil
      if registry.isHeldByCall { session.waits(for: .call) }
      session.loadBegins()
      _ = fitSettings()
      backend.load(session.load(with: settings))
      if !session.isPaused, registry.soundMayBeGone { askForSound(session) }
      if session.isScrubbing { backend.setScrubbing(true) }
    }
  }

  /// Another player has the engines now, and ours has been stopped.
  func giveWay() {
    take { [self] in
      end()
      forgetsPicture()
      leave()
    }
  }

  /// The app has gone or is back, or its picture shows elsewhere.
  func sightChanged() {
    take { [self] in
      holdOrLetGo()
      if !registry.isAway { asksAgain() }
    }
  }

  /// The computer falls asleep, and nothing may sound by itself when it wakes, however soon that is.
  func deviceSleeps() {
    take { [self] in
      guard let session else { return }
      session.wishes(isPaused: true, at: now)
      sendWish(session)
    }
  }

  func factsChanged() {
    if told != nil { take {} }
  }

  /// The last call. The engine has been stopped, if it was ours.
  func dispose() {
    end()
    forgetsPicture()
    leave()
    isGone = true
    inbox = []
    timer?.alarm.cancel()
    timer = nil
  }

  // MARK: - loads and their end

  /// Loads the session's source, on its engine.
  private func begin(_ session: PlayerSession) {
    keepsPicture()
    session.knock = nil
    session.isOut()
    registry.prepare(session.backend)
    // The one before has been told to stop.
    if engine !== session.backend { takeOff() }
  }

  /// The engine lets go of its picture with the next load, and with every stop. Where one is kept already, nothing has
  /// shown since.
  private func keepsPicture() {
    if hasPictureOfItsOwn, still == nil, surface != nil, !isElsewhere { still = engine?.still() }
  }

  private func forgetsPicture() { (still, hasPictureOfItsOwn) = (nil, false) }

  /// The engines work for somebody else from now on.
  private func leave() {
    takeOff()
    forgetLeaving()
  }

  private func takeOff() {
    guard let old = engine else { return }
    (engine, leaving) = (nil, old)
    old.attach(to: nil)
    losesItsWindow()
  }

  /// The engine closes it, and may say so only when somebody else plays on it.
  private func losesItsWindow() {
    if isInPip { events.append(.pip(false)) }
    (isInPip, isOnTv) = (false, false)
  }

  private func forgetLeaving() {
    leaving?.delegate = nil
    leaving = nil
  }

  /// This open is over, and whoever still waits for an answer gets it. Without a last snapshot the player is idle.
  private func end(with last: SkySnapshot = .idle) {
    answerAll()
    for file in session?.takeFiles() ?? [] { file.answer(false) }
    events.removeAll(where: \.isAboutSource)
    clearCues()
    session = nil
    shown = last
    if last.state == .idle { (column, size, hasPictures) = (nil, nil, true) }
  }

  /// `place`: where the source has nothing more, in seconds. Nil: where the picture is.
  private func fail(_ finding: FailureMapper.Finding, at place: Double? = nil, _ session: PlayerSession) {
    isDue = true
    let isLasting = !finding.failure.recoverable
    if isLasting, moves(session, after: finding) { return }
    if isLasting { session.isOut() }
    count(finding, at: place, session)
  }

  private func count(_ finding: FailureMapper.Finding, at place: Double? = nil, _ session: PlayerSession) {
    let step = session.policy.failed(finding, on: session.loadRoute, reading: session.reading, now: now)
    if case .giveUp = step, finding.cause == .refused, finding.failure.kind != .expired,
      EndVerdict.onlyTheTailIsMissing(session.reading, at: place)
    {
      return end(with: session.last(.ended, nil, settings))
    }
    act(step, session)
    // It was silent for too long, and it may find its server again before the next try. What it has loaded would play on
    // while the server is asked, and once more behind the answer.
    if session === self.session, session.policy.isBetweenTries || session.knock != nil, engine === session.backend {
      engine?.pause()
    }
  }

  /// mpv never takes over the window that there is, nor the TV. It has one of its own only where the app is in front, and
  /// there its picture is on the app's page at once. Else the window stays, for the app's next source.
  private var wouldBeSeenOnMpv: Bool {
    !isElsewhere || !isOnTv && !registry.isAway && surface != nil && registry.capabilities(of: .mpv).pip
  }

  /// Whether the other engine takes the source: once in an open.
  private func moves(_ session: PlayerSession, after finding: FailureMapper.Finding) -> Bool {
    guard finding.cause != .noFilm, finding != FailureMapper.noPicture || wouldBeSeenOnMpv else { return false }
    let next = session.budget.take(
      after: finding.failure, of: session.request.source, on: session.loadRoute, hasBeenReady: session.hasBeenReady,
      onlyAetherMinds: finding.cause == .onlyAether)
    guard let next, let route = next.route, let backend = registry.backend(for: next) else { return false }
    if session.hasBeenReady {
      // An engine that gets bytes and never shows a picture would go on for ever, if the policy knew of no outage.
      act(session.policy.failed(finding.whileTheEngineTries, on: nil, reading: session.reading, now: now), session)
    } else {
      events.append(.failed(finding.whileTheEngineTries.failure))
    }
    session.move(to: backend, route, after: finding)
    begin(session)
    return true
  }

  private func act(_ step: RecoveryPolicy.Step, _ session: PlayerSession) {
    switch step {
    case .nothing: break
    case .tell(let failure): events.append(.failed(failure))
    case .tryAgain: if session.asksFirst { ask(session) } else { begin(session) }
    case .fail(let finding): fail(finding, session)
    case .giveUp(let failure):
      end(with: session.last(.failed, nil, settings))
      // The app may open it again, and by then the engine may be let go.
      keepsPicture()
      events.append(.failed(failure))
      if !isInPip { session.backend.callPictureInPictureOff() }
      registry.retire()
    }
  }

  /// One byte tells whether the server lets us in again. A whole load would ask it several times.
  private func ask(_ session: PlayerSession) {
    guard session.knock == nil else { return }
    questions += 1
    let mine = questions
    session.knock = mine
    registry.system.ask(session.request.source) { [weak self, weak session] no in
      self?.take {
        guard let self, let session, session === self.session, session.knock == mine else { return }
        session.knock = nil
        self.isDue = true
        // A page may only say that the server is back soon. The engine finds out, and the film has its minute.
        if let no, no != FailureMapper.pageInstead { self.count(no, session) } else { self.begin(session) }
      }
    }
  }

  // MARK: - one thing at a time

  /// The only way in, for Dart, for an engine and for the timer. What an engine says in the middle of a call waits until
  /// that call is through. Then Dart hears of all of it: one snapshot, and the events behind it.
  private func take(_ work: @escaping @MainActor () -> Void) {
    guard !isGone else { return }
    inbox.append(work)
    guard !isBusy else { return }
    isBusy = true
    if told == nil { told = abilities }
    while true {
      drain()
      look()
      guard isDue || !inbox.isEmpty else { break }
      if inbox.isEmpty {
        isDue = false
        judge()
      }
    }
    isBusy = false
    setTimer()
    guard registry.isOwner(self) else { return }
    registry.stayAwake(registry.platform == .macOS ? isWaitedFor : isSilent)
    registry.pictureIsElsewhere(isElsewhere)
  }

  private func drain() {
    while !inbox.isEmpty { inbox.removeFirst()() }
  }

  /// Reads the engine, and tells Dart what is new.
  private func look() {
    guard !isGone else { return }
    // Another player has just taken it, and it has stopped: what it says now, 0:00 and no length, isn't about ours.
    if session != nil, !registry.isOwner(self) { return }
    var isWaitedFor = false
    if let session {
      let word = session.stage == .waiting ? nil : session.backend.reading()
      if let route = word?.snapshot.route { session.picked(route) }
      if fitSettings() { engine?.apply(settings) }
      let wish = session.isPaused
      session.read(word, settings, isAway: registry.isAway, hasNetwork: registry.system.hasNetwork, now: now)
      if session.isPaused != wish { isDue = true }
      if session.hasBeenReady { hasPictureOfItsOwn = true }
      shown = session.shown
      column = session.likelyRoute
      hasPictures = word?.hasPictures ?? hasPictures
      // Where nobody looks an engine says nothing of its picture.
      if still != nil, let word, word.pictureIsUp || !word.needsPicture && session.stage == .loaded { still = nil }
      isWaitedFor = session.seekChanged
      session.seekChanged = false
      sendSeek(session)
    } else {
      shown.rate = settings.rate
      shown.volume = settings.volume
    }

    if let width = shown.videoWidth, let height = shown.videoHeight {
      let new = SkyEvent.videoSize(width: width, height: height)
      if new != size {
        size = new
        events.insert(new, at: 0)
        isWaitedFor = true
      }
    }
    if scheduler.offer(shown, seekChanged: isWaitedFor, now: now) {
      registry.outbox.show(shown, openId: openId, seekId: seekId, of: id)
    }
    showCard()
    let can = abilities
    if can != told {
      told = can
      events.append(.capabilities(can))
    }
    let news = events
    events = []
    for event in news { registry.outbox.tell(event, openId: openId, of: id) }
  }

  /// On the engine that has our picture. Behind an end the card stays until something else comes.
  private func showCard() {
    guard let engine, shown.state != .idle, session == nil || session?.backend === engine else { return }
    let length = shown.durationMs > 0 || shown.isLive ? shown.durationMs : settings.metadata?.durationMs ?? 0
    let new = SkyCard(
      metadata: settings.metadata, positionMs: shown.positionMs, durationMs: length,
      rate: shown.playing ? shown.rate : 0, isPaused: shown.paused || session == nil, isLive: shown.isLive,
      isSeekable: shown.isSeekable && settings.offersSeek)
    if let card, new.isShown(by: card.shown, after: now - card.at) { return }
    card = (new, now)
    engine.show(new)
  }

  /// What only time tells: whether the engine gets on, and whether the next try is due. Not at every look: two that
  /// follow at once see the same place, and it would count as standing still.
  private func judge() {
    // It isn't the engine's fault that it stands while the sound is on its way. The next try waits for no answer.
    guard let session, session.question == nil || session.stage == .waiting else { return }
    if session.stage != .waiting {
      let load = session.loads
      session.backend.look(at: session.reading, now: now)
      if !inbox.isEmpty {
        drain()
        guard session === self.session, session.loads == load, session.stage != .waiting else { return }
        look()
      }
      // The other routes say it themselves when nothing comes any more.
      if !session.waitsForItsList, session.likelyRoute == .aetherBypass || session.likelyRoute == .mpv {
        switch session.watch.look(at: session.reading, now: now) {
        case .nothing: break
        case .jumpToEdge:
          session.takeSeek(to: nil, keyframe: true)
          return sendSeek(session)
        case .reload: return fail(FailureMapper.silence(Int(session.watch.patience)), session)
        }
      }
    }
    act(session.policy.look(at: session.reading, now: now), session)
  }

  /// One timer or none. An earlier one stays, and sees for itself what is due.
  private func setTimer() {
    let policy = session?.policy
    let tick = scheduler.interval(whileTryWaits: policy?.isBetweenTries ?? false).map { now + $0 }
    // The stream goes on without a picture that is paused.
    let edge = shown.paused ? session?.reading.leavesTheEdgeIn.map { now + $0 } : nil
    guard !isGone, let due = [tick, policy?.nextLook, edge].compactMap({ $0 }).min() else {
      timer?.alarm.cancel()
      timer = nil
      return
    }
    if let timer, timer.due <= due { return }
    timer?.alarm.cancel()
    let alarm = registry.system.after(max(due - now, 0)) { [weak self] in
      guard let self else { return }
      timer = nil
      take { self.isDue = true }
    }
    timer = (due, alarm)
  }

  // MARK: - while the app is away

  /// Nothing is heard then, whoever has pressed.
  private var hasToWait: Bool { registry.isOutOfSight && !settings.backgroundPlayback }

  private func holdOrLetGo() {
    guard let session, session.isHeld != hasToWait else { return }
    if hasToWait { session.hold(at: now) } else { session.letGo(at: now) }
    if registry.isHeldByCall { session.waits(for: .call) }
    sendWish(session)
  }

  /// Also where it stands already: the engine would play on by itself when a call ends.
  private func sendWish(_ session: PlayerSession) {
    // Whoever plays on after a long pause wants the next try now.
    isDue = true
    session.question = nil
    guard session.stage != .waiting else {
      if !session.isPaused { registry.willPlay() }
      return
    }
    if session.isPaused { return session.backend.pause() }
    guard registry.soundMayBeGone else { return session.backend.play() }
    askForSound(session)
  }

  private func askForSound(_ session: PlayerSession) {
    questions += 1
    let mine = questions
    session.question = mine
    registry.takeSound { [weak self, weak session] isOurs in
      self?.take {
        // Another question has come, or nobody wants to know any more.
        guard let self, let session, session === self.session, session.question == mine else { return }
        session.question = nil
        self.isDue = true
        // Where it is told to play all the same, a film stands or is silent.
        if isOurs { session.hasSound() } else { self.isRefusedSound(session) }
        guard session.stage != .waiting else { return }
        if session.isPaused { session.backend.pause() } else { session.backend.play() }
      }
    }
  }

  private func isRefusedSound(_ session: PlayerSession) {
    session.isRefusedSound(inCall: registry.system.isInCall)
    asksInASecond(session)
  }

  private func asksInASecond(_ session: PlayerSession) {
    guard session.asksAgain else { return }
    _ = registry.system.after(1) { [weak self, weak session] in
      self?.take { if session === self?.session { self?.asksAgain() } }
    }
  }

  /// It stays paused until the answer is there: nobody has to see how it tries.
  private func asksAgain() {
    guard let session, session.wait == .sound, session.question == nil else { return }
    if registry.isHeldByCall { session.waits(for: .call) } else { askForSound(session) }
  }

  /// What the system does to our sound.
  func hear(_ word: SkySoundWord) {
    take { [self] in
      guard let session else { return }
      switch word {
      case .callBegins: session.waits(for: .system)
      case .callEnds(mayPlay: true) where registry.isHeldByCall:
        session.waitsForTheLine()
        asksInASecond(session)
      case .callEnds(let mayPlay): session.waitIsOver(mayPlay: mayPlay)
      case .lineIsBusy: session.waits(for: .call)
      // An alarm or another app may still have the sound.
      case .lineIsFree: if session.wait != .system { session.waitIsOver() }
      case .headphonesGone: session.wishes(isPaused: true, at: now)
      // The next load asks for the sound, and with it for all that an engine sets up only once.
      case .isLost:
        if session.stage != .waiting { fail(FailureMapper.lostConnection, session) }
        return
      }
      sendWish(session)
    }
  }

  /// It should play, and nobody hears anything: also between two films, while the app looks for the next.
  private var isSilent: Bool {
    guard registry.isAway, !hasToWait else { return false }
    guard let session else { return shown.state == .ended || shown.state == .failed }
    return session.asksAgain || !shown.paused && !shown.playing
  }

  /// A Mac slows an app down whose window is covered and that makes no sound: a film would load a hundred times slower
  /// than the line can.
  private var isWaitedFor: Bool { session != nil && !shown.paused && shown.state != .ended && shown.state != .failed }

  // MARK: - small things

  /// A speed or a volume that was set on another route comes down to what this one can, and stays there. True: it did.
  private func fitSettings() -> Bool {
    guard let route = session?.loadRoute else { return false }
    let can = registry.capabilities(of: route)
    let old = settings
    settings.rate = min(max(settings.rate, can.minRate), can.maxRate)
    settings.volume = min(settings.volume, can.maxVolume)
    return settings != old
  }

  private func sendSeek(_ session: PlayerSession) {
    guard let seek = session.seekToSend(lastNumber + 1) else { return }
    lastNumber += 1
    if let place = seek.place {
      session.backend.seek(toMs: place, keyframe: seek.keyframe, number: lastNumber)
    } else {
      session.backend.seekToLiveEdge(number: lastNumber)
    }
  }

  private func hand(_ file: PlayerSession.File, to session: PlayerSession) {
    // An engine that opens the film anew by itself brings along what it has got.
    let load = session.ownLoads
    guard file.load != load else { return }
    file.load = load
    session.backend.addSubtitle(file.subtitle) { [weak self, weak session] isTaken in
      self?.take {
        // The next load gets it again, if this one never came to it.
        guard let session, session.ownLoads == load, session.answered(file, isTaken: isTaken) else { return }
        file.answer(isTaken)
      }
    }
  }

  /// What answers `answer`, once. `instead` is asked where an `open`, a `stop` or a new load comes first.
  private func owe<Answer>(
    _ instead: @escaping @MainActor () -> Answer, _ answer: @escaping @MainActor (Answer) -> Void
  ) -> @MainActor (Answer) -> Void {
    lastNumber += 1
    let number = lastNumber
    owed[number] = { answer(instead()) }
    return { [weak self] value in
      if self?.owed.removeValue(forKey: number) != nil { answer(value) }
    }
  }

  private func answerAll() {
    let all = owed.sorted { $0.key < $1.key }
    owed = [:]
    for (_, no) in all { no() }
  }

  /// A line would stay on the screen, over whatever comes next.
  private func clearCues() {
    lines = ([], nil)
    if showsCues { showLines() }
  }

  /// In a window of its own and on a TV the engine draws them.
  private func showLines() {
    let cues = isElsewhere ? [] : lines.cues
    let second = isElsewhere ? lines.second.map { _ in [] } : lines.second
    events.append(.cues(cues, second: second))
    showsCues = !cues.isEmpty || second?.isEmpty == false
  }
}

// MARK: - what an engine says

extension DarwinPlayer: PlayerBackendDelegate {
  /// Drops what comes from an engine that has nothing of ours any more: the last words about a load that has failed.
  private func hear(_ backend: any PlayerBackend, _ work: @escaping @MainActor (PlayerSession) -> Void) {
    take { [self] in
      if backend === engine, let session, session.stage != .waiting { work(session) }
    }
  }

  public func backendDidChange(_ backend: any PlayerBackend) { hear(backend) { _ in } }
  public func backendWantsLook(_ backend: any PlayerBackend) { hear(backend) { [self] _ in isDue = true } }

  public func backend(_ backend: any PlayerBackend, didBeginLoadAt place: Int64?) {
    hear(backend) { [self] session in
      clearCues()
      session.loadBegan(at: place)
    }
  }

  public func backendDidLoad(_ backend: any PlayerBackend) {
    hear(backend) { [self] session in
      guard session.stage == .loading else { return }
      session.loadIsThrough()
      tellTracks(session)
      let picks = session.picksToTell()
      for (type, id) in picks.tracks { backend.selectTrack(type, id: id) }
      if picks.isSecondNew { backend.selectSecondarySubtitle(id: session.secondId) }
      for file in session.files { hand(file, to: session) }
      sendSeek(session)
    }
  }

  public func backend(_ backend: any PlayerBackend, didEndSeek number: Int) {
    hear(backend) { $0.seekEnded(number) }
  }

  public func backend(_ backend: any PlayerBackend, didEndAt place: Double?, why: FailureMapper.Finding?) {
    hear(backend) { [self] session in
      let verdict = EndVerdict.judge(
        session.reading, at: place, hasPlaylist: session.hasPlaylist, isLiveHint: session.isLiveHint,
        why: why)
      switch verdict {
      // It was at its end already when the viewer went back.
      case .ended where session.isSentBack, .failed where session.isSeekSent: begin(session)
      case .ended: end(with: session.last(.ended, backend.reading(), settings))
      case .broken(let finding), .failed(let finding): fail(finding, at: place, session)
      }
    }
  }

  public func backend(_ backend: any PlayerBackend, didFail finding: FailureMapper.Finding, at place: Double?) {
    hear(backend) { [self] session in
      let isForNow = finding == FailureMapper.wholeFileOnly && session.hasBeenSeekable
      // Whoever goes on from here counts from there.
      if let place { session.isOut(atMs: Int64(milliseconds: place)) }
      fail(isForNow ? FailureMapper.wholeFileOnlyForNow : finding, at: place, session)
    }
  }

  /// At once, and not in its turn: the picture goes as soon as this returns.
  public func backend(_ backend: any PlayerBackend, losesPicture picture: any PictureStill) {
    guard !isGone, backend === engine, session != nil, still == nil, surface != nil, !isElsewhere else { return }
    still = picture
  }

  public func backend(_ backend: any PlayerBackend, didListTracks tracks: [SkyTrack]) {
    hear(backend) { [self] session in
      session.listed = tracks
      tellTracks(session)
    }
  }

  private func tellTracks(_ session: PlayerSession) {
    if let tracks = session.tracksToTell() { events.append(.tracks(tracks)) }
  }

  public func backend(_ backend: any PlayerBackend, didShowCues cues: [SkyCue], second: [SkyCue]?) {
    hear(backend) { [self] _ in
      lines = (cues, second)
      if !isElsewhere { showLines() }
    }
  }

  public func backend(
    _ backend: any PlayerBackend, didSelectDecoder name: String, for type: SkyTrackType, isHardware: Bool
  ) {
    hear(backend) { [self] _ in events.append(.decoder(name: name, type: type, isHardware: isHardware)) }
  }

  // These four belong to the engine, not to what it plays.

  public func backend(_ backend: any PlayerBackend, didSetPaused isPaused: Bool) {
    take { [self] in
      if backend === engine || backend === leaving { hasSetPaused(isPaused, backend) }
    }
  }

  private func hasSetPaused(_ isPaused: Bool, _ backend: any PlayerBackend) {
    // Between two tries, and with nothing open, the engine isn't asked how things stand.
    session?.wishes(isPaused: isPaused, at: now)
    isDue = true
    guard !isPaused, backend === engine else { return }
    guard let session, session.stage != .waiting, !session.isHeld else { return backend.pause() }
    if registry.soundMayBeGone { askForSound(session) }
  }

  public func backend(_ backend: any PlayerBackend, didChangePip isActive: Bool) {
    take { [self] in
      guard backend === engine, isActive != isInPip else { return }
      goes { isInPip = isActive }
      events.append(.pip(isActive))
    }
  }

  public func backend(_ backend: any PlayerBackend, didChangeTv isOnTv: Bool) {
    take { [self] in
      if backend === engine { goes { self.isOnTv = isOnTv } }
    }
  }

  private func goes(_ change: () -> Void) {
    let was = isElsewhere
    change()
    if was != isElsewhere, showsCues || !lines.cues.isEmpty || lines.second?.isEmpty == false { showLines() }
  }

  /// So a press does the same on each engine, whatever that one is at, and a skip is a seek like any other.
  public func backend(_ backend: any PlayerBackend, didPress press: SkyPress) {
    take { [self] in
      guard backend === engine || backend === leaving else { return }
      switch press {
      case .play: self.press(isPaused: false)
      case .pause: self.press(isPaused: true)
      case .toggle: self.press(isPaused: !(session?.isPaused ?? true))
      case .next: events.append(.remote(SkyRemoteCommand(.next, handled: false)))
      case .previous: events.append(.remote(SkyRemoteCommand(.previous, handled: false)))
      case .skip(let seconds):
        let command = SkyRemoteCommand(seconds < 0 ? .seekBackward : .seekForward, handled: session != nil)
        seekByPress(command, to: shown.positionMs + Int64(seconds * 1000))
      case .seek(let place):
        seekByPress(SkyRemoteCommand(.seekTo, positionMs: place, handled: session != nil), to: place)
      }
    }
  }

  /// With nothing open, as behind an end, the app knows what a play means.
  private func press(isPaused: Bool) {
    events.append(.remote(SkyRemoteCommand(isPaused ? .pause : .play, handled: session != nil)))
    guard let session else { return }
    session.wishes(isPaused: isPaused, at: now)
    sendWish(session)
  }

  /// Where the controls offer none, a press that comes all the same is dropped, and the app hears nothing of it.
  private func seekByPress(_ command: SkyRemoteCommand, to place: Int64) {
    guard shown.isSeekable, settings.offersSeek, let place = placeInTheMaking(place) else { return }
    events.append(.remote(command))
    guard let session else { return }
    let first = shown.seekableStartMs ?? 0
    let last = shown.seekableEndMs ?? (shown.durationMs > 0 ? shown.durationMs : .max)
    session.takeSeek(to: min(max(place, first), last), keyframe: false)
    sendSeek(session)
    if session.stage == .waiting { isDue = true }
  }
}
