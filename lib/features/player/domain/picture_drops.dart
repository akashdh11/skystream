import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:sky_core/sky_core.dart';

import '../../../core/utils/stream_quality_sorter.dart' show qualityBadgeLabel;

/// Whether the device can't keep up with the picture, by what the engine has
/// counted: it has dropped a good part of the pictures for ten seconds on end.
///
/// Once, a few of them at a busy moment, or after a seek, is no sign of that.
final class PictureDrops {
  /// How often the engine is asked.
  static const Duration window = Duration(seconds: 5);

  /// How many windows on end have to be bad.
  static const int _windows = 2;

  /// What of a window's pictures has to be dropped, in percent, and how many at
  /// least: a film stutters for everybody then.
  static const int _percent = 30;
  static const int _least = 10;

  /// How many, where the engine can't say what it has shown: a third of 24 a
  /// second.
  static const int _leastAlone = 40;

  ({int dropped, int? shown, int seeks})? _last;
  int _bad = 0;

  /// What the engine has counted since it opened the media, and how many seeks
  /// were asked for by now. True where the device can't keep up.
  bool counted({
    required int dropped,
    required int? shown,
    required int seeks,
  }) {
    final last = _last;
    _last = (dropped: dropped, shown: shown, seeks: seeks);
    if (last == null) return false;
    final lost = dropped - last.dropped;
    final drawn = shown == null || last.shown == null
        ? null
        : shown - last.shown!;
    if (lost < 0 || (drawn ?? 0) < 0 || seeks != last.seeks) {
      // Counted anew, or on the way to another place.
      _bad = 0;
      return false;
    }
    final heavy = drawn == null
        ? lost >= _leastAlone
        : lost >= _least && lost * 100 >= (lost + drawn) * _percent;
    _bad = heavy ? _bad + 1 : 0;
    return _bad >= _windows;
  }

  /// The film stood still, or nobody saw it: what comes next is counted by
  /// itself.
  void startOver() {
    _last = null;
    _bad = 0;
  }
}

/// How tall a picture of [size] is in the sense of "1080p": a wide film of
/// 1920 x 800 is one, and so is a video of 1080 x 1920. Null where there is none.
int? linesOfPicture(Size? size) {
  if (size == null || size.isEmpty) return null;
  return math.max(size.shortestSide, size.longestSide * 9 / 16).round();
}

/// How tall the picture of [source] is by what its label says, or null where it
/// says nothing of it.
int? linesOfSource(StreamResult source) => switch (qualityBadgeLabel(source)) {
  '4K' => 2160,
  '2K' => 1440,
  final label => int.tryParse(label.replaceFirst('p', '')),
};

/// Whether a picture of [lines] is a lower quality than one of [than]. Encoders
/// cut or add a few, so 1080 isn't lower than 1088.
bool isLighter(int? lines, {required int than}) =>
    lines != null && lines * 10 < than * 9;
