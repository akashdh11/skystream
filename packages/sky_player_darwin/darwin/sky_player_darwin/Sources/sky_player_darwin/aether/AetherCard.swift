import AVFoundation
import AetherEngine
import MediaPlayer
import SkyPlayerCore

/// The film's name and poster on the system's controls, and the buttons beside them. The place, the speed and the length
/// the engine writes itself, on each of its routes. Its buttons it leaves to the player, all but the word that a film
/// can't or may not be sought in: it offers a seek in whatever has a length.
@MainActor
final class AetherCard: AetherPart {
  private unowned let backend: AetherBackend
  private let artwork = Artwork()
  private var metadata: SkyMetadata?
  private var seekButtons: [NSKeyValueObservation] = []
  private var offersSeek = true

  init(_ backend: AetherBackend) {
    self.backend = backend
    artwork.onPicture = { [weak self] in self?.name() }
    backend.engine.nowPlayingCommandInterceptor = { [weak backend] command in
      backend?.press(SkyPress(command))
      return true
    }
  }

  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) { artwork.show(metadata?.artworkUrl, anew: true) }

  func didLoad(_ probe: SourceProbe?) { fitSeekButtons() }
  func didReload() { fitSeekButtons() }
  func itemDidChange(_ item: AVPlayerItem?) { fitSeekButtons() }
  func end() { seekButtons = [] }

  func complete(_ reading: inout BackendReading) { if offersSeek != canSeek { writeButtons() } }

  /// In a channel the engine offers none itself.
  private var canSeek: Bool {
    backend.settings.offersSeek && (backend.engine.isLive || backend.engine.isSourceSeekable != false)
  }

  func apply(_ settings: SkySettings, insteadOf old: SkySettings) {
    guard settings.metadata != metadata else { return }
    metadata = settings.metadata
    artwork.show(metadata?.artworkUrl)
    writeButtons()
    name()
  }

  private func writeButtons() {
    // Where they are allowed again, the next line has the engine write them.
    fitSeekButtons()
    // The interceptor hears of them first. Here they only say which buttons there are.
    backend.engine.setNowPlayingTrackCommands(
      next: Self.button(metadata?.hasNext), previous: Self.button(metadata?.hasPrevious))
  }

  private static func button(_ isThere: Bool?) -> (@MainActor @Sendable () -> Void)? {
    guard isThere == true else { return nil }
    return {}
  }

  /// The engine switches them on again with each thing it writes, so they are switched off as often. Each load can have
  /// other ones: AVPlayer's routes on iOS have a session of their own.
  private func fitSeekButtons() {
    seekButtons = []
    offersSeek = canSeek
    guard !offersSeek else { return }
    var centers = [MPRemoteCommandCenter.shared()]
    #if os(iOS)
      if let session = backend.engine.videoNowPlayingSession ?? backend.engine.audioNowPlayingSession {
        centers.append(session.remoteCommandCenter)
      }
    #endif
    for center in centers {
      let buttons: [MPRemoteCommand] = [
        center.changePlaybackPositionCommand, center.skipForwardCommand, center.skipBackwardCommand,
      ]
      seekButtons += buttons.map { button in
        button.observe(\.isEnabled, options: .initial) { button, _ in
          if button.isEnabled { button.isEnabled = false }
        }
      }
    }
  }

  /// Also right before each load of the engine's: with a stop it has forgotten the name.
  func name() { backend.engine.setNowPlayingInfo(nowPlayingWords(metadata, artwork)) }
}

extension SkyPress {
  init(_ command: NowPlayingRemoteCommand) {
    self =
      switch command {
      case .play: .play
      case .pause: .pause
      case .togglePlayPause: .toggle
      case .skip(let seconds): .skip(seconds: seconds)
      case .changePosition(let place): .seek(toMs: Int64(milliseconds: place))
      case .nextTrack: .next
      case .previousTrack: .previous
      }
  }
}
