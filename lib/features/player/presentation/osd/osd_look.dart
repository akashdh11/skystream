import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:sky_player_mpv/osd.dart';

import '../../../../common/l10n/own_direction.dart';
import '../view_models/player_metrics.dart';
import '../view_models/small_window.dart';

/// Puts the player's sizes, which are in dp, on the pixels of mpv's screen.
///
/// Every edge ends on a whole pixel, since any other is soft. So two places that
/// meet in dp meet on the screen too: each is rounded by where it is, and not by
/// how large it is.
final class OsdLook {
  const OsdLook(
    this.metrics, {
    required this.scale,
    required this.measure,
    this.direction = TextDirection.ltr,
    this.beside = 0,
    this._larger = 1,
  });

  /// For a [screen] of this size in pixels, with [scale] of them to a dp. A TV's
  /// layout is drawn larger there, as in the app's own window ([tvLookScale]).
  /// [top] is what the window's own buttons keep clear of it, in dp of the window.
  factory OsdLook.onScreen(
    Size screen, {
    required DeviceClass device,
    required double scale,
    required OsdTextMeasurer measure,
    required TextScaler scaler,
    required TextDirection direction,
    double top = 0,
  }) {
    final window = screen / scale;
    final larger = tvLookScale(
      window,
      device: device,
      platform: defaultTargetPlatform,
    );
    return OsdLook(
      PlayerMetrics(
        device: device,
        window: window / larger,
        safeArea: EdgeInsets.only(top: top / larger),
        textScaler: scaler,
      ),
      scale: scale * larger,
      measure: measure,
      direction: direction,
      larger: larger,
    );
  }

  /// Its window is the screen's size in dp, without what is [beside] it.
  final PlayerMetrics metrics;

  /// How many pixels a dp has.
  final double scale;
  final OsdTextMeasurer measure;

  /// Which way the viewer's script runs.
  final TextDirection direction;

  bool get mirrored => direction == TextDirection.rtl;

  /// Whether the player's own controls have room, under those of the window. Without
  /// it there is the picture alone.
  bool get hasBars =>
      !SmallWindow.holds(metrics.safeArea.deflateSize(metrics.window));

  /// How much of the screen others have beside the film, in dp: where a line ends.
  final double beside;

  /// How many times larger than the window's own dp a TV's layout is drawn.
  final double _larger;

  /// Where the film's part begins, in pixels from the left of the screen. What is
  /// drawn with this look counts from there.
  double get from => mirrored ? px(beside) : 0;

  /// All of the screen, in dp.
  Size get screen => metrics.window + Offset(beside, 0);

  /// The same with [taken] dp of the screen for others.
  OsdLook leaving(double taken) => taken == 0
      ? this
      : OsdLook(
          PlayerMetrics(
            device: metrics.device,
            window: Size(metrics.window.width - taken, metrics.window.height),
            safeArea: metrics.safeArea,
            textScaler: metrics.textScaler,
            colors: metrics.colors,
          ),
          scale: scale,
          measure: measure,
          direction: direction,
          beside: beside + taken,
          larger: _larger,
        );

  /// [text], which the viewer's language didn't write, held together in a line
  /// that has more in it.
  String own(String text) => keptInOwnDirection(text, page: direction);

  /// The same with letters of their own size, for a text that is as large as it
  /// can be in its place already.
  OsdLook get unscaled => OsdLook(
    PlayerMetrics(
      device: metrics.device,
      window: metrics.window,
      safeArea: metrics.safeArea,
      colors: metrics.colors,
    ),
    scale: scale,
    measure: measure,
    direction: direction,
    beside: beside,
    larger: _larger,
  );

  /// The same in the window's own dp, for its buttons: they stand as in the app's
  /// window in every layout.
  OsdLook get inWindow => _larger == 1
      ? this
      : OsdLook(
          PlayerMetrics(
            device: DeviceClass.desktop,
            window: metrics.window * _larger,
            safeArea: metrics.safeArea * _larger,
            textScaler: metrics.textScaler,
            colors: metrics.colors,
          ),
          scale: scale / _larger,
          measure: measure,
          direction: direction,
          beside: beside * _larger,
        );

  /// The same, drawn at a [part] of its size.
  OsdLook smaller(double part) => OsdLook(
    metrics,
    scale: scale * part,
    measure: measure,
    direction: direction,
    beside: beside,
    larger: _larger,
  );

  double px(double dp) => (dp * scale).roundToDouble();

  Offset at(Offset dp) => Offset(px(dp.dx), px(dp.dy));

  Rect rect(Rect dp) =>
      Rect.fromLTRB(px(dp.left), px(dp.top), px(dp.right), px(dp.bottom));

  /// A square of [side] dp round [center]. It stays a square, wherever that is.
  Rect square(Offset center, double side) {
    final size = px(side);
    final corner = center * scale - Offset(size / 2, size / 2);
    return Offset(corner.dx.roundToDouble(), corner.dy.roundToDouble()) &
        Size.square(size);
  }

  /// How many pixels a hairline has: one at least.
  double get hairline => math.max(1, px(1));

  /// A box with [radius] dp at its corners.
  OsdBox box(
    Rect dp, {
    String? id,
    Color? fill,
    double radius = 0,
    Color? outline,
  }) => OsdBox(
    rect(dp),
    id: id,
    fill: fill,
    radius: BorderRadius.circular(radius * scale),
    outline: outline,
    outlineWidth: hairline,
  );

  OsdBox disc(Offset center, double diameter, Color fill) {
    final where = square(center, diameter);
    return OsdBox(
      where,
      fill: fill,
      radius: BorderRadius.circular(where.width / 2),
    );
  }

  /// What the pointer hits, and nobody sees.
  OsdBox target(String id, Rect dp) => OsdBox(rect(dp), id: id);

  /// [glyph] in the middle of [center]. One that points along the script does so
  /// in a mirrored one too.
  OsdIcon icon(
    IconData glyph, {
    required Offset center,
    required double size,
    required Color color,
  }) => OsdIcon(
    glyph,
    // The font draws its glyphs for a square on whole pixels.
    center: square(center, size).center,
    size: px(size),
    color: color,
    mirrored: mirrored && glyph.matchTextDirection,
  );

  /// How high a line of [style] is, in dp.
  double lineHeight(TextStyle style) =>
      metrics.textScaler.scale(style.fontSize!) * style.height!;

  /// How wide [text] comes out in [style], in dp.
  double widthOf(String text, TextStyle style, {TextDirection? direction}) =>
      (_hasEqualDigits(style)
          ? _widest(
              this.text(text, style, at: Offset.zero, direction: direction),
            )
          : measure.width(
              text,
              _size(style),
              style.fontWeight!,
              direction: direction ?? this.direction,
            )) /
      scale;

  static bool _hasEqualDigits(TextStyle style) =>
      style.fontFeatures?.contains(const FontFeature.tabularFigures()) ?? false;

  double _widest(OsdText text) => [
    for (final line in linesOf(text, measure)) lineWidth(text, line, measure),
  ].fold(0, math.max);

  /// How wide [text] comes out in [style] where there is [room] for it, in dp,
  /// and in how many lines.
  ({double width, int lines}) fit(
    String text,
    TextStyle style, {
    required double room,
    int maxLines = 1,
  }) {
    final laid = this.text(
      text,
      style,
      at: Offset.zero,
      width: room,
      maxLines: maxLines,
    );
    return (width: _widest(laid) / scale, lines: linesOf(laid, measure).length);
  }

  /// A text whose line starts at the top at [at], with its left end, its middle
  /// or its right end there as [align] says. It runs with the page, as in the app's
  /// own window, whatever its first letter is: what the page's language didn't write
  /// is marked with its own way ([own]). [family] is a font of the system's.
  OsdText text(
    String text,
    TextStyle style, {
    required Offset at,
    OsdAlign align = OsdAlign.left,
    double? width,
    int maxLines = 1,
    List<(String, TextStyle)> more = const [],
    TextDirection? direction,
    String? family,
  }) => OsdText(
    text,
    at: at * scale,
    align: align,
    width: width == null ? null : width * scale,
    maxLines: maxLines,
    size: _size(style),
    lineHeight: _size(style) * style.height!,
    letterSpacing: (style.letterSpacing ?? 0) * scale,
    weight: style.fontWeight!,
    color: style.color ?? metrics.colors.text1,
    equalDigits: _hasEqualDigits(style),
    more: [
      for (final (text, style) in more)
        OsdSpan(text, color: style.color, weight: style.fontWeight),
    ],
    direction: direction ?? this.direction,
    family: family,
  );

  /// A line to type into, [padding] dp in from its ends.
  OsdTextField textField(
    Rect dp, {
    required String id,
    required String text,
    required int caret,
    required bool focused,
    required TextStyle style,
    required String hint,
    required Color hintColor,
    double padding = 0,
  }) => OsdTextField(
    rect(dp),
    id: id,
    text: text,
    caret: caret,
    focused: focused,
    size: _size(style),
    color: style.color ?? metrics.colors.text1,
    weight: style.fontWeight!,
    placeholder: hint,
    placeholderColor: hintColor,
    caretWidth: math.max(1, px(2)),
    padding: padding * scale,
    // As in the app's own window: it begins at the start side, whatever is typed.
    direction: direction,
  );

  double _size(TextStyle style) =>
      metrics.textScaler.scale(style.fontSize!) * scale;

  /// Black from an edge of the screen into the picture.
  List<OsdPart> scrim(PlayerScrim scrim, {required bool fromTop}) {
    final screen = metrics.window;
    double y(double distance) =>
        px(fromTop ? distance : screen.height - distance);
    Color black(double opacity) =>
        const Color(0xFF000000).withValues(alpha: opacity);
    final points = scrim.points;
    return [
      for (var i = 0; i + 1 < points.length; i++)
        if (fromTop)
          OsdGradient(
            Rect.fromLTRB(
              0,
              y(points[i].distance),
              px(screen.width),
              y(points[i + 1].distance),
            ),
            from: black(points[i].opacity),
            to: black(points[i + 1].opacity),
          )
        else
          OsdGradient(
            Rect.fromLTRB(
              0,
              y(points[i + 1].distance),
              px(screen.width),
              y(points[i].distance),
            ),
            from: black(points[i + 1].opacity),
            to: black(points[i].opacity),
          ),
    ];
  }
}
