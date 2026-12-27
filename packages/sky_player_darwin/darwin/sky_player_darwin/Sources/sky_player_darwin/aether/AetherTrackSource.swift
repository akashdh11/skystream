import SkyPlayerCore

/// The tracks of a stream that AVPlayer reads by itself. AetherEngine lists only the sound that plays there and can't
/// change it, and AVPlayer would draw the subtitles that the engine selects.
@MainActor
protocol AetherTrackSource: AnyObject {
  /// Qualities, sounds and texts, with ids from `TrackIds`, and `selected` as it plays.
  var tracks: [SkyTrack] { get }
  /// `id`: one of `tracks`; for a text also `SkyTrack.offId`, for a quality `SkyTrack.autoId`. It is said once for each
  /// choice, so a new item needs it again from whoever hears it. Then say `AetherTracks.refresh`.
  /// `inAMoment`: until then the engine may still take off what AVPlayer plays.
  func select(_ type: SkyTrackType, id: String, inAMoment: Bool)
  /// The picture is outside the app, or back in it. Outside only AVPlayer can draw the subtitles.
  func isOutside(_ isOutside: Bool)
}
