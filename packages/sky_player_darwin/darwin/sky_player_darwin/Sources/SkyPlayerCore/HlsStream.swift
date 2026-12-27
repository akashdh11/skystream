/// What a playlist says of its sounds, its subtitles and its variants, as AVPlayer has read it.
public enum HlsStream {
  /// One rendition.
  public struct Rendition: Equatable, Sendable {
    /// Its `NAME` in the playlist. AVPlayer's own name for it is only the language, in the phone's language.
    public var name: String?
    public var language: String?
    public var isDefault: Bool
    /// Only what the sound leaves open.
    public var isForced: Bool
    /// It tells what is said and what is to be heard.
    public var isForTheDeaf: Bool
    /// Somebody tells what is to be seen.
    public var describesThePicture: Bool
    /// The playlist names no such one: AVPlayer offers it by itself.
    public var isAVPlayersOwn: Bool
    /// One of AVPlayer's own: captions inside the picture, which may be there or not. See `HiddenCaptions`.
    public var isAGuess: Bool

    public init(
      name: String? = nil, language: String? = nil, isDefault: Bool = false, isForced: Bool = false,
      isForTheDeaf: Bool = false, describesThePicture: Bool = false, isAVPlayersOwn: Bool = false,
      isAGuess: Bool = false
    ) {
      self.name = name
      self.language = language
      self.isDefault = isDefault
      self.isForced = isForced
      self.isForTheDeaf = isForTheDeaf
      self.describesThePicture = describesThePicture
      self.isAVPlayersOwn = isAVPlayersOwn || isAGuess
      self.isAGuess = isAGuess
    }
  }

  /// `selected`: the place of the one that plays.
  public static func sounds(_ renditions: [Rendition], selected: Int?) -> [SkyTrack] {
    tracks(.audio, renditions, selected) { rendition, track in
      // A track has no word of its own for a described picture. It is for who asks for it, as a commentary is.
      track.commentary = rendition.describesThePicture || TrackTitle.isCommentary(rendition.name ?? "")
    }
  }

  /// `hidden`: the captions inside the picture have been seen, so they are a track like any other.
  public static func texts(_ renditions: [Rendition], selected: Int?, hidden: Bool = false) -> [SkyTrack] {
    tracks(.text, renditions, selected, hidden: hidden) { rendition, track in
      if rendition.isAGuess {
        // Nobody says more of them than that.
        track.codec = "eia_608"
        track.isDefault = false
        return
      }
      track.forced = rendition.isForced || TrackTitle.isForced(rendition.name ?? "")
      track.hearingImpaired = rendition.isForTheDeaf
      track.commentary = TrackTitle.isCommentary(rendition.name ?? "")
    }
  }

  private static func tracks(
    _ type: SkyTrackType, _ renditions: [Rendition], _ selected: Int?, hidden: Bool = false,
    _ edit: (Rendition, inout SkyTrack) -> Void
  ) -> [SkyTrack] {
    // The place in AVPlayer's group is the id, and only what is listed counts for "Track 2".
    renditions.enumerated().filter { !$0.element.isAVPlayersOwn || hidden && $0.element.isAGuess }.enumerated().map {
      number, one in
      let (place, rendition) = one
      var track = SkyTrack(
        type: type, id: type == .audio ? TrackIds.audio(place) : TrackIds.text(place),
        label: TrackLabel.text(title: rendition.name, language: rendition.language, place: number + 1),
        language: rendition.language, isDefault: rendition.isDefault, selected: place == selected)
      edit(rendition, &track)
      return track
    }
  }

  /// Whether the stream is sound alone. Nil: the playlist doesn't say. One without `CODECS` proves nothing, and one that
  /// is no master has no variants.
  public static func isSoundAlone(_ variants: [(hasSound: Bool, hasPicture: Bool)]) -> Bool? {
    if variants.contains(where: \.hasPicture) { return false }
    return !variants.isEmpty && variants.allSatisfy(\.hasSound) ? true : nil
  }

  /// Whether the variants name no other picture than HEVC. AVPlayer may show the other one.
  public static func isAllHevc(_ codecs: [UInt32]) -> Bool { codecs.allSatisfy(hevc.contains) }

  private static let hevc = Set(["hvc1", "hev1", "dvh1", "dvhe"].map { $0.utf8.reduce(0) { $0 << 8 | UInt32($1) } })
}
