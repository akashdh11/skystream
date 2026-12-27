import Foundation
import MediaPlayer
import SkyPlayerCore

/// The lock screen, the control center and the media keys, for a film on mpv. AetherEngine does the same for its own
/// four routes, at the same places, so this one leaves nothing behind when it goes.
@MainActor
final class SystemCard {
  var onPress: @MainActor (SkyPress) -> Void = { _ in }

  /// In seconds, as AetherEngine's.
  static let skip = 10.0

  #if DEBUG
    /// For the tests on a device.
    static weak var shown: SystemCard?
  #endif

  private let artwork = Artwork()
  private var card: SkyCard?
  private var shownAt = 0.0
  private var buttons: [Button] = []

  private struct Button {
    var command: MPRemoteCommand
    var target: Any
    var wasEnabled: Bool
  }

  init() {
    artwork.onPicture = { [weak self] in self?.write() }
  }

  func show(_ card: SkyCard?) {
    let isFirst = self.card == nil
    self.card = card
    shownAt = ProcessInfo.processInfo.systemUptime
    #if DEBUG
      Self.shown = card == nil ? nil : self
    #endif
    guard let card else { return takeOff() }
    artwork.show(card.metadata?.artworkUrl, anew: isFirst)
    if buttons.isEmpty { putOnButtons() }
    let commands = MPRemoteCommandCenter.shared()
    let (hasNext, hasPrevious) = (card.metadata?.hasNext == true, card.metadata?.hasPrevious == true)
    commands.nextTrackCommand.isEnabled = hasNext
    commands.previousTrackCommand.isEnabled = hasPrevious
    commands.changePlaybackPositionCommand.isEnabled = card.isSeekable
    // The system shows either these two or the other two.
    for command in [commands.skipForwardCommand, commands.skipBackwardCommand] {
      command.isEnabled = card.isSeekable && !hasNext && !hasPrevious
    }
    write()
  }

  private func write() {
    guard let card else { return }
    var words = nowPlayingWords(card.metadata, artwork)
    let since = ProcessInfo.processInfo.systemUptime - shownAt
    words[MPNowPlayingInfoPropertyElapsedPlaybackTime] = Double(card.positionMs) / 1000 + since * card.rate
    words[MPNowPlayingInfoPropertyPlaybackRate] = card.rate
    words[MPNowPlayingInfoPropertyDefaultPlaybackRate] = 1.0
    words[MPNowPlayingInfoPropertyIsLiveStream] = card.isLive
    if card.durationMs > 0 { words[MPMediaItemPropertyPlaybackDuration] = Double(card.durationMs) / 1000 }
    let center = MPNowPlayingInfoCenter.default()
    center.nowPlayingInfo = words
    center.playbackState = card.isPaused ? .paused : .playing
  }

  private func putOnButtons() {
    let commands = MPRemoteCommandCenter.shared()
    for command in [commands.skipForwardCommand, commands.skipBackwardCommand] {
      command.preferredIntervals = [NSNumber(value: Self.skip)]
    }
    add(commands.playCommand) { _ in .play }
    add(commands.pauseCommand) { _ in .pause }
    add(commands.togglePlayPauseCommand) { _ in .toggle }
    add(commands.nextTrackCommand) { _ in .next }
    add(commands.previousTrackCommand) { _ in .previous }
    add(commands.skipForwardCommand) { ($0 as? MPSkipIntervalCommandEvent).map { .skip(seconds: $0.interval) } }
    add(commands.skipBackwardCommand) { ($0 as? MPSkipIntervalCommandEvent).map { .skip(seconds: -$0.interval) } }
    add(commands.changePlaybackPositionCommand) {
      ($0 as? MPChangePlaybackPositionCommandEvent).map { .seek(toMs: Int64($0.positionTime * 1000)) }
    }
  }

  /// The system calls on a queue of its own.
  private func add(_ command: MPRemoteCommand, _ read: @escaping @Sendable (MPRemoteCommandEvent) -> SkyPress?) {
    let wasEnabled = command.isEnabled
    let target = command.addTarget { @Sendable [weak self] event in
      guard let press = read(event) else { return .commandFailed }
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.press(press) } }
      return .success
    }
    command.isEnabled = true
    buttons.append(Button(command: command, target: target, wasEnabled: wasEnabled))
  }

  /// One that was on its way when the film was stopped is nobody's any more.
  func press(_ press: SkyPress) {
    if card != nil { onPress(press) }
  }

  private func takeOff() {
    artwork.show(nil)
    guard !buttons.isEmpty else { return }
    for button in buttons {
      button.command.removeTarget(button.target)
      button.command.isEnabled = button.wasEnabled
    }
    buttons = []
    let center = MPNowPlayingInfoCenter.default()
    center.nowPlayingInfo = nil
    center.playbackState = .stopped
  }
}
