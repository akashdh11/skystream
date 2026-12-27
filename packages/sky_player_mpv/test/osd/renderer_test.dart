import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd/renderer.dart';
import 'package:sky_player_mpv/src/osd/scene.dart';
import 'package:sky_player_mpv/src/osd/text_measurer.dart';

const _white = Color(0xFFFFFFFF);
const _black = Color(0xFF000000);
const _amber = Color(0xFFFFC107);

// `_pause` and `_check`.
const _pause = IconData(0xe47c);
const _check = IconData(0xe156);

/// What every line of text starts with, by the way it runs.
const _ltr = '\u200E';
const _rtl = '\u200F';

/// What every event starts with.
String _at(String x, String y, {int anchor = 7}) =>
    '{\\an$anchor\\pos($x,$y)\\q2\\bord0\\shad0\\blur0';

/// The events of [parts], drawn with 10 pixels a character at size 20.
List<String> _render(
  List<OsdPart> parts, [
  OsdTextMeasurer measure = const FakeOsdTextMeasurer(),
]) {
  final text = renderScene(OsdScene(parts), measure);
  return text.isEmpty ? const [] : text.split('\n');
}

/// Where an event is.
({double x, double y}) _place(String event) {
  final at = RegExp(r'\\pos\((-?[\d.]+),(-?[\d.]+)\)').firstMatch(event)!;
  return (x: double.parse(at[1]!), y: double.parse(at[2]!));
}

/// Its clip, when it has one.
List<int>? _clip(String event) =>
    RegExp(r'\\clip\((.*?)\)')
        .firstMatch(event)?[1]!
        .split(',')
        .map(int.parse)
        .toList();

String _alpha(String event) => RegExp(r'\\1a&H(..)&').firstMatch(event)![1]!;

class _Counting extends FakeOsdTextMeasurer {
  int asked = 0;

  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) {
    asked++;
    return super.width(text, size, weight);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const box = Rect.fromLTWH(10, 20, 100, 40);

  test('a mirrored icon turns round its own middle', () {
    OsdIcon icon({required bool mirrored}) => OsdIcon(
      _pause,
      center: const Offset(60, 40),
      size: 20,
      color: _white,
      mirrored: mirrored,
    );
    final [plain] = _render([icon(mirrored: false)]);
    final [mirrored] = _render([
      OsdGroup([icon(mirrored: true)], offset: const Offset(100, 7)),
    ]);
    expect(plain, isNot(contains(r'\fry')));
    expect(_place(mirrored), (x: 150, y: 37));
    expect(mirrored, contains(r'\org(160,47)\fry180}'));
  });

  test('a scene renders one line per shape, in order', () {
    final text = renderScene(
      const OsdScene([
        OsdBox(
          box,
          fill: Color(0xFF232323),
          radius: BorderRadius.all(Radius.circular(4)),
        ),
        OsdIcon(
          _pause,
          center: Offset(60, 40),
          size: 20,
          color: Color(0xFFF5F5F5),
        ),
        OsdText(
          r'Hollow {Peak}',
          at: Offset(10, 60),
          size: 20,
          lineHeight: 30,
          weight: FontWeight.w600,
          color: Color(0x80ABCDEF),
        ),
      ]),
      const FakeOsdTextMeasurer(),
    );
    expect(
      text,
      r'{\an7\pos(10,20)\q2\bord0\shad0\blur0\1c&H232323&\1a&H00&\p1}'
      'm 4 0 l 96 0 b 98.21 0 100 1.79 100 4 l 100 36 '
      'b 100 38.21 98.21 40 96 40 l 4 40 b 1.79 40 0 38.21 0 36 '
      'l 0 4 b 0 1.79 1.79 0 4 0\n'
      r'{\an7\pos(50,30)\q2\bord0\shad0\blur0\fnMaterial Icons\b0\fs20'
      '\\1c&HF5F5F5&\\1a&H00&}\uE47C\n'
      r'{\an7\pos(10,55.28)\q2\bord0\shad0\blur0\fnInstrument Sans SemiBold\b600'
      r'\fs26.72\1c&HEFCDAB&\1a&H7F&\p1}m 0 0 0 26.72{\p0}'
      '${_ltr}Hollow \\{Peak}',
    );
  });

  test('an empty scene is an empty text', () {
    expect(renderScene(const OsdScene([]), const FakeOsdTextMeasurer()), '');
    expect(_render(const [OsdGroup([])]), isEmpty);
  });

  group('a box', () {
    test('draws its outline over its fill', () {
      expect(
        _render(const [
          OsdBox(
            box,
            fill: _black,
            outline: Color(0x14FFFFFF),
            outlineWidth: 2,
          ),
        ]),
        [
          '${_at('10', '20')}${r'\1c&H000000&\1a&H00&\p1}'}m 0 0 l 100 0 100 40 0 40',
          '${_at('10', '20')}${r'\1c&HFFFFFF&\1a&HEB&\p1}'}m 0 0 l 100 0 100 40 0 40 m 98 2 l 2 2 2 38 98 38',
        ],
      );
    });

    test('that shows nothing is only there for the pointer', () {
      expect(_render(const [OsdBox(box, id: 'skip')]), isEmpty);
      expect(_render(const [OsdBox(box, fill: Color(0x00FFFFFF))]), isEmpty);
      expect(_render(const [OsdBox(Rect.zero, fill: _white)]), isEmpty);
    });

    test('has no outline when that has no width', () {
      final plain = _render(const [OsdBox(box, fill: _black)]);
      for (final width in [0.0, -2.0, double.nan]) {
        expect(
          _render([
            OsdBox(box, fill: _black, outline: _white, outlineWidth: width),
          ]),
          plain,
          reason: '$width',
        );
      }
    });

    test('has square corners where a radius is no number', () {
      List<String> corners(BorderRadius radius) =>
          _render([OsdBox(box, fill: _black, outline: _white, radius: radius)]);
      final square = corners(BorderRadius.zero);
      for (final radius in [double.nan, -8.0]) {
        expect(corners(BorderRadius.circular(radius)), square);
      }
      expect(
        corners(
          const BorderRadius.only(
            topLeft: Radius.circular(8),
            topRight: Radius.circular(double.nan),
          ),
        ),
        corners(const BorderRadius.only(topLeft: Radius.circular(8))),
      );
      expect(
        corners(BorderRadius.circular(double.infinity)),
        corners(BorderRadius.circular(20)),
        reason: 'as round as can be',
      );
    });
  });

  group('a gradient', () {
    test('draws its strips', () {
      const rect = Rect.fromLTWH(10, 20, 100, 4);
      const strip = r'\p1}m 0 0 l 100 0 100 1 0 1';
      expect(
        _render(const [
          OsdGradient(rect, from: Color(0x80000000), to: Color(0x00000000)),
        ]),
        [
          '${_at('10', '20')}\\1c&H000000&\\1a&H8F&$strip',
          '${_at('10', '21')}\\1c&H000000&\\1a&HAF&$strip',
          '${_at('10', '22')}\\1c&H000000&\\1a&HCF&$strip',
          '${_at('10', '23')}\\1c&H000000&\\1a&HEF&$strip',
        ],
      );
    });

    test('runs from left to right too', () {
      const rect = Rect.fromLTWH(10, 20, 2, 40);
      const strip = r'\p1}m 0 0 l 1 0 1 40 0 40';
      expect(
        _render(const [
          OsdGradient(rect, from: _black, to: _white, axis: Axis.horizontal),
        ]),
        [
          '${_at('10', '20')}\\1c&H404040&\\1a&H00&$strip',
          '${_at('11', '20')}\\1c&HBFBFBF&\\1a&H00&$strip',
        ],
      );
    });

    test(
      'has no gap and no overlap between its strips, wherever its group stands',
      () {
        const scrim = OsdGradient(
          Rect.fromLTWH(0.3, 0.7, 1440, 240.4),
          from: Color(0x01000000),
          to: Color(0xD6000000),
        );
        final events = _render(const [
          OsdGroup([scrim], offset: Offset(0.4, 569.6)),
        ]);
        var y = 570.0;
        for (final event in events) {
          final (x: x, y: top) = _place(event);
          final [width, height] = RegExp(r'm 0 0 l (\d+) 0 \1 (\d+) 0 \2$')
              .firstMatch(event)!
              .groups([1, 2])
              .map((n) => int.parse(n!))
              .toList();
          expect((x, top, width), (1, y, 1440));
          y += height;
        }
        expect(y, 811);
        final alphas = [
          for (final event in events) int.parse(_alpha(event), radix: 16),
        ];
        for (var i = 1; i < alphas.length; i++) {
          expect(
            alphas[i - 1] - alphas[i],
            1,
            reason: 'a step is as small as it can be',
          );
        }
      },
    );

    test('draws a strip for each colour, not for each pixel', () {
      const flat = OsdGradient(
        Rect.fromLTWH(0, 0, 100, 1000),
        from: Color(0x0A000000),
        to: Color(0x00000000),
      );
      expect(_render(const [flat]), hasLength(10));
    });

    test('draws only the strips inside the clip', () {
      const scrim = OsdGradient(
        Rect.fromLTWH(0, 0, 100, 200),
        from: _black,
        to: Color(0x00000000),
      );
      final events = _render(const [
        OsdGroup([scrim], clip: Rect.fromLTWH(20, 50, 30, 3)),
      ]);
      expect(events.map((e) => (_place(e).x, _place(e).y, _clip(e))), [
        (20, 50, null),
        (20, 51, null),
        (20, 52, null),
      ]);
      expect(events.first, endsWith('m 0 0 l 30 0 30 1 0 1'));
    });
  });

  group('a group', () {
    test('fades all its children', () {
      final events = _render(const [
        OsdGroup([
          OsdBox(box, fill: _white),
          OsdText('a', at: Offset.zero, size: 20, color: Color(0x80FFFFFF)),
          OsdGroup([
            OsdIcon(_pause, center: Offset.zero, size: 20, color: _white),
          ], opacity: 0.5),
        ], opacity: 0.5),
        OsdBox(box, fill: _white),
      ]);
      expect(events.map(_alpha), ['7F', 'BF', 'BF', '00']);
      expect(
        _render(const [
          OsdGroup([OsdBox(box, fill: _white)], opacity: 0),
        ]),
        isEmpty,
      );
    });

    test('moves its children, and its clip stays', () {
      final events = _render(const [
        OsdGroup([
          OsdGroup(
            [OsdBox(box, fill: _white)],
            offset: Offset(0, -10),
            clip: Rect.fromLTWH(0, 0, 50, 50),
          ),
        ], offset: Offset(100, 200)),
      ]);
      expect(_place(events.single), (x: 110, y: 210));
      expect(_clip(events.single), [100, 200, 150, 250]);
    });

    test('ends where the groups around it end', () {
      List<int>? clipOf(Rect inner) {
        final events = _render([
          OsdGroup([
            OsdGroup(const [OsdBox(box, fill: _white)], clip: inner),
          ], clip: const Rect.fromLTRB(0, 0, 60, 50)),
        ]);
        return events.isEmpty ? null : _clip(events.single);
      }

      expect(clipOf(const Rect.fromLTRB(20, 30, 200, 200)), [20, 30, 60, 50]);
      expect(clipOf(const Rect.fromLTRB(20.4, 29.6, 40.5, 200)), [
        20,
        30,
        41,
        50,
      ]);
      expect(
        clipOf(const Rect.fromLTRB(60, 0, 200, 200)),
        isNull,
        reason: 'they only touch',
      );
    });

    test('asks for no clip where nothing is cut', () {
      final events = _render(const [
        OsdGroup([
          OsdBox(box, fill: _white),
        ], clip: Rect.fromLTWH(0, 0, 200, 200)),
        OsdGroup([OsdBox(box, fill: _white)], clip: box),
      ]);
      expect(events.map((e) => _clip(e)), [null, null]);
    });

    test('rows outside the clip are not drawn', () {
      OsdGroup row(int i) => OsdGroup(
        [
          const OsdBox(Rect.fromLTWH(0, 0, 400, 48), fill: _black),
          OsdText(
            'Episode $i, with a title',
            at: const Offset(16, 4),
            size: 15,
            lineHeight: 20,
            width: 100,
            color: _white,
          ),
          OsdText(
            'Sub $i',
            at: const Offset(16, 24),
            size: 13,
            lineHeight: 18,
            color: _white,
          ),
          const OsdIcon(
            _check,
            center: Offset(380, 24),
            size: 20,
            color: _white,
          ),
        ],
        id: 'row $i',
        offset: Offset(0, 48.0 * i),
      );
      final list = OsdGroup([
        OsdGroup([
          for (var i = 0; i < 500; i++) row(i),
        ], offset: const Offset(0, -4810)),
      ], clip: const Rect.fromLTWH(0, 0, 400, 480));
      final measure = _Counting();
      final events = _render([list], measure);
      expect(
        events.where((e) => e.contains('Sub')).map((e) => e.split('}').last),
        [for (var i = 100; i < 110; i++) '${_ltr}Sub $i'],
      );
      // Ten rows with four parts, and of the next one the top 10 pixels.
      expect(events, hasLength(10 * 4 + 2));
      expect(measure.asked, lessThan(11 * 12));
    });
  });

  group('a text', () {
    const label = OsdText(
      'Hollow Peak',
      at: Offset(100, 50),
      size: 20,
      lineHeight: 30,
      color: _white,
    );

    test('long text ends in an ellipsis and never cuts a character', () {
      final event = _render(const [
        OsdText(
          '👨‍👩‍👧🇮🇳e\u0301 and more',
          at: Offset(100, 50),
          size: 20,
          lineHeight: 30,
          width: 40,
          color: _white,
        ),
      ]).single;
      expect(
        event,
        '${_at('100', '45.28')}'
        r'\clip(98,46,142,86)\fnInstrument Sans\b400\fs26.72\1c&HFFFFFF&\1a&H00&'
        r'\p1}m 0 0 0 26.72{\p0}'
        '$_ltr👨‍👩‍👧🇮🇳e\u0301…',
      );
    });

    test('with a width never leaves it, whatever font mpv takes', () {
      final events = _render(const [
        OsdText('a', at: Offset(100, 50), size: 20, width: 80, color: _white),
        OsdText(
          'a',
          at: Offset(100, 50),
          size: 20,
          width: 80,
          color: _white,
          align: OsdAlign.center,
        ),
        OsdText(
          'a',
          at: Offset(100, 50),
          size: 20,
          width: 80,
          color: _white,
          align: OsdAlign.right,
        ),
        OsdText('a', at: Offset(100, 50), size: 20, color: _white),
      ]);
      expect(events.map((e) => _place(e).x), everyElement(100));
      expect(
        [for (final e in events) e.substring(0, 5)],
        [r'{\an7', r'{\an8', r'{\an9', r'{\an7'],
      );
      // A letter may reach a tenth of its size past its own width.
      expect(
        [for (final e in events) (_clip(e)?[0], _clip(e)?[2])],
        [(98, 182), (58, 142), (18, 102), (null, null)],
      );
    });

    test('has room for what other scripts put above and below', () {
      // Arabic letters reach 1.3 up and 0.68 down, Kannada ones 0.53.
      final event = _render(const [
        OsdText(
          'ಕನ್ನಡ',
          at: Offset(0, 50),
          size: 100,
          width: 900,
          color: _white,
        ),
      ]).single;
      final baseline = _place(event).y + 133.6;
      final [_, top, _, bottom] = _clip(event)!;
      expect(baseline - top, greaterThanOrEqualTo(130));
      expect(bottom - baseline, greaterThanOrEqualTo(68));
    });

    test('is cut by the group around it as well', () {
      final events = _render(const [
        OsdGroup([
          OsdText(
            'abc',
            at: Offset(100, 50),
            size: 20,
            lineHeight: 30,
            width: 80,
            color: _white,
          ),
          OsdText(
            'abc',
            at: Offset(100, 50),
            size: 20,
            lineHeight: 30,
            color: _white,
          ),
        ], clip: Rect.fromLTRB(110, 60, 500, 500)),
      ]);
      expect(events.map((e) => _clip(e)), [
        [110, 60, 182, 86],
        [110, 60, 500, 500],
      ]);
    });

    test('stands with its capitals in the middle of its line', () {
      // Capitals are 0.72 high, and the baseline is on a whole pixel, 1.336
      // below the event's place.
      for (final (lineHeight, baseline) in [
        (30.0, 72),
        (40.0, 77),
        (41.0, 78),
      ]) {
        final event = _render([
          OsdText(
            'H',
            at: const Offset(0, 50),
            size: 20,
            lineHeight: lineHeight,
            color: _white,
          ),
        ]).single;
        expect(_place(event).y + 26.72, closeTo(baseline, 1e-9));
      }
      final natural = _render(const [
        OsdText('H', at: Offset(0, 50), size: 20, color: _white),
      ]).single;
      expect(
        _place(natural).y + 26.72,
        closeTo(69, 1e-9),
        reason: '50 + 24.4 / 2 + 7.2',
      );
    });

    test('keeps its baseline, whatever font its letters come from', () {
      // libass hangs a line from its highest letter, and each font has another
      // height. None is higher than the cell, and so high is the strut.
      for (final text in ['Hollow', 'Привет', 'ಕನ್ನಡ', '字幕']) {
        final event = _render([
          OsdText(
            text,
            at: const Offset(0, 50),
            size: 17,
            lineHeight: 30,
            color: _white,
          ),
        ]).single;
        final parts = RegExp(
          r'\\fs([\d.]+)\\.*\\p1\}m 0 0 0 ([\d.]+)\{\\p0\}(.*)$',
        ).firstMatch(event)!;
        expect(parts[2], parts[1]);
        expect(parts[3], '$_ltr$text');
        expect(
          _place(event).y + double.parse(parts[2]!),
          closeTo(71, 0.01),
          reason: '50 + 30 / 2 + 6.12, on a whole pixel',
        );
      }
    });

    test('runs the way of its first letter on all its lines', () {
      List<String> lines(
        String text, {
        List<OsdSpan> more = const [],
        TextDirection? direction,
      }) => [
        for (final event in _render([
          OsdText(
            text,
            more: more,
            direction: direction,
            at: Offset.zero,
            size: 20,
            width: 100,
            maxLines: 3,
            color: _white,
          ),
        ]))
          event.split('{\\p0}').last,
      ];
      expect(lines('שלום עולם S01E03 1080p'), [
        '$_rtlשלום עולם',
        '${_rtl}S01E03',
        '${_rtl}1080p',
      ]);
      expect(lines('Hollow S1 שלום עולם'), [
        '${_ltr}Hollow S1',
        '$_ltrשלום עולם',
      ]);
      expect(lines('مرحبا').single, startsWith(_rtl));
      // Neither numbers nor signs have a direction.
      expect(lines('12: שלום').single, startsWith(_rtl));
      expect(lines('12:01 / 5').single, startsWith(_ltr));
      expect(
        lines('12 ', more: const [OsdSpan('שלום')]).single,
        startsWith('${_rtl}12 '),
      );
      expect(
        lines('Hollow Peak S1', direction: TextDirection.rtl),
        everyElement(startsWith(_rtl)),
      );
      expect(lines('שלום', direction: TextDirection.ltr).single, '$_ltrשלום');
    });

    test('is an event for each of its lines', () {
      final events = _render(const [
        OsdText(
          'the quick brown fox',
          at: Offset(100, 50),
          size: 20,
          lineHeight: 30,
          width: 100,
          maxLines: 2,
          align: OsdAlign.center,
          color: _white,
        ),
      ]);
      expect(events.map((e) => (_place(e).y, e.split('}').last)), [
        (45.28, '${_ltr}the quick'),
        (75.28, '${_ltr}brown fox'),
      ]);
    });

    test('changes its look inside the line', () {
      final event = _render(const [
        OsdText(
          'Hollow Peak ',
          more: [
            OsdSpan(
              '· S1 E3 {x}',
              color: Color(0xFFABABAB),
              weight: FontWeight.w400,
            ),
            OsdSpan(' end'),
          ],
          at: Offset(100, 50),
          size: 20,
          lineHeight: 30,
          weight: FontWeight.w600,
          color: _white,
        ),
      ]).single;
      expect(
        event,
        '${_at('100', '45.28')}'
        r'\fnInstrument Sans SemiBold\b600\fs26.72\1c&HFFFFFF&\1a&H00&'
        r'\p1}m 0 0 0 26.72{\p0}'
        '${_ltr}Hollow Peak '
        r'{\fnInstrument Sans\b400\1c&HABABAB&\1a&H00&}· S1 E3 \{x}'
        r'{\fnInstrument Sans SemiBold\b600\1c&HFFFFFF&\1a&H00&}\hend',
      );
    });

    test('has its outline round its letters and not round the strut', () {
      String event({required double width, double opacity = 1}) => _render([
        OsdGroup([
          OsdText(
            'Hollow Peak',
            at: const Offset(100, 50),
            size: 20,
            lineHeight: 30,
            color: _white,
            outline: const Color(0xFF102030),
            outlineWidth: width,
          ),
        ], opacity: opacity),
      ]).single;
      expect(
        event(width: 1.5),
        '${_at('100', '45.28')}'
        r'\fnInstrument Sans\b400\fs26.72\1c&HFFFFFF&\1a&H00&'
        r'\p1}m 0 0 0 26.72{\p0\bord1.5\3c&H302010&\3a&H00&}'
        '${_ltr}Hollow Peak',
      );
      expect(event(width: 1.5, opacity: 0.5), contains(r'\3a&H7F&'));
      expect(event(width: 0), isNot(contains(r'\3c')));
    });

    test('has room for its outline where it is cut', () {
      Rect cut(double outline) {
        final event = _render([
          OsdText(
            'a',
            at: const Offset(100, 50),
            size: 20,
            width: 80,
            color: _white,
            outline: _white,
            outlineWidth: outline,
          ),
        ]).single;
        final edges = RegExp(r'\\clip\((.+?)\)')
            .firstMatch(event)![1]!
            .split(',')
            .map(double.parse)
            .toList();
        return Rect.fromLTRB(edges[0], edges[1], edges[2], edges[3]);
      }

      expect(cut(4), cut(0).inflate(4));
    });

    test('has all of it in the font it is to have', () {
      final event = _render(const [
        OsdText(
          'She said ',
          more: [OsdSpan('no', weight: FontWeight.w700)],
          family: 'Consolas',
          at: Offset(100, 50),
          size: 20,
          lineHeight: 30,
          color: _white,
        ),
      ]).single;
      expect(event, contains(r'\fnConsolas\b400\fs22.3'));
      expect(event, contains(r'{\fnConsolas\b700\1c'));
      expect(event, isNot(contains('Instrument Sans')));
      // The baseline is where it is in any font.
      expect(event, startsWith(_at('100', '45.28')));
      expect(event, contains('m 0 0 0 26.72'));
    });

    test('leans the words that are to, and no other', () {
      final event = _render(const [
        OsdText(
          '',
          more: [
            OsdSpan('She said ', weight: FontWeight.w600),
            OsdSpan('no', weight: FontWeight.w600, italic: true),
            OsdSpan('.', weight: FontWeight.w600),
          ],
          at: Offset(100, 50),
          size: 20,
          lineHeight: 30,
          color: _white,
        ),
      ]).single;
      const look = r'\fnInstrument Sans SemiBold\b600';
      const color = r'\1c&HFFFFFF&\1a&H00&';
      expect(
        event.substring(event.indexOf(r'{\p0')),
        '{\\p0\\i0}${_ltr}She said '
        '{$look\\i1$color}no'
        '{$look\\i0$color}.',
      );
    });

    test('spreads its letters', () {
      final event = _render(const [
        OsdText(
          'LIVE',
          at: Offset.zero,
          size: 11,
          letterSpacing: 0.66,
          color: _white,
        ),
      ]).single;
      // The mark stands before the spacing, or it would be spread as well.
      expect(event, endsWith('m 0 0 0 14.7{\\p0}$_ltr{\\fsp0.66}LIVE'));
      expect(_render(const [label]).single, isNot(contains(r'\fsp')));
    });

    test('takes figures of one width when it is told to', () {
      String shown(OsdText text) => _render([text]).single.split('{\\p0}').last;
      OsdText clock({required bool equalDigits}) => OsdText(
        '21:1',
        at: Offset.zero,
        size: 20,
        color: _white,
        letterSpacing: 2,
        equalDigits: equalDigits,
        more: const [OsdSpan(' +5%', weight: FontWeight.w600)],
      );
      expect(
        shown(clock(equalDigits: false)),
        '$_ltr{\\fsp2}21:1'
        '{\\fnInstrument Sans SemiBold\\b600\\1c&HFFFFFF&\\1a&H00&}\\h+5%',
      );
      const figures = r'{\fnInstrument Sans Figures 400\b400}';
      const letters = r'{\fnInstrument Sans\b400}';
      expect(
        shown(clock(equalDigits: true)),
        '$_ltr{\\fsp2}${figures}21$letters:${figures}1$letters'
        '{\\fnInstrument Sans SemiBold\\b600\\1c&HFFFFFF&\\1a&H00&}\\h'
        '{\\fnInstrument Sans Figures 600\\b600}+5%'
        '{\\fnInstrument Sans SemiBold\\b600}',
      );
    });

    test('stays in its event, whatever it holds', () {
      const nasty = [
        r'{\p1}m 0 0 l 9 9',
        r'a\Nb\nc\hd\{e\}f\',
        r'\',
        '{',
        '}{',
        'one\ntwo\r\nthree\rfour\u2028five\u2029six\u0085seven\veight\fnine',
        'nul\u0000 behind',
        '\u202Eright to left\u2066 and never closed',
        '\uD800 half \uDC00',
        ' {\\pos(1,1)} ',
        '{\\c&H0000FF&}\n{\\r}',
      ];
      for (final text in nasty) {
        for (final (maxLines, equalDigits) in [(1, false), (3, true)]) {
          final events = _render([
            OsdText(
              text,
              more: [OsdSpan(text)],
              at: Offset.zero,
              size: 20,
              width: 2000,
              maxLines: maxLines,
              equalDigits: equalDigits,
              color: _white,
            ),
          ]);
          for (final event in events) {
            expect(event, startsWith(r'{\an7\pos('));
            // Our own tags aside, no brace opens and no backslash makes a tag.
            final ours = event.replaceAll(
              RegExp(r'\{\\(an|p0|fn|fsp)[^{}]*\}'),
              '',
            );
            expect(ours, isNot(matches(RegExp(r'(?<!\\)\{'))), reason: event);
            expect(
              ours,
              isNot(matches(RegExp('\\\\(?![{h\u2060])'))),
              reason: event,
            );
            expect(
              ours,
              isNot(matches(RegExp(r'[\x00-\x1F\x7F-\x9F\u2028\u2029]'))),
            );
          }
        }
      }
    });

    test('of nothing draws nothing', () {
      expect(
        _render(const [OsdText('', at: Offset.zero, size: 20, color: _white)]),
        isEmpty,
      );
      for (final width in [0.0, -1.0]) {
        expect(
          _render([
            OsdText(
              'a',
              at: Offset.zero,
              size: 20,
              width: width,
              color: _white,
            ),
          ]),
          isEmpty,
          reason: 'there is no room for it',
        );
      }
      expect(
        _render(const [
          OsdText(
            '\n\n',
            at: Offset.zero,
            size: 20,
            maxLines: 9,
            color: _white,
          ),
        ]),
        isEmpty,
      );
      expect(
        _render(const [OsdText('a', at: Offset.zero, size: 0, color: _white)]),
        isEmpty,
      );
    });
  });

  group('an arc', () {
    test('draws its track below its line', () {
      final events = _render(const [
        OsdArc(
          center: Offset(50, 60),
          radius: 20,
          width: 4,
          color: _white,
          track: Color(0x1FFFFFFF),
          sweep: 0.25,
        ),
      ]);
      expect(events.map((e) => (_place(e).x, _place(e).y, _alpha(e))), [
        (30, 40, 'E0'),
        (30, 40, '00'),
      ]);
    });

    test('that has not begun shows its track alone', () {
      const arc = OsdArc(
        center: Offset(50, 60),
        radius: 20,
        width: 4,
        color: _white,
        track: _black,
        sweep: 0,
      );
      expect(_render(const [arc]), hasLength(1));
    });

    test('whose line has no width shows nothing', () {
      for (final width in [0.0, -4.0, double.nan]) {
        expect(
          _render([
            OsdArc(
              center: const Offset(50, 60),
              radius: 20,
              width: width,
              color: _white,
              track: _black,
              sweep: 0.5,
            ),
          ]),
          isEmpty,
          reason: '$width',
        );
      }
    });
  });

  group('lines', () {
    const line = [Offset(20, 30), Offset(40, 30)];

    test('stand where their points are', () {
      final [event] = _render(const [
        OsdLines([line], width: 2, color: Color(0x80FFFFFF)),
      ]);
      expect(_place(event), (x: 19, y: 29));
      expect(_alpha(event), '7F');
      expect(event, endsWith('m 1 0 l 21 0 21 2 1 2'));
    });

    test('without a width or a point show nothing', () {
      for (final (lines, width) in [
        (const [line], 0.0),
        (const [line], double.nan),
        (const <List<Offset>>[], 2.0),
        (
          const [
            [Offset(double.nan, 0), Offset(3, 0)],
          ],
          2.0,
        ),
      ]) {
        expect(
          _render([OsdLines(lines, width: width, color: _white)]),
          isEmpty,
          reason: '$lines $width',
        );
      }
    });
  });

  group('a seek bar', () {
    const track = Color(0x52FFFFFF);
    const loaded = Color(0x73FFFFFF);
    const bar = Rect.fromLTWH(48, 700, 1000, 32);

    test('draws track, buffer, pieces and thumb', () {
      final events = _render(const [
        OsdSeekBar(
          bar,
          height: 8,
          color: _white,
          bufferedColor: loaded,
          trackColor: track,
          played: 0.3,
          buffered: 0.5,
          pieces: [
            OsdSeekPiece(0.1, color: _amber, trackColor: Color(0x59FFC107)),
            OsdSeekPiece(0.9),
          ],
          thumb: OsdBox(
            Rect.fromLTWH(-7, -7, 14, 14),
            fill: _white,
            radius: BorderRadius.all(Radius.circular(7)),
          ),
        ),
      ]);
      expect(events, hasLength(6));
      // The first piece is played to its end, 3 pixels before the next.
      expect(
        events[0],
        startsWith(
          '${_at('48', '712')}${r'\1c&H07C1FF&\1a&H00&\p1}'}m 4 0 l 93 0 b ',
        ),
      );
      // The second one is cut on whole pixels: played, loaded, left. It is one
      // drawing, so its round ends are the same in all three.
      const second =
          'm 4 0 l 793 0 b 795.21 0 797 1.79 797 4 797 6.21 795.21 8 793 8 l 4 8 b 1.79 8 0 6.21 0 4 0 1.79 1.79 0 4 0';
      expect(
        events[1],
        '${_at('148', '712')}${r'\clip(148,712,348,720)\1c&HFFFFFF&\1a&H00&\p1}'}$second',
      );
      expect(
        events[2],
        '${_at('148', '712')}${r'\clip(348,712,548,720)\1c&HFFFFFF&\1a&H5F&\p1}'}$second',
      );
      expect(
        events[3],
        '${_at('148', '712')}${r'\clip(548,712,945,720)\1c&HFFFFFF&\1a&HAD&\p1}'}$second',
      );
      // What the pieces leave is one more, up to the end.
      expect(
        events[4],
        startsWith(
          '${_at('948', '712')}${r'\1c&HFFFFFF&\1a&HAD&\p1}'}m 4 0 l 96 0 b ',
        ),
      );
      expect(
        events[5],
        startsWith(
          '${_at('341', '709')}${r'\1c&HFFFFFF&\1a&H00&\p1}'}m 7 0 b ',
        ),
      );
    });

    test('raises the piece under the pointer and marks the place', () {
      final events = _render(const [
        OsdSeekBar(
          bar,
          height: 8,
          color: _white,
          bufferedColor: loaded,
          trackColor: track,
          pieces: [OsdSeekPiece(0.5)],
          pointer: 0.5,
          pointerHeight: 12,
          mark: OsdBox(Rect.fromLTWH(-1, -6, 2, 12), fill: _white),
        ),
      ]);
      expect(events.map((e) => (_place(e).x, _place(e).y)), [
        (48, 712),
        (548, 710),
        (547, 710),
      ]);
      expect(events[0], contains('m 4 0 l 493 0 b '));
      expect(events[1], contains('m 6 0 l 494 0 b '));
    });

    test('with the pointer at its end raises its last piece alone', () {
      List<double> tops(double pointer, List<double> ends) => [
        for (final event in _render([
          OsdSeekBar(
            bar,
            height: 8,
            color: _white,
            bufferedColor: loaded,
            trackColor: track,
            pieces: [for (final end in ends) OsdSeekPiece(end)],
            pointer: pointer,
            pointerHeight: 12,
          ),
        ]))
          _place(event).y,
      ];
      expect(tops(1, [0.1, 0.5, 0.9]), [712, 712, 712, 710]);
      expect(tops(1, [0.5, 1]), [712, 710]);
      expect(tops(1, []), [710]);
      expect(tops(0, [0.1, 0.5, 0.9]), [710, 712, 712, 712]);
      expect(tops(0.1, [0.1, 0.5, 0.9]), [712, 710, 712, 712]);
    });

    test('is a plain line without pieces, played or not', () {
      OsdSeekBar at(double played, {double buffered = 0}) => OsdSeekBar(
        bar,
        height: 8,
        color: _white,
        bufferedColor: loaded,
        trackColor: track,
        played: played,
        buffered: buffered,
      );
      expect(_render([at(0)]).map(_alpha), ['AD']);
      expect(_render([at(1)]).map(_alpha), ['00']);
      expect(_render([at(7)]).map(_alpha), [
        '00',
      ], reason: 'the clock may run past the length');
      // A time divided by a length that isn't known yet.
      for (final none in [double.nan, double.infinity]) {
        expect(_render([at(none, buffered: none)]).map(_alpha), ['AD']);
      }
      expect(_render([at(0.5, buffered: 0.2)]).map(_alpha), [
        '00',
        'AD',
      ], reason: 'loaded lies behind what was played');
    });

    test('of a film without a length has its thumb at the start', () {
      final events = _render(const [
        OsdSeekBar(
          bar,
          height: 8,
          color: _white,
          bufferedColor: loaded,
          trackColor: track,
          played: double.infinity,
          buffered: double.infinity,
          pieces: [OsdSeekPiece(double.infinity, color: _amber)],
          thumb: OsdBox(Rect.fromLTWH(-7, -7, 14, 14), fill: _white),
        ),
      ]);
      expect(events.map((e) => (_place(e).x, _alpha(e))), [
        (48, 'AD'),
        (41, '00'),
      ]);
    });

    test('leaves out a piece that has no room', () {
      final events = _render(const [
        OsdSeekBar(
          bar,
          height: 8,
          color: _white,
          bufferedColor: loaded,
          trackColor: track,
          pieces: [
            OsdSeekPiece(0.5),
            OsdSeekPiece(0.502),
            OsdSeekPiece(0.4),
            OsdSeekPiece(2),
          ],
        ),
      ]);
      expect(events.map((e) => _place(e).x), [48, 550]);
    });

    test('moves, fades and ends with its group', () {
      final events = _render(const [
        OsdGroup(
          [
            OsdSeekBar(
              bar,
              height: 8,
              color: _white,
              bufferedColor: loaded,
              trackColor: track,
              played: 0.5,
              thumb: OsdBox(Rect.fromLTWH(-7, -7, 14, 14), fill: _white),
            ),
          ],
          offset: Offset(-48, 10),
          clip: Rect.fromLTRB(0, 0, 800, 726),
          opacity: 0.5,
        ),
      ]);
      expect(events.map((e) => (_place(e).x, _place(e).y, _alpha(e))), [
        (0, 722, '7F'),
        (0, 722, 'D6'),
        (493, 719, '7F'),
      ]);
      expect(events.map((e) => _clip(e)), [
        [0, 722, 500, 726],
        [500, 722, 800, 726],
        [0, 0, 800, 726],
      ]);
    });
  });

  group('a text field', () {
    const field = Rect.fromLTWH(100, 50, 130, 40);
    OsdTextField typed(
      String text,
      int caret, {
      bool focused = true,
      String placeholder = 'Find subtitles',
      TextDirection? direction,
    }) => OsdTextField(
      field,
      text: text,
      caret: caret,
      focused: focused,
      size: 20,
      color: _white,
      padding: 14,
      placeholder: placeholder,
      placeholderColor: const Color(0xFF808080),
      direction: direction,
    );
    const font =
        r'\fnInstrument Sans\b400\fs26.72\1c&HFFFFFF&\1a&H00&'
        r'\p1}m 0 0 0 26.72{\p0}';

    test('the caret stands after the text before it', () {
      // 30 pixels of text from 114 on, and half of the caret on either side.
      expect(_render([typed('abcd', 3)]), [
        '${_at('114', '50.28')}\\clip(112,51,218,91)$font${_ltr}abcd',
        '${_at('143', '58')}${r'\1c&HFFFFFF&\1a&H00&\p1}'}m 0 0 l 2 0 2 24 0 24',
      ]);
      expect(_place(_render([typed('abcd', 0)]).last).x, 113);
      expect(_place(_render([typed('abcd', 4)]).last).x, 153);
    });

    test('without the focus there is no caret', () {
      expect(_render([typed('abcd', 3, focused: false)]), hasLength(1));
    });

    test('a caret that blinks leaves the text where it is', () {
      OsdTextField blinking({required bool showsCaret}) => OsdTextField(
        field,
        text: 'abcdefghijklmnopqrst',
        caret: 10,
        focused: true,
        showsCaret: showsCaret,
        size: 20,
        color: _white,
      );
      final [text, _] = _render([blinking(showsCaret: true)]);
      expect(_render([blinking(showsCaret: false)]), [text]);
    });

    test('where the text runs from right to left the caret is on its left', () {
      const measure = FakeOsdTextMeasurer(rightToLeft: true);
      expect(_place(_render([typed('abcd', 0)], measure).last).x, 153);
      expect(_place(_render([typed('abcd', 3)], measure).last).x, 123);
      expect(_place(_render([typed('abcd', 4)], measure).last).x, 113);
    });

    test('a long text scrolls to its caret', () {
      // 100 pixels of room for the text and the caret behind it, 200 of text.
      const long = 'abcdefghijklmnopqrst';
      (double, double) at(
        int caret, [
        OsdTextMeasurer measure = const FakeOsdTextMeasurer(),
      ]) {
        final events = _render([typed(long, caret)], measure);
        return (_place(events[0]).x, _place(events[1]).x);
      }

      expect(at(0), (114, 113));
      expect(at(3), (
        114,
        143,
      ), reason: 'it stays while the caret is in the first half');
      expect(at(10), (64, 163), reason: 'the caret in the middle');
      expect(at(20), (14, 213), reason: 'the end of the text');
      const rightToLeft = FakeOsdTextMeasurer(rightToLeft: true);
      expect(at(0, rightToLeft), (14, 213));
      expect(at(20, rightToLeft), (114, 113));
      for (var i = 0; i <= long.length; i++) {
        for (final measure in [const FakeOsdTextMeasurer(), rightToLeft]) {
          expect(at(i, measure).$2, inInclusiveRange(113, 213));
        }
      }
    });

    test('shows its placeholder while it is empty, cut to its width', () {
      final events = _render([typed('', 0)]);
      expect(events.first, contains(r'\1c&H808080&'));
      expect(events.first, endsWith('}${_ltr}Find subt…'));
      expect(_place(events.first), (x: 114, y: 50.28));
      expect(_clip(events.first), [112, 51, 218, 91]);
      expect(_place(events.last).x, 113);
    });

    group('from right to left', () {
      // Hebrew letters, which run from the right themselves.
      const hebrew = FakeOsdTextMeasurer(rightToLeft: true);
      const rtl = TextDirection.rtl;

      test('has its text and its caret at the right end', () {
        final [text, caret] = _render([typed('אבגד', 0)], hebrew);
        expect(
          text,
          '${_at('216', '50.28', anchor: 9)}\\clip(112,51,218,91)$font$_rtlאבגד',
        );
        expect(_place(caret), (x: 215, y: 58));
        expect(_place(_render([typed('אבגד', 3)], hebrew).last).x, 185);
        expect(_place(_render([typed('אבגד', 4)], hebrew).last).x, 175);
      });

      test('has its placeholder there, and the caret beside it', () {
        for (final (placeholder, direction, shown) in [
          ('חיפוש', null, 'חיפוש'),
          // Cut at its own end, also where the line goes the other way.
          ('Find subtitles', rtl, 'Find subt…$_ltr'),
        ]) {
          final [text, caret] = _render([
            typed('', 0, placeholder: placeholder, direction: direction),
          ]);
          expect(text, startsWith(_at('216', '50.28', anchor: 9)));
          expect(text, endsWith('}$_rtl$shown'));
          expect(_clip(text), [112, 51, 218, 91]);
          expect(_place(caret).x, 215);
        }
      });

      test('has what is typed there, whatever that is', () {
        // English still reads from the left, so its start is the left end of it.
        final [text, start] = _render([typed('abcd', 0, direction: rtl)]);
        expect(text, startsWith(_at('216', '50.28', anchor: 9)));
        expect(text, endsWith('}${_rtl}abcd'));
        expect(_place(start).x, 175);
        final end = _render([typed('abcd', 4, direction: rtl)]).last;
        expect(_place(end).x, 215);
        // A number has no direction, so the placeholder's stays.
        final [number, _] = _render([typed('12', 2, placeholder: 'חיפוש')]);
        expect(number, startsWith(_at('216', '50.28', anchor: 9)));
        final [hebrewLeft, _] = _render([
          typed('אבגד', 0, direction: TextDirection.ltr),
        ], hebrew);
        expect(hebrewLeft, startsWith(_at('114', '50.28')));
      });

      test('scrolls a long text to its caret', () {
        // The mirror image of the one from left to right.
        final long = 'אבגדה' * 4;
        (double, double) at(int caret) {
          final events = _render([typed(long, caret)], hebrew);
          return (_place(events[0]).x, _place(events[1]).x);
        }

        expect(at(0), (216, 215));
        expect(at(3), (216, 185));
        expect(at(10), (266, 165), reason: 'the caret in the middle');
        expect(at(20), (316, 115), reason: 'the end of the text');
      });

      test('shows the end of a long text, whatever that is', () async {
        // Its brackets take more room here than in a line from left to right.
        const long = '(Hollow Peak, the third season)';
        final fonts = await OsdTextMeasurer.load();
        double end(TextDirection direction) {
          final field = typed(long, long.length, direction: direction);
          return _place(_render([field], fonts).last).x;
        }

        expect(end(TextDirection.ltr), 213);
        expect(end(rtl), 115);
      });
    });

    test('a caret that points nowhere goes to the nearest place', () {
      expect(_place(_render([typed('abcd', 99)]).last).x, 153);
      expect(_place(_render([typed('abcd', -1)]).last).x, 113);
      // What isn't shown isn't counted either.
      expect(_place(_render([typed('a\u0000\u0007bcd', 4)]).last).x, 133);
    });
  });

  test('a number that is none draws nothing and spoils nothing', () {
    const nan = double.nan;
    const nowhere = Rect.fromLTWH(nan, 0, 10, 10);
    const line = [
      OsdBox(nowhere, fill: _white),
      OsdBox(Rect.fromLTWH(0, 0, double.infinity, 10), fill: _white),
      OsdGradient(nowhere, from: _white, to: _black),
      OsdText('a', at: Offset(nan, 0), size: 20, width: 100, color: _white),
      OsdText('a', at: Offset(0, nan), size: 20, color: _white),
      OsdText('a', at: Offset.zero, size: nan, color: _white),
      OsdIcon(_pause, center: Offset(nan, 0), size: 20, color: _white),
      OsdArc(
        center: Offset(50, 50),
        radius: 20,
        width: 4,
        color: _white,
        sweep: nan,
      ),
      OsdArc(
        center: Offset(50, 50),
        radius: 20,
        width: 4,
        color: _white,
        start: nan,
        sweep: 0.5,
      ),
      OsdSeekBar(
        nowhere,
        height: 8,
        color: _white,
        bufferedColor: _white,
        trackColor: _white,
      ),
      OsdTextField(
        nowhere,
        text: 'a',
        caret: 0,
        focused: true,
        size: 20,
        color: _white,
      ),
      OsdGroup([OsdBox(box, fill: _white)], offset: Offset(nan, 0)),
      OsdGroup([OsdBox(box, fill: _white)], opacity: nan),
      OsdGroup([OsdBox(box, fill: _white)], clip: nowhere),
    ];
    for (final part in line) {
      expect(_render([part]), isEmpty, reason: '${line.indexOf(part)}');
    }
  });
}
