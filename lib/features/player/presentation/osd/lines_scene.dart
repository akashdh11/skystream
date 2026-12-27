import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show CuePlacement, SubtitleEdge, TextCue;

import '../../../settings/settings.dart' show PlayerSettings;
import '../../application/engine_settings.dart' show engineSubtitleStyleFrom;
import '../../domain/subtitle_style.dart';
import 'osd_look.dart';

/// The lines of a subtitle file that the app draws itself on mpv's screen, as
/// mpv draws them from the same [settings]: in the same letters, as large, as
/// bold and as far from the bottom, and one too long for the window goes on below
/// at the same word. So nothing jumps when it takes over the file.
///
/// The bars push those at the bottom up by [lift], a part of the screen's height,
/// as they do with mpv's own, and those at the top down to [top], in dp. The
/// panel has the parts [aside] of its width, and they stand in the middle of the
/// rest. A size of letters is a share of the screen, so neither the system's text
/// size nor a TV's larger layout has a part in it.
OsdScene linesScene(
  OsdLook look,
  List<TextCue> lines,
  PlayerSettings settings, {
  double lift = 0,
  LinesAside aside = noLinesAside,
  double top = 0,
}) {
  final screen = look.metrics.window * look.scale;
  final style = engineSubtitleStyleFrom(settings);
  final colors = sideCarLookFrom(settings);
  // mpv goes by the window's height, also where that is not its shorter side.
  final size = screen.height / subtitleRelativeSize(settings.subtitleSize);
  final family = colors.fontFamily;
  final lineHeight = size * (family == null ? _lineHeight : _systemLineHeight);
  // It counts the rest on a picture of 720 lines.
  final unit = screen.height / 720;
  final beside = colors.backgroundColor == null
      ? 0.0
      : boxReach(settings, screen.height);
  // Half of the stroke lies under the letters, and here all of it outside.
  final outline = style.edge == SubtitleEdge.none
      ? 0.0
      : style.edgeSize / 2 * unit;
  final between = size * 0.15 + 2 * beside;
  final center = screen.width * (1 + aside.left - aside.right) / 2;

  _Line laid(TextCue cue) {
    OsdText text(double top, double width) => OsdText(
      '',
      more: [
        for (final span in cue.spans)
          OsdSpan(
            span.text,
            weight: settings.subtitleBold || span.bold
                ? FontWeight.w700
                : family == null
                ? FontWeight.w600
                : FontWeight.w400,
            italic: span.italic,
          ),
      ],
      at: Offset(center, top),
      align: OsdAlign.center,
      width: width,
      maxLines: _mostLines,
      size: size,
      family: family,
      lineHeight: lineHeight,
      color: colors.color,
      outline: colors.outlineColor,
      outlineWidth: outline,
    );
    final width = _evenWidth(
      (width) => text(0, width),
      screen.width * (1 - aside.left - aside.right) - 2 * unit * _sideMargin,
      look.measure,
    );
    final still = text(0, width);
    final block = Size(
      widthOf(still, look.measure),
      linesOf(still, look.measure).length * lineHeight,
    );
    return (
      height: block.height,
      at: (top) => [
        if (colors.backgroundColor case final fill?)
          OsdBox(
            _onPixels(
              (Offset(center - block.width / 2, top) & block).inflate(beside),
            ),
            fill: fill,
          ),
        text(top, width),
      ],
    );
  }

  List<_Line> at(CuePlacement place) => [
    for (final cue in lines)
      if (cue.placement == place && cue.text.trim().isNotEmpty) laid(cue),
  ];

  double heightOf(List<_Line> lines) =>
      lines.fold(-between, (height, line) => height + line.height + between);

  /// One below the other, from [top] on.
  List<OsdPart> stacked(Iterable<_Line> lines, double top) {
    final parts = <OsdPart>[];
    for (final line in lines) {
      parts.addAll(line.at(top));
      top += line.height + between;
    }
    return parts;
  }

  final edge = screen.height * 0.06;
  final middle = at(CuePlacement.middle);
  final bottom = at(CuePlacement.bottom);
  return OsdScene([
    ...stacked(
      at(CuePlacement.top),
      math.max(edge, top * look.scale + edge / 2),
    ),
    ...stacked(middle, (screen.height - heightOf(middle)) / 2),
    // The one that came first keeps its place, and the next one stands over it.
    // Too many or too large ones begin at the top, and go on over the bars.
    ...stacked(
      bottom.reversed,
      math.max(
        0,
        screen.height *
                (1 - style.bottomOffsetFraction - lineLift(lift, style)) -
            heightOf(bottom),
      ),
    ),
  ]);
}

/// How wide [text] may be, [most] at most, so that a line which goes on below is
/// about as long as the next one: mpv moves words down until they are (libass,
/// wrap style 0). That is the narrowest width with no line more and no word taken
/// apart. Chinese and Japanese, which have no words here, fill the first line.
double _evenWidth(
  OsdText Function(double width) text,
  double most,
  OsdTextMeasurer measure,
) {
  (int, String) broken(double width) {
    final lines = linesOf(text(width), measure);
    return (
      lines.length,
      [for (final line in lines) line.map((run) => run.text).join()]
          .join(' ')
          .replaceAll(_marks, ''),
    );
  }

  final whole = text(most).more.map((span) => span.text).join();
  final full = broken(most);
  if (full.$1 <= '\n'.allMatches(whole.trim()).length + 1) return most;
  var (narrow, wide) = (0.0, most);
  while (wide - narrow > most / 200) {
    final width = (narrow + wide) / 2;
    broken(width) == full ? wide = width : narrow = width;
  }
  return wide;
}

/// What holds a line's order where it breaks, and shows nothing.
final _marks = RegExp('[\u200E\u200F\u2066-\u2069]');

/// [rect] on whole pixels, as any other edge is soft.
Rect _onPixels(Rect rect) => Rect.fromLTRB(
  rect.left.roundToDouble(),
  rect.top.roundToDouble(),
  rect.right.roundToDouble(),
  rect.bottom.roundToDouble(),
);

/// The parts of the screen's width at its sides that the lines keep off.
typedef LinesAside = ({double left, double right});

const LinesAside noLinesAside = (left: 0, right: 0);

/// A subtitle, laid out: how high it is, and what it is with its top there.
typedef _Line = ({double height, List<OsdPart> Function(double top) at});

/// How far apart libass has the lines of Instrument Sans, for letters of 1, and
/// those of the system's fonts.
const _lineHeight = 1.336;
const _systemLineHeight = 1.115;

/// More than any subtitle has.
const _mostLines = 8;

/// What mpv leaves free on each side, whatever the size of the letters: its
/// `sub-margin-x`.
const _sideMargin = 19.0;

/// How far mpv's box reaches beyond the text (`mpv_subtitles.dart`), in a window of
/// this [height].
double boxReach(PlayerSettings settings, double height) =>
    4 * engineSubtitleScale(settings) * height / 720;
