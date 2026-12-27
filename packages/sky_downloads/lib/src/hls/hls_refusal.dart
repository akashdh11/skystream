import 'hls_list.dart';
import 'joiner.dart';

/// Why a stream can't be saved, by its lists alone (plan 5D, R2).
enum HlsRefusal {
  /// It still goes on, or never ends.
  live,

  /// Only the player of a big shop has its key.
  protected,

  /// There are only the pictures for a seek bar.
  keyFramesOnly,

  /// Picture and sound, or one part and the next, are different kinds of file,
  /// which don't go into one.
  mixed,

  /// A sound that comes apart ends long before the picture. The film would go on
  /// in silence, and nobody would have been told.
  soundEnds;

  /// What stands against [picture] with the [sounds] beside it, or null. What
  /// the parts themselves hold is only known once the first ones are there.
  static HlsRefusal? of(HlsMedia picture, [List<HlsMedia> sounds = const []]) {
    if (picture.isKeyFramesOnly) return keyFramesOnly;
    final all = [picture, ...sounds];
    if (all.any((track) => !track.isWhole)) return live;
    final parts = all.expand((track) => track.parts);
    if (parts.any(_isProtected)) return protected;
    // The parts of an mp4 need a header, and no others have one.
    final isMp4 = picture.parts.first.head != null;
    if (parts.any((part) => (part.head != null) != isMp4)) return mixed;
    if (sounds.any((sound) => _endsEarly(sound, picture))) return soundEnds;
    return null;
  }

  /// A film may end in silence for a while. More than that is no film's end.
  static bool _endsEarly(HlsMedia sound, HlsMedia picture) {
    final silence = picture.reach - sound.reach;
    return silence > droppedMost && silence * 10 > picture.reach;
  }

  static bool _isProtected(HlsPart part) =>
      !(part.lock?.isOpenable ?? true) ||
      !(part.head?.lock?.isOpenable ?? true);
}
