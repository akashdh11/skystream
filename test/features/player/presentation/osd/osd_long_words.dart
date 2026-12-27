/// What the tests of long titles and of pages from right to left share: the
/// titles, what somebody reads of a line, and what holds for every scene.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFonts;
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/features/player/presentation/osd/bars_scene.dart'
    show osdBarGround, osdTitleGround;
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/prompts_scene.dart'
    show osdCard;
import 'package:skystream/features/player/presentation/osd/window_corner.dart'
    show WindowCorner;
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;

import 'panel/osd_panel_picture.dart' show savePictures;

/// A title as people have them, and five of about 120 characters.
enum Words {
  usual('Harbour Lights'),
  latin(
    'The Long Way Down From the Mountain to the Harbour at the End of the '
    'Winter, and Back Again Before Anybody Noticed (2024)',
  ),
  arabic(
    'الطريق الطويل من الجبل إلى الميناء في نهاية الشتاء، ثم العودة مرة أخرى '
    'قبل أن يلاحظ أحد من أهل القرية ما حدث (الجزء 2)',
  ),

  /// Most of it goes with an Arabic page, though it begins with Latin letters.
  latinFirst(
    'Harbour Lights: الطريق الطويل من الجبل إلى الميناء في نهاية الشتاء، ثم '
    'العودة مرة أخرى قبل أن يلاحظ أحد ما حدث هناك (2024)',
  ),
  arabicFirst(
    'أضواء الميناء: The Long Way Down From the Mountain to the Harbour at the '
    'End of the Winter, and Back Again [Part 2]',
  ),
  oneWord('Donaudampfschiffahrtselektrizitätenhauptbetriebswerkbauunterb');

  const Words(this.title);

  final String title;

  /// Whether it is worth a picture to look at.
  bool get isPictured => this == latin || this == latinFirst;
}

const small = Size(640, 400);

/// The smallest window that shows more than the film (`PlayerBars.least`).
const least = Size(280, 200);
const wide = Size(2560, 1080);
const wider = Size(3440, 1440);

/// Letters for Arabic, which no font of the app has: in pictures to look at, a
/// title is one then. The tests go by the squares that stand for it.
Future<void> loadArabicForPictures() async {
  if (Platform.environment['OSD_PICTURES'] == null) return;
  final file = File('/System/Library/Fonts/SFArabic.ttf');
  if (!file.existsSync()) return;
  final bytes = file.readAsBytesSync();
  for (final family in ['FlutterTest', 'Ahem']) {
    await ui.loadFontFromList(bytes, fontFamily: family);
  }
}

// What somebody reads.

/// Where the "…" of a cut line stands.
enum Dots { none, left, right, inside }

/// A letter as it is read: which one of its text it is, spaces and what doesn't
/// show left out, and whether the line runs to the left there.
typedef SeenLetter = ({int at, String letter, bool leftwards});

/// A text as somebody sees it: its lines, each from left to right.
final class Seen {
  Seen(this.lines, this.dots, this.whole);

  final List<List<SeenLetter>> lines;
  final Dots dots;

  /// How many letters the whole text has.
  final int whole;

  int get shown => lines.fold(0, (sum, line) => sum + line.length);

  @override
  String toString() =>
      [for (final line in lines) line.map(_look).join(), dots.name].join(' | ');

  /// In what [drawn] reads differently from this, or null.
  ///
  /// The app and mpv measure letters each by its own rules, so a line can hold a
  /// word more here than there. What both have on a line is compared: of the first
  /// one always, and of the others while they begin with the same letter.
  String? differs(Seen drawn) {
    if (drawn.whole != whole) return 'another text';
    var from = 0;
    for (var i = 0; i < math.min(lines.length, drawn.lines.length); i++) {
      final (here, there) = (lines[i], drawn.lines[i]);
      final both = from + math.min<int>(here.length, there.length);
      final halves = {
        for (final line in [here, there])
          for (final it in line)
            if (!_isWhole(it, line)) it.at,
        // A number that one of them cuts in the middle.
        ..._cutNumber(here.length > there.length ? here : there, both),
      };
      String looks(List<SeenLetter> line) => [
        for (final it in line)
          if (it.at < both && !halves.contains(it.at)) _look(it),
      ].join();
      if (looks(here) != looks(there)) {
        return 'reads "$drawn"\ninstead of "$this"';
      }
      if (here.length != there.length) break;
      from = both;
    }
    return null;
  }

  static String _otherHalf(String letter) {
    const sides = '()[]{}<>«»';
    final at = sides.indexOf(letter);
    return at < 0 ? letter : sides[at.isEven ? at + 1 : at - 1];
  }

  static final _digit = RegExp(r'\p{Nd}', unicode: true);

  /// The letters of [line] before the one at [end] that are of one number with it.
  static Iterable<int> _cutNumber(List<SeenLetter> line, int end) sync* {
    final digits = {
      for (final it in line)
        if (_digit.hasMatch(it.letter)) it.at,
    };
    if (!digits.contains(end)) return;
    for (var at = end - 1; digits.contains(at); at--) {
      yield at;
    }
  }

  /// How [it] looks: in a line to the left a bracket shows its other side.
  static String _look(SeenLetter it) =>
      it.leftwards ? _otherHalf(it.letter) : it.letter;

  /// Whether [it] is no bracket, or its other half is on [line] too. mpv gets each
  /// line by itself, so there a bracket whose other half is on the line before, or
  /// is cut away, goes by the letters beside it.
  static bool _isWhole(SeenLetter it, List<SeenLetter> line) =>
      _otherHalf(it.letter) == it.letter ||
      line.any((other) => other.letter == _otherHalf(it.letter));
}

final _marks = RegExp(
  '[\u200B\u200E\u200F\u2066-\u2069\u202A-\u202E\u2060\uFFFC]',
);
bool _isSeen(String letter) => letter.replaceAll(_marks, '').trim().isNotEmpty;

/// The letters of [painter] on each of its lines. [from]: how many came before.
List<List<SeenLetter>> _linesOf(TextPainter painter, String text, int from) {
  final lines = painter.computeLineMetrics();
  final found = [for (final _ in lines) <(double, SeenLetter)>[]];
  var (at, unit) = (from, 0);
  for (final letter in text.characters) {
    final end = unit + letter.length;
    final boxes = painter.getBoxesForSelection(
      TextSelection(baseOffset: unit, extentOffset: end),
    );
    unit = end;
    if (!_isSeen(letter)) continue;
    final number = at++;
    if (boxes.isEmpty) continue;
    final box = boxes.first;
    final middle = (box.top + box.bottom) / 2;
    var line = 0;
    for (var i = 1; i < lines.length; i++) {
      if (middle > lines[i].baseline - lines[i].ascent) line = i;
    }
    if (box.right - box.left <= 0) continue;
    found[line].add((
      (box.left + box.right) / 2,
      (
        at: number,
        letter: letter,
        leftwards: box.direction == TextDirection.rtl,
      ),
    ));
  }
  return [
    for (final line in found)
      [
        for (final (_, letter) in line..sort((a, b) => a.$1.compareTo(b.$1)))
          letter,
      ],
  ];
}

/// What somebody reads of [paragraph] in the app's own window.
Seen seenIn(RenderParagraph paragraph) {
  final sizes = <Size>[];
  paragraph.visitChildren((child) => sizes.add((child as RenderBox).size));
  final placeholders = <PlaceholderDimensions>[];
  paragraph.text.visitChildren((span) {
    if (span is WidgetSpan) {
      placeholders.add(
        PlaceholderDimensions(
          size: sizes[placeholders.length],
          alignment: span.alignment,
          baseline: span.baseline,
        ),
      );
    }
    return true;
  });
  final isCut = paragraph.overflow == TextOverflow.ellipsis;
  final painter =
      TextPainter(
          text: paragraph.text,
          textAlign: paragraph.textAlign,
          textDirection: paragraph.textDirection,
          textScaler: paragraph.textScaler,
          maxLines: paragraph.maxLines,
          ellipsis: isCut ? '…' : null,
          locale: paragraph.locale,
          strutStyle: paragraph.strutStyle,
          textWidthBasis: paragraph.textWidthBasis,
          textHeightBehavior: paragraph.textHeightBehavior,
        )
        ..setPlaceholderDimensions(placeholders)
        ..layout(
          minWidth: paragraph.constraints.minWidth,
          maxWidth: paragraph.softWrap || isCut
              ? paragraph.constraints.maxWidth
              : double.infinity,
        );
  final text = paragraph.text.toPlainText();
  final lines = _linesOf(painter, text, 0);
  var dots = Dots.none;
  if (isCut && painter.didExceedMaxLines) {
    // The text engine cuts a line at the end of its paragraph, whatever the
    // letters there are (`NfOwnWay`).
    dots = paragraph.textDirection == TextDirection.rtl
        ? Dots.left
        : Dots.right;
  }
  painter.dispose();
  return Seen(lines, dots, text.characters.where(_isSeen).length);
}

String wholeOf(OsdText text) =>
    (text.text + text.more.map((span) => span.text).join()).replaceAll(
      '\n',
      ' ',
    );

/// What somebody reads of [text] on mpv's screen, which has every line of it as
/// a text of its own that runs the same way.
Seen seenOf(OsdText text, OsdTextMeasurer measure) {
  final direction = directionOfLines(text);
  final whole = wholeOf(text).characters.where(_isSeen).toList();
  final all = linesOf(text, measure);
  final lines = <List<SeenLetter>>[];
  var at = 0;
  var dots = Dots.none;
  for (final (index, runs) in all.indexed) {
    final line = runs.map((run) => run.text).join();
    final painter = _drawn(line, direction);
    final found = _linesOf(painter, line, at);
    painter.dispose();
    if (found.length != 1) {
      fail(
        'A line is drawn as ${found.length}: ${line.runes.map((it) => it > 0x7e || it < 0x20 ? '<${it.toRadixString(16)}>' : String.fromCharCode(it)).join()}',
      );
    }
    var seen = found.single;
    at += seen.length;
    final last = seen.where((it) => it.at == at - 1).firstOrNull;
    if (index == all.length - 1 &&
        last?.letter == '…' &&
        (at < whole.length || whole[at - 1] != '…')) {
      dots = switch (seen.indexOf(last!)) {
        final place when place == seen.length - 1 => Dots.right,
        0 => Dots.left,
        _ => Dots.inside,
      };
      seen = [...seen]..remove(last);
    }
    lines.add(seen);
  }
  return Seen(lines, dots, whole.length);
}

TextPainter _drawn(String line, TextDirection direction) => TextPainter(
  text: TextSpan(
    text: line,
    style: const TextStyle(
      fontFamily: NfFonts.family,
      package: NfFonts.package,
      fontSize: 20,
    ),
  ),
  textDirection: direction,
  // Without a width Flutter lays a line to the left out again at just its own, and
  // a very long one can then break by a rounding.
)..layout(maxWidth: 1e5);

/// The lines of [text] from left to right as they are drawn, their "…" with them.
List<List<SeenLetter>> asRead(OsdText text, OsdTextMeasurer measure) => [
  for (final runs in linesOf(text, measure))
    seenOf(
      OsdText(
        runs.map((run) => run.text).join(),
        at: Offset.zero,
        size: text.size,
        color: text.color,
        direction: directionOfLines(text),
      ),
      measure,
    ).lines.single,
];

final _strong = RegExp(r'\p{L}', unicode: true);
final _arabic = RegExp('[\u0590-\u08FF\uFB1D-\uFEFC]');

/// What is wrong with where the "…" of [text] stands, or null: it is behind the
/// last letter that stays, to the side that one is read to, and between the two is
/// only what comes after that letter, such as a year.
String? cutWrong(OsdText text, OsdTextMeasurer measure) {
  final seen = seenOf(text, measure);
  if (seen.shown == seen.whole) return null;
  final line = asRead(text, measure).last;
  final read = line.map((it) => it.letter).join();
  final dots = line.indexWhere((it) => it.letter == '…');
  if (dots < 0) return 'no "…" in "$read"';
  final letters = [
    for (final it in line)
      if (_strong.hasMatch(it.letter)) it,
  ]..sort((a, b) => a.at.compareTo(b.at));
  if (letters.isEmpty) return null;
  final last = letters.last;
  // Behind a name that is whole, the page goes on, and so does its "…".
  final raw = linesOf(text, measure).last.map((run) => run.text).join();
  final cut = raw.lastIndexOf('…');
  if (raw.lastIndexOf('\u2069', cut) > raw.lastIndexOf(last.letter, cut)) {
    final end = directionOfLines(text) == TextDirection.rtl
        ? line.first
        : line.last;
    return end.letter == '…' ? null : 'the "…" is not at the end: "$read"';
  }
  final at = line.indexOf(last);
  final leftwards = _arabic.hasMatch(last.letter);
  if (leftwards ? dots > at : dots < at) {
    return 'the "…" is before the end: "$read"';
  }
  final between = leftwards
      ? line.sublist(dots + 1, at)
      : line.sublist(at + 1, dots);
  return between.every((it) => it.at > last.at)
      ? null
      : 'something else is before the "…": "$read"';
}

/// Whether [text] has letters that go the other way than its line.
bool goesBothWays(OsdText text) => wholeOf(text).characters.any(
  (letter) =>
      _strong.hasMatch(letter) &&
      _arabic.hasMatch(letter) != (directionOfLines(text) == TextDirection.rtl),
);

// What every scene keeps to.

/// A part where it shows, on [screen] or in the frames round it.
final class Shown {
  Shown(this.part, this.place, this.frame, this.offset);

  final OsdPart part;
  final Rect place;

  /// What is outside doesn't show. Null without one.
  final Rect? frame;
  final Offset offset;

  bool get isText => part is OsdText;

  /// Whether any of it shows.
  bool get isSeen => switch (frame) {
    final frame? => _reachesInto(place, frame),
    null => true,
  };

  /// What of it shows.
  Rect get seen => switch (frame) {
    final frame? => place.intersect(frame),
    null => place,
  };

  bool get isWhole => switch (frame) {
    final frame? => _holds(frame, place),
    null => true,
  };

  String get name => switch (part) {
    final OsdText text => '"${wholeOf(text).characters.take(24)}"',
    OsdIcon(:final icon) => 'the glyph ${icon.codePoint.toRadixString(16)}',
    _ => part.id ?? '${part.runtimeType}',
  };

  @override
  String toString() =>
      '$name (${place.left.round()}, ${place.top.round()}, '
      '${place.right.round()}, ${place.bottom.round()})';
}

const _near = 1.0;

bool _reachesInto(Rect a, Rect b) {
  final both = a.intersect(b);
  return both.width > _near && both.height > _near;
}

bool _holds(Rect outer, Rect inner, [double by = _near]) =>
    inner.left >= outer.left - by &&
    inner.top >= outer.top - by &&
    inner.right <= outer.right + by &&
    inner.bottom <= outer.bottom + by;

/// How much room the letters of [text] take, line under line.
Rect roomOfText(OsdText text, OsdTextMeasurer measure) {
  final lines = linesOf(text, measure);
  final width = [for (final line in lines) lineWidth(text, line, measure)]
      .fold(0.0, math.max);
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

/// All parts of [scenes], the lowest first.
List<Shown> shownIn(Iterable<OsdScene> scenes, OsdTextMeasurer measure) {
  final all = <Shown>[];
  void add(List<OsdPart> parts, Offset by, Rect? frame) {
    for (final part in parts) {
      final place = switch (part) {
        OsdGroup(:final children, :final offset, :final clip) => () {
          final own = clip?.shift(by);
          add(
            children,
            by + offset,
            own == null
                ? frame
                : frame == null
                ? own
                : frame.intersect(own),
          );
          return null;
        }(),
        OsdBox(:final rect) ||
        OsdGradient(:final rect) ||
        OsdTextField(:final rect) ||
        OsdSeekBar(:final rect) => rect,
        OsdText() => roomOfText(part, measure),
        OsdIcon(:final center, :final size) => Rect.fromCenter(
          center: center,
          width: size,
          height: size,
        ),
        OsdArc(:final center, :final radius) => Rect.fromCircle(
          center: center,
          radius: radius,
        ),
        OsdLines(:final lines, :final width) =>
          lines
              .expand((line) => line)
              .map((point) => Rect.fromPoints(point, point))
              .reduce((all, point) => all.expandToInclude(point))
              .inflate(width / 2),
      };
      if (place != null) all.add(Shown(part, place.shift(by), frame, by));
    }
  }

  for (final scene in scenes) {
    add(scene.children, Offset.zero, null);
  }
  return all;
}

/// What other parts stand on, so that a press beside them is no press on the
/// film.
bool isGround(String? id) =>
    id == null ||
    const {
      osdTitleGround,
      osdBarGround,
      osdCard,
      'menuGround',
      WindowCorner.groundId,
    }.contains(id) ||
    id.endsWith('.ground') ||
    id == 'panel';

/// What is wrong with [scenes], in words. [scrolls]: whether what doesn't fit in
/// a frame can be scrolled to.
List<String> faultsOf(
  List<OsdScene> scenes,
  OsdLook look, {
  bool scrolls = false,
}) {
  final measure = look.measure;
  final screen = Offset.zero & look.metrics.window * look.scale;
  final all = shownIn(scenes, measure).where((it) => it.isSeen).toList();
  final faults = <String>[];
  bool isFace(OsdPart part) =>
      part is OsdBox && (part.fill != null || part.outline != null);

  for (final (index, it) in all.indexed) {
    final part = it.part;
    if (part is! OsdText && part is! OsdIcon && !isFace(part)) continue;
    if (it.place.isEmpty && part is! OsdText) continue;
    if (!_holds(screen, it.seen)) faults.add('$it leaves the window');
    if (part is! OsdText) continue;
    if (!scrolls && !it.isWhole) faults.add('$it is cut by its frame');
    if (wholeOf(part).trim().isEmpty) continue;

    final said = seenOf(part, measure);
    if (said.shown == 0) {
      faults.add('nothing is left of $it');
      continue;
    }
    if (part.width case final width? when it.place.width > width + _near) {
      faults.add('$it is wider than its $width');
    }
    if (said.shown < said.whole && said.dots == Dots.none) {
      faults.add('$it is cut without "…"');
    }
    if (cutWrong(part, measure) case final fault?) faults.add('$it: $fault');

    // The nearest under it that its line starts on.
    final start = switch (part.align) {
      OsdAlign.left => it.place.centerLeft,
      OsdAlign.center => it.place.center,
      OsdAlign.right => it.place.centerRight - const Offset(0.5, 0),
    };
    final under = all
        .take(index)
        .where((face) => isFace(face.part) && face.place.contains(start))
        .lastOrNull;
    if (under != null && !_holds(under.place, it.seen)) {
      faults.add('$it runs over $under');
    }

    for (final other in all.skip(index + 1)) {
      if (other.part is OsdText &&
          wholeOf(other.part as OsdText).trim().isNotEmpty &&
          _reachesInto(it.seen, other.seen)) {
        faults.add('$it lies on $other');
      }
      if (other.part is OsdIcon &&
          _reachesInto(it.seen, other.seen.deflate(other.place.width / 6))) {
        faults.add('$it lies on $other');
      }
    }
    for (final (below, target) in all.indexed) {
      if (target.part is OsdText || isGround(target.part.id)) continue;
      // What it stands on lies over that one, and has the press there.
      if (all
          .skip(below + 1)
          .any(
            (own) =>
                own.part is! OsdText &&
                own.part.id != null &&
                _holds(own.seen, it.seen),
          )) {
        continue;
      }
      if (_reachesInto(it.seen, target.seen) && !_holds(target.seen, it.seen)) {
        faults.add('$it lies half on $target');
      }
    }
  }
  return faults;
}

/// Whether a press at what can be seen of each button is that button's.
List<String> missesOf(OsdScene scene, OsdLook look) {
  final all = shownIn([scene], look.measure);
  final screen = Offset.zero & look.metrics.window * look.scale;
  // A row of the panel has buttons of its own: `panel.less.size` in
  // `panel.row.size`.
  bool isOf(String id, String? hit) =>
      hit == id ||
      (hit != null &&
          id.startsWith('panel.row.') &&
          hit.endsWith('.${id.substring('panel.row.'.length)}'));
  return [
    for (final (index, it) in all.indexed)
      if (!isGround(it.part.id) && it.isSeen)
        for (final content in [
          it,
          // What stands on it comes after it.
          ...all
              .skip(index + 1)
              .takeWhile((next) => next.part.id == null)
              .where((next) => next.part is OsdIcon || next.isText),
        ])
          if (it.place.contains(content.place.center) &&
              screen.contains(content.place.center) &&
              (content.frame?.contains(content.place.center) ?? true))
            if (hitTest(scene, content.place.center, look.measure)?.part.id
                case final hit when !isOf(it.part.id!, hit))
              'a press on $content is on $hit and not on ${it.part.id}',
  ];
}

/// In what [mirrored] isn't [plain] in a mirror. What [mayStay] says may be at the
/// same place on both, as what follows the film is, and [others] have an order of
/// their own.
List<String> unmirrored(
  List<OsdScene> plain,
  List<OsdScene> mirrored,
  OsdLook look, {
  bool Function(Shown part)? mayStay,
  bool Function(Shown part)? others,
  double by = 2,
}) {
  final (here, there) = (
    shownIn(plain, look.measure),
    shownIn(mirrored, look.measure),
  );
  if (here.length != there.length) {
    return ['${there.length} parts instead of ${here.length}'];
  }
  final width = look.metrics.window.width * look.scale;
  final faults = <String>[];
  for (final (index, it) in here.indexed) {
    final other = there[index];
    if (others?.call(it) ?? false) continue;
    if ((mayStay?.call(it) ?? false) &&
        _holds(it.place.inflate(by), other.place, 0)) {
      continue;
    }
    final Rect(:left, :top, :right, :bottom) = it.place;
    final wanted = Rect.fromLTRB(width - right, top, width - left, bottom);
    // A cut line can end a letter sooner on one page than on the other: a text
    // goes by the side it begins on.
    final align = switch (it.part) {
      OsdText(:final align) => align,
      _ => null,
    };
    final off = [
      if (align == OsdAlign.center)
        other.place.center.dx - wanted.center.dx
      else ...[
        if (align != OsdAlign.right) other.place.right - wanted.right,
        if (align != OsdAlign.left) other.place.left - wanted.left,
      ],
      other.place.top - wanted.top,
      other.place.bottom - wanted.bottom,
    ].map((it) => it.abs()).reduce(math.max);
    if (off > by) faults.add('$other is not the mirror of $it');
    if ((it.part, other.part) case (final OsdIcon a, final OsdIcon b)
        when b.mirrored != a.icon.matchTextDirection || a.mirrored) {
      faults.add('$other points the wrong way');
    }
  }
  return faults;
}

/// A look for a window of [size] dp on a screen with [scale] pixels to a dp.
OsdLook lookFor(
  Size size, {
  DeviceClass device = DeviceClass.desktop,
  TextDirection direction = TextDirection.ltr,
  double text = 1,
  double scale = 1,
  double top = 0,
}) => OsdLook.onScreen(
  size * scale,
  device: device,
  scale: scale,
  measure: OsdTextMeasurer.loaded!,
  scaler: TextScaler.linear(text),
  direction: direction,
  top: top,
);

/// [scenes] with each line as mpv is told of it: broken, cut and run as it is
/// there. Then a picture of them shows no more than that.
List<OsdScene> asDrawn(List<OsdScene> scenes, OsdTextMeasurer measure) {
  Iterable<OsdPart> of(OsdPart part) sync* {
    switch (part) {
      case OsdGroup(:final children, :final offset, :final clip):
        yield OsdGroup(
          [...children.expand(of)],
          offset: offset,
          clip: clip,
          opacity: part.opacity,
        );
      case OsdText(:final at, :final size):
        final height = part.lineHeight ?? size * 1.22;
        for (final (index, runs) in linesOf(part, measure).indexed) {
          yield OsdText(
            '',
            more: [
              for (final run in runs)
                OsdSpan(
                  run.text,
                  color: run.color,
                  weight: run.weight,
                  italic: run.italic,
                ),
            ],
            at: at.translate(0, index * height),
            size: size,
            color: part.color,
            weight: part.weight,
            align: part.align,
            lineHeight: height,
            letterSpacing: part.letterSpacing,
            equalDigits: part.equalDigits,
            direction: directionOfLines(part),
          );
        }
      default:
        yield part;
    }
  }

  return [
    for (final scene in scenes) OsdScene([...scene.children.expand(of)]),
  ];
}

// Beside the app's own window.

String _lettersOf(String text) =>
    text.characters.where(_isSeen).join().replaceAll(_marks, '');

/// In what the texts of [scenes] read otherwise than those of the widgets
/// [within] that show the same: letter for letter from left to right, and cut at
/// the same end. Where they stand and how many lines they have is for the tests
/// beside this one, with titles as people have them: a menu, for one, has a line
/// for each of its rows here, and as many as it takes in the app.
List<String> readsOtherwise(
  Finder within,
  List<OsdScene> scenes,
  OsdLook look,
) {
  final paragraphs = [
    for (final element
        in find
            .descendant(of: within, matching: find.byType(RichText))
            .evaluate())
      if (element.findAncestorWidgetOfExactType<Icon>() == null)
        element.renderObject! as RenderParagraph,
  ];
  final faults = <String>[];
  var compared = 0;
  for (final it in shownIn(scenes, look.measure)) {
    final part = it.part;
    if (part is! OsdText || !it.isSeen) continue;
    final letters = _lettersOf(wholeOf(part));
    if (letters.isEmpty) continue;
    final same = [
      for (final paragraph in paragraphs)
        if (_lettersOf(paragraph.text.toPlainText()) == letters) paragraph,
    ];
    // The app builds only the rows that show.
    if (same.isEmpty) continue;
    compared++;
    Rect placeOf(RenderParagraph paragraph) => MatrixUtils.transformRect(
      paragraph.getTransformTo(null),
      Offset.zero & paragraph.size,
    );
    final paragraph = same.reduce(
      (a, b) =>
          (placeOf(a).top - it.place.top).abs() <=
              (placeOf(b).top - it.place.top).abs()
          ? a
          : b,
    );
    final (app, drawn) = (seenIn(paragraph), seenOf(part, look.measure));
    // A line that is cut in a name which goes the other way has its "…" at the end
    // of the page in the app, before the name's first letter. Here it is behind
    // the last one that stays ([cutWrong]), so another part of the name shows.
    if ((app.dots != Dots.none || drawn.dots != Dots.none) &&
        goesBothWays(part)) {
      continue;
    }
    if (app.differs(drawn) case final fault?) {
      faults.add('$it $fault');
    } else if (app.dots != Dots.none &&
        drawn.dots != Dots.none &&
        app.dots != drawn.dots) {
      faults.add(
        '$it has its dots ${drawn.dots.name} and not ${app.dots.name}: '
        '"$drawn" and "$app"',
      );
    }
  }
  if (compared == 0) faults.add('nothing is in both windows');
  return faults;
}

/// With `OSD_PICTURES` set to a folder: the part [of] the app's window and beside
/// it the same as mpv would have it, as [name] there.
Future<void> savePair(
  WidgetTester tester,
  String name,
  List<OsdScene> scenes,
  OsdLook look, {
  required Rect of,
}) => savePictures(tester, name, asDrawn(scenes, look.measure), of: of);
