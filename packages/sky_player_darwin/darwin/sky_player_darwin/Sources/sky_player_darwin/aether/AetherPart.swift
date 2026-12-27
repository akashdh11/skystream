import AVFoundation
import AetherEngine
import SkyPlayerCore

/// A job beside playing that `AetherBackend` leaves to an object of its own. The backend tells it what happens, in this
/// order: `willLoad`, `didLoad` once, `itemDidChange`, `apply` and `look` in between, and the next `willLoad` or `end`.
///
/// It speaks to the player through `AetherBackend.tell`, which drops what is about an older load. What an `@Published`
/// property of the engine hands to a sink is new, but the property still has the old value then: take what was handed
/// over, or read the property in `AetherBackend.onNextTurn`.
@MainActor
protocol AetherPart: AnyObject {
  /// A load begins, and whatever was about the one before is over. `options` hold what a plain film needs; add what is
  /// yours. The engine still has the old film.
  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions)
  /// The engine knows its source. The player hears of it right after this, so its tracks have to be listed here.
  /// `probe` is nil for what AVPlayer reads itself.
  func didLoad(_ probe: SourceProbe?)
  /// The engine has opened the same source anew at its place, for `AetherBackend.reopen`. In between it had no tracks and
  /// no length.
  func didReload()
  /// AVPlayer's item, also when only the item is another one. Nil: this route has none, or not yet.
  func itemDidChange(_ item: AVPlayerItem?)
  /// `old` had been in force until now. Also at each load, right before `willLoad`.
  func apply(_ settings: SkySettings, insteadOf old: SkySettings)
  /// How things stand, for the player. It holds what is known of any film. Called often: only cheap things here.
  func complete(_ reading: inout BackendReading)
  /// The player's own look, up to four times a second, and none while nothing moves.
  func look(at reading: SkyReading, now: Double)
  /// Nothing is loaded any more.
  func end()
}

extension AetherPart {
  func willLoad(_ load: SkyLoad, _ options: inout LoadOptions) {}
  func didLoad(_ probe: SourceProbe?) {}
  func didReload() {}
  func itemDidChange(_ item: AVPlayerItem?) {}
  func apply(_ settings: SkySettings, insteadOf old: SkySettings) {}
  func complete(_ reading: inout BackendReading) {}
  func look(at reading: SkyReading, now: Double) {}
  func end() {}
}
