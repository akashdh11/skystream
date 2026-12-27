import Foundation

// How `DarwinPlayer` and its two engines speak to each other. On the other side stand `AetherBackend` and `MpvBackend`
// in the shell, and a scripted one in the tests.
//
// All of it runs on the main actor, and nothing is `async`: an answer comes by closure. So calls keep their order, and
// a test runs without waiting for anything.

/// What outlives an `open`: each lasts until it is set again.
public struct SkySettings: Equatable, Sendable {
  public var options = SkyOptions()
  public var rate = 1.0
  /// 1.0 is 100 %.
  public var volume = 1.0
  public var audioDelayMs: Int64 = 0
  public var subtitleDelayMs: Int64 = 0
  public var assRendering = SkyAssRendering.fileStyle
  /// How far subtitles are lifted, as a fraction of the video area's height.
  public var subtitleInset = 0.0
  /// What covers a side of the video area, as fractions of its width.
  public var coveredLeft = 0.0
  public var coveredRight = 0.0
  /// For files beside the video. Nil: found out from the bytes.
  public var subtitleCharset: String?
  public var fit = SkyVideoFit.fit
  public var transform = SkyVideoTransform()
  public var autoPip = false
  public var backgroundPlayback = false
  public var metadata: SkyMetadata?
  /// Whether the system's controls may offer a seek, if the film can be sought in at all.
  public var offersSeek: Bool { metadata?.canSeek != false }

  public init() {}
}

/// The picture scaled around its middle, then moved by fractions of the video area, to the right and down.
public struct SkyVideoTransform: Equatable, Sendable {
  public var scale: Double
  public var panX: Double
  public var panY: Double

  public init(scale: Double = 1, panX: Double = 0, panY: Double = 0) {
    self.scale = scale
    self.panX = panX
    self.panY = panY
  }
}

/// What the viewer chose while this open plays. The next one begins without it.
public struct SkyPicks: Equatable, Sendable {
  public enum Pick: Equatable, Sendable {
    /// Nobody chose, or `auto`: the preferences decide.
    case auto
    case off
    /// As it was listed when it was chosen. The other engine, and a new load, may give it another id.
    case track(SkyTrack)

    /// What to select among `tracks`: that track's id there, or `SkyTrack.autoId` where there is none like it.
    public func id(in tracks: [SkyTrack]) -> String {
      switch self {
      case .auto: SkyTrack.autoId
      case .off: SkyTrack.offId
      case .track(let track): TrackChoice.find(track, in: tracks)?.id ?? SkyTrack.autoId
      }
    }
  }

  public var video = Pick.auto
  public var audio = Pick.auto
  public var text = Pick.auto
  public var secondText: SkyTrack?
  /// The files that `addSubtitle` brought, beside those of the source.
  public var added: [SkySubtitle] = []

  public init() {}

  public subscript(type: SkyTrackType) -> Pick {
    get {
      switch type {
      case .video: video
      case .audio: audio
      case .text: text
      }
    }
    set {
      switch type {
      case .video: video = newValue
      case .audio: audio = newValue
      case .text: text = newValue
      }
    }
  }
}

/// One load, and all a backend needs for it. `DarwinPlayer` makes one for each open, for each new try after a failure,
/// and for the change to the other engine.
public struct SkyLoad: Equatable, Sendable {
  /// As it was asked for, but for `startMs` and `autoPlay`: those say how things stand now.
  public var request: SkyOpenRequest
  public var settings: SkySettings
  public var picks: SkyPicks
  /// This open has shown a picture already. So its server is worth another question, where the app would rather have a
  /// dead one fail fast and take the next mirror.
  public var hasPlayed: Bool
  /// See `RecoveryPolicy.timeToAsk`.
  public var timeToAsk: Double
  /// The app has named a place, be it the beginning: so it takes the source for a film.
  public var isPlaced: Bool

  public init(
    request: SkyOpenRequest, settings: SkySettings = SkySettings(), picks: SkyPicks = SkyPicks(),
    hasPlayed: Bool = false, timeToAsk: Double = 50, isPlaced: Bool = false
  ) {
    self.request = request
    self.settings = settings
    self.picks = picks
    self.hasPlayed = hasPlayed
    self.timeToAsk = timeToAsk
    self.isPlaced = isPlaced
  }
}

/// How things stand in the engine at this moment.
public struct BackendReading: Equatable, Sendable {
  /// As the engine says it, also where a load has just made it forget. `paused` is the wish, whoever has it, and right
  /// behind `play`, `pause` and `load` already the new one. `route` is nil until this load has picked one. Nobody reads
  /// `state`, `playing`, `rate` and `volume`: the player knows them better.
  public var snapshot: SkySnapshot
  /// As in `SkyReading`.
  public var aheadMs: Int64 = 0
  public var phase: StateMapper.Phase
  /// This load's picture is on the screen.
  public var pictureIsUp: Bool
  /// False for sound alone: no engine says "picture" there.
  public var needsPicture: Bool
  /// The view for it is in a window. Elsewhere no engine says that a picture is up.
  public var isInWindow = true
  /// As in `SkyReading`.
  public var isAsking = false
  /// As in `SkyReading`.
  public var bytes: Int64
  public var targetDuration: Double?
  public var readerIsIdle: Bool
  /// HLS and DASH say by themselves when a live stream is over.
  public var hasPlaylist: Bool
  /// As in `SkyReading`.
  public var isPlayedOut: Bool
  /// As in `SkyReading`.
  public var leavesTheEdgeIn: Double?
  /// Whether there can be pictures of this source for the seek bar, on a route that has them. Nil: not known yet.
  public var hasPictures: Bool?
  /// With a `snapshot` that is live: the engine only plays it as a channel, and doesn't know whether it is one. Nil: it
  /// knows.
  public var doubt: LiveProof.Doubt?
  /// What an engine without a window for channels has loaded of a stream whose length nobody knows, in seconds, up to
  /// where a little is left to play. In a film that is still being made one can go back and forward there.
  public var held: ClosedRange<Double>?
  /// A stream that began where a film does, and by now its playlist has let go of that place. No channel plays there.
  public var isFarFromItsEdge = false

  public init(
    snapshot: SkySnapshot = .idle, phase: StateMapper.Phase = .idle, pictureIsUp: Bool = false,
    needsPicture: Bool = true, bytes: Int64 = 0, targetDuration: Double? = nil, readerIsIdle: Bool = false,
    hasPlaylist: Bool = false, isPlayedOut: Bool = false, leavesTheEdgeIn: Double? = nil, hasPictures: Bool? = nil
  ) {
    self.snapshot = snapshot
    self.phase = phase
    self.pictureIsUp = pictureIsUp
    self.needsPicture = needsPicture
    self.bytes = bytes
    self.targetDuration = targetDuration
    self.readerIsIdle = readerIsIdle
    self.hasPlaylist = hasPlaylist
    self.isPlayedOut = isPlayedOut
    self.leavesTheEdgeIn = leavesTheEdgeIn
    self.hasPictures = hasPictures
  }
}

/// One way of playing. It wraps an engine that lives as long as the app.
///
/// What an engine still says about an older load is the backend's to drop, by a number that every `load` and `stop`
/// raises. Its player hears only of the last one.
///
/// Until it has said `backendDidLoad` it is asked for `play`, `pause`, `setScrubbing`, `apply`, `attach`, another `load`
/// and `stop`, and for nothing else: whatever needs a source waits in the player.
@MainActor
public protocol PlayerBackend: AnyObject {
  var delegate: (any PlayerBackendDelegate)? { get set }

  /// Puts the picture, and the layer for the subtitles it draws itself, on `surface`. Nil takes them off.
  func attach(to surface: (any PlayerSurface)?)

  /// Replaces what is loaded. One source after another never goes through `stop`: the picture would go black,
  /// picture-in-picture would close, and in the background iOS would refuse the new start. It can also come before the
  /// `done` of a `stop`, and takes that back: what is there still, the sound session above all, stays.
  ///
  /// Scrubbing is off with each load.
  func load(_ load: SkyLoad)

  /// Lets go of the media. `forNext`: the other engine, or another player, comes right after it, so the screen stays in
  /// its mode. `done` is called once, when the sound session is free; that takes a second at most.
  func stop(forNext: Bool, then done: @escaping @MainActor () -> Void)

  func preload(_ source: SkySource, budget: SkyBudget)

  /// Asked up to four times a second, and at each change: it has to be cheap.
  func reading() -> BackendReading

  /// At each look of the snapshot timer, with what the player made of the last `reading`.
  func look(at reading: SkyReading, now: Double)

  func play()
  func pause()
  /// `number` comes back with `didEndSeek`: several seeks may be under way, and only the last one's end counts. A place
  /// outside the window of a live stream is taken as the nearest one inside.
  func seek(toMs position: Int64, keyframe: Bool, number: Int)
  func seekToLiveEdge(number: Int)
  func setScrubbing(_ active: Bool)
  func frameStep(backward: Bool)

  /// Nobody can see its picture: the app is away, and neither a window of its own nor a TV shows it. Said behind the
  /// pause when the app goes, and before the play at its return. It holds for whatever is loaded until then.
  func setOutOfSight(_ isOutOfSight: Bool)
  /// The system's sound service has begun anew: what makes the sound here is dead, and the next `load` needs another.
  func soundIsLost()
  /// The system is short of memory, and ends whoever keeps too much of it.
  func memoryIsShort()
  /// What the system's controls show from now on. AetherEngine writes most of it itself. `stop` takes it off.
  func show(_ card: SkyCard)

  /// All settings, at each change of one. The backend looks for itself what is new.
  func apply(_ settings: SkySettings)
  /// `id`: a track's, or `SkyTrack.autoId`, or `SkyTrack.offId`.
  func selectTrack(_ type: SkyTrackType, id: String)
  func selectSecondarySubtitle(id: String?)

  /// Each of these three answers exactly once. Before a "yes" to a file comes the list that has it, as the track that
  /// is selected.
  func addSubtitle(_ subtitle: SkySubtitle, then answer: @escaping @MainActor (Bool) -> Void)
  func seekPreview(atMs position: Int64, maxWidth: Int, then answer: @escaping @MainActor (Data?) -> Void)
  func enterPictureInPicture(then answer: @escaping @MainActor (Bool) -> Void)
  /// The film has failed, and nobody knows whether another one comes. A window that was asked for and isn't there yet
  /// would show a picture that has stopped: it stays away, and whoever asked for it hears "no".
  func callPictureInPictureOff()

  func stats() -> SkyStats

  /// The picture that shows now, for the time until the next one is there. What plays is paused for it, so it is only
  /// asked for where another load or the end comes right behind it. Nil: none shows, or it can't be had.
  func still() -> (any PictureStill)?
}

@MainActor
public protocol PlayerBackendDelegate: AnyObject {
  /// Something that a snapshot shows is different: the route, the size and the wish to play too.
  func backendDidChange(_ backend: any PlayerBackend)
  /// `look` has something to say now. While a film plays, the next one may be a second away.
  func backendWantsLook(_ backend: any PlayerBackend)

  /// The backend loads again by itself: for a delay, for another reader, after the background. Nil: at the live edge.
  func backend(_ backend: any PlayerBackend, didBeginLoadAt place: Int64?)
  /// The engine knows its source now: length or window, and the tracks, which it has listed before.
  func backendDidLoad(_ backend: any PlayerBackend)
  /// A seek is over. It has landed, or the engine refused it and stands where it was.
  func backend(_ backend: any PlayerBackend, didEndSeek number: Int)

  /// Nothing more comes. `place`, in seconds, and `why`: where something was missing, and what was wrong there. An
  /// engine's own clock says the length by then. A phase alone, `ended` or `error`, ends nothing.
  func backend(_ backend: any PlayerBackend, didEndAt place: Double?, why: FailureMapper.Finding?)
  /// Where the failure is `recoverable`, the engine is trying again by itself. `place`, in seconds: where a part of the
  /// film is missing, if the engine doesn't stand there any more.
  func backend(_ backend: any PlayerBackend, didFail finding: FailureMapper.Finding, at place: Double?)

  /// The film has broken off, and its picture goes as soon as this returns. Why, the engine says a moment later. Said in
  /// the middle of what it hears: nobody may ask it anything here.
  func backend(_ backend: any PlayerBackend, losesPicture picture: any PictureStill)

  func backend(_ backend: any PlayerBackend, didListTracks tracks: [SkyTrack])
  /// The lines to show now. `second`: nil while no second subtitle is chosen.
  func backend(_ backend: any PlayerBackend, didShowCues cues: [SkyCue], second: [SkyCue]?)
  func backend(_ backend: any PlayerBackend, didSelectDecoder name: String, for type: SkyTrackType, isHardware: Bool)
  /// Somebody else than the player has paused it, or has it play on: the button of a picture-in-picture window, or the
  /// engine by itself. Said at once, whatever the engine is at: the next load goes by it. `reading` says the same from
  /// then on. Of calls and headphones the player hears from the system.
  func backend(_ backend: any PlayerBackend, didSetPaused isPaused: Bool)
  /// True as soon as a window is on its way: the app may leave the screen before it is there.
  func backend(_ backend: any PlayerBackend, didChangePip isActive: Bool)
  /// A TV shows the picture, over AirPlay. Not said where it gets the sound alone.
  func backend(_ backend: any PlayerBackend, didChangeTv isOnTv: Bool)
  /// Somebody has pressed a button of the system's. The backend does nothing about it: the player does, and tells Dart.
  func backend(_ backend: any PlayerBackend, didPress press: SkyPress)
}

extension PlayerBackendDelegate {
  public func backend(_ backend: any PlayerBackend, didFail finding: FailureMapper.Finding) {
    self.backend(backend, didFail: finding, at: nil)
  }
}

/// What the system does to the sound of the app.
public enum SkySoundWord: Equatable, Sendable {
  /// Or another app plays, an alarm rings, Siri listens. The end isn't promised.
  case callBegins
  /// `mayPlay`: the sound may come back by itself.
  case callEnds(mayPlay: Bool)
  /// Somebody is on the line, or it rings, and nobody is any more. The two are said also to an app whose sound no call
  /// has taken: a film that is opening has none yet.
  case lineIsBusy, lineIsFree
  /// What only the viewer could hear is gone, and the film would go on out of the loudspeaker.
  case headphonesGone
  /// The system's sound service has begun anew. Nothing works any more that a film had from it.
  case isLost
}

/// Where a picture shows: the platform view's own view. The core only hands it on.
@MainActor
public protocol PlayerSurface: AnyObject {
  /// Lies over the engine's picture, whichever engine that is of. Nil takes it off.
  func show(still: (any PictureStill)?)
}

/// The last picture of a film, made by a backend for a surface. The core only hands it on.
public protocol PictureStill: AnyObject {}

/// Makes the backends, each once, when it is first needed. Nil: this build can't play on it.
@MainActor
public protocol BackendFactory: AnyObject {
  func aether() -> (any PlayerBackend)?
  func mpv() -> (any PlayerBackend)?
}

/// What the players need of the system. A test has one whose time it turns by hand.
@MainActor
public protocol PlayerSystem: AnyObject {
  /// Seconds of a clock that goes on while the device sleeps, as `RunningClock` wants it.
  var now: Double { get }
  var hasNetwork: Bool { get }
  /// True while the app is away, should play and is silent: before a first sound, in an outage, between two films. The
  /// system stops an app then, its timers too, unless it asks for time. On a computer: while a film should play at all.
  var staysAwake: Bool { get set }
  /// Somebody is on the line, or it rings. An app may play into a call, so the system doesn't refuse it the sound.
  var isInCall: Bool { get }
  /// Makes the sound ours again, with all that a film needs of it, and answers exactly once, in the order of the
  /// questions. False: somebody has it who comes first, or the app may not take it in the background.
  func takeSound(then answer: @escaping @MainActor (Bool) -> Void)
  /// Asks the server of `source` for one byte. Nil: it lets us in. Answers exactly once, within some seconds.
  func ask(_ source: SkySource, then answer: @escaping @MainActor (FailureMapper.Finding?) -> Void)
  /// Calls `work` once, after `seconds`, unless the answer is cancelled before.
  func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) -> any PlayerTimer
}

@MainActor
public protocol PlayerTimer: AnyObject {
  func cancel()
}

/// The way to Dart.
@MainActor
public protocol PlayerOutbox: AnyObject {
  func show(_ snapshot: SkySnapshot, openId: Int64, seekId: Int64, of player: Int64)
  func tell(_ event: SkyEvent, openId: Int64, of player: Int64)
}

/// The contract's events.
public enum SkyEvent: Equatable, Sendable {
  case failed(SkyFailure)
  case tracks([SkyTrack])
  case videoSize(width: Int, height: Int)
  case cues([SkyCue], second: [SkyCue]?)
  case decoder(name: String, type: SkyTrackType, isHardware: Bool)
  case pip(Bool)
  case remote(SkyRemoteCommand)
  case capabilities(SkyCapabilities)

  /// It means nothing once another source is open.
  var isAboutSource: Bool {
    switch self {
    case .failed, .tracks, .videoSize, .cues, .decoder: true
    case .pip, .remote, .capabilities: false
    }
  }
}
