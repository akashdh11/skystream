import SkyPlayerCore

#if os(iOS)
  import Flutter
#elseif os(macOS)
  import FlutterMacOS
#endif

/// Joins the players to Flutter: Dart's calls go to them, and what they say goes to Dart.
///
/// Flutter's engine alone holds it. When that one goes, so does the plugin, and all players with it.
@MainActor
public final class SkyPlayerDarwinPlugin: NSObject, FlutterPlugin {
  private let registry: PlayerRegistry
  private let system = DarwinSystem()
  private let screen: HdrScreen
  private let diskCache: DiskCacheChannel
  private let sight: AppSight
  #if os(iOS)
    private let sound: SoundWatch
  #endif
  #if DEBUG
    private let diagnostics: DiagnosticsChannel
    private let gate: GateChannel
  #endif

  init(messenger: FlutterBinaryMessenger) {
    #if os(iOS)
      let platform = SkyPlatform.iOS
    #elseif os(macOS)
      let platform = SkyPlatform.macOS
    #endif
    let outbox = DartOutbox(messenger: messenger)
    registry = PlayerRegistry(
      platform: platform, facts: .ofThisBuild(), factory: DarwinBackends(system: system), outbox: outbox, system: system
    )
    screen = HdrScreen { [weak registry] in registry?.facts.displaySupportsHdr = $0 }
    diskCache = DiskCacheChannel(messenger: messenger)
    sight = AppSight(registry)
    #if os(iOS)
      sound = SoundWatch { [weak registry] in registry?.hear($0) }
    #endif
    #if DEBUG
      diagnostics = DiagnosticsChannel(messenger: messenger, registry: registry, outbox: outbox)
      gate = GateChannel(messenger: messenger)
    #endif
  }

  deinit {
    let registry = registry
    MainActor.assumeIsolated { registry.disposeAll() }
  }

  // Flutter registers plugins on the main thread.
  nonisolated public static func register(with registrar: FlutterPluginRegistrar) {
    MainActor.assumeIsolated {
      let plugin = SkyPlayerDarwinPlugin(messenger: registrar.binaryMessenger)
      SkyPlayerHostApiSetup.setUp(binaryMessenger: registrar.binaryMessenger, api: plugin)
      registrar.register(PlayerViewFactory(registry: plugin.registry), withId: PlayerViewFactory.viewType)
    }
  }

  /// Dart takes a throw for a fault of the engine, and writes it into the app's error log.
  private func player(_ id: Int64) throws -> DarwinPlayer {
    guard let player = registry.player(id) else {
      throw PigeonError(code: "no-player", message: "There is no player \(id)", details: nil)
    }
    return player
  }
}

/// Sends each message at once. Both calls are made on the main thread, straight from where something has changed: from
/// a `Task` the messages would lose their order.
///
/// The registry keeps it. Were it the plugin itself, the two would hold each other and outlive Flutter's engine.
@MainActor
private final class DartOutbox: PlayerOutbox {
  private let events: SkyPlayerEventApi

  init(messenger: FlutterBinaryMessenger) {
    events = SkyPlayerEventApi(binaryMessenger: messenger)
  }

  func show(_ snapshot: SkySnapshot, openId: Int64, seekId: Int64, of player: Int64) {
    let message = SnapshotMessage(snapshot, openId: openId, seekId: seekId)
    events.onSnapshot(playerId: player, snapshot: message, completion: { _ in })
  }

  func tell(_ event: SkyEvent, openId: Int64, of player: Int64) {
    events.onEvent(playerId: player, event: EventMessage(event, openId: openId), completion: { _ in })
  }
}

extension SkyPlayerDarwinPlugin: @preconcurrency SkyPlayerHostApi {
  func create() throws -> Int64 {
    system.watchNetwork()
    #if os(iOS)
      system.watchCalls { [weak registry] in registry?.hear($0) }
    #endif
    return registry.create()
  }

  func dispose(playerId: Int64) throws { registry.dispose(playerId) }

  func capabilities(playerId: Int64) throws -> CapabilitiesMessage {
    CapabilitiesMessage(try player(playerId).capabilities)
  }

  func capabilitiesFor(playerId: Int64, source: SourceMessage) throws -> CapabilitiesMessage {
    CapabilitiesMessage(try player(playerId).capabilities(for: SkySource(source)))
  }

  func configure(playerId: Int64, options: OptionsMessage) throws {
    try player(playerId).change { $0.options = SkyOptions(options) }
  }

  func open(playerId: Int64, request: OpenRequest) throws {
    try player(playerId).open(SkyOpenRequest(request), openId: request.openId)
  }

  func preload(playerId: Int64, source: SourceMessage, budget: BudgetMessage) throws {
    let player = try player(playerId)
    guard let source = SkySource(source) else { return }
    player.preload(source, budget: SkyBudget(budget))
  }

  /// The engine takes a new link only at an open.
  func goOnFrom(
    playerId: Int64, source: SourceMessage, completion: @escaping (Result<Bool, Error>) -> Void
  ) {
    completion(Result { try player(playerId) }.map { _ in false })
  }

  func stop(playerId: Int64) throws { try player(playerId).stop() }
  func play(playerId: Int64) throws { try player(playerId).play() }
  func pause(playerId: Int64) throws { try player(playerId).pause() }

  func seekTo(playerId: Int64, seekId: Int64, positionMs: Int64, keyframe: Bool) throws {
    try player(playerId).seek(toMs: positionMs, keyframe: keyframe, seekId: seekId)
  }

  func seekToLiveEdge(playerId: Int64) throws { try player(playerId).seekToLiveEdge() }
  func setScrubbing(playerId: Int64, active: Bool) throws { try player(playerId).setScrubbing(active) }
  func frameStep(playerId: Int64, backward: Bool) throws { try player(playerId).frameStep(backward: backward) }

  func seekPreview(
    playerId: Int64, positionMs: Int64, maxWidth: Int64,
    completion: @escaping (Result<FlutterStandardTypedData?, Error>) -> Void
  ) {
    do {
      try player(playerId).seekPreview(atMs: positionMs, maxWidth: Int(maxWidth)) { picture in
        completion(.success(picture.map { FlutterStandardTypedData(bytes: $0) }))
      }
    } catch {
      completion(.failure(error))
    }
  }

  func setRate(playerId: Int64, rate: Double) throws { try player(playerId).change { $0.rate = rate } }
  func setVolume(playerId: Int64, volume: Double) throws { try player(playerId).change { $0.volume = volume } }

  func selectTrack(playerId: Int64, type: TrackTypeMessage, id: String) throws {
    try player(playerId).selectTrack(SkyTrackType(type), id: id)
  }

  func selectSecondarySubtitle(playerId: Int64, id: String?) throws {
    try player(playerId).selectSecondarySubtitle(id: id)
  }

  func addSubtitle(
    playerId: Int64, subtitle: SubtitleMessage, completion: @escaping (Result<Bool, Error>) -> Void
  ) {
    do {
      let player = try player(playerId)
      guard let subtitle = SkySubtitle(subtitle) else { return completion(.success(false)) }
      player.addSubtitle(subtitle) { completion(.success($0)) }
    } catch {
      completion(.failure(error))
    }
  }

  /// Dart draws the text, so of a style only the look of styled subtitles is for us.
  func setSubtitleStyle(playerId: Int64, style: SubtitleStyleMessage) throws {
    try player(playerId).change { $0.assRendering = SkyAssRendering(style.assRendering) }
  }

  /// What is drawn here, ASS files and pictures, keeps clear of the sides too. See `SubtitleFrame`.
  func setSubtitleInsets(
    playerId: Int64, bottomFraction: Double, leftFraction: Double, rightFraction: Double
  ) throws {
    try player(playerId).change {
      ($0.subtitleInset, $0.coveredLeft, $0.coveredRight) = (bottomFraction, leftFraction, rightFraction)
    }
  }

  func setSubtitleEncoding(playerId: Int64, charset: String?) throws {
    try player(playerId).change { $0.subtitleCharset = charset }
  }

  func setDelays(playerId: Int64, audioMs: Int64, subtitleMs: Int64) throws {
    try player(playerId).change {
      $0.audioDelayMs = audioMs
      $0.subtitleDelayMs = subtitleMs
    }
  }

  func setVideoFit(playerId: Int64, fit: VideoFitMessage) throws {
    try player(playerId).change { $0.fit = SkyVideoFit(fit) }
  }

  func setVideoTransform(playerId: Int64, scale: Double, panX: Double, panY: Double) throws {
    try player(playerId).change { $0.transform = SkyVideoTransform(scale: scale, panX: panX, panY: panY) }
  }

  func enterPictureInPicture(playerId: Int64, completion: @escaping (Result<Bool, Error>) -> Void) {
    do {
      try player(playerId).enterPictureInPicture { completion(.success($0)) }
    } catch {
      completion(.failure(error))
    }
  }

  func setAutoPip(playerId: Int64, enabled: Bool) throws { try player(playerId).change { $0.autoPip = enabled } }

  func setBackgroundPlayback(playerId: Int64, enabled: Bool) throws {
    try player(playerId).change { $0.backgroundPlayback = enabled }
  }

  func setMediaMetadata(playerId: Int64, metadata: MediaMetadataMessage?) throws {
    try player(playerId).change { $0.metadata = metadata.map { SkyMetadata($0) } }
  }

  func stats(playerId: Int64) throws -> StatsMessage { StatsMessage(try player(playerId).stats()) }
}

extension FlutterPluginRegistrar {
  /// iOS has a function for it and macOS a property.
  fileprivate var binaryMessenger: FlutterBinaryMessenger {
    #if os(iOS)
      messenger()
    #elseif os(macOS)
      messenger
    #endif
  }
}
