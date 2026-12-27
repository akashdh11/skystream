import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd/ass.dart';

import 'drawing.dart';

void main() {
  group('colours and numbers', () {
    test('ARGB maps to ASS colour and alpha', () {
      expect(assColor(const Color(0xFF102030)), r'\1c&H302010&\1a&H00&');
      expect(assColor(const Color(0xAE102030)), r'\1c&H302010&\1a&H51&');
      expect(assColor(const Color(0x00FFFFFF)), r'\1c&HFFFFFF&\1a&HFF&');
    });

    test('an opacity multiplies the alpha', () {
      expect(assColor(const Color(0xFF000000), 0.5), r'\1c&H000000&\1a&H7F&');
      expect(assColor(const Color(0x80000000), 0.5), r'\1c&H000000&\1a&HBF&');
    });

    test('a number has two decimals at most and never an exponent', () {
      expect(assNumber(12), '12');
      expect(assNumber(12.5), '12.5');
      expect(assNumber(12.346), '12.35');
      expect(assNumber(12.041), '12.04');
      expect(assNumber(-0.5), '-0.5');
      expect(assNumber(-3.25), '-3.25');
      expect(assNumber(-0.001), '0');
      expect(assNumber(1e-9), '0');
      expect(assNumber(1e21), '1000000');
      expect(assNumber(double.negativeInfinity), '-1000000');
      expect(assNumber(double.nan), '0');
    });
  });

  group('text', () {
    test('braces, backslashes and line breaks show as text', () {
      expect(escapeAss('Hollow Peak'), 'Hollow Peak');
      expect(escapeAss(r'{\pos(0,0)}'), '\\{\\\u2060pos(0,0)}');
      expect(
        escapeAss(r'C:\new\Now\h\{a}'),
        'C:\\\u2060new\\\u2060Now\\\u2060h\\\u2060\\{a}',
      );
      expect(escapeAss('one\ntwo'), r'one\Ntwo');
    });

    test('every kind of line break is one break, and none starts an event', () {
      for (final line in [
        '\n',
        '\r',
        '\r\n',
        '\v',
        '\f',
        '\u0085',
        '\u2028',
        '\u2029',
      ]) {
        expect(
          escapeAss('a${line}b'),
          r'a\Nb',
          reason: line.codeUnits.toString(),
        );
      }
      expect(escapeAss('a\n\r\nb'), r'a\N\Nb');
    });

    test(
      'a character that ends the text early or shows nothing is left out',
      () {
        expect(escapeAss('a\u0000b\u001Bc\u007Fd\u009Be'), 'abcde');
        expect(escapeAss('a\tb'), 'a b');
        expect(escapeAss('a\uD83Db'), 'ab', reason: 'half a pair');
        expect(escapeAss('a\uDE00b'), 'ab', reason: 'the other half');
        expect(
          escapeAss('\u{1F600}{'),
          '\u{1F600}\\{',
          reason: 'a whole pair stays',
        );
      },
    );

    test('its first letter says which way it runs', () {
      for (final text in [
        'שלום',
        'مرحبا',
        'ܫܠܡܐ',
        'ދިވެހި',
        '𞤀𞤣𞤤𞤢𞤥',
        'ﷺ',
        '«12. שלום» abc',
      ]) {
        expect(directionOf(text), TextDirection.rtl, reason: text);
      }
      for (final text in [
        'Hollow',
        'Привет',
        'नमस्ते',
        '日本',
        '4K שלום',
        '31:08 / 52:10',
        '٣١',
        '',
      ]) {
        expect(directionOf(text), TextDirection.ltr, reason: text);
      }
    });

    test('a space at the start of a line stays', () {
      expect(escapeAss('  a  b'), r'\h a  b');
      expect(escapeAss('\ta'), r'\ha');
      expect(escapeAss('a\n b'), r'a\N\hb');
    });
  });

  group('fonts', () {
    test('the font size uses the cell factor', () {
      expect(assTextFont(100, FontWeight.w400), endsWith(r'\fs133.6'));
      expect(assTextFont(13, FontWeight.w400), endsWith(r'\fs17.37'));
      expect(assIconFont(20), r'\fnMaterial Icons\b0\fs20');
    });

    test('a strut is as high as the cell and has no line to show', () {
      expect(assTextFont(20, FontWeight.w400), endsWith(r'\fs26.72'));
      expect(assStrut(20), 'm 0 0 0 26.72');
    });

    test('each weight maps to its family and bold flag', () {
      expect(
        assTextFont(10, FontWeight.w400),
        r'\fnInstrument Sans\b400\fs13.36',
      );
      expect(
        assTextFont(10, FontWeight.w500),
        r'\fnInstrument Sans Medium\b500\fs13.36',
      );
      expect(
        assTextFont(10, FontWeight.w600),
        r'\fnInstrument Sans SemiBold\b600\fs13.36',
      );
      expect(
        assTextFont(10, FontWeight.w700),
        r'\fnInstrument Sans\b700\fs13.36',
      );
    });

    test('a font of the system goes by its name, and by its own cell', () {
      expect(
        assTextFont(20, FontWeight.w700, 'Times New Roman'),
        r'\fnTimes New Roman\b700\fs22.3',
      );
      expect(
        assFace(FontWeight.w400, 'a}{\\b900\n'),
        r'\fnab900\b400',
        reason: 'nothing in a name is a tag',
      );
    });

    test('a weight that is not bundled goes to the nearest', () {
      expect(AssFace.of(FontWeight.w100), AssFace.regular);
      expect(AssFace.of(FontWeight.w300), AssFace.regular);
      expect(AssFace.of(FontWeight.w900), AssFace.bold);
      expect(AssFace.of(const FontWeight(540)), AssFace.medium);
      expect(AssFace.of(const FontWeight(560)), AssFace.semiBold);
    });
  });

  group('drawings', () {
    const box = Size(100, 40);

    test('a box is four points', () {
      expect(assBox(box), 'm 0 0 l 100 0 100 40 0 40');
    });

    test('a rounded box is one drawing with four curves', () {
      expect(
        assBox(box, const BorderRadius.all(Radius.circular(10))),
        'm 10 0 l 90 0 b 95.52 0 100 4.48 100 10 l 100 30 '
        'b 100 35.52 95.52 40 90 40 l 10 40 b 4.48 40 0 35.52 0 30 '
        'l 0 10 b 0 4.48 4.48 0 10 0',
      );
    });

    test('each corner has a radius of its own', () {
      final drawing = assBox(
        box,
        const BorderRadius.horizontal(left: Radius.circular(20)),
      );
      expect(curvesIn(drawing), 2);
      final path = pathOf(drawing);
      expect(path.contains(const Offset(2, 2)), isFalse);
      expect(path.contains(const Offset(2, 38)), isFalse);
      expect(path.contains(const Offset(98, 2)), isTrue);
      expect(path.contains(const Offset(98, 38)), isTrue);
    });

    test('a radius larger than the box makes a pill', () {
      final drawing = assBox(box, const BorderRadius.all(Radius.circular(999)));
      expect(drawing, assBox(box, const BorderRadius.all(Radius.circular(20))));
      expect(pathOf(drawing).getBounds(), Offset.zero & box);
    });

    test('an outline lies inside the edge and leaves the middle open', () {
      expect(
        assFrame(box, 2),
        'm 0 0 l 100 0 100 40 0 40 m 98 2 l 2 2 2 38 98 38',
      );
      final path = pathOf(
        assFrame(box, 2, const BorderRadius.all(Radius.circular(10))),
      );
      expect(path.getBounds(), Offset.zero & box);
      expect(path.contains(const Offset(1, 20)), isTrue);
      expect(path.contains(const Offset(3, 20)), isFalse);
      expect(path.contains(const Offset(50, 1)), isTrue);
      expect(path.contains(const Offset(50, 20)), isFalse);
      expect(
        path.contains(const Offset(1, 1)),
        isFalse,
        reason: 'outside the round corner',
      );
      expect(
        path.contains(const Offset(3.7, 3.7)),
        isTrue,
        reason: 'on the round corner',
      );
      expect(
        path.contains(const Offset(5, 5)),
        isFalse,
        reason: 'inside the round corner',
      );
    });

    test('an outline as wide as the box fills it', () {
      expect(assFrame(box, 20), assBox(box));
    });

    group('an arc', () {
      // On a circle 100 wide with a line of 10: its middle runs 45 from the
      // centre.
      Offset at(double turn, [double radius = 45]) =>
          const Offset(50, 50) +
          Offset.fromDirection((turn - 0.25) * 2 * math.pi, radius);

      test('of a whole turn is a ring', () {
        final drawing = assArc(100, 10, 0, 1);
        expect(curvesIn(drawing), 8);
        final path = pathOf(drawing);
        expect(path.getBounds(), const Rect.fromLTWH(0, 0, 100, 100));
        for (var i = 0; i < 16; i++) {
          expect(path.contains(at(i / 16)), isTrue);
          expect(path.contains(at(i / 16, 38)), isFalse);
          expect(path.contains(at(i / 16, 52)), isFalse);
        }
        expect(
          assArc(100, 10, 0.3, 4),
          drawing,
          reason: 'more than a turn is a turn',
        );
      });

      test('starts at the top and runs clockwise', () {
        final path = pathOf(assArc(100, 10, 0, 0.25));
        expect(path.contains(at(0.01)), isTrue);
        expect(path.contains(at(0.125)), isTrue);
        expect(path.contains(at(0.24)), isTrue);
        expect(path.contains(at(0.125, 38)), isFalse);
        expect(path.contains(at(0.5)), isFalse);
        expect(path.contains(at(0.75)), isFalse);
      });

      test('has round ends', () {
        // An end reaches half the line's width, 5, past the arc's own end.
        final path = pathOf(assArc(100, 10, 0, 0.25));
        const past = 4.5 / 45 / (2 * math.pi);
        expect(path.contains(at(-past)), isTrue);
        expect(path.contains(at(0.25 + past)), isTrue);
        expect(
          path.contains(at(-past, 49)),
          isFalse,
          reason: 'round, not square',
        );
        expect(
          path.contains(at(0.25 + past, 41)),
          isFalse,
          reason: 'round, not square',
        );
        expect(path.contains(at(0.25 + 2 * past)), isFalse);
      });

      test('may start anywhere and run past the top', () {
        final path = pathOf(assArc(100, 10, 0.9, 0.7));
        expect(path.contains(at(0.95)), isTrue);
        expect(path.contains(at(0)), isTrue);
        expect(path.contains(at(0.55)), isTrue);
        expect(path.contains(at(0.75)), isFalse);
      });
    });

    group('of lines', () {
      const corner = [Offset(10, 50), Offset(10, 10), Offset(50, 10)];
      const square = [
        Offset(10, 10),
        Offset(50, 10),
        Offset(50, 50),
        Offset(10, 50),
        Offset(10, 10),
      ];

      test('is as wide as they are, with sharp corners', () {
        final path = pathOf(assLines([corner], 4));
        expect(path.getBounds(), const Rect.fromLTRB(8, 8, 50, 50));
        for (final on in const [Offset(8.1, 8.1), Offset(11.9, 30)]) {
          expect(path.contains(on), isTrue, reason: '$on');
        }
        for (final off in const [Offset(12.1, 12.1), Offset(30, 30)]) {
          expect(path.contains(off), isFalse, reason: '$off');
        }
        expect(
          pathOf(assLines([corner.reversed.toList()], 4)).getBounds(),
          path.getBounds(),
        );
      });

      test('leaves nothing out where two cross', () {
        final path = pathOf(
          assLines(const [
            [Offset(0, 0), Offset(40, 40)],
            [Offset(0, 40), Offset(40, 0)],
          ], 2),
        );
        expect(path.contains(const Offset(20, 20)), isTrue);
        expect(path.contains(const Offset(20, 10)), isFalse);
      });

      test('closes one that ends where it began, and may fill it', () {
        for (final way in [square, square.reversed.toList()]) {
          final frame = pathOf(assLines([way], 4));
          expect(frame.getBounds(), const Rect.fromLTRB(8, 8, 52, 52));
          expect(frame.contains(const Offset(8.1, 8.1)), isTrue);
          expect(frame.contains(const Offset(30, 30)), isFalse);
          final filled = pathOf(
            assLines(
              [
                way,
                const [Offset(30, 40), Offset(30, 60)],
              ],
              4,
              isFilled: true,
            ),
          );
          expect(filled.contains(const Offset(30, 30)), isTrue);
          expect(filled.contains(const Offset(30, 48)), isTrue);
          expect(filled.contains(const Offset(30, 59)), isTrue);
        }
      });

      test('has nothing of a single point, nor of one twice', () {
        expect(assLines(const [], 2), isEmpty);
        expect(
          assLines(const [
            [Offset(5, 5)],
          ], 2),
          isEmpty,
        );
        final path = pathOf(
          assLines(const [
            [Offset(0, 5), Offset(5, 5), Offset(5, 5), Offset(9, 5)],
          ], 2),
        );
        expect(path.getBounds(), const Rect.fromLTRB(0, 4, 9, 6));
      });
    });
  });

  group('an event', () {
    test('resets what the style of the screen may set', () {
      expect(
        assEvent(10, 20.5, r'\p1', 'm 0 0'),
        r'{\an7\pos(10,20.5)\q2\bord0\shad0\blur0\p1}m 0 0',
      );
    });

    test('can hang from another corner, behind a clip', () {
      expect(
        assEvent(
          10,
          20,
          '',
          'x',
          anchor: 9,
          clip: const Rect.fromLTRB(1, 2, 30, 40),
        ),
        r'{\an9\pos(10,20)\q2\bord0\shad0\blur0\clip(1,2,30,40)}x',
      );
    });
  });
}
