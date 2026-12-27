import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../osd/ass.dart' show assCell, assSystemCell;

/// What makes subtitles look like [style]: always every option, so that nothing
/// of an earlier style stays.
///
/// mpv counts sizes on a picture 720 lines high (options.rst:3097). It draws
/// neither a box with round corners nor a second box around all of the text, so
/// `backgroundRadius` and `windowArgb` say nothing here.
///
/// It multiplies more than the letters with `sub-scale`: the gap under a
/// subtitle file's lines (sd_ass.c, `configure_ass`), and the edge. Both are
/// the style's own, whatever the size, so they are divided by it here.
///
/// All of it grows with the window, the edge too. The app's own subtitles keep
/// their edge in dp, so the two are alike in a window 720 dp high; in a larger
/// one mpv's edge is as much thicker as the letters are larger.
Map<String, Object> subtitleStyleOptions(SubtitleStyle style) {
  // The box takes the shadow's colour and its size for its own, so a shadow
  // can't be had together with it (options.rst:3133).
  final hasBox = style.backgroundArgb >>> 24 != 0;
  final edge = style.edgeSize / style.fontScale;
  return {
    'sub-font': style.fontFamily ?? _family,
    'sub-font-size': _em * (style.fontFamily == null ? assCell : assSystemCell),
    'sub-scale': style.fontScale,
    'secondary-sub-scale': style.fontScale,
    'sub-bold': style.bold,
    'sub-italic': style.italic,
    'sub-color': _colour(style.textArgb),
    // The port's outline is a stroke, with half of it under the letter. mpv
    // puts all of it outside.
    'sub-outline-size': style.edge == SubtitleEdge.outline ? edge / 2 : 0.0,
    'sub-outline-color': _colour(style.edgeArgb),
    'sub-shadow-offset': hasBox
        ? _boxMargin
        : switch (style.edge) {
            SubtitleEdge.none || SubtitleEdge.outline => 0.0,
            SubtitleEdge.dropShadow || SubtitleEdge.raised => edge,
            SubtitleEdge.depressed => -edge,
          },
    'sub-border-style': hasBox ? 'background-box' : 'outline-and-shadow',
    'sub-back-color': _colour(hasBox ? style.backgroundArgb : style.edgeArgb),
    'sub-align-x': (style.alignment ?? SubtitleAlignment.center).name,
    'sub-margin-y': (style.bottomOffsetFraction * 720 / style.fontScale)
        .round(),
    'sub-ass-override': switch (style.assRendering) {
      AssRendering.fileStyle => 'scale',
      AssRendering.appStyle => 'force',
    },
  };
}

/// The app's own letters, out of our own files (`sub-fonts-dir`): as heavy as in
/// its own subtitles, and with a bolder file for what is bold in one, which
/// `tool/make_subtitle_bold.py` made. libass falls back to it too, for a styled
/// subtitle whose font isn't there.
const _family = 'Instrument Sans SemiBold';

/// The size of the letters: as the app draws its own subtitles, a 24th of the
/// picture's height.
const _em = 30.0;

/// How far the box reaches beyond the text.
const _boxMargin = 4.0;

/// Lifts every kind of subtitle by [bottomFraction] of the area's height. Not
/// with `sub-margin-y-offset`, which leaves ASS and image subtitles where they
/// are.
///
/// [lines] is the look of a text file's lines, and null for what has its places from
/// its own file. mpv lifts a picture by that part of the height, but a line by that
/// part of what is above its margin. So a text file's are told to go further, until
/// they are up by [lineLift]. Nobody knows the margins in a file with styles: its
/// lines go up as mpv has it.
Map<String, Object> subtitleInsetOptions(
  double bottomFraction, {
  SubtitleStyle? lines,
}) {
  final part = lines == null
      ? bottomFraction.clamp(0.0, 1.0)
      : lineLift(bottomFraction, lines) / _above(lines);
  return {'sub-pos': 100 * (1 - part)};
}

/// How far up the lines of a text file go that look like [lines], as a part of the
/// window's height, where they are to go up by [asked]: by all of it. But a line that
/// is high as it is would come to the title that the controls have at the top. So it
/// goes up only as far as two lines have room under that, or as far as mpv alone would
/// take it, if that is more.
double lineLift(double asked, SubtitleStyle lines) {
  final part = asked.clamp(0.0, 1.0);
  final above = _above(lines);
  final cue = 2 * _lineHeight * lines.fontScale * _em / 720;
  final room = above - cue - _titleShare;
  return math.min(math.min(part, above), math.max(part * above, room));
}

/// What is above the margin of [lines].
double _above(SubtitleStyle lines) =>
    1 - lines.bottomOffsetFraction.clamp(0.0, .9);

/// How far apart libass has the lines of our letters, for letters of 1.
const _lineHeight = 1.336;

/// What the title takes at the top of a window of the usual size.
const _titleShare = .15;

/// Keeps the lines of text files off [left] and [right], parts of [area]'s width,
/// and off mpv's own margin beyond them. [video] is the size the picture is meant
/// to be shown at, as [fit] has it in [room], the part of [area] that is the
/// picture's: all of the window, unless another is given. [marginRight] is our own
/// library's (`tool/patches/mpv-margin-right.patch`): mpv has one margin for both
/// sides, which then has to be the larger one. The lines stay in the middle of the
/// picture there.
///
/// mpv counts the margins in parts of the width that a picture of this shape has
/// where it just fits into the window, whether it is cropped, zoomed or as large
/// as it was made: `configure_ass` (sd_ass.c) goes by its shape alone, and libass
/// fits that into the window. So ask again when any of it changes. While one of
/// the sizes isn't known, the picture counts as wide as the window.
Map<String, Object> subtitleMarginOptions({
  required double left,
  required double right,
  required VideoFit fit,
  required Size area,
  required Size video,
  Size? room,
  bool hasMarginRight = true,
}) {
  final shape = fit == VideoFit.stretch ? room ?? area : video;
  final fitted = area.isEmpty || shape.isEmpty
      ? 1.0
      : math.min(1.0, area.height * shape.width / shape.height / area.width);
  int margin(double part) => (ownMargin + 960 * part / fitted).round();
  return hasMarginRight
      ? {'sub-margin-x': margin(left), marginRight: margin(right)}
      : {'sub-margin-x': margin(math.max(left, right))};
}

/// Lays the subtitles that have a place of their own into what [left] and [right],
/// parts of the window's width, leave of it: pictures, and the lines of a file with
/// styles. They get smaller, as if the picture ended there, and each keeps to the
/// edge that it is at. What such a file puts at a place in the picture stays there.
/// mpv does it only where something reaches over the picture.
///
/// The options are our own library's (`tool/patches/mpv-sub-room.patch`). Without
/// them these subtitles go on below what covers them.
Map<String, Object> subtitleRoomOptions({
  required double left,
  required double right,
}) => {
  roomLeft: left.clamp(0.0, _mostCovered),
  roomRight: right.clamp(0.0, _mostCovered),
};

const roomLeft = 'sub-room-left';
const roomRight = 'sub-room-right';

/// mpv takes no more.
const _mostCovered = 0.9;

/// Whether subtitles of this kind have styles and places of their own.
bool hasStyles(String? codec) => const {'ass', 'ssa'}.contains(codec);

/// Whether subtitles of this kind have their places from their file: those with
/// styles, and those that are pictures (`sd_lavc.c`).
bool hasOwnPlaces(String? codec) =>
    hasStyles(codec) || _pictures.contains(codec);

const _pictures = {
  'hdmv_pgs_subtitle',
  'dvd_subtitle',
  'dvb_subtitle',
  'dvb_teletext',
  'arib_caption',
  'xsub',
};

/// The margin at the right alone, as `sub-margin-x` is that at the left.
const marginRight = 'sub-margin-right';

/// mpv's own margin, on a picture 960 wide.
const ownMargin = 19;

/// The encoding to read a subtitle with: the viewer's choice, else the one its
/// source declared, else mpv finds it out. It counts for what is added from then
/// on.
///
/// A file in UTF-8 is read as such in any case. So that name would only keep
/// mpv from looking, and a file that is in another encoding after all would
/// come out as broken letters.
Map<String, Object> subtitleEncodingOptions({
  String? chosen,
  String? declared,
}) {
  final encoding = (chosen ?? declared ?? '').trim();
  return {
    'sub-codepage': switch (encoding.toLowerCase()) {
      '' || 'utf-8' || 'utf8' => 'auto',
      _ => encoding,
    },
  };
}

/// A positive delay makes that stream later.
Map<String, Object> delayOptions({
  Duration audio = Duration.zero,
  Duration subtitles = Duration.zero,
}) => {
  'audio-delay': _seconds(audio),
  'sub-delay': _seconds(subtitles),
  'secondary-sub-delay': _seconds(subtitles),
};

double _seconds(Duration duration) =>
    duration.inMicroseconds / Duration.microsecondsPerSecond;

/// `#AARRGGBB`.
String _colour(int argb) =>
    '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';
