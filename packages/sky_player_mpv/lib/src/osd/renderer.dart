import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'ass.dart';
import 'place.dart';
import 'scene.dart';
import 'text_editing.dart';
import 'text_measurer.dart';

/// [scene] as ASS events, one on each line, for `EngineOsd.draw`. A scene that
/// shows nothing is an empty text, which clears the layer.
String renderScene(OsdScene scene, OsdTextMeasurer measure) {
  final renderer = _Renderer(measure);
  for (final part in scene.children) {
    renderer.draw(part, const OsdPlace());
  }
  return renderer.events.join('\n');
}

class _Renderer {
  _Renderer(this.measure);

  final OsdTextMeasurer measure;
  final events = <String>[];

  void draw(OsdPart part, OsdPlace place) => switch (part) {
    OsdGroup() => _group(part, place),
    OsdBox() => _box(part, place),
    OsdGradient() => _gradient(part, place),
    OsdText() => _text(part, place),
    OsdIcon() => _icon(part, place),
    OsdArc() => _arc(part, place),
    OsdLines() => _lines(part, place),
    OsdSeekBar() => _seekBar(part, place),
    OsdTextField() => _textField(part, place),
  };

  void _group(OsdGroup group, OsdPlace place) {
    final inside = place.inside(group);
    if (inside == null) return;
    for (final child in group.children) {
      draw(child, inside);
    }
  }

  void _box(OsdBox box, OsdPlace place) {
    final rect = box.rect.shift(place.offset);
    _shape(place, rect, box.fill, () => assBox(rect.size, box.radius));
    if (!(box.outlineWidth > 0)) return;
    _shape(
      place,
      rect,
      box.outline,
      () => assFrame(rect.size, box.outlineWidth, box.radius),
    );
  }

  /// In strips of one colour, as thin as a pixel. Two strips that shared a
  /// pixel would show it twice as a line, so each is a whole number of them on
  /// the screen, whatever the groups around it do.
  void _gradient(OsdGradient gradient, OsdPlace place) {
    final whole = wholePixels(gradient.rect.shift(place.offset));
    if (!place.shows(whole)) return;
    final shown = place.clip?.intersect(whole) ?? whole;
    final down = gradient.axis == Axis.vertical;
    final first = down ? whole.top : whole.left;
    final length = down ? whole.height : whole.width;
    final end = down ? shown.bottom : shown.right;

    Color colorAt(double pixel) =>
        Color.lerp(gradient.from, gradient.to, (pixel + 0.5 - first) / length)!;

    var start = down ? shown.top : shown.left;
    while (start < end) {
      final color = colorAt(start);
      final tags = assColor(color, place.opacity);
      var stop = start + 1;
      while (stop < end && assColor(colorAt(stop), place.opacity) == tags) {
        stop++;
      }
      final strip = down
          ? Rect.fromLTRB(shown.left, start, shown.right, stop)
          : Rect.fromLTRB(start, shown.top, stop, shown.bottom);
      _shape(place, strip, color, () => assBox(strip.size));
      start = stop;
    }
  }

  void _text(OsdText text, OsdPlace place) {
    final OsdText(:size, :width, :align) = text;
    final at = text.at + place.offset;
    final lineHeight = lineHeightOf(text);
    // How far the text reaches, before anything is measured.
    final left = width == null ? -_anywhere : leftEnd(align, at.dx, width);
    final right = width == null ? _anywhere : left + width;
    Rect line(int i) =>
        _lettersArea(left, right, _baseline(at.dy, lineHeight, i, size), size);

    final all = line(0).expandToInclude(line(text.maxLines - 1));
    if (!at.dx.isFinite || !place.shows(all)) return;
    final direction = directionOfLines(text);
    final lines = linesOf(text, measure);
    for (final (i, runs) in lines.indexed) {
      _letters(
        place,
        runs,
        at.dx,
        _baseline(at.dy, lineHeight, i, size),
        size,
        line(i),
        align: align,
        direction: direction,
        letterSpacing: text.letterSpacing,
        equalDigits: text.equalDigits,
        family: text.family,
        outline: text.outline,
        outlineWidth: text.outlineWidth,
        // mpv may take another font than Dart did for a letter the bundled
        // ones don't have, and a wider one.
        cut: width != null,
      );
    }
  }

  /// Instrument Sans reaches 0.97 up and 0.25 down, and its capitals 0.72 up:
  /// 0.36 below the middle of the line they stand in its middle, as in CSS.
  static const _middleToBaseline = 0.36;

  /// Further than any screen.
  static const _anywhere = 1e6;

  /// The baseline of line [i], on a whole pixel: letters are sharper there.
  static double _baseline(double top, double height, int i, double size) =>
      (top + height * (i + 0.5) + size * _middleToBaseline).roundToDouble();

  /// What letters between [left] and [right] may cover. In the bundled fonts
  /// they reach up to 0.99 above the baseline, 0.35 below it and 0.1 past their
  /// own width. Arabic reaches 1.3 above it and 0.68 below, Kannada 0.53.
  static Rect _lettersArea(
    double left,
    double right,
    double baseline,
    double size,
  ) => Rect.fromLTRB(
    left - size * 0.1,
    baseline - size * 1.3,
    right + size * 0.1,
    baseline + size * 0.7,
  );

  /// One line of text at [x] on its [baseline]. Nothing of it shows outside
  /// [area] when it is [cut].
  void _letters(
    OsdPlace place,
    List<OsdRun> runs,
    double x,
    double baseline,
    double size,
    Rect area, {
    required bool cut,
    required OsdAlign align,
    required TextDirection direction,
    double letterSpacing = 0,
    bool equalDigits = false,
    String? family,
    Color? outline,
    double outlineWidth = 0,
  }) {
    if (runs.isEmpty || !place.shows(area)) return;
    final hasOutline = outline != null && outlineWidth > 0;
    String color(OsdRun run) => assColor(run.color, place.opacity);
    String letters(OsdRun run) =>
        equalDigits ? _withEqualDigits(run) : escapeAss(run.text);
    final first = runs.first;
    // The spacing behind the mark, which would get it as well.
    final spacing = letterSpacing == 0 ? '' : '{${assSpacing(letterSpacing)}}';
    // Behind the drawing before the text, which would get one as well.
    final outlined = hasOutline
        ? assOutline(outlineWidth, outline, place.opacity)
        : '';
    final leans = runs.any((run) => run.italic);
    String slant(OsdRun run) => leans ? '\\i${run.italic ? 1 : 0}' : '';
    final body = StringBuffer(
      '${assStrut(size)}{\\p0$outlined${slant(first)}}'
      '${assDirection(direction)}$spacing${letters(first)}',
    );
    for (final run in runs.skip(1)) {
      final look = assFace(run.weight, family);
      body.write(
        '{$look${slant(run)}${color(run)}}'
        '${letters(run)}',
      );
    }
    _event(
      place,
      area,
      Offset(x, baseline - size * assCell),
      '${assTextFont(size, first.weight, family)}${color(first)}\\p1',
      body.toString(),
      anchor: switch (align) {
        OsdAlign.left => 7,
        OsdAlign.center => 8,
        OsdAlign.right => 9,
      },
      cut: cut
          ? _outward(hasOutline ? area.inflate(outlineWidth) : area)
          : null,
    );
  }

  /// The letters of [run], with figures of one width.
  static String _withEqualDigits(OsdRun run) {
    final face = AssFace.of(run.weight);
    return escapeAss(run.text).replaceAllMapped(
      equalFigures,
      (figures) => '{${face.figures}}${figures[0]}{${face.tags}}',
    );
  }

  void _icon(OsdIcon icon, OsdPlace place) {
    final OsdIcon(:size) = icon;
    final square = iconSquare(icon).shift(place.offset);
    if (!place.shows(square)) return;
    _event(
      place,
      square,
      square.topLeft,
      [
        assIconFont(size),
        assColor(icon.color, place.opacity),
        if (icon.mirrored) assMirror(square.center),
      ].join(),
      String.fromCharCode(icon.icon.codePoint),
    );
  }

  void _arc(OsdArc arc, OsdPlace place) {
    final OsdArc(:width, :start, :sweep) = arc;
    if (!(width > 0)) return;
    final box = arcSquare(arc).shift(place.offset);
    _shape(place, box, arc.track, () => assArc(box.width, width, 0, 1));
    if (sweep > 0 && start.isFinite) {
      _shape(
        place,
        box,
        arc.color,
        () => assArc(box.width, width, start, sweep),
      );
    }
  }

  void _lines(OsdLines part, OsdPlace place) {
    final OsdLines(:width, :lines, :isFilled) = part;
    if (!(width > 0)) return;
    final box = linesBox(part);
    if (!box.isFinite || box.isEmpty) return;
    _shape(
      place,
      box.shift(place.offset),
      part.color,
      () => assLines(
        [
          for (final line in lines)
            [for (final point in line) point - box.topLeft],
        ],
        width,
        isFilled: isFilled,
      ),
    );
  }

  void _seekBar(OsdSeekBar bar, OsdPlace place) {
    final rect = bar.rect.shift(place.offset);
    if (!rect.isFinite) return;
    final middle = rect.center.dy;
    double xOf(double part) => seekX(rect, part).roundToDouble();
    final played = xOf(bar.played);
    final loaded = math.max(played, xOf(bar.buffered));
    final pointer = bar.pointer == null ? null : wholePart(bar.pointer!);

    var start = 0.0;
    for (final piece in [...bar.pieces, const OsdSeekPiece(1)]) {
      final end = wholePart(piece.end);
      if (end <= start) continue;
      final under =
          pointer != null && pointer >= start && (pointer < end || end == 1);
      final height = under ? bar.pointerHeight ?? bar.height : bar.height;
      final box = Rect.fromLTRB(
        xOf(start),
        middle - height / 2,
        end < 1 ? (xOf(end) - bar.gap).roundToDouble() : xOf(end),
        middle + height / 2,
      );
      start = end;
      if (box.width <= 0) continue;

      // Each stretch is the whole piece behind a clip, so the round ends stay
      // the piece's own, and none lies over another when the bar fades.
      void stretch(double from, double to, Color color) {
        final cut = Rect.fromLTRB(
          math.max(from, box.left),
          box.top,
          math.min(to, box.right),
          box.bottom,
        );
        if (cut.width <= 0) return;
        _shape(
          place,
          box,
          color,
          () => assBox(box.size, BorderRadius.all(Radius.circular(height / 2))),
          cut: cut == box ? null : _outward(cut),
        );
      }

      final track = piece.trackColor ?? bar.trackColor;
      stretch(box.left, played, piece.color ?? bar.color);
      stretch(played, loaded, Color.alphaBlend(bar.bufferedColor, track));
      stretch(loaded, box.right, track);
    }

    if (bar.mark case final mark? when pointer != null) {
      draw(mark, place.on(bar, pointer));
    }
    if (bar.thumb case final thumb?) draw(thumb, place.on(bar, bar.played));
  }

  void _textField(OsdTextField field, OsdPlace place) {
    final OsdTextField(:size, :color, :weight, :caretWidth) = field;
    final rect = field.rect.shift(place.offset);
    if (!place.shows(rect)) return;
    final left = rect.left + field.padding;
    final right = rect.right - field.padding;

    final typed = OsdTextEditing.of(field);
    final text = textIn(field, typed, measure);
    final direction = directionIn(field, typed);
    // It hangs from its start: where mpv has a letter in another width than
    // Dart, the rest of the text moves and the caret there doesn't.
    final align = direction == TextDirection.rtl
        ? OsdAlign.right
        : OsdAlign.left;
    if (typed.text.isEmpty) {
      final placeholder = OsdText(
        field.placeholder,
        at: Offset(text.start, field.rect.top),
        align: align,
        direction: direction,
        width: right - left,
        lineHeight: rect.height,
        size: size,
        weight: weight,
        color: field.placeholderColor ?? color,
      );
      _text(placeholder, place);
    } else {
      final baseline = _baseline(rect.top, rect.height, 0, size);
      _letters(
        place,
        [(text: typed.text, color: color, weight: weight, italic: false)],
        text.start + place.offset.dx,
        baseline,
        size,
        _lettersArea(left, right, baseline, size),
        align: align,
        direction: direction,
        cut: true,
      );
    }
    if (!field.focused || !field.showsCaret) return;
    // As high as the font's own line, and between two letters, not over one.
    final half = size * naturalHeight / 2;
    final start = (text.caret + place.offset.dx - caretWidth / 2)
        .roundToDouble();
    final box = Rect.fromLTRB(
      start,
      (rect.center.dy - half).roundToDouble(),
      start + caretWidth,
      (rect.center.dy + half).roundToDouble(),
    );
    _shape(place, box, color, () => assBox(box.size));
  }

  /// A drawing in [box], whose top left corner is the drawing's (0, 0).
  void _shape(
    OsdPlace place,
    Rect box,
    Color? color,
    String Function() drawing, {
    Rect? cut,
  }) {
    if (color == null || assAlpha(color, place.opacity) == 0) return;
    if (!place.shows(box)) return;
    _event(
      place,
      box,
      box.topLeft,
      '${assColor(color, place.opacity)}\\p1',
      drawing(),
      cut: cut,
    );
  }

  /// Writes an event that draws inside [area], which shows at least in part. It
  /// ends at [cut] and at the clip of the groups around it.
  void _event(
    OsdPlace place,
    Rect area,
    Offset at,
    String tags,
    String body, {
    int anchor = 7,
    Rect? cut,
  }) {
    var clip = cut;
    if (place.clip case final around?) {
      if (cut != null) {
        clip = cut.intersect(around);
        if (clip.isEmpty) return;
      } else if (area.intersect(around) != area) {
        clip = around;
      }
    }
    events.add(assEvent(at.dx, at.dy, tags, body, anchor: anchor, clip: clip));
  }

  static Rect _outward(Rect rect) => Rect.fromLTRB(
    rect.left.floorToDouble(),
    rect.top.floorToDouble(),
    rect.right.ceilToDouble(),
    rect.bottom.ceilToDouble(),
  );
}
