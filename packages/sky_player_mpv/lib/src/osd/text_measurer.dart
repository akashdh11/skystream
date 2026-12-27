import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'ass.dart';
import 'scene.dart';

/// Says how wide a text comes out before mpv draws it. A text counts as it
/// shows: on one line, and without the characters that show nothing.
abstract interface class OsdTextMeasurer {
  /// Loads the fonts mpv draws with, once for the whole app.
  static Future<OsdTextMeasurer> load() =>
      _loading ??= _BundledFonts.load().then(
        (fonts) => _loaded = fonts,
        onError: (Object error, StackTrace stack) {
          _loading = null;
          return Future<OsdTextMeasurer>.error(error, stack);
        },
      );
  static Future<OsdTextMeasurer>? _loading;

  /// What [load] has given, for who can't wait for it a second time: null
  /// before it has.
  static OsdTextMeasurer? get loaded => _loaded;
  static OsdTextMeasurer? _loaded;

  /// The width of [text] on one line, spaces at its end included. The line runs
  /// in [direction], or the way of its first letter. From right to left a sign
  /// beside a Latin letter stands by itself, so the two aren't kerned. [family]
  /// is as in [OsdText.family].
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  });

  /// Where the caret stands when [index] code units of [text] lie before it: how
  /// far right of the end where the line starts. A line from right to left starts
  /// at its right end, so its carets are at 0 and below. [direction] is as in
  /// [width].
  double caretX(
    String text,
    double size,
    FontWeight weight,
    int index, {
    TextDirection? direction,
  });
}

/// Half the size for every character: plain numbers for a test.
class FakeOsdTextMeasurer implements OsdTextMeasurer {
  const FakeOsdTextMeasurer({this.rightToLeft = false});

  /// Every letter runs from right to left, as if it were Hebrew.
  final bool rightToLeft;

  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) => plainLine(text).characters.length * size / 2;

  @override
  double caretX(
    String text,
    double size,
    FontWeight weight,
    int index, {
    TextDirection? direction,
  }) {
    final before = width(text.substring(0, index), size, weight);
    final whole = width(text, size, weight);
    final fromLeft = rightToLeft ? whole - before : before;
    final startsRight = direction == null
        ? rightToLeft
        : direction == TextDirection.rtl;
    return startsRight ? fromLeft - whole : fromLeft;
  }
}

/// Measures with the files mpv draws with. What they have no letters for comes
/// from the system's fonts, and there Dart and libass may choose differently.
class _BundledFonts implements OsdTextMeasurer {
  static Future<OsdTextMeasurer> load() async {
    for (final face in AssFace.values) {
      final file = await rootBundle.load(
        'packages/sky_player_mpv/assets/osd_fonts/${face.file}',
      );
      await ui.loadFontFromList(
        Uint8List.sublistView(file),
        fontFamily: _family(face),
      );
    }
    return _BundledFonts();
  }

  /// A name no other font has, so the app's own text never changes.
  static String _family(AssFace face) => 'sky_player_mpv/${face.file}';

  /// libass scales its letters without hinting, so one large size stands for
  /// all.
  static const _size = 100.0;

  /// The widths at one pixel an em. A scene is drawn again and again with much
  /// the same texts.
  final _widths = [
    for (final _ in AssFace.values)
      <(String, TextDirection?, String?), double>{},
  ];
  static const _mostWidths = 2000;

  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) {
    final face = AssFace.of(weight);
    final known = _widths[face.index];
    final key = (text, direction, family);
    if (known[key] case final width?) return width * size;
    if (known.length == _mostWidths) known.remove(known.keys.first);
    final shown = plainLine(text);
    final runs = direction ?? directionOf(shown);
    final paragraph = _paragraph(shown, face, runs, family: family);
    final width = known[key] =
        paragraph.maxIntrinsicWidth / _size * _scaleOf(family);
    paragraph.dispose();
    return width * size;
  }

  /// How much smaller libass has the letters of [family] than Dart: it sizes a
  /// font by its cell.
  double _scaleOf(String? family) =>
      family == null ? 1 : _scales[family] ??= assSystemCell / _cellOf(family);

  /// How high the cell of [family] is, for a text of one pixel an em. A line in
  /// Dart has the font's gap to the next one in its height as well, unless it is
  /// told to leave its first and its last edge as the font has them.
  static double _cellOf(String family) {
    const size = 1000.0;
    final paragraph =
        (ui.ParagraphBuilder(
                ui.ParagraphStyle(
                  textHeightBehavior: const ui.TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                ),
              )
              ..pushStyle(
                ui.TextStyle(fontFamily: family, fontSize: size, height: 1),
              )
              ..addText('x'))
            .build()
          ..layout(const ui.ParagraphConstraints(width: double.infinity));
    final height = paragraph.height;
    paragraph.dispose();
    return height > 0 ? height / size : assSystemCell;
  }

  final _scales = <String, double>{};

  /// [text] on a line that runs in [direction]. The last one is kept: an arrow
  /// key and a click ask for every place in a line.
  _LaidOut _layOut(String text, AssFace face, TextDirection? direction) {
    final key = (text, face, direction);
    if (_last case final last? when last.key == key) return last;
    final shown = plainLine(text);
    final runs = direction ?? directionOf(shown);
    final paragraph = _paragraph(shown, face, runs);
    var start = 0.0;
    if (runs == TextDirection.rtl) {
      // Its right end. The spaces at the end of the text are left of 0, so this
      // is less than the width.
      for (final box in paragraph.getBoxesForRange(0, shown.length)) {
        start = math.max(start, box.right);
      }
    }
    _last?.paragraph.dispose();
    return _last = (key: key, shown: shown, paragraph: paragraph, start: start);
  }

  _LaidOut? _last;

  @override
  double caretX(
    String text,
    double size,
    FontWeight weight,
    int index, {
    TextDirection? direction,
  }) {
    final (key: _, :shown, :paragraph, :start) = _layOut(
      text,
      AssFace.of(weight),
      direction,
    );
    if (shown.isEmpty) return 0;
    var at = index.clamp(0, text.length);
    if (shown != text) at = plainLine(text.substring(0, at)).length;
    // The character before the caret, or the first one when none is.
    final character = CharacterRange.at(shown, at)..collapseToStart();
    final behind = character.moveBack();
    if (!behind) character.moveNext();
    final first = character.stringBeforeLength;
    final end = first + character.current.length;

    var boxes = paragraph.getBoxesForRange(first, end);
    // The text engine can take two of Dart's characters for one, as in Khmer,
    // and it has no box for a part of that.
    while (boxes.isEmpty && character.moveBack()) {
      boxes = paragraph.getBoxesForRange(character.stringBeforeLength, end);
    }
    if (boxes.isEmpty) return 0;
    final leftToRight = boxes.last.direction == TextDirection.ltr;
    final x = leftToRight == behind ? boxes.last.right : boxes.last.left;
    return (x - start) / _size * size;
  }

  static ui.Paragraph _paragraph(
    String text,
    AssFace face,
    TextDirection direction, {
    String? family,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        fontFamily: family ?? _family(face),
        fontWeight: face.weight,
        fontSize: _size,
        textAlign: TextAlign.left,
        textDirection: direction,
      ),
    )..addText(text);
    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
  }
}

/// A line of text laid out, and where in that it starts.
typedef _LaidOut = ({
  (String, AssFace, TextDirection?) key,
  String shown,
  ui.Paragraph paragraph,
  double start,
});

/// A stretch of a line in one look.
typedef OsdRun = ({String text, Color color, FontWeight weight, bool italic});

/// The lines [text] is drawn in, broken and cut to its width and its
/// [OsdText.maxLines]. What the text covers is as high as their number times
/// the line height.
List<List<OsdRun>> linesOf(OsdText text, OsdTextMeasurer measure) =>
    _Lines(text, measure).lines();

/// How wide [text] comes out, which is as wide as its widest line. A box of this
/// width, or of the next whole pixel, never cuts it.
double widthOf(OsdText text, OsdTextMeasurer measure) =>
    [for (final line in linesOf(text, measure)) lineWidth(text, line, measure)]
        .fold(0, math.max);

/// Which way every line of [text] runs. It is one for all of them, since a line
/// of a Hebrew title can start with a number.
TextDirection directionOfLines(OsdText text) =>
    text.direction ??
    directionOf(text.text + text.more.map((span) => span.text).join());

/// The marks that hold a text's order and show nothing.
final _unseen = RegExp('[\u200E\u200F\u061C$isolateLtr-$isolateEnd]');

/// How wide a [line] of [text] comes out.
double lineWidth(OsdText text, List<OsdRun> line, OsdTextMeasurer measure) {
  final OsdText(:size) = text;
  final direction = directionOfLines(text);
  var width = 0.0;
  for (final run in line) {
    if (text.equalDigits) {
      for (final figures in equalFigures.allMatches(run.text)) {
        width += figures[0]!.length * equalFigure * size;
      }
    }
    // What is between them stands by itself: they are of another font.
    for (final part
        in text.equalDigits ? run.text.split(equalFigures) : [run.text]) {
      if (part.isEmpty) continue;
      width += measure.width(
        part,
        size,
        run.weight,
        direction: direction,
        family: text.family,
      );
    }
    if (text.letterSpacing != 0) {
      width +=
          text.letterSpacing *
          run.text.replaceAll(_unseen, '').characters.length;
    }
  }
  return width;
}

/// A part of a text that runs by itself, from the character at [start] to the one
/// at [end]. [way] is null for one that has no letters.
class _Part {
  _Part(this.start, this.end, this.way);

  final int start;
  int end;
  TextDirection? way;
}

class _Lines {
  _Lines(this._text, this._measure) {
    for (final span in [OsdSpan(_text.text), ..._text.more]) {
      final plain = _text.maxLines == 1
          ? plainLine(span.text)
          : plainText(span.text);
      if (plain.isEmpty) continue;
      _runs.add((
        text: plain,
        color: span.color ?? _text.color,
        weight: span.weight ?? _text.weight,
        italic: span.italic,
      ));
      _all += plain;
    }
    if (_isolate.hasMatch(_all)) _findParts();
  }

  final OsdText _text;
  final OsdTextMeasurer _measure;
  final _runs = <OsdRun>[];
  var _all = '';

  static const _ellipsis = '…';

  static final _isolate = RegExp('[$isolateLtr-$isolateEnd]');

  /// The parts that run by themselves, each from the character that opens it to
  /// the one that closes it, in the order they begin.
  final _parts = <_Part>[];

  void _findParts() {
    final open = <_Part>[];
    for (final (:at, :character, :way) in waysIn(_all)) {
      if (way != null) {
        if (open.isNotEmpty) open.last.way ??= way;
      } else if (character == '\n') {
        // Every isolate ends with its line, closed or not.
        for (final part in open) {
          part.end = at;
        }
        open.clear();
      } else if (character != isolateEnd) {
        final part = _Part(at, _all.length, switch (character) {
          isolateLtr => TextDirection.ltr,
          isolateRtl => TextDirection.rtl,
          _ => null,
        });
        _parts.add(part);
        open.add(part);
      } else if (open.isNotEmpty) {
        open.removeLast().end = at;
      }
    }
  }

  /// The parts that go on at [at], the outermost first.
  List<_Part> _partsAt(int at) => [
    for (final part in _parts)
      if (part.start < at && at <= part.end) part,
  ];

  /// The letters with a way from [from] to [end] that stand in no part which
  /// begins there.
  Iterable<({int at, TextDirection way})> _letters(int from, int end) sync* {
    for (final (:at, character: _, :way) in waysIn(_all.substring(from, end))) {
      final place = from + at;
      if (way != null && !_isApart(place, from)) yield (at: place, way: way);
    }
  }

  /// Whether the character at [at] stands in a part that begins at [from] or later.
  bool _isApart(int at, int from) => _parts.any(
    (part) => part.start >= from && part.start < at && at < part.end,
  );

  /// Whether a letter or a part goes the other way than the page. Most texts have
  /// none, and then there is nothing to mark.
  late final bool _isMixed = () {
    final page = directionOfLines(_text);
    return waysIn(_all).any((it) => it.way != null && it.way != page) ||
        _parts.any((part) => (part.way ?? TextDirection.ltr) != page);
  }();

  /// What goes by the letters around it. A number goes with the one before it.
  static final _sign = RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true);

  /// What a sign goes by, and the end of what it stands in.
  static final _besideSigns = RegExp(
    r'[\p{L}\p{N}\u200E\u200F\u061C\n]',
    unicode: true,
  );
  static final _arabicNumber = RegExp('[\u0660-\u0669]');

  /// Which way that goes which comes first behind [end], up to [until]: a letter its
  /// own, and a number that of the [last] letter, but for Arabic's own numbers. Null
  /// where the paragraph ends before.
  TextDirection? _wayBehind(int end, int until, TextDirection last) {
    for (final found in _besideSigns.allMatches(_all, end)) {
      if (found.start >= until) return null;
      if (_isApart(found.start, end)) continue;
      final character = found[0]!;
      if (character == '\n') return null;
      if (_arabicNumber.hasMatch(character)) return TextDirection.rtl;
      return waysIn(character).firstOrNull?.way ?? last;
    }
    return null;
  }

  /// The mark behind the "…" of a line that is cut at [end]. A line is cut in the
  /// order it is read, so the "…" belongs behind the last letter that stays. Where
  /// that one goes the other way than what it stands in, the "…" would land before
  /// the first one.
  ///
  /// [goesOn]: the text goes on in the next line instead. A comma at the end of
  /// this one then stands between two words, and goes their way if both go the
  /// same.
  String _markAt(int end, {bool goesOn = false}) {
    if (end == 0 || !_isMixed) return '';
    final inside = _partsAt(end).lastOrNull;
    // What the text itself breaks is a paragraph of its own.
    final last = _letters(
      inside == null ? _all.lastIndexOf('\n', end - 1) + 1 : inside.start + 1,
      end,
    ).lastOrNull;
    final around = inside == null
        ? directionOfLines(_text)
        : inside.way ?? TextDirection.ltr;
    if (last == null || last.way == around) return '';
    if (goesOn) {
      if (!_sign.hasMatch(_all.substring(last.at, end))) return '';
      final until = inside?.end ?? _all.length;
      if (_wayBehind(end, until, last.way) != last.way) return '';
    }
    return assDirection(last.way);
  }

  /// [_line] as it is drawn. libass gets every line as a text of its own, so what
  /// began on the line before is opened again, and what is still open is closed.
  /// [goesOn]: whether the next line goes on with the same paragraph.
  List<OsdRun> _whole(
    int start,
    int end, {
    String tail = '',
    bool goesOn = false,
  }) {
    final line = _line(start, end, tail);
    if (line.isEmpty) return line;
    void put(int index, String Function(String text) change) {
      final (:text, :color, :weight, :italic) = line[index];
      line[index] = (
        text: change(text),
        color: color,
        weight: weight,
        italic: italic,
      );
    }

    final before = [
      for (final part in _partsAt(start))
        part.way == TextDirection.rtl ? isolateRtl : isolateLtr,
    ].join();
    final behind =
        (goesOn || tail.isNotEmpty ? _markAt(end, goesOn: goesOn) : '') +
        isolateEnd * _partsAt(end).length;
    if (before.isNotEmpty) put(0, (text) => before + text);
    if (behind.isNotEmpty) put(line.length - 1, (text) => text + behind);
    return line;
  }

  /// Between two words, beside a Chinese or Japanese character, or where the text
  /// itself says so ([_mayEnd]). Not before a
  /// mark that closes a quotation, nor before the space in front of it: "Settings
  /// › Accounts" doesn't go on with "›" (Unicode's line breaking, rule 15b).
  static final _between = RegExp(
    '(?! *[›»’”](?: |\$))(?:(?<=[ \\-–—$_mayEnd$_ideographs])|(?=[ $_ideographs]))',
    unicode: true,
  );

  /// A place where a line may end inside a word, as in the name of a file. It is
  /// not drawn: libass would look for it in every font.
  static const _mayEnd = '\u200B';
  static const _ideographs =
      r'\u2E80-\u9FFF\uF900-\uFAFF\uFF00-\uFFEF\u{20000}-\u{3FFFF}';

  List<List<OsdRun>> lines() {
    final lines = <List<OsdRun>>[];
    final most = _text.width;
    if (_all.isEmpty || most != null && !(most > 0)) return lines;
    var start = 0;
    while (true) {
      final breakAt = _all.indexOf('\n', start);
      final lineEnd = breakAt < 0 ? _all.length : breakAt;
      final end = _withoutSpaces(start, lineEnd);
      final fits = _fits(start, end);
      if (lines.length == _text.maxLines - 1 && !(fits && breakAt < 0)) {
        final cut = _stops(start, end, _ellipsis).last;
        return lines
          ..add(_whole(start, _withoutSpaces(start, cut), tail: _ellipsis));
      }
      final stop = fits ? end : _wrap(start, end);
      lines.add(_whole(start, _withoutSpaces(start, stop), goesOn: !fits));
      start = stop;
      while (start < lineEnd && _all[start] == ' ') {
        start++;
      }
      if (start == lineEnd) {
        if (breakAt < 0) return lines;
        start++;
      }
    }
  }

  /// Where a line from [start] ends that has no room for all up to [end].
  int _wrap(int start, int end) {
    final stops = _stops(start, end);
    for (final stop in stops.reversed) {
      if (stop > start && _between.matchAsPrefix(_all, stop) != null) {
        return stop;
      }
    }
    // Inside a word, then. One character at least, or the text never ends.
    return stops.length > 1
        ? stops.last
        : start + _all.substring(start, end).characters.first.length;
  }

  int _withoutSpaces(int start, int end) {
    while (end > start && _all[end - 1] == ' ') {
      end--;
    }
    return end;
  }

  /// What stands from [start] to [end], with [tail] in the look it ends in.
  List<OsdRun> _line(int start, int end, [String tail = '']) {
    final line = <OsdRun>[];
    final last = math.max(start, end - 1);
    var at = 0;
    for (final (:text, :color, :weight, :italic) in _runs) {
      final next = at + text.length;
      final from = math.max(start, at);
      final to = math.min(end, next);
      final part = to > from
          ? text.substring(from - at, to - at).replaceAll(_mayEnd, '')
          : '';
      final ending = at <= last && last < next ? tail : '';
      if (part.isNotEmpty || ending.isNotEmpty) {
        line.add((
          text: part + ending,
          color: color,
          weight: weight,
          italic: italic,
        ));
      }
      at = next;
    }
    return line;
  }

  bool _fits(int start, int end, [String tail = '']) {
    final most = _text.width;
    if (most == null || start == end && tail.isEmpty) return true;
    // Enough for a rounding error: a box can be as wide as [widthOf] says.
    return lineWidth(_text, _line(start, end, tail), _measure) <= most + 0.01;
  }

  /// The places between characters where a line from [start] can stop with room
  /// for [tail]. The last is as far as it goes, and [end] at most.
  List<int> _stops(int start, int end, [String tail = '']) {
    final stops = [start];
    final rest = _all.substring(start, end).characters.iterator;
    // In growing steps, so a long text isn't measured far past the cut.
    var step = 8;
    var fits = 0;
    while (true) {
      for (var i = 0; i < step && rest.moveNext(); i++) {
        stops.add(stops.last + rest.current.length);
      }
      if (stops.length == fits + 1) return stops;
      if (!_fits(start, stops.last, tail)) break;
      fits = stops.length - 1;
      step *= 2;
    }
    var tooFar = stops.length - 1;
    while (tooFar - fits > 1) {
      final middle = (fits + tooFar) ~/ 2;
      _fits(start, stops[middle], tail) ? fits = middle : tooFar = middle;
    }
    return stops..length = fits + 1;
  }
}
