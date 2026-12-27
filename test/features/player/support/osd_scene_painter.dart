/// Draws a scene of mpv's screen on a canvas, so that a test can hold it beside
/// the widgets it has to look like.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show InputDecoration, InputDecorator, TextField;
import 'package:nightfall/nightfall.dart'
    show NfFonts, NfTextField, TvFieldPrompt;
import 'package:sky_player_mpv/osd.dart';

/// Every part [scene] has, each where it shows, its groups left out.
Iterable<(OsdPart, Offset)> partsOf(OsdScene scene) sync* {
  Iterable<(OsdPart, Offset)> of(List<OsdPart> parts, Offset by) sync* {
    for (final part in parts) {
      if (part is OsdGroup) {
        yield* of(part.children, by + part.offset);
      } else {
        yield (part, by);
      }
    }
  }

  yield* of(scene.children, Offset.zero);
}

/// Those of [partsOf] that a clip leaves something of. [placeOf] says where one is,
/// or null for one that counts anyway.
Iterable<(OsdPart, Offset)> _seenPartsOf(
  OsdScene scene,
  Rect? Function(OsdPart part) placeOf,
) sync* {
  Iterable<(OsdPart, Offset)> of(
    List<OsdPart> parts,
    Offset by,
    Rect clip,
  ) sync* {
    for (final part in parts) {
      if (part is OsdGroup) {
        final own = part.clip?.shift(by);
        yield* of(
          part.children,
          by + part.offset,
          own == null ? clip : clip.intersect(own),
        );
      } else if (_shows(placeOf(part)?.shift(by), clip)) {
        yield (part, by);
      }
    }
  }

  yield* of(scene.children, Offset.zero, Rect.largest);
}

/// What a clip leaves less of than this is as good as gone: the two drawings may
/// differ by so much.
const _least = 3.0;

bool _shows(Rect? place, Rect clip) {
  if (place == null) return true;
  final left = place.intersect(clip);
  return left.width > _least && left.height > _least;
}

double _bottomOf(RenderBox box) =>
    box.localToGlobal(box.size.bottomLeft(Offset.zero)).dy;

/// Whether the widget of [box] paints anything there, and no clip over it takes it
/// away.
bool isSeen(Element element, RenderBox box) {
  var isThere = true;
  element.visitAncestorElements((above) {
    if (above.widget case Visibility(visible: false)) isThere = false;
    return isThere;
  });
  if (!isThere) return false;
  var clip = Rect.largest;
  RenderObject child = box;
  for (var parent = box.parent; parent != null; parent = parent.parent) {
    if (parent.describeApproximatePaintClip(child) case final own?) {
      clip = clip.intersect(
        MatrixUtils.transformRect(parent.getTransformTo(null), own),
      );
    }
    child = parent;
  }
  return _shows(box.localToGlobal(Offset.zero) & box.size, clip);
}

/// Where [text] begins, as wide as its first line and as high as all of them.
Rect _placeOf(OsdText text, OsdTextMeasurer measure) {
  final lines = linesOf(text, measure);
  final width = lineWidth(text, lines.first, measure);
  final left =
      text.at.dx -
      switch (text.align) {
        OsdAlign.left => 0,
        OsdAlign.center => width / 2,
        OsdAlign.right => width,
      };
  return Rect.fromLTWH(
    left,
    text.at.dy,
    width,
    lines.length * (text.lineHeight ?? text.size * 1.22),
  );
}

/// The nearest of [all] to [place], which it is taken from.
T _take<T>(List<T> all, double Function(T one) distance, String what) {
  expect(all, isNotEmpty, reason: '$what is not drawn');
  final nearest = all.reduce((a, b) => distance(a) <= distance(b) ? a : b);
  all.remove(nearest);
  return nearest;
}

Color? _colorOf(InlineSpan span) {
  Color? color;
  void look(InlineSpan span, Color? from) {
    if (span is! TextSpan || color != null) return;
    final own = span.style?.color ?? from;
    if ((span.text ?? '').isNotEmpty) color = own;
    for (final child in span.children ?? const <InlineSpan>[]) {
      look(child, own);
    }
  }

  look(span, null);
  return color;
}

void _expectColor(Color drawn, Color? shown, String what) {
  if (shown == null) return;
  int at(double part) => (part * 255).round();
  expect(
    (at(drawn.a), at(drawn.r), at(drawn.g), at(drawn.b)),
    (at(shown.a), at(shown.r), at(shown.g), at(shown.b)),
    reason: 'the colour of $what',
  );
}

/// [text] without the marks for its direction. The app puts them round a title
/// that goes the other way, where a line of mpv's has a direction of its own.
String _letters(String text) =>
    text.replaceAll(RegExp('[\u2066-\u2069]'), '').trim();

/// Holds [scenes] against the widgets that show the same: every text and every
/// glyph of [within] that can be seen has to be in the scenes, in the same place,
/// size and colour, and nothing else. A scene knows no shadows, so no widget may have
/// one. Only what ends above the height [downTo] counts.
void expectDrawnAs(
  WidgetTester tester,
  Finder within,
  Iterable<OsdScene> scenes,
  OsdTextMeasurer measure, {
  double by = 1.5,
  double iconBy = 1,
  double downTo = double.infinity,
}) {
  final parts = [
    for (final scene in scenes)
      ..._seenPartsOf(
        scene,
        (part) => switch (part) {
          OsdText() => _placeOf(part, measure),
          OsdIcon(:final center, :final size) => Rect.fromCenter(
            center: center,
            width: size,
            height: size,
          ),
          OsdTextField(:final rect) => rect,
          _ => null,
        },
      ),
  ];
  _expectFieldsAs(tester, within, [
    for (final (part, offset) in parts)
      if (part case final OsdTextField field) (field, offset),
  ], by: by);
  final texts = [
    for (final (part, offset) in parts)
      if (part case final OsdText text
          when _placeOf(text, measure).bottom + offset.dy <= downTo)
        (text, offset),
  ];
  final icons = [
    for (final (part, offset) in parts)
      if (part case final OsdIcon icon
          when icon.center.dy + icon.size / 2 + offset.dy <= downTo)
        (icon, offset),
  ];
  for (final element
      in find
          .descendant(of: within, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    // A glyph is a text of a font of its own.
    if (element.findAncestorWidgetOfExactType<Icon>() != null) continue;
    // And a hint is the field's own.
    if (element.findAncestorWidgetOfExactType<InputDecorator>() != null) {
      continue;
    }
    final plain = paragraph.text.toPlainText(includePlaceholders: false).trim();
    if (plain.isEmpty || !isSeen(element, paragraph)) continue;
    if (_bottomOf(paragraph) > downTo) continue;
    final all = paragraph.text.toPlainText();
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(
        // Behind a glyph that stands in the line.
        baseOffset: all.indexOf(plain[0]),
        extentOffset: all.length,
      ),
    );
    // It can be drawn smaller than it was laid out, to have room.
    final line = MatrixUtils.transformRect(
      paragraph.getTransformTo(null),
      boxes
          .where((box) => (box.top - boxes.first.top).abs() < 2)
          .map((box) => box.toRect())
          .reduce((all, box) => all.expandToInclude(box)),
    );
    final top = paragraph.localToGlobal(Offset.zero).dy;
    // More than one can say the same.
    final same = [
      for (final (text, offset) in texts)
        if (_letters(
              [text.text, for (final span in text.more) span.text].join(),
            ) ==
            _letters(plain))
          (text, offset),
    ];
    final found = _take(
      same,
      (it) => (it.$2.dy + it.$1.at.dy - top).abs(),
      '"$plain"',
    );
    texts.remove(found);
    final (text, offset) = found;
    final Rect(left: from, width: drawnWidth) = _placeOf(text, measure);
    final left = offset.dx + from;
    // Where the line breaks, the app's still has its space: at the left where the
    // page goes from right to left, as a rule.
    // A cut line can end a letter earlier in one of them.
    final near = by + (paragraph.didExceedMaxLines ? text.size / 2 : 0);
    final broken = boxes.any((box) => (box.top - boxes.first.top).abs() >= 2);
    if (broken) {
      expect(
        math.min(
          (left - line.left).abs(),
          (left + drawnWidth - line.right).abs(),
        ),
        lessThanOrEqualTo(by),
        reason: 'neither end of "$plain"',
      );
    } else {
      expect(left, closeTo(line.left, near), reason: 'the left of "$plain"');
      expect(
        left + drawnWidth,
        closeTo(line.right, near),
        reason: 'the right of "$plain"',
      );
    }
    expect(
      left + drawnWidth / 2,
      closeTo(line.center.dx, 2 * by),
      reason: 'the middle of "$plain"',
    );
    expect(
      offset.dy + text.at.dy,
      closeTo(top, by),
      reason: 'the top of "$plain"',
    );
    _expectColor(text.color, _colorOf(paragraph.text), '"$plain"');
    expect(
      paragraph.text.style?.shadows ?? const <Shadow>[],
      isEmpty,
      reason: 'what lies round "$plain"',
    );
  }
  expect(texts, isEmpty, reason: 'texts that no widget shows');

  for (final element
      in find.descendant(of: within, matching: find.byType(Icon)).evaluate()) {
    final widget = element.widget as Icon;
    final box = element.renderObject! as RenderBox;
    if (!isSeen(element, box) || _bottomOf(box) > downTo) continue;
    final middle = box.localToGlobal(box.size.center(Offset.zero));
    final same = [
      for (final icon in icons)
        if (icon.$1.icon == widget.icon) icon,
    ];
    final found = _take(
      same,
      (it) => (it.$1.center + it.$2 - middle).distance,
      '${widget.icon}',
    );
    icons.remove(found);
    final (icon, offset) = found;
    final off = icon.center + offset - middle;
    expect(
      off.distance,
      lessThanOrEqualTo(2.5 * by),
      reason: 'the place of ${widget.icon}: ${icon.center} and $middle',
    );
    expect(
      widget.shadows ?? const <Shadow>[],
      isEmpty,
      reason: 'what lies round ${widget.icon}',
    );
    final scale = box.getTransformTo(null).getMaxScaleOnAxis();
    expect(
      icon.size,
      closeTo((widget.size ?? box.size.width) * scale, iconBy),
      reason: '${widget.icon}',
    );
    final glyph = find
        .descendant(
          of: find.byElementPredicate((it) => it == element),
          matching: find.byType(RichText),
        )
        .evaluate()
        .firstOrNull;
    if (glyph?.renderObject case final RenderParagraph glyph) {
      _expectColor(icon.color, _colorOf(glyph.text), '${widget.icon}');
    }
  }
  expect(icons, isEmpty, reason: 'glyphs that no widget shows');
}

/// Each line to type into is in [fields], where it is and with what it says.
void _expectFieldsAs(
  WidgetTester tester,
  Finder within,
  List<(OsdTextField, Offset)> fields, {
  required double by,
}) {
  // A list has more of them than one sees.
  final shown = find
      .descendant(of: within, matching: find.byType(TextField))
      .evaluate()
      .where((it) => isSeen(it, it.renderObject! as RenderBox));
  expect(fields, hasLength(shown.length));
  for (final (index, element) in shown.indexed) {
    final (field, offset) = fields[index];
    final widget = element.widget as TextField;
    final editable = find.descendant(
      of: find.byElementPredicate((it) => it == element),
      matching: find.byType(EditableText),
    );
    final style = tester.widget<EditableText>(editable).style;
    final line = tester.getRect(editable);
    final drawn = field.rect.shift(offset).deflate(field.padding);
    expect(field.text, widget.controller!.text);
    // In "Full screen mode" the app's empty field waits for OK, and says so in place
    // of its hint. This one takes letters as soon as it has the focus, and has a
    // caret: it keeps its hint.
    final said = _hintOf(widget.decoration!);
    expect(
      field.placeholder,
      said != null && said == TvFieldPrompt.maybeOf(element)
          ? element.findAncestorWidgetOfExactType<NfTextField>()!.hint
          : said,
    );
    expect(field.focused, widget.focusNode!.hasFocus);
    expect(drawn.left, closeTo(line.left, by), reason: 'the start of the line');
    expect(drawn.right, closeTo(line.right, by), reason: 'its end');
    expect(drawn.center.dy, closeTo(line.center.dy, by), reason: 'its height');
    final scale = MediaQuery.textScalerOf(element);
    expect(field.size, closeTo(scale.scale(style.fontSize!), 0.5));
    _expectColor(field.color, style.color, 'what is typed');
    _expectColor(
      field.placeholderColor!,
      widget.decoration!.hintStyle!.color,
      'the hint',
    );
  }
}

/// The words of a field's hint. The kit's field draws it itself where it has no
/// label, and what a TV's says in its place.
String? _hintOf(InputDecoration look) => switch (look.hint) {
  ExcludeSemantics(child: Text(:final data)) => data,
  Semantics(child: ExcludeSemantics(child: Text(:final data))) => data,
  _ => look.hintText,
};

/// The scenes of a screen, the lowest first.
class OsdScenePainter extends CustomPainter {
  const OsdScenePainter(this.scenes);

  final List<OsdScene> scenes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final scene in scenes) {
      _paint(canvas, scene.children, 1);
    }
  }

  void _paint(Canvas canvas, List<OsdPart> parts, double opacity) {
    Paint fill(Color color) =>
        Paint()..color = color.withValues(alpha: color.a * opacity);
    for (final part in parts) {
      switch (part) {
        case OsdGroup(:final clip, :final offset, :final children):
          canvas.save();
          if (clip != null) canvas.clipRect(clip);
          canvas.translate(offset.dx, offset.dy);
          _paint(canvas, children, opacity * part.opacity);
          canvas.restore();
        case OsdBox(:final rect, :final radius, :final outline):
          if (part.fill case final color?) {
            canvas.drawRRect(radius.toRRect(rect), fill(color));
          }
          if (outline != null) {
            canvas.drawRRect(
              radius.toRRect(rect).deflate(part.outlineWidth / 2),
              fill(outline)
                ..style = PaintingStyle.stroke
                ..strokeWidth = part.outlineWidth,
            );
          }
        case OsdGradient(:final rect, :final from, :final to, :final axis):
          final down = axis == Axis.vertical;
          canvas.drawRect(
            rect,
            Paint()
              ..shader = LinearGradient(
                begin: down ? Alignment.topCenter : Alignment.centerLeft,
                end: down ? Alignment.bottomCenter : Alignment.centerRight,
                colors: [
                  from.withValues(alpha: from.a * opacity),
                  to.withValues(alpha: to.a * opacity),
                ],
              ).createShader(rect),
          );
        case OsdText():
          _text(canvas, part, opacity);
        case OsdIcon(:final icon, :final center, :final size):
          final glyph = TextPainter(
            text: TextSpan(
              text: String.fromCharCode(icon.codePoint),
              style: TextStyle(
                fontFamily: icon.fontFamily,
                package: icon.fontPackage,
                fontSize: size,
                height: 1,
                color: part.color.withValues(alpha: part.color.a * opacity),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          canvas
            ..save()
            ..translate(center.dx, center.dy);
          if (part.mirrored) canvas.scale(-1, 1);
          glyph.paint(canvas, Offset(-size / 2, -size / 2));
          canvas.restore();
          glyph.dispose();
        case OsdArc(:final center, :final radius, :final width):
          final line = Rect.fromCircle(
            center: center,
            radius: radius - width / 2,
          );
          void arc(Color color, double start, double sweep) => canvas.drawArc(
            line,
            (start - 0.25) * 2 * math.pi,
            sweep * 2 * math.pi,
            false,
            fill(color)
              ..style = PaintingStyle.stroke
              ..strokeWidth = width
              ..strokeCap = StrokeCap.round,
          );
          if (part.track case final track?) arc(track, 0, 1);
          arc(part.color, part.start, part.sweep);
        case OsdLines(:final lines, :final isFilled):
          for (final line in lines) {
            final isClosed = line.first == line.last;
            final path = Path()
              ..addPolygon(isClosed ? line.sublist(1) : line, isClosed);
            if (isFilled && isClosed) canvas.drawPath(path, fill(part.color));
            canvas.drawPath(
              path,
              fill(part.color)
                ..style = PaintingStyle.stroke
                ..strokeWidth = part.width,
            );
          }
        // The words alone: where they stand in the line is the toolkit's matter.
        case OsdTextField(:final rect, :final text, :final padding):
          final isHint = text.isEmpty;
          TextPainter(
              text: TextSpan(
                text: isHint ? part.placeholder : text,
                style: TextStyle(
                  fontFamily: NfFonts.family,
                  package: NfFonts.package,
                  fontSize: part.size,
                  fontWeight: part.weight,
                  color: isHint
                      ? part.placeholderColor ?? part.color
                      : part.color,
                ),
              ),
              textDirection: part.direction ?? TextDirection.ltr,
            )
            ..layout(
              minWidth: rect.width - 2 * padding,
              maxWidth: rect.width - 2 * padding,
            )
            ..paint(
              canvas,
              Offset(rect.left + padding, rect.center.dy - part.size * 0.7),
            );
        case OsdSeekBar():
          throw UnimplementedError('$part has no picture in a test yet');
      }
    }
  }

  void _text(Canvas canvas, OsdText text, double opacity) {
    TextStyle style(Color color, FontWeight weight) => TextStyle(
      fontFamily: NfFonts.family,
      package: NfFonts.package,
      fontSize: text.size,
      height: (text.lineHeight ?? text.size * 1.22) / text.size,
      leadingDistribution: TextLeadingDistribution.even,
      letterSpacing: text.letterSpacing,
      fontWeight: weight,
      color: color.withValues(alpha: color.a * opacity),
      fontFeatures: [if (text.equalDigits) const FontFeature.tabularFigures()],
    );
    final painter = TextPainter(
      text: TextSpan(
        text: text.text,
        style: style(text.color, text.weight),
        children: [
          for (final span in text.more)
            TextSpan(
              text: span.text,
              style: style(
                span.color ?? text.color,
                span.weight ?? text.weight,
              ),
            ),
        ],
      ),
      textDirection: text.direction ?? TextDirection.ltr,
      textAlign: switch (text.align) {
        OsdAlign.left => TextAlign.left,
        OsdAlign.center => TextAlign.center,
        OsdAlign.right => TextAlign.right,
      },
      maxLines: text.maxLines,
      ellipsis: text.width == null ? null : '…',
    )..layout(maxWidth: text.width ?? double.infinity);
    final left = switch (text.align) {
      OsdAlign.left => text.at.dx,
      OsdAlign.center => text.at.dx - painter.width / 2,
      OsdAlign.right => text.at.dx - painter.width,
    };
    painter
      ..paint(canvas, Offset(left, text.at.dy))
      ..dispose();
  }

  @override
  bool shouldRepaint(OsdScenePainter old) => old.scenes != scenes;
}
