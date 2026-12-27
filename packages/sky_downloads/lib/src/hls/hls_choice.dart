import 'dart:math' as math;

import 'package:collection/collection.dart';

import '../files/stream_wish.dart' show mostShownOf;
import 'hls_list.dart';
import 'language_code.dart';

/// Which of a film's sizes to save (plan 5D, R3), as it would be played: the
/// one that the link names with [named], else the best that isn't above
/// [atMost], else the smallest there is. Both are the lines of a full picture,
/// 1080 for example. Where the one that is named isn't there, and nobody has said
/// how high it may be, the best below it is taken. Without a named one, those
/// that [hasRoom] refuses are passed over while there is another.
///
/// Of two that are as good, the one with more bits a second. One that the
/// device can't show is only taken when there is no other, and then the smallest:
/// that has the best chance to be shown after all. [showsAtMost] has the most
/// lines by the beginning of a format's name (`StreamWish.showsAtMost`).
HlsPicture choosePicture(
  HlsMaster film, {
  int? named,
  int? atMost,
  Map<String, int> showsAtMost = const {},
  bool Function(HlsPicture picture)? hasRoom,
}) {
  var there = film.pictures;
  // What is left when one filter leaves nothing is what was there before.
  bool keep(bool Function(HlsPicture picture) isGood) {
    final good = there.where(isGood).toList();
    if (good.isNotEmpty) there = good;
    return good.isNotEmpty;
  }

  keep((picture) => picture.hasPicture);
  final isAnyShown = keep((it) => _isShown(it, showsAtMost));
  final wanted = isAnyShown ? named : null;
  final limit = isAnyShown ? atMost ?? named : 0;
  keep((picture) => _lines(picture) != null);

  int bits(HlsPicture picture) => picture.bandwidth ?? 0;
  int lines(HlsPicture picture) => _lines(picture) ?? 0;
  if (wanted != null) {
    final same = there.where((it) => _isAbout(lines(it), wanted));
    if (same.isNotEmpty) return maxBy(same, bits)!;
  }
  final allowed = there.where(
    (it) =>
        (limit == null || lines(it) <= limit * _slack) &&
        (hasRoom == null || hasRoom(it)),
  );
  if (allowed.isEmpty) {
    final least = there.map(lines).min;
    return maxBy(there.where((it) => lines(it) == least), bits)!;
  }
  final most = allowed.map(lines).max;
  return maxBy(allowed.where((it) => lines(it) == most), bits)!;
}

/// Whether each format of [picture] is shown at its height. One of an unknown
/// height is left out only when its format is never shown. One that doesn't say
/// its format is shown as high as the best of them.
bool _isShown(HlsPicture picture, Map<String, int> showsAtMost) {
  final lines = _lines(picture) ?? 1;
  final codecs = (picture.codecs ?? '').trim().toLowerCase();
  if (codecs.isEmpty) {
    final most = mostShownOf(showsAtMost);
    return most == null || lines <= most * _slack;
  }
  return codecs.split(',').every((codec) {
    final beginning = maxBy(
      showsAtMost.keys.where(codec.trim().startsWith),
      (beginning) => beginning.length,
    );
    return beginning == null || lines <= showsAtMost[beginning]! * _slack;
  });
}

/// The lines that a picture would have if it filled a screen. A film as wide as
/// in a cinema has 1920 x 800, and is no worse for it.
int? _lines(HlsPicture picture) {
  final HlsPicture(:width, :height) = picture;
  if (height == null) return null;
  // One that is taller than wide goes by its short side.
  if (width != null && width < height) return width;
  return math.max(height, ((width ?? 0) * 9 / 16).round());
}

/// Some lists say 1088 for 1080, or 1916 x 1036. And a cinema's 4K is 4096 wide,
/// which would be 2304 lines.
const double _slack = 1.07;

bool _isAbout(int lines, int wanted) =>
    lines <= wanted * _slack && lines * _slack >= wanted;

/// The sound to fetch beside [picture] (plan 5D, R4): that of the person's
/// [languages], the first that there is, and what the film itself begins with.
/// So at most two, the person's first. One in which somebody tells what the
/// picture shows is only taken when there is no other.
///
/// They are those of the picture's group. Where it names none, or one that no
/// sound is in, all count: else the film would be silent, and nobody told.
///
/// Empty when the sound lies inside the picture's own parts. What lies there
/// comes along anyway, and is never among these.
List<HlsTrack> chooseSounds(
  HlsMaster film,
  HlsPicture picture, {
  List<String> languages = const [],
}) {
  final sounds = film.tracks.where((it) => it.kind == HlsTrackKind.sound);
  final own = sounds.where((it) => it.group == picture.sound);
  final all = own.isEmpty ? sounds : own;
  final there = [
    ...all.where((it) => !it.isDescribed),
    ...all.where((it) => it.isDescribed),
  ];
  if (there.isEmpty) return const [];
  final first =
      there.firstWhereOrNull((it) => it.isDefault && !it.isDescribed) ??
      there.first;
  final wished = languages
      .map(languageForFile)
      .nonNulls
      .map(
        (wanted) => there.firstWhereOrNull(
          (it) => languageOfTrack(it.language, it.name) == wanted,
        ),
      )
      .nonNulls
      .firstOrNull;
  return [
    for (final track in {?wished, first})
      if (track.address != null) track,
  ];
}

/// Whether the sound of [picture] can't be had, when [chooseSounds] has given
/// none: the list names some at addresses that nobody can ask, and none that
/// lies inside the picture's parts.
bool isSoundLost(HlsMaster film, HlsPicture picture) =>
    film.hasLostSound &&
    !film.tracks.any(
      (it) =>
          it.kind == HlsTrackKind.sound &&
          (picture.sound ?? it.group) == it.group,
    );
