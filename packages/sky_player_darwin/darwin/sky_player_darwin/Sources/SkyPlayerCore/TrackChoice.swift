/// The tracks to play when a stream opens, by the viewer's wishes. The desktop's engine chooses by the same rules.
public enum TrackChoice {
  /// The id of the sound to play: one in the first wished language that there is any in, else any. Among those the one
  /// that plays stays, and only then the stream's default counts: an engine plays another than the default where it
  /// can't decode that one. Nil: there is no sound, so it is left to the engine.
  public static func audio(in tracks: [SkyTrack], for preferences: SkyPreferences) -> String? {
    let sounds = candidates(.audio, in: tracks, preferences)
    let wished = inFirst(of: preferences.audioLanguages.map { TrackLanguage($0) }, sounds)
    return (wished.isEmpty ? sounds : wished).preferring(\.selected).preferring(\.isDefault).first?.id
  }

  /// The id of the subtitle to show, or `SkyTrack.offId`. `sound` is the id of the sound that will play, nil for the
  /// one that plays now: with `forcedOnly` its language counts, and not a wished one.
  public static func subtitle(
    in tracks: [SkyTrack], for preferences: SkyPreferences, sound: String? = nil
  ) -> String {
    let subtitles = candidates(.text, in: tracks, preferences)
    let forced = subtitles.filter(\.forced)
    let choice: SkyTrack?
    switch preferences.subtitles {
    case .off: choice = nil
    case .forcedOnly:
      let playing = tracks.first { $0.type == .audio && (sound == nil ? $0.selected : $0.id == sound) }
      choice = inFirst(of: [playing.flatMap(language)], forced).first
    case .auto:
      let wishes = preferences.subtitleLanguages.map { TrackLanguage($0) }
      choice =
        inFirst(of: wishes, subtitles.filter { !$0.forced }).first ?? inFirst(of: wishes, forced).first
        ?? subtitles.first(where: \.isDefault)
    }
    return choice?.id ?? SkyTrack.offId
  }

  /// The track that `chosen` is among `tracks`: in a new load, or on the other engine, which counts them its own way.
  /// Nil: there is none like it, so the preferences decide.
  public static func find(_ chosen: SkyTrack, in tracks: [SkyTrack]) -> SkyTrack? {
    let all = tracks.filter { $0.type == chosen.type }
    if chosen.type == .video {
      return all.filter { $0.height == chosen.height }.preferring { $0.id == chosen.id }.first
    }
    let twins = all.filter { $0.label == chosen.label && language(of: $0) == language(of: chosen) }
    if !twins.isEmpty { return twins.preferring { $0.id == chosen.id }.first }
    return inFirst(of: [language(of: chosen)], all)
      .preferring { $0.forced == chosen.forced && $0.commentary == chosen.commentary }.first
  }

  private static func candidates(
    _ type: SkyTrackType, in tracks: [SkyTrack], _ preferences: SkyPreferences
  ) -> [SkyTrack] {
    let all = tracks.filter { $0.type == type }
    return preferences.avoidCommentary ? all.preferring { !$0.commentary } : all
  }

  /// The tracks in the first of `languages` that there are any in, and of those the ones with exactly its tag, where
  /// there are such.
  private static func inFirst(of languages: [TrackLanguage?], _ tracks: [SkyTrack]) -> [SkyTrack] {
    for case let wished? in languages {
      let found = tracks.filter { language(of: $0)?.code == wished.code }
      if !found.isEmpty { return found.preferring { language(of: $0) == wished } }
    }
    return []
  }

  /// By its tag, else by its label: "Hindi DD 5.1" often has no tag.
  private static func language(of track: SkyTrack) -> TrackLanguage? {
    TrackLanguage(track.language) ?? TrackLanguage(namedIn: track.label)
  }
}

extension [SkyTrack] {
  /// Those that `test` holds for, or all where it holds for none.
  fileprivate func preferring(_ test: (SkyTrack) -> Bool) -> [SkyTrack] {
    let preferred = filter(test)
    return preferred.isEmpty ? self : preferred
  }
}
