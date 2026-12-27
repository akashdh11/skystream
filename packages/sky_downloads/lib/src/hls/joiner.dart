import 'dart:typed_data';

import 'hls_list.dart';

/// Makes one file out of a stream's parts while they arrive (plan 5D, R6).
///
/// The sound that a stream has apart lies beside its picture in the file, so a
/// sound part is given before the picture part that it is heard with
/// ([joinOrder]). It is kept in memory until then. **What [addPicture] gives is
/// written behind what was there;** once that is safe on the disk, [toPlain] says
/// all that is needed to go on after a kill.
///
/// A part that throws has changed nothing: it can be given again, or left out.
abstract interface class Joiner {
  /// What the file begins with.
  Uint8List begin();

  /// Which stretches of it are only filled in by [finish]. **Until then they
  /// don't count as there,** or a kill in the middle of that leaves a file that
  /// seems whole.
  List<({int from, int to})> get room;

  /// Takes the part [index] of the sound list [track], and says whether that
  /// tells itself when it is heard. Without that two parts of it can be the same
  /// bytes, as silence is.
  bool addSound(int track, int index, StreamPart part);

  /// Takes the next part of the picture, and gives what is to be written.
  JoinedPart addPicture(StreamPart part);

  /// What follows the last part, and what is still to be filled in, when the
  /// [parts] are all that was written.
  JoinedEnd finish(Iterable<JoinedPlace> parts);

  /// From which part on the sound list [track] is needed again after a kill.
  int soundFrom(int track);

  /// How far it is, for a file.
  Map<String, Object?> toPlain();
}

/// A part of a stream as it came, unlocked.
final class StreamPart {
  const StreamPart(
    this.bytes, {
    this.stretch = 0,
    this.at = Duration.zero,
    this.gap = Duration.zero,
    this.head,
  });

  final Uint8List bytes;

  /// When it begins by its list ([startsOf]), and how much of that is missing
  /// right in front of it.
  final Duration at;
  final Duration gap;

  /// How many breaks the list has up to here. At a break the clock, the tracks'
  /// numbers and the [head] can be others. Picture and sound count alike.
  final int stretch;

  /// The header that an mp4's part needs.
  final Uint8List? head;
}

/// How long a part of the file is and plays, for the index in front of an mp4.
/// One that doesn't begin with a key frame can't be sought to.
typedef JoinedPlace = ({int length, int time, bool isKey});

/// What a part became.
typedef JoinedPart = ({Uint8List bytes, JoinedPlace place});

/// The end of a file: what is written behind it, and what is written over the
/// room that was kept.
typedef JoinedEnd = ({Uint8List tail, List<({int at, Uint8List bytes})> fill});

/// How many samples a part may have: pictures and pieces of sound. One of 64 MB
/// that is a whole film in poor quality has 300,000.
const int samplesMost = 500000;

/// Why a part can't be joined.
enum JoinFault implements Exception {
  /// It is no part, or not all of it: a page, or a line that was cut.
  broken,

  /// It has no picture.
  noPicture,

  /// Its picture or its sound is of another kind than the film's, as inserted
  /// advertising's can be. The file can't have both.
  anotherFormat,

  /// It is locked in a way that only the players of the big shops can open.
  protected,

  /// There is much sound for which no picture comes that it would be heard with.
  /// The film would go on in silence, and nobody would have been told.
  lostSound,
}

/// How much sound may be dropped in a row, because its picture is over.
const Duration droppedMost = Duration(seconds: 30);

/// How long sound that is there may wait while the picture goes on without it.
/// Two lists can name the same moment half a minute apart, when they round.
const Duration stuckMost = Duration(minutes: 2);

/// How many bytes of a sound list may wait for their picture.
const int waitingMost = 64 * 1024 * 1024;

/// Does [work] on bytes that a site sent: where they end too early, they are
/// [JoinFault.broken].
T onBytes<T>(T Function() work) {
  try {
    return work();
  } on RangeError {
    throw JoinFault.broken;
  }
}

/// In which order the parts of [picture] and [sounds] are needed: each sound
/// part right before the first picture part that it is heard with. A step
/// without a sound list is the picture's.
///
/// It begins at the picture part [from], and in each sound list where
/// [soundsFrom] says ([Joiner.soundFrom]). When the whole picture is there, only
/// the sound that [Joiner.finish] may still need is left.
Iterable<({int? sound, int part})> joinOrder(
  HlsMedia picture,
  List<HlsMedia> sounds, {
  int from = 0,
  List<int>? soundsFrom,
}) sync* {
  final next = soundsFrom?.toList() ?? List.filled(sounds.length, 0);
  final starts = [for (final sound in sounds) startsOf(sound)];
  for (final (i, start) in startsOf(picture).indexed.skip(from)) {
    final end = start + picture.parts[i].time;
    final isLast = i == picture.parts.length - 1;
    for (final (k, sound) in sounds.indexed) {
      // A list counts in milliseconds, or less exactly.
      while (next[k] < sound.parts.length &&
          (isLast ||
              starts[k][next[k]] < end - const Duration(milliseconds: 1))) {
        yield (sound: k, part: next[k]++);
      }
    }
    yield (sound: null, part: i);
  }
  if (from < picture.parts.length) return;
  for (final (k, sound) in sounds.indexed) {
    for (var part = next[k]; part < sound.parts.length; part++) {
      yield (sound: k, part: part);
    }
  }
}

/// When each part of [media] begins, by its list. What the list says is missing
/// takes its time as well.
List<Duration> startsOf(HlsMedia media) {
  var end = Duration.zero;
  return [
    for (final HlsPart(:gap, :time) in media.parts) (end += gap + time) - time,
  ];
}

/// How many breaks lie before each part of [media] ([StreamPart.stretch]).
///
/// For a sound list the [picture] goes along. When the two don't have as many
/// breaks, a sound part belongs to the picture that plays in its middle.
List<int> stretchesOf(HlsMedia media, {HlsMedia? picture}) {
  final own = _breaksIn(media);
  if (picture == null) return own;
  final theirs = _breaksIn(picture);
  if (own.last == theirs.last) return own;
  final starts = startsOf(picture);
  var part = 0;
  return [
    for (final (k, start) in startsOf(media).indexed)
      () {
        final middle = start + media.parts[k].time ~/ 2;
        while (part + 1 < starts.length && starts[part + 1] <= middle) {
          part++;
        }
        return theirs[part];
      }(),
  ];
}

List<int> _breaksIn(HlsMedia media) {
  var count = 0;
  return [
    for (final (k, part) in media.parts.indexed)
      k > 0 && part.isAfterBreak ? ++count : count,
  ];
}

/// Breaks in the clock that no list names: when a part begins by more than so
/// many seconds elsewhere than where the last one has ended, and elsewhere than
/// its list says as well. Where something is missing the clock goes on, and the
/// list with it.
const int jumpSeconds = 10;

/// Which stretch of one clock a part belongs to: [declared] by the list, and
/// within that a new one after each jump. [last] is the one of the part before.
int stretchOf(int declared, {required int? last, required bool isAfterJump}) =>
    last == null || last >> 16 != declared
    ? declared << 16
    : isAfterJump
    ? last + 1
    : last;
