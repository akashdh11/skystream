/// Which tracks of a film shall play: what the viewer chose in this open, else what the preferences say.
///
/// An engine asks it again whenever its list is another one: after a load, after a new sound, with a file that came
/// later. As long as nothing has to change the answer is the same.
public struct TrackWishes: Equatable, Sendable {
  public var picks: SkyPicks
  public var preferences: SkyPreferences

  public init(picks: SkyPicks = SkyPicks(), preferences: SkyPreferences = SkyPreferences()) {
    self.picks = picks
    self.preferences = preferences
  }

  /// The id of the sound to change to. Nil: the one that plays is right.
  ///
  /// `engineChose`: the engine has picked it by the same languages, and knows what it can decode, so its pick stands. It
  /// goes by the files' tags alone though, and "Hindi DD 5.1" often has none.
  public func sound(in tracks: [SkyTrack], engineChose: Bool) -> String? {
    let pick = picks.audio.id(in: tracks)
    let isLeftToUs = pick == SkyTrack.autoId
    let id = isLeftToUs ? TrackChoice.audio(in: tracks, for: preferences) : pick
    guard let track = tracks.first(where: { $0.type == .audio && $0.id == id }), !track.selected else { return nil }
    return isLeftToUs && engineChose && TrackLanguage(track.language) != nil ? nil : track.id
  }

  /// The id of the subtitle to show, or `SkyTrack.offId`.
  public func text(in tracks: [SkyTrack]) -> String {
    let pick = picks.text.id(in: tracks)
    return pick == SkyTrack.autoId ? TrackChoice.subtitle(in: tracks, for: preferences) : pick
  }

  /// The id of the second subtitle. Nil: none.
  public func second(in tracks: [SkyTrack]) -> String? {
    picks.secondText.flatMap { TrackChoice.find($0, in: tracks)?.id }
  }
}
