import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd/ass.dart';
import 'package:sky_player_mpv/src/osd/scene.dart';
import 'package:sky_player_mpv/src/osd/text_measurer.dart';

const _regular = FontWeight.w400;
const _white = Color(0xFFFFFFFF);
const _grey = Color(0xFFABABAB);

/// Counts what it is asked. 10 pixels a character at size 20.
class _Counting extends FakeOsdTextMeasurer {
  final asked = <String>[];

  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) {
    asked.add(text);
    return super.width(text, size, weight);
  }
}

/// Sees each part of a character, as a font does that can't join them.
class _CodeUnits extends FakeOsdTextMeasurer {
  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) => text.length * size / 2;
}

/// A 1 is 4 pixels wide at size 20, and any other character 10.
class _NarrowOne extends FakeOsdTextMeasurer {
  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) =>
      super.width(text, size, weight) -
      '1'.allMatches(text).length * size * 0.3;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the bundled fonts', () {
    late OsdTextMeasurer fonts;
    setUpAll(() async => fonts = await OsdTextMeasurer.load());

    test('give their own widths, in every weight', () {
      // The advances in the files, of 1000 units an em.
      for (final (text, weight, units) in [
        ('0', FontWeight.w400, 666),
        ('1', FontWeight.w400, 391),
        ('…', FontWeight.w400, 655),
        ('…', FontWeight.w500, 692),
        ('…', FontWeight.w600, 728),
        ('…', FontWeight.w700, 765),
        ('1', FontWeight.w700, 385),
      ]) {
        expect(
          fonts.width(text, 1000, weight),
          closeTo(units, 1),
          reason: '$text $weight',
        );
      }
    });

    test('leave a font of the system its own, as large as libass has it', () {
      // The one font of a system that a test has: every letter is a square, and
      // its line as high.
      double width(String text, FontWeight weight) =>
          fonts.width(text, 100, weight, family: 'FlutterTest');
      expect(width('ill', FontWeight.w400), closeTo(3 * 111.5, 0.01));
      expect(width('WWW', FontWeight.w700), closeTo(3 * 111.5, 0.01));
      expect(
        widthOf(
          const OsdText(
            'ill',
            family: 'FlutterTest',
            at: Offset.zero,
            size: 100,
            color: _white,
          ),
          fonts,
        ),
        closeTo(3 * 111.5, 0.01),
      );
      expect(
        fonts.width('ill', 100, FontWeight.w400),
        lessThan(100),
        reason: 'and Instrument Sans its own',
      );
    });

    test('grow evenly with the size', () {
      const text = 'Hollow Peak';
      expect(
        fonts.width(text, 13, _regular),
        closeTo(fonts.width(text, 1000, _regular) * 0.013, 1e-6),
      );
    });

    test('count a space at the end, where the caret goes next', () {
      expect(
        fonts.width('a ', 1000, _regular),
        closeTo(fonts.width('a', 1000, _regular) + 200, 1),
      );
      expect(
        fonts.caretX('a ', 1000, _regular, 2),
        closeTo(fonts.caretX('a ', 1000, _regular, 1) + 200, 1),
      );
    });

    test('measure what shows of a text, and nothing makes them fail', () {
      for (final (text, shown) in [
        ('one\ntwo', 'one two'),
        ('one\r\ntwo', 'one two'),
        ('one\u2028two\vthree\u0085', 'one two three '),
        ('one\ttwo', 'one two'),
        ('\u0000be\u001Bll\u0007', 'bell'),
        ('ha\uD83Dlf a \uDE00pair', 'half a pair'),
        ('\uD83D', ''),
      ]) {
        final reason = '${text.codeUnits}';
        for (final measure in [fonts, const FakeOsdTextMeasurer()]) {
          double width(String text) => measure.width(text, 20, _regular);
          double caretX(String text) =>
              measure.caretX(text, 20, _regular, text.length);
          expect(width(text), closeTo(width(shown), 1e-9), reason: reason);
          expect(caretX(text), closeTo(caretX(shown), 1e-9), reason: reason);
        }
      }
    });

    test(
      'put the caret at the same letter when some of the text is hidden',
      () {
        for (final (text, index, shown, there) in [
          ('one\r\ntwo', 5, 'one two', 4),
          ('one\r\ntwo', 4, 'one two', 4),
          ('\u0007one', 2, 'one', 1),
          ('a\uD83Db', 2, 'ab', 1),
          ('a\uD83Db', 3, 'ab', 2),
        ]) {
          for (final measure in [fonts, const FakeOsdTextMeasurer()]) {
            expect(
              measure.caretX(text, 20, _regular, index),
              closeTo(measure.caretX(shown, 20, _regular, there), 1e-9),
              reason: '$index in ${text.codeUnits}',
            );
          }
        }
      },
    );

    test('a width goes by the direction of its line', () {
      // From right to left a sign stands apart from the letter or the digit
      // beside it, and the two aren't kerned.
      for (final text in ['(abc)', '7.', '¿Qué?']) {
        const rtl = TextDirection.rtl;
        double width([TextDirection? direction]) =>
            fonts.width(text, 100, _regular, direction: direction);
        expect(width(), width(TextDirection.ltr), reason: text);
        expect(width(rtl), greaterThan(width() + 10), reason: text);
        expect(
          fonts.caretX(text, 100, _regular, text.length, direction: rtl),
          closeTo(-width(rtl), 0.01),
          reason: 'the caret behind $text',
        );
      }
    });

    test('are loaded once', () async {
      expect(await OsdTextMeasurer.load(), same(fonts));
    });

    test('put the caret behind the text before it', () {
      const text = 'Hollow Peak';
      double at(int index) => fonts.caretX(text, 20, _regular, index);
      expect(at(0), 0);
      expect(at(6), closeTo(fonts.width('Hollow', 20, _regular), 0.5));
      expect(at(text.length), closeTo(fonts.width(text, 20, _regular), 0.01));
      expect(fonts.caretX('', 20, _regular, 0), 0);
    });

    test(
      'the caret in an Arabic text stands to the left of the text before it',
      () {
        const text = 'مرحبا';
        final whole = fonts.width(text, 20, _regular);
        expect(whole, greaterThan(0));
        expect(
          fonts.caretX(text, 20, _regular, 0),
          closeTo(0, 0.01),
          reason: 'the line starts at the right',
        );
        expect(
          fonts.caretX(text, 20, _regular, text.length),
          closeTo(-whole, 0.01),
          reason: 'and ends at the left',
        );
        for (var i = 1; i <= text.length; i++) {
          expect(
            fonts.caretX(text, 20, _regular, i),
            lessThan(fonts.caretX(text, 20, _regular, i - 1)),
          );
        }
      },
    );

    test('the caret in mixed text goes by the character before it', () {
      // Shown as "abc " and then the Hebrew word from right to left.
      const text = 'abc שלום';
      final latin = fonts.width('abc ', 20, _regular);
      final whole = fonts.width(text, 20, _regular);
      double at(int index) => fonts.caretX(text, 20, _regular, index);
      expect(at(4), closeTo(latin, 0.5));
      expect(
        at(5),
        inExclusiveRange(latin, whole),
        reason: 'left of the first letter, which is the last one shown',
      );
      expect(at(8), closeTo(latin, 0.5), reason: 'left of the last letter');
      // A text that starts in Hebrew runs from the right, Latin words too.
      const other = 'שלום abc';
      expect(fonts.caretX(other, 20, _regular, 0), closeTo(0, 0.01));
      expect(
        fonts.caretX(other, 20, _regular, 8),
        closeTo(-fonts.width('שלום ', 20, _regular), 0.5),
      );
    });

    test('the caret in mixed text goes by the direction of its line', () {
      const text = 'abc אבג';
      final latin = fonts.width('abc', 20, _regular);
      final whole = fonts.width(text, 20, _regular);
      double at(int index, TextDirection direction) =>
          fonts.caretX(text, 20, _regular, index, direction: direction);
      expect(at(0, TextDirection.ltr), closeTo(0, 0.01));
      expect(at(3, TextDirection.ltr), closeTo(latin, 0.5));
      // Shown as the Hebrew word and then "abc" at the right end.
      expect(at(0, TextDirection.rtl), closeTo(-latin, 0.5));
      expect(at(3, TextDirection.rtl), closeTo(0, 0.01));
      expect(at(7, TextDirection.rtl), closeTo(-whole, 0.5));
    });

    test('the caret goes past the spaces at the end of a line', () {
      const rtl = TextDirection.rtl;
      double width(String text) => fonts.width(text, 20, _regular);
      for (final (text, direction, places) in [
        ('abc ', null, [0.0, width('abc'), width('abc ')]),
        ('שלום ', null, [0.0, -width('שלום'), -width('שלום ')]),
        ('שלום  ', null, [0.0, -width('שלום'), -width('שלום  ')]),
        // English still reads from the left, and the space is left of it.
        ('abc ', rtl, [-width('abc'), 0.0, -width('abc ')]),
        ('  ', rtl, [0.0, 0.0, -width('  ')]),
      ]) {
        final word = text.trimRight().length;
        for (final (i, index) in [0, word, text.length].indexed) {
          expect(
            fonts.caretX(text, 20, _regular, index, direction: direction),
            closeTo(places[i], 0.01),
            reason: '$index in "$text"',
          );
        }
      }
    });

    test('the caret stays right while several lines take turns', () {
      for (var round = 0; round < 2; round++) {
        for (final text in ['Hollow Peak', 'Whiteout', 'Hollow\nPeak']) {
          for (final weight in [_regular, FontWeight.w700]) {
            expect(
              fonts.caretX(text, 20, weight, text.length),
              closeTo(fonts.width(text, 20, weight), 0.01),
            );
          }
        }
        double start(TextDirection? direction) =>
            fonts.caretX('abc אבג', 20, _regular, 0, direction: direction);
        expect(start(null), closeTo(0, 0.01));
        expect(start(TextDirection.rtl), lessThan(-10));
        expect(start(TextDirection.ltr), closeTo(0, 0.01));
      }
    });

    test('all places of a long line are read from one layout', () {
      // An arrow key and a click ask for each. Laid out again for every place, a
      // line would take as long as 200 lines do. It takes about a tenth of that.
      String line(int i) => '$i ${'Hollow Peak ' * 17}'.substring(0, 200);
      Duration fastest(int Function(int attempt, int place) number) {
        var best = const Duration(days: 1);
        for (var attempt = 0; attempt < 7; attempt++) {
          final watch = Stopwatch()..start();
          for (var place = 0; place < 200; place++) {
            fonts.caretX(line(number(attempt, place)), 20, _regular, place);
          }
          if (watch.elapsed < best) best = watch.elapsed;
        }
        return best;
      }

      final others = fastest((attempt, place) => 1000 + attempt * 200 + place);
      final one = fastest((attempt, place) => attempt);
      expect(one * 2, lessThan(others));
    });

    test('the caret goes past letters that are one to the text engine', () {
      // Khmer: the engine takes the second and the third character for one.
      const text = 'aខ្មែរ';
      double at(int index) => fonts.caretX(text, 20, _regular, index);
      double width(int end) =>
          fonts.width(text.substring(0, end), 20, _regular);
      expect(at(1), closeTo(width(1), 0.01));
      expect(at(3), closeTo(width(1), 0.01), reason: 'not between them');
      expect(at(5), closeTo(width(5), 0.01));
      expect(at(6), closeTo(width(6), 0.01));
      expect(fonts.caretX('ខ្មែ', 20, _regular, 2), 0);
    });

    test('the caret never stands inside a character', () {
      const text = 'a👨‍👩‍👧b';
      final before = fonts.caretX(text, 20, _regular, 1);
      final behind = fonts.caretX(text, 20, _regular, text.length - 1);
      expect(behind, greaterThan(before));
      for (var i = 1; i < text.length - 1; i++) {
        expect(fonts.caretX(text, 20, _regular, i), before);
      }
      expect(
        fonts.caretX(text, 20, _regular, 99),
        fonts.caretX(text, 20, _regular, text.length),
      );
    });
  });

  test(
    'the fake counts half the size for a character, whatever it is made of',
    () {
      const fake = FakeOsdTextMeasurer();
      expect(fake.width('ab', 20, _regular), 20);
      expect(fake.width('👨‍👩‍👧e\u0301', 20, FontWeight.w700), 20);
      expect(fake.caretX('abc', 20, _regular, 1), 10);
      const hebrew = FakeOsdTextMeasurer(rightToLeft: true);
      expect(hebrew.width('abc', 20, _regular), 30);
      expect(hebrew.caretX('abc', 20, _regular, 1), -10);
      for (final (measure, direction, x) in [
        (fake, TextDirection.ltr, 10),
        (fake, TextDirection.rtl, -20),
        (hebrew, TextDirection.ltr, 20),
        (hebrew, TextDirection.rtl, -10),
      ]) {
        expect(measure.caretX('abc', 20, _regular, 1, direction: direction), x);
      }
    },
  );

  group('the width of a text', () {
    const fake = FakeOsdTextMeasurer();
    OsdText text(
      String text, {
      List<OsdSpan> more = const [],
      double? width,
      int maxLines = 1,
      double size = 20,
      FontWeight weight = _regular,
      double letterSpacing = 0,
      bool equalDigits = false,
      TextDirection? direction,
    }) => OsdText(
      text,
      more: more,
      direction: direction,
      at: Offset.zero,
      width: width,
      maxLines: maxLines,
      size: size,
      weight: weight,
      color: _white,
      letterSpacing: letterSpacing,
      equalDigits: equalDigits,
    );

    test('counts its spans and its letter spacing', () {
      expect(widthOf(text('Hollow'), fake), 60);
      expect(
        widthOf(text('Hollow', more: const [OsdSpan(' · S1')]), fake),
        110,
      );
      expect(widthOf(text('LIVE', letterSpacing: 2), fake), 48);
      expect(widthOf(text(''), fake), 0);
    });

    test('is that of what shows', () {
      expect(widthOf(text('one\r\ntwo\u0000'), fake), 70);
      expect(widthOf(text('Hollow   '), fake), 60);
    });

    test('is that of its widest line', () {
      const long = 'the quick brown fox jumps over';
      expect(widthOf(text('one\nthree\nto', maxLines: 9), fake), 50);
      expect(widthOf(text(long, width: 95, maxLines: 9), fake), 90);
      expect(widthOf(text(long, width: 86), fake), 80, reason: 'the qui…');
    });

    group('in the bundled fonts', () {
      late OsdTextMeasurer fonts;
      setUpAll(() async => fonts = await OsdTextMeasurer.load());
      const weights = [
        FontWeight.w400,
        FontWeight.w500,
        FontWeight.w600,
        FontWeight.w700,
      ];

      test('is enough for a box that never cuts it', () {
        for (final label in ['4K', '720p', 'Skip Intro', 'To. AVATAR 7/4']) {
          for (final weight in weights) {
            for (final size in [11.0, 13.0, 16.5]) {
              for (final (spacing, equalDigits) in [
                (0.0, false),
                (0.66, false),
                (0.0, true),
                (0.66, true),
              ]) {
                OsdText inside(double? width) => text(
                  label,
                  more: const [OsdSpan(' · S1', weight: FontWeight.w400)],
                  width: width,
                  size: size,
                  weight: weight,
                  letterSpacing: spacing,
                  equalDigits: equalDigits,
                );
                final pill = widthOf(inside(null), fonts) + 32;
                final [line] = linesOf(inside(pill - 32), fonts);
                expect(line.map((run) => run.text), [label, ' · S1']);
              }
            }
          }
        }
      });

      test('as a box leaves the lines of a long text as they are', () {
        const long = 'the quick brown fox jumps over 4K and 1080p';
        for (var width = 20.0; width < 300; width += 7) {
          for (final maxLines in [1, 2, 9]) {
            OsdText inside(double width) =>
                text(long, width: width, maxLines: maxLines);
            final box = widthOf(inside(width), fonts);
            expect(box, lessThan(width + 0.02));
            expect(
              linesOf(inside(box), fonts),
              linesOf(inside(width), fonts),
              reason: '$maxLines lines in $width',
            );
          }
        }
      });

      test('goes by the direction of all its lines', () {
        const rtl = TextDirection.rtl;
        double width(String text) =>
            fonts.width(text, 20, _regular, direction: rtl);
        expect(
          widthOf(text('(abc)', direction: rtl), fonts),
          closeTo(width('(abc)'), 1e-9),
        );
        expect(
          widthOf(text('שלום ', more: const [OsdSpan('(abc)')]), fonts),
          closeTo(width('שלום ') + width('(abc)'), 1e-9),
          reason: 'its first letter is Hebrew',
        );
      });

      test('is the same at every time of a clock with equal digits', () {
        for (final weight in weights) {
          double clock(String time, {bool equalDigits = true}) => widthOf(
            text(
              time,
              more: const [OsdSpan(' / 52:10')],
              weight: weight,
              equalDigits: equalDigits,
            ),
            fonts,
          );
          final width = clock('00:00');
          for (final time in ['31:08', '11:11', '47:44', '29:59']) {
            expect(clock(time), closeTo(width, 1e-9), reason: '$time $weight');
          }
          expect(
            clock('11:11', equalDigits: false),
            lessThan(clock('00:00', equalDigits: false) - 5),
          );
        }
      });

      test('of equal digits changes no letter', () {
        double width(String shown) =>
            widthOf(text(shown, size: 1000, equalDigits: true), fonts);
        const letters = 'AVATAR To.';
        final alone = fonts.width(letters, 1000, _regular);
        expect(width(letters), alone);
        expect(width('74'), closeTo(1200, 1e-6), reason: 'and none is kerned');
        expect(width('${letters}7$letters'), closeTo(2 * alone + 600, 1e-6));
      });

      // mpv has them from fonts of their own.
      test('of equal digits is what Flutter gives them, and so are they '
          'themselves', () async {
        const all = '0123456789%+<=>\u00D7\u00F7\u2030\u2212';
        Future<(double, List<int>)> drawn(
          String file,
          FontWeight weight, {
          List<ui.FontFeature>? features,
        }) async {
          final font = await rootBundle.load(
            'packages/sky_player_mpv/assets/osd_fonts/$file',
          );
          await ui.loadFontFromList(
            Uint8List.sublistView(font),
            fontFamily: 'test/$file',
          );
          final builder =
              ui.ParagraphBuilder(
                  ui.ParagraphStyle(
                    fontFamily: 'test/$file',
                    fontSize: 40,
                    fontWeight: weight,
                  ),
                )
                ..pushStyle(ui.TextStyle(fontFeatures: features, color: _white))
                ..addText(all);
          final paragraph = builder.build()
            ..layout(const ui.ParagraphConstraints(width: double.infinity));
          final recorder = ui.PictureRecorder();
          // At a slant, since Linux fits upright letters to the pixels, by
          // rules each font file has of its own.
          ui.Canvas(recorder)
            ..rotate(0.1)
            ..drawParagraph(paragraph, Offset.zero);
          final image = await recorder.endRecording().toImage(500, 120);
          final bytes = await image.toByteData();
          return (paragraph.maxIntrinsicWidth, bytes!.buffer.asUint8List());
        }

        for (final face in AssFace.values) {
          final (width, picture) = await drawn(
            face.file,
            face.weight,
            features: const [ui.FontFeature.tabularFigures()],
          );
          expect(width, closeTo(all.length * equalFigure * 40, 0.01));
          expect(picture.any((byte) => byte > 0), isTrue);
          final (own, ownPicture) = await drawn(
            face.file.replaceFirst('Sans-', 'SansFigures-'),
            face.weight,
          );
          expect(own, closeTo(width, 0.01));
          expect(ownPicture, picture, reason: '${face.weight}');
          expect(equalFigures.stringMatch(all), all);
        }
      });
    });
  });

  group('the lines of a text', () {
    OsdText text(
      String text, {
      double? width,
      int maxLines = 1,
      List<OsdSpan> more = const [],
      double letterSpacing = 0,
      bool equalDigits = false,
    }) => OsdText(
      text,
      at: Offset.zero,
      size: 20,
      color: _white,
      width: width,
      maxLines: maxLines,
      more: more,
      letterSpacing: letterSpacing,
      equalDigits: equalDigits,
    );

    List<String> lines(
      OsdText text, [
      OsdTextMeasurer measure = const FakeOsdTextMeasurer(),
    ]) => [
      for (final line in linesOf(text, measure))
        line.map((run) => run.text).join('|'),
    ];

    test('a text that has room stays as it is', () {
      expect(lines(text('Hollow Peak')), ['Hollow Peak']);
      expect(lines(text('Hollow Peak', width: 110)), ['Hollow Peak']);
      expect(lines(text('', width: 110)), isEmpty);
    });

    test('a long text ends in an ellipsis and never cuts a character', () {
      expect(lines(text('Hollow Peak', width: 109)), ['Hollow Pe…']);
      const family = '👨‍👩‍👧';
      const flag = '🇮🇳';
      const accent = 'e\u0301';
      expect(lines(text('$family$flag${accent}ab', width: 40)), [
        '$family$flag$accent…',
      ]);
      expect(lines(text('$family$flag${accent}ab', width: 30)), [
        '$family$flag…',
      ]);
      expect(lines(text('क्षितिज', width: 20)), ['क्षि…']);
      final apart = linesOf(text('a${family}b', width: 60), _CodeUnits());
      expect(apart.single.single.text, 'a…', reason: 'a part of it had room');
    });

    test('no space stays before the ellipsis', () {
      expect(lines(text('Hollow Peak', width: 80)), ['Hollow…']);
    });

    test('spaces at the end cut nothing', () {
      expect(lines(text('Hollow   ', width: 60)), ['Hollow']);
    });

    test('where nothing has room the ellipsis stands alone', () {
      expect(lines(text('Hollow', width: 5)), ['…']);
    });

    test('without a width at all there is no line', () {
      for (final width in [0.0, -0.001, -20.0, double.nan]) {
        expect(lines(text('Hollow', width: width)), isEmpty);
        expect(lines(text('Hollow Peak', width: width, maxLines: 3)), isEmpty);
      }
    });

    test('a width that is off by a rounding error cuts nothing', () {
      expect(lines(text('Hollow Peak', width: 110 - 1e-9)), ['Hollow Peak']);
      expect(lines(text('Hollow Peak', width: 109.9)), ['Hollow Pe…']);
    });

    test('words go on the next line, and the last line is cut', () {
      const long = 'the quick brown fox jumps over';
      expect(lines(text(long, width: 100, maxLines: 9)), [
        'the quick',
        'brown fox',
        'jumps over',
      ]);
      expect(lines(text(long, width: 100, maxLines: 2)), [
        'the quick',
        'brown fox…',
      ]);
      expect(lines(text(long, width: 90, maxLines: 9)), [
        'the quick',
        'brown fox',
        'jumps',
        'over',
      ]);
      expect(lines(text('a well-known', width: 90, maxLines: 2)), [
        'a well-',
        'known',
      ]);
    });

    test('no line starts with a mark that closes a quotation', () {
      expect(
        lines(text('under Settings › Accounts', width: 140, maxLines: 9)),
        ['under', 'Settings ›', 'Accounts'],
      );
      expect(
        lines(text('the › Accounts', width: 40, maxLines: 9)).first,
        'the',
      );
      expect(lines(text('he said ›so', width: 80, maxLines: 9)), [
        'he said',
        '›so',
      ], reason: 'there it opens one');
    });

    test('a word longer than a line breaks anywhere', () {
      expect(lines(text('Hollow.Peak.S01E03.2160p', width: 100, maxLines: 3)), [
        'Hollow.Pea',
        'k.S01E03.2',
        '160p',
      ]);
      expect(lines(text('ab', width: 5, maxLines: 3)), ['a', 'b']);
    });

    test(
      'a word breaks where the text says that it may, and nothing of that is '
      'drawn',
      () {
        const name = 'Hollow.\u200BPeak.\u200BS01E03.\u200B2160p';
        expect(lines(text(name, width: 130, maxLines: 3)), [
          'Hollow.Peak.',
          'S01E03.2160p',
        ]);
        expect(lines(text(name, width: 400)), ['Hollow.Peak.S01E03.2160p']);
        expect(lines(text(name, width: 130)), ['Hollow.Peak.…']);
      },
    );

    test('Chinese and Japanese break between any two characters', () {
      expect(lines(text('ab 日本語の字幕', width: 60, maxLines: 3)), [
        'ab 日本語',
        'の字幕',
      ]);
      expect(lines(text('ab cd日本語', width: 50, maxLines: 3)), [
        'ab cd',
        '日本語',
      ], reason: 'and before the first');
    });

    test(
      'a line break starts a line, or is a space where only one line shows',
      () {
        expect(lines(text('one\r\ntwo\n\nfour', maxLines: 9)), [
          'one',
          'two',
          '',
          'four',
        ]);
        expect(lines(text('one\ntwo')), ['one two']);
        expect(lines(text('one\ntwo\nthree', width: 200, maxLines: 2)), [
          'one',
          'two…',
        ]);
        expect(lines(text('one\ntwo\nthree', maxLines: 2)), ['one', 'two…']);
      },
    );

    test('spans keep their looks, and the cut falls where the room ends', () {
      final title = text(
        'Hollow ',
        more: const [
          OsdSpan('· S1', color: _grey, weight: FontWeight.w600),
          OsdSpan(' · x'),
        ],
        width: 120,
      );
      expect(linesOf(title, const FakeOsdTextMeasurer()), [
        [
          (text: 'Hollow ', color: _white, weight: _regular, italic: false),
          (text: '· S1…', color: _grey, weight: FontWeight.w600, italic: false),
        ],
      ]);
      expect(lines(text('Hollow ', more: const [OsdSpan('· S1')], width: 70)), [
        'Hollow…',
      ]);
    });

    test('the ellipsis takes the look of the text it stands for', () {
      final two = text(
        'one\n',
        more: const [OsdSpan('two\nthree', color: _grey)],
        maxLines: 2,
        width: 5,
      );
      expect(linesOf(two, const FakeOsdTextMeasurer()).last.single, (
        text: '…',
        color: _white,
        weight: _regular,
        italic: false,
      ), reason: 'one breaks after its first character');
      final second = text(
        'a\n',
        more: const [OsdSpan('two', color: _grey)],
        maxLines: 2,
        width: 10,
      );
      expect(
        linesOf(second, const FakeOsdTextMeasurer()).last.single.color,
        _grey,
      );
    });

    test('letter spacing takes room', () {
      expect(lines(text('abcd', width: 48, letterSpacing: 2)), ['abcd']);
      expect(lines(text('abcd', width: 47, letterSpacing: 2)), ['ab…']);
    });

    test('equal digits take their own room', () {
      // 11 is 8 pixels wide, or 24 with those.
      final measure = _NarrowOne();
      expect(lines(text('a11', width: 18), measure), ['a11']);
      expect(lines(text('a11', width: 33, equalDigits: true), measure), [
        'a1…',
      ]);
      expect(lines(text('a11', width: 34, equalDigits: true), measure), [
        'a11',
      ]);
    });

    test(
      'a very long text is measured whole once, then only where it is cut',
      () {
        final measure = _Counting();
        final long = 'word ' * 2000;
        expect(
          linesOf(text(long, width: 300, maxLines: 2), measure),
          hasLength(2),
        );
        expect(
          measure.asked.where((t) => t.length > 200),
          hasLength(lessThan(3)),
        );
        expect(measure.asked.length, lessThan(24));
      },
    );
  });
}
