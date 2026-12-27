/// Every player of the app, and which one owns the two engines: the app has one of each, however many players there are.
@MainActor
public final class PlayerRegistry {
  let outbox: any PlayerOutbox
  let system: any PlayerSystem
  let platform: SkyPlatform
  private let factory: any BackendFactory
  /// How the engines were built and what the screen can do. A change may change what the players can do, and they tell.
  public var facts: SkyBuildFacts {
    didSet {
      guard facts != oldValue else { return }
      for id in players.keys.sorted() { players[id]?.factsChanged() }
    }
  }

  #if DEBUG
    /// For the tests on a device: mpv has to play whatever may fall back to it.
    public var sendsAllToMpv = false
  #endif

  /// How often somebody or something may have taken our sound, and up to which of them we have it back.
  private var soundLosses = 0
  private var soundIsBack = 0
  /// The viewer has pressed play during this call.
  private var playsInCall = false

  private(set) var isAway = false
  /// In a window of its own or on a TV.
  private var isElsewhere = false

  private var players: [Int64: DarwinPlayer] = [:]
  private var lastId: Int64 = 0
  private var owner: DarwinPlayer?

  /// Only one engine has something loaded, whoever owns them.
  private enum Engine {
    case free
    case loaded(any PlayerBackend)
    case stopping(any PlayerBackend, number: Int, forNext: Bool)
    /// It has let go of its media, but not of the screen's mode and the sound session, which somebody was to take over.
    case kept(any PlayerBackend)
  }
  private var engine = Engine.free
  /// Gets its load when the other one is done.
  private var waiting: (any PlayerBackend)?
  private var stops = 0
  private var leaving: (any PlayerTimer)?
  /// A failed film stands only for its window's sake.
  private var standsForItsWindow = false

  private var aether: (any PlayerBackend)?
  private var mpv: (any PlayerBackend)?

  public init(
    platform: SkyPlatform, facts: SkyBuildFacts, factory: any BackendFactory, outbox: any PlayerOutbox,
    system: any PlayerSystem
  ) {
    self.platform = platform
    self.facts = facts
    self.factory = factory
    self.outbox = outbox
    self.system = system
  }

  public func create() -> Int64 {
    lastId += 1
    players[lastId] = DarwinPlayer(id: lastId, registry: self)
    return lastId
  }

  public func player(_ id: Int64) -> DarwinPlayer? { players[id] }

  public func dispose(_ id: Int64) {
    guard let player = players.removeValue(forKey: id) else { return }
    if player === owner {
      letGo()
      owner = nil
      stayAwake(false)
      pictureIsElsewhere(false)
    }
    player.dispose()
  }

  /// Flutter's engine goes, and with it everybody who could listen.
  public func disposeAll() {
    for id in players.keys.sorted() { dispose(id) }
  }

  // MARK: the app is away

  /// Nobody sees the app any more. On a computer another window may cover it, and that is nothing.
  public func appIsAway() {
    guard platform == .iOS else { return }
    soundLosses += 1
    sight(isAway: true, isElsewhere)
  }

  public func appIsBack() { sight(isAway: false, isElsewhere) }

  /// The computer falls asleep: its lid was closed, or somebody has told it to.
  public func deviceSleeps() { owner?.deviceSleeps() }

  /// The system asks every app for some of its memory back.
  public func memoryIsShort() { for engine in [aether, mpv] { engine?.memoryIsShort() } }

  /// Picture-in-picture or a TV shows the owner's picture, wherever the app is.
  func pictureIsElsewhere(_ isElsewhere: Bool) {
    if isElsewhere != self.isElsewhere { sight(isAway: isAway, isElsewhere) }
    if !isElsewhere, standsForItsWindow { letGo() }
  }

  var isOutOfSight: Bool { isAway && !isElsewhere }

  private func sight(isAway: Bool, _ isElsewhere: Bool) {
    let was = isOutOfSight
    (self.isAway, self.isElsewhere) = (isAway, isElsewhere)
    let engines = was == isOutOfSight ? [] : [aether, mpv].compactMap { $0 }
    if was { for engine in engines { engine.setOutOfSight(false) } }
    owner?.sightChanged()
    if !was { for engine in engines { engine.setOutOfSight(true) } }
  }

  func stayAwake(_ isNeeded: Bool) {
    if system.staysAwake != isNeeded { system.staysAwake = isNeeded }
  }

  // MARK: the sound

  /// The engines hear of it only here: what a call does must not depend on what they are at.
  public func hear(_ word: SkySoundWord) {
    switch word {
    case .callBegins, .lineIsBusy: (soundLosses, playsInCall) = (soundLosses + 1, false)
    case .lineIsFree: playsInCall = false
    // The system takes the sound of a playing app with its headphones.
    case .headphonesGone: soundLosses += 1
    case .isLost:
      soundLosses += 1
      for engine in [aether, mpv] { engine?.soundIsLost() }
    case .callEnds: break
    }
    owner?.hear(word)
  }

  /// A call is on, and nobody has asked for a film in it: nothing may begin by itself.
  var isHeldByCall: Bool { system.isInCall && !playsInCall }

  /// Without it a film plays in silence, or stands. Behind the app the system may take it in each pause, and tells
  /// nobody.
  var soundMayBeGone: Bool { soundIsBack < soundLosses || isAway || system.isInCall }

  /// The viewer has pressed play while there is nothing to play yet.
  func willPlay() { playsInCall = system.isInCall }

  func takeSound(then answer: @escaping @MainActor (Bool) -> Void) {
    let losses = soundLosses
    system.takeSound { [weak self] isOurs in
      if let self, isOurs {
        soundIsBack = losses
        playsInCall = system.isInCall
      }
      answer(isOurs)
    }
  }

  // MARK: which engine

  /// Nil: the general answer.
  func capabilities(of route: SkyRoute?, for source: SkySource? = nil) -> SkyCapabilities {
    guard let route else { return CapabilityTable.general(platform: platform, facts: facts) }
    var can = CapabilityTable.capabilities(for: route, platform: platform, facts: facts)
    // Both engines send a source's own `Cookie` as it is, and then none that the server sets.
    if let source, RequestHeaders.holdCookie(for: source) { can.serverCookies = false }
    return can
  }

  func decide(_ source: SkySource) -> RouteDecision {
    let decision = Router.decide(source, facts: facts)
    #if DEBUG
      if sendsAllToMpv, case .aether = decision { return .mpv(.fallback) }
    #endif
    return decision
  }

  /// Nil: the source is refused, or this build has no such engine.
  func backend(for decision: RouteDecision) -> (any PlayerBackend)? {
    switch decision {
    case .aether:
      if aether == nil { aether = made(factory.aether()) }
      return aether
    case .mpv:
      if mpv == nil { mpv = made(factory.mpv()) }
      return mpv
    case .refused: return nil
    }
  }

  /// Whether that one would play it. Asking makes no engine.
  func isMade(_ backend: any PlayerBackend, for decision: RouteDecision) -> Bool {
    switch decision {
    case .aether: aether === backend
    case .mpv: mpv === backend
    case .refused: false
    }
  }

  private func made(_ engine: (any PlayerBackend)?) -> (any PlayerBackend)? {
    if isOutOfSight { engine?.setOutOfSight(true) }
    return engine
  }

  // MARK: who has it

  func isOwner(_ player: DarwinPlayer) -> Bool { player === owner }

  /// The engines are `player`'s from now on. Whoever had them plays nothing any more.
  func makeOwner(_ player: DarwinPlayer) {
    guard player !== owner else { return }
    let before = owner
    owner = player
    settle()
    if case .loaded(let backend) = engine { stop(backend, forNext: true) }
    before?.giveWay()
  }

  /// Has the owner load on `backend`: at once, or as soon as the other engine has let go. An engine that plays or stops
  /// takes a new load by itself.
  func prepare(_ backend: any PlayerBackend) {
    settle()
    switch engine {
    case .loaded(let other) where other !== backend:
      waiting = backend
      stop(other, forNext: true)
    case .stopping(let other, _, _) where other !== backend:
      waiting = backend
    default:
      begin(backend)
    }
  }

  /// Nothing plays any more, and nothing is about to: the screen's mode and the sound session go back to the system.
  func letGo() {
    settle()
    switch engine {
    case .loaded(let backend), .kept(let backend), .stopping(let backend, _, forNext: true):
      stop(backend, forNext: false)
    case .free, .stopping: break
    }
  }

  /// The owner has failed. The next mirror mostly comes at once, and takes the engine over as it is, with
  /// picture-in-picture. If nobody comes, nothing may run on. In the small window or on a TV it stands for longer: the
  /// app gives a host that has played half a minute (`hostDownAfter`), and behind the Home screen the next mirror plays
  /// only while the window is there.
  func retire() {
    settle()
    switch engine {
    case .free, .stopping(_, _, forNext: false): return
    case .loaded(let backend): backend.pause()
    case .kept, .stopping: break
    }
    leaving = system.after(10) { [weak self] in
      guard let self else { return }
      guard isElsewhere else { return letGo() }
      standsForItsWindow = true
      leaving = system.after(30) { [weak self] in self?.letGo() }
    }
  }

  /// Whatever was about to happen, something else does.
  private func settle() {
    waiting = nil
    leaving?.cancel()
    leaving = nil
    standsForItsWindow = false
  }

  private func begin(_ backend: any PlayerBackend) {
    engine = .loaded(backend)
    owner?.load(on: backend)
  }

  private func stop(_ backend: any PlayerBackend, forNext: Bool) {
    stops += 1
    let number = stops
    engine = .stopping(backend, number: number, forNext: forNext)
    backend.stop(forNext: forNext) { [weak self] in self?.isDone(number) }
  }

  private func isDone(_ number: Int) {
    // A load, or another stop, may have come in between.
    guard case .stopping(let backend, number, let forNext) = engine else { return }
    engine = forNext ? .kept(backend) : .free
    guard let next = waiting else { return }
    waiting = nil
    begin(next)
  }
}
