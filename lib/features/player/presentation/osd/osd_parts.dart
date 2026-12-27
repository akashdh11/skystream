import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:nightfall/nightfall.dart' show NfSizes, NfStates, NfType;
import 'package:sky_player_mpv/osd.dart';

import '../view_models/next_card.dart' show WordsMeasure;
import 'osd_look.dart';

/// Which part of the screen the mouse is on, which one is being pressed, which
/// one has the focus of the keys, and which one's name stands beside it.
final class OsdTouch {
  const OsdTouch({this.hovered, this.pressed, this.focused, this.named});

  final String? hovered;
  final String? pressed;
  final String? focused;
  final String? named;

  /// What it says of the parts that [test] takes, and nothing of the others.
  OsdTouch where(bool Function(String? id) test) {
    String? among(String? id) => test(id) ? id : null;
    return OsdTouch(
      hovered: among(hovered),
      pressed: among(pressed),
      focused: among(focused),
      named: among(named),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is OsdTouch &&
      other.hovered == hovered &&
      other.pressed == pressed &&
      other.focused == focused &&
      other.named == named;

  @override
  int get hashCode => Object.hash(hovered, pressed, focused, named);
}

/// Words as mpv writes them, on whole dp as `WidgetWords` has them.
final class OsdLetters implements WordsMeasure {
  const OsdLetters(this._look);

  final OsdLook _look;

  @override
  Size text(
    String text,
    TextStyle style, {
    required double width,
    int lines = 1,
  }) {
    final height = _look.lineHeight(style);
    final fit = width.isInfinite
        ? (width: _look.widthOf(text, style), lines: 1)
        : _look.fit(text, style, room: math.max(0, width), maxLines: lines);
    return Size(fit.width.ceilToDouble(), (fit.lines * height).ceilToDouble());
  }

  /// The room that [text] takes on one line, with a dp to spare for rounding.
  double room(String text, TextStyle style) =>
      this.text(text, style, width: double.infinity).width + 1;
}

/// How something shows that it has the focus.
enum OsdRing {
  /// A ring round it: a button, a chip.
  outside,

  /// A ring inside its edge, for what stands edge to edge: a row, a tab.
  inside,

  /// None, and no shade under the mouse either: a TV turns it white, which its
  /// own fill says.
  none,
}

/// Something one presses, as the kit's `NfInteractive` shows it in the app's own
/// window: [content] on a [face], over both what the mouse and the keys do to it,
/// and at the one with the focus a [ring].
///
/// [face] and [radius] are in the screen's pixels, and [target], what the mouse
/// hits, in dp. [ink] is the colour of the content.
List<OsdPart> pressable(
  OsdLook look,
  String id, {
  required Rect face,
  required double radius,
  required OsdTouch touch,
  required Color ink,
  Rect? target,
  Color? fill,
  Color? outline,
  OsdRing ring = OsdRing.outside,
  List<OsdPart> content = const [],
}) {
  const alphas = NfStates();
  final focused = touch.focused == id;
  final layer = ring == OsdRing.none
      ? null
      : touch.pressed == id
      ? alphas.pressed
      : focused
      ? alphas.focus
      : touch.hovered == id
      ? alphas.hover
      : null;
  return [
    if (target == null) OsdBox(face, id: id) else look.target(id, target),
    if (fill != null || outline != null)
      OsdBox(
        face,
        fill: fill,
        radius: BorderRadius.circular(radius),
        outline: outline,
        outlineWidth: math.max(1, look.px(1)),
      ),
    ...content,
    if (layer != null)
      OsdBox(
        face,
        fill: ink.withValues(alpha: layer),
        radius: BorderRadius.circular(radius),
      ),
    if (focused) ...ringOf(look, face, radius: radius, ring: ring),
  ];
}

/// The [ring] that says that [face] has the focus, both in the screen's pixels.
List<OsdPart> ringOf(
  OsdLook look,
  Rect face, {
  required double radius,
  OsdRing ring = OsdRing.outside,
}) {
  final metrics = look.metrics;
  OsdBox band(double out, double width, Color color) => OsdBox(
    face.inflate(out),
    outline: color,
    outlineWidth: width,
    radius: BorderRadius.circular(math.max(0, radius + out)),
  );
  final gap = math.max(1.0, look.px(metrics.ringGap));
  final width = math.max(1.0, look.px(metrics.ringWidth));
  return switch (ring) {
    OsdRing.outside => [
      band(gap, gap, metrics.gap),
      band(gap + width, width, metrics.icon),
    ],
    OsdRing.inside => [
      band(0, gap, metrics.icon),
      band(-gap, gap, metrics.gap),
    ],
    OsdRing.none => const [],
  };
}

/// Where the kit puts a popover of [size] that opens from [anchor]: under it and
/// level with its start. Where [room] ends before that it goes to the other side
/// of [anchor].
Rect popoverPlace(
  Rect anchor,
  Size size, {
  required Rect room,
  required bool mirrored,
}) {
  final Size(:width, :height) = size;
  var left = mirrored ? anchor.right - width : anchor.left;
  if (mirrored ? left < room.left : left + width > room.right) {
    left = mirrored ? anchor.left : anchor.right - width;
  }
  final top = anchor.bottom + height <= room.bottom
      ? anchor.bottom
      : anchor.top - height;
  return Offset(
        left.clamp(room.left, math.max(room.left, room.right - width)),
        top.clamp(room.top, math.max(room.top, room.bottom - height)),
      ) &
      size;
}

/// The sizes of the kit's `NfButton`, the pill with a label and perhaps an icon
/// before it, which only draws in the app's own window.
enum PillSize { m, l }

final class PillButton {
  const PillButton(
    this.look, {
    required this.id,
    required this.label,
    this.icon,
    this.filled = false,
    this.size = PillSize.m,
  });

  final OsdLook look;
  final String id;
  final String label;
  final IconData? icon;

  /// White, for the one that is meant to be pressed.
  final bool filled;
  final PillSize size;

  NfSizes get _sizes => NfSizes.forDevice(look.metrics.device);
  TextStyle get _style {
    final type = NfType.forDevice(look.metrics.device);
    return (size == PillSize.l ? type.buttonL : type.buttonM).copyWith(
      color: _color,
    );
  }

  Color get _color =>
      filled ? look.metrics.colors.onWhite1 : look.metrics.colors.text1;

  double get height => size == PillSize.l ? _sizes.buttonL : _sizes.buttonM;
  double get _glyph =>
      size == PillSize.l ? _sizes.buttonIconL : _sizes.buttonIconM;
  double get _inset => size == PillSize.l ? height / 2 : 18;

  /// The side with the icon has less room.
  double get _before => icon == null ? 0 : _glyph + _gap - _iconSideLess;
  static const _gap = 8.0;
  static const _iconSideLess = 4.0;

  double get width => 2 * _inset + _before + look.widthOf(label, _style);

  /// As the kit's `NfFitLine.label`: in large text a label that is longer than
  /// [room] is smaller, down to its size at 100 %, before it is cut.
  TextStyle _styleIn(double room) {
    final style = _style;
    final size = style.fontSize!;
    final least = size / look.metrics.textScaler.scale(size);
    final part = room / look.widthOf(label, style);
    if (least >= 1 || part >= 1) return style;
    return style.copyWith(fontSize: size * math.max(part, least));
  }

  List<OsdPart> draw(Rect place, OsdTouch touch) {
    final colors = look.metrics.colors;
    final color = _color;
    final face = look.rect(place);
    final room = place.width - 2 * _inset - _before;
    final style = _styleIn(room);
    final (width: labelWidth, lines: _) = look.fit(label, style, room: room);
    // In a wider pill what is in it stands in the middle.
    final from = (place.width - labelWidth - _before) / 2;
    double x(double from) =>
        look.mirrored ? place.right - from : place.left + from;
    return pressable(
      look,
      id,
      face: face,
      radius: face.height / 2,
      fill: filled ? colors.text1 : colors.surface4,
      ink: color,
      touch: touch,
      content: [
        if (icon case final icon?)
          look.icon(
            icon,
            center: Offset(
              x(from - _iconSideLess + _glyph / 2),
              place.center.dy,
            ),
            size: _glyph,
            color: color,
          ),
        look.text(
          label,
          style,
          at: Offset(
            x(from + _before),
            place.center.dy - look.lineHeight(style) / 2,
          ),
          align: look.mirrored ? OsdAlign.right : OsdAlign.left,
          width: labelWidth,
        ),
      ],
    );
  }
}
