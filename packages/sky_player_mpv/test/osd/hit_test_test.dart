import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd/hit_test.dart';
import 'package:sky_player_mpv/src/osd/renderer.dart';
import 'package:sky_player_mpv/src/osd/scene.dart';
import 'package:sky_player_mpv/src/osd/text_measurer.dart';

const _white = Color(0xFFFFFFFF);

/// `_pause`.
const _pause = IconData(0xe47c);

/// The id under the pointer at [x], [y].
String? _at(
  List<OsdPart> parts,
  double x,
  double y, [
  OsdTextMeasurer measure = const FakeOsdTextMeasurer(),
]) => hitTest(OsdScene(parts), Offset(x, y), measure)?.part.id;

/// The first and the last whole pixel from the left at height [y] that hit
/// [id].
(int, int)? _across(List<OsdPart> parts, double y, String id) {
  final hits = [
    for (var x = 0; x < 400; x++)
      if (_at(parts, x.toDouble(), y) == id) x,
  ];
  return hits.isEmpty ? null : (hits.first, hits.last);
}

/// The same from the top at [x].
(int, int)? _down(List<OsdPart> parts, double x, String id) {
  final hits = [
    for (var y = 0; y < 400; y++)
      if (_at(parts, x, y.toDouble()) == id) y,
  ];
  return hits.isEmpty ? null : (hits.first, hits.last);
}

OsdBox _box(String? id, double left, double top, double width, double height) =>
    OsdBox(Rect.fromLTWH(left, top, width, height), id: id, fill: _white);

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

/// Remembers what it measured.
class _Measurer extends FakeOsdTextMeasurer {
  final measured = <String>{};

  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) {
    measured.add(text);
    return super.width(text, size, weight);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the pointer hits the part on top', () {
    final parts = [_box('under', 0, 0, 50, 50), _box('over', 25, 0, 50, 50)];
    expect(_at(parts, 10, 10), 'under');
    expect(_at(parts, 30, 10), 'over');
    expect(_at(parts, 60, 10), 'over');
    expect(_at(parts, 80, 10), isNull);
  });

  test('a part without an id lets the pointer through', () {
    final parts = [_box('button', 0, 0, 50, 50), _box(null, 0, 0, 90, 90)];
    expect(_at(parts, 10, 10), 'button');
    expect(_at(parts, 60, 60), isNull);
  });

  test('a box takes the pointer on every pixel it covers and on no other', () {
    final parts = [_box('box', 10, 20, 100, 40)];
    expect(_across(parts, 30, 'box'), (10, 109));
    expect(_down(parts, 30, 'box'), (20, 59));
  });

  test('a box that shows nothing takes the pointer too', () {
    const parts = [OsdBox(Rect.fromLTWH(10, 20, 100, 40), id: 'row')];
    expect(_at(parts, 50, 40), 'row');
  });

  test('a row half out of its list is hit only where it shows', () {
    final parts = [
      OsdGroup(
        [
          OsdGroup([_box('1', 0, 0, 100, 40)]),
          OsdGroup([_box('2', 0, 0, 100, 40)], offset: const Offset(0, 40)),
          OsdGroup([_box('3', 0, 0, 100, 40)], offset: const Offset(0, 80)),
        ],
        clip: const Rect.fromLTWH(0, 100, 100, 70),
        offset: const Offset(0, 80),
      ),
    ];
    expect(_down(parts, 50, '1'), (100, 119));
    expect(_down(parts, 50, '2'), (120, 159));
    expect(_down(parts, 50, '3'), (160, 169));
  });

  test('a clip ends on the same whole pixels as in the picture', () {
    final parts = [
      OsdGroup([
        _box('row', 0, 0, 100, 40),
      ], clip: const Rect.fromLTRB(20.4, 0, 49.6, 40)),
    ];
    expect(_across(parts, 10, 'row'), (20, 49));
  });

  test('a group that has faded out lets the pointer through', () {
    List<OsdPart> bar(double opacity) => [
      _box('under', 0, 0, 50, 50),
      OsdGroup([_box('bar', 0, 0, 50, 50)], opacity: opacity),
    ];
    expect(_at(bar(0.1), 10, 10), 'bar');
    expect(_at(bar(0), 10, 10), 'under');
    expect(_at(bar(double.nan), 10, 10), 'under');
  });

  test('the pointer hits what the renderer draws there', () {
    // Boxes in groups in groups, each box in a colour that says which it is.
    // What the last event over a pixel is, the pointer has to hit.
    final random = math.Random(20);
    double number(int most) => random.nextInt(most).toDouble();
    Rect rect() => Rect.fromLTWH(
      number(80) - 10,
      number(80) - 10,
      number(60) + 1,
      number(60) + 1,
    );
    var hits = 0;
    for (var round = 0; round < 60; round++) {
      var boxes = 0;
      OsdPart part(int depth) {
        if (depth == 0 || random.nextInt(3) == 0) {
          final id = ++boxes;
          return OsdBox(rect(), id: '$id', fill: Color(0xFF000000 | id));
        }
        return OsdGroup(
          [for (var i = 0; i < 3; i++) part(depth - 1)],
          offset: Offset(number(40) - 20, number(40) - 20),
          clip: random.nextBool() ? rect() : null,
          opacity: random.nextInt(6) == 0 ? 0 : 1,
        );
      }

      final scene = OsdScene([for (var i = 0; i < 4; i++) part(3)]);
      final drawn = [
        for (final event in renderScene(
          scene,
          const FakeOsdTextMeasurer(),
        ).split('\n'))
          _drawnBox(event),
      ];
      for (var x = 0; x < 100; x += 3) {
        for (var y = 0; y < 100; y += 3) {
          final at = Offset(x.toDouble(), y.toDouble());
          final top = drawn.where((box) => box.area.contains(at)).lastOrNull;
          final hit = hitTest(scene, at, const FakeOsdTextMeasurer());
          expect(hit?.part.id, top?.id, reason: 'round $round at $at');
          if (hit != null) hits++;
        }
      }
    }
    expect(hits, greaterThan(10000), reason: 'the scenes hold something');
  });

  group('a group with an id', () {
    final parts = [
      _box('list', 0, 0, 200, 40),
      OsdGroup(
        [
          _box(null, 0, 0, 100, 40),
          const OsdGroup([
            OsdText('Hello', at: Offset(120, 0), size: 20, color: _white),
          ]),
          _box('menu', 80, 0, 20, 40),
          _box(null, 0, 0, 100, 40),
        ],
        id: 'row',
        offset: const Offset(10, 0),
      ),
    ];

    test('is hit where one of its parts is', () {
      expect(_at(parts, 5, 10), 'list');
      expect(_at(parts, 10, 10), 'row');
      expect(_at(parts, 115, 10), 'list', reason: 'between the two');
      expect(_at(parts, 131, 10), 'row', reason: 'on the text');
      expect(_at(parts, 185, 10), 'list');
    });

    test('leaves the pointer to an id inside it', () {
      expect(_at(parts, 95, 10), 'menu');
    });

    test('is not hit outside its clip', () {
      final cut = [
        OsdGroup(
          [_box(null, 0, 0, 100, 40)],
          id: 'row',
          clip: const Rect.fromLTWH(20, 0, 30, 40),
        ),
      ];
      expect(_across(cut, 10, 'row'), (20, 49));
    });
  });

  group('a text', () {
    // Ten pixels a character.
    OsdText text(
      String text, {
      OsdAlign align = OsdAlign.left,
      double? width,
      int maxLines = 1,
      double letterSpacing = 0,
      bool equalDigits = false,
      List<OsdSpan> more = const [],
    }) => OsdText(
      text,
      id: 'text',
      at: const Offset(200, 100),
      size: 20,
      lineHeight: 30,
      color: _white,
      align: align,
      width: width,
      maxLines: maxLines,
      letterSpacing: letterSpacing,
      equalDigits: equalDigits,
      more: more,
    );

    test('is hit on its line, from its first letter to its last', () {
      expect(_across([text('Hello')], 110, 'text'), (200, 249));
      expect(_down([text('Hello')], 210, 'text'), (100, 129));
      expect(_across([text('Hello', width: 90)], 110, 'text'), (200, 249));
    });

    test('is hit where its alignment puts it', () {
      OsdText at(OsdAlign align) => text('Hello', align: align, width: 90);
      expect(_across([at(OsdAlign.center)], 110, 'text'), (175, 224));
      expect(_across([at(OsdAlign.right)], 110, 'text'), (150, 199));
    });

    test('is hit no wider than it may get', () {
      // Not even the "…" has room.
      expect(_across([text('Hello', width: 6)], 110, 'text'), (200, 205));
    });

    test('is hit on each of its lines, as wide as that one is', () {
      final two = [text('Hello you', width: 60, maxLines: 3)];
      expect(_across(two, 110, 'text'), (200, 249));
      expect(_across(two, 140, 'text'), (200, 229));
      expect(_down(two, 210, 'text'), (100, 159));
    });

    test('is hit as wide as its spans and its letter spacing make it', () {
      final parts = [
        text('Hel', letterSpacing: 2, more: const [OsdSpan('lo')]),
      ];
      expect(_across(parts, 110, 'text'), (200, 259));
    });

    test('is hit in the room its equal digits have', () {
      final measure = _NarrowOne();
      expect(_at([text('11')], 207, 110, measure), 'text');
      expect(_at([text('11')], 208, 110, measure), isNull);
      final equal = [text('11', equalDigits: true)];
      expect(_at(equal, 223, 110, measure), 'text');
      expect(_at(equal, 224, 110, measure), isNull);
    });

    test('from right to left is hit where its lines are', () {
      final hebrew = [
        text(
          'שלום עולם S01E03',
          align: OsdAlign.right,
          width: 100,
          maxLines: 2,
        ),
      ];
      expect(_across(hebrew, 110, 'text'), (110, 199));
      expect(_across(hebrew, 140, 'text'), (140, 199));
    });

    test('is as high as its font without a line height', () {
      const parts = [
        OsdText('Hi', id: 'text', at: Offset(0, 100), size: 50, color: _white),
      ];
      expect(_down(parts, 10, 'text'), (100, 160));
    });

    test('without letters is nowhere', () {
      expect(_at([text('')], 200, 110), isNull);
      expect(_at([text('Hello', width: double.nan)], 500, 110), isNull);
    });
  });

  test('an icon and an arc are hit in their squares', () {
    const parts = [
      OsdIcon(
        _pause,
        id: 'icon',
        center: Offset(50, 50),
        size: 24,
        color: _white,
      ),
      OsdArc(
        id: 'arc',
        center: Offset(150, 50),
        radius: 20,
        width: 3,
        color: _white,
      ),
    ];
    expect(_across(parts, 40, 'icon'), (38, 61));
    expect(_down(parts, 40, 'icon'), (38, 61));
    expect(_across(parts, 31, 'arc'), (130, 169));
  });

  test('lines are hit in the rectangle around them', () {
    const parts = [
      OsdLines(
        [
          [Offset(20, 30), Offset(40, 50)],
          [Offset(40, 30), Offset(20, 50)],
        ],
        id: 'lines',
        width: 2,
        color: _white,
      ),
    ];
    expect(_across(parts, 40, 'lines'), (19, 40));
    expect(_down(parts, 40, 'lines'), (29, 50));
  });

  test('a gradient and a text field are hit in their rectangles', () {
    const parts = [
      OsdGradient(
        Rect.fromLTWH(10, 0, 40, 20),
        id: 'dark',
        from: Color(0x00000000),
        to: Color(0xFF000000),
      ),
      OsdTextField(
        Rect.fromLTWH(100, 0, 80, 20),
        id: 'search',
        text: '',
        caret: 0,
        focused: false,
        size: 16,
        color: _white,
      ),
    ];
    expect(_across(parts, 10, 'dark'), (10, 49));
    expect(_across(parts, 10, 'search'), (100, 179));
  });

  group('a seek bar', () {
    OsdSeekBar bar({double played = 0, double width = 200, OsdPart? mark}) =>
        OsdSeekBar(
          Rect.fromLTWH(100, 40, width, 24),
          id: 'seek',
          height: 4,
          color: _white,
          bufferedColor: _white,
          trackColor: _white,
          played: played,
          pointer: 0.5,
          thumb: _box('thumb', -8, -8, 16, 16),
          mark: mark,
        );

    test('is hit in the whole of its rectangle, not only on its line', () {
      expect(_down([bar()], 200, 'seek'), (40, 63));
      expect(_across([bar(played: 0.5)], 42, 'seek'), (100, 299));
    });

    test('is hit on its thumb where that stands out of it', () {
      expect(_across([bar()], 50, 'seek'), (92, 299));
      expect(_across([bar(played: 1)], 50, 'seek'), (100, 307));
      expect(_across([bar(played: 1, width: 200.4)], 50, 'seek'), (
        100,
        307,
      ), reason: 'it is drawn on a whole pixel');
      final moved = [
        OsdGroup([bar(played: 1)], offset: const Offset(10, 0)),
      ];
      expect(_across(moved, 50, 'seek'), (110, 317));
    });

    test('keeps the pointer from the ids of what stands on it', () {
      final mark = _box('mark', -4, -30, 8, 60);
      expect(_at([bar(mark: mark)], 200, 50), 'seek');
      expect(_at([bar(mark: mark)], 200, 30), isNull);
    });

    test('knows the part of the film at the pointer', () {
      final scene = OsdScene([
        OsdGroup([bar()], offset: const Offset(10, 0)),
      ]);
      final hit = hitTest(
        scene,
        const Offset(160, 50),
        const FakeOsdTextMeasurer(),
      )!;
      expect(hit.fractionAt(160), 0.25);
      expect(hit.fractionAt(110), 0);
      expect(hit.fractionAt(310), 1);
      expect(hit.fractionAt(-900), 0);
      expect(hit.fractionAt(9000), 1);
    });

    test('without a width has no part of the film anywhere', () {
      expect(OsdHit(bar(width: 0), Offset.zero).fractionAt(100), isNull);
      expect(OsdHit(bar(width: 0), Offset.zero).fractionAt(900), isNull);
    });

    test('is the only part that has one', () {
      final box = OsdHit(_box('box', 0, 0, 10, 10), Offset.zero);
      expect(box.fractionAt(5), isNull);
    });
  });

  group('a click in a text field', () {
    OsdScene search(
      String text, {
      int caret = 0,
      double left = 100,
      TextDirection? direction,
    }) => OsdScene([
      OsdGroup([
        OsdTextField(
          Rect.fromLTWH(left - 20, 50, 130, 40),
          id: 'search',
          text: text,
          caret: caret,
          focused: true,
          size: 20,
          color: _white,
          padding: 14,
          direction: direction,
        ),
      ], offset: const Offset(20, 0)),
    ]);

    /// The text with a `|` where a click at [x] puts the caret.
    String? click(
      OsdScene scene,
      double x, [
      OsdTextMeasurer measure = const FakeOsdTextMeasurer(),
    ]) {
      final typed = hitTest(scene, Offset(x, 70), measure)?.caretAt(x, measure);
      return typed?.text.replaceRange(typed.caret, typed.caret, '|');
    }

    test('falls between the two characters nearest to it', () {
      // The text starts at 114, and a character is 10 wide.
      final scene = search('abcd');
      expect(click(scene, 101), '|abcd');
      expect(click(scene, 118), '|abcd');
      expect(click(scene, 120), 'a|bcd');
      expect(click(scene, 143), 'abc|d');
      expect(click(scene, 229), 'abcd|');
      expect(click(search(''), 150), '|');
    });

    test('counts what a long text has scrolled', () {
      // Its caret is in the middle of the 100 pixels there are, at 164.
      final scene = search('abcdefghijklmnopqrst', caret: 10);
      expect(click(scene, 164), 'abcdefghij|klmnopqrst');
      expect(click(scene, 133), 'abcdefg|hijklmnopqrst');
      expect(click(scene, 215), 'abcdefghijklmno|pqrst');
    });

    test('goes by the right end where the text starts there', () {
      // The text ends at 216, and its first character is the last one there.
      const hebrew = FakeOsdTextMeasurer(rightToLeft: true);
      final scene = search('אבגד');
      expect(click(scene, 229, hebrew), '|אבגד');
      expect(click(scene, 212, hebrew), '|אבגד');
      expect(click(scene, 210, hebrew), 'א|בגד');
      expect(click(scene, 187, hebrew), 'אבג|ד');
      expect(click(scene, 101, hebrew), 'אבגד|');
      // English in such a field ends there and still reads from the left.
      final english = search('abcd', direction: TextDirection.rtl);
      expect(click(english, 101), '|abcd');
      expect(click(english, 187), 'a|bcd');
      expect(click(english, 229), 'abcd|');
    });

    test('goes by the text as it shows', () {
      expect(click(search('a\nb\x07cd'), 144), 'a b|cd');
    });

    test('is only in a text field', () {
      final box = OsdHit(_box('box', 0, 0, 10, 10), Offset.zero);
      expect(box.caretAt(5, const FakeOsdTextMeasurer()), isNull);
    });

    // In Flutter's tests the letters of other scripts are boxes, but they stand
    // in their order.
    test('on the caret leaves it there, in both directions', () async {
      final fonts = await OsdTextMeasurer.load();
      for (final (text, measure, direction) in [
        ('abcdefghijklmnopqrst', const FakeOsdTextMeasurer(), null),
        (
          'abcdefghijklmnopqrst',
          const FakeOsdTextMeasurer(rightToLeft: true),
          null,
        ),
        ('Hollow Peak, the third season', fonts, null),
        ('Hollow Peak, the third season', fonts, TextDirection.rtl),
        ('नमस्ते', fonts, null),
        ('الموسم الثاني من المسلسل', fonts, null),
        ('الموسم الثاني من المسلسل', fonts, TextDirection.ltr),
        ('שלום', fonts, null),
        ('שלום ', fonts, null),
        ('abc אבג def', fonts, null),
        ('abc אבג def', fonts, TextDirection.rtl),
        ('abc ', fonts, TextDirection.rtl),
        ('a👨‍👩‍👧b', fonts, null),
      ]) {
        double xOf(int caret) => measure.caretX(
          text,
          20,
          FontWeight.w400,
          caret,
          direction: direction,
        );
        var caret = 0;
        for (final character in ['', ...text.characters]) {
          caret += character.length;
          final scene = search(text, caret: caret, direction: direction);
          final drawn = renderScene(scene, measure).split('\n').last;
          final x = double.parse(
            RegExp(r'\\pos\((.*?),').firstMatch(drawn)![1]!,
          );
          // In the middle of the two pixels the caret is wide.
          final hit = hitTest(scene, Offset(x + 1, 70), measure);
          final there = hit!.caretAt(x + 1, measure)!.caret;
          // Where two scripts meet, two places are at the same spot.
          expect(
            xOf(there),
            closeTo(xOf(caret), 0.01),
            reason: '$caret became $there in $text',
          );
        }
      }
    });
  });

  test('of 500 rows only the one under the pointer is measured', () {
    final measure = _Measurer();
    final parts = [
      OsdGroup(
        [
          for (var i = 0; i < 500; i++)
            OsdGroup([
              OsdText(
                'Episode $i',
                id: '$i',
                at: Offset.zero,
                size: 20,
                lineHeight: 40,
                width: 250,
                color: _white,
              ),
            ], offset: Offset(0, i * 40)),
        ],
        clip: const Rect.fromLTWH(0, 0, 300, 400),
        offset: const Offset(0, -8000),
      ),
    ];
    expect(_at(parts, 20, 90, measure), '202');
    expect(_at(parts, 290, 90, measure), isNull, reason: 'beside the text');
    expect(measure.measured, {'Episode 202'});
  });

  group('looking for a part', () {
    final scene = OsdScene([
      _box('here', 0, 0, 10, 10),
      OsdGroup(
        [
          OsdGroup([_box('there', 0, 500, 10, 10)], offset: const Offset(3, 4)),
          _box('faded', 0, 0, 10, 10),
        ],
        id: 'list',
        opacity: 0,
        clip: const Rect.fromLTWH(0, 0, 10, 10),
        offset: const Offset(100, 200),
      ),
      _box('here', 20, 0, 10, 10),
    ]);
    OsdHit? find(String id) => findPart(scene, (part) => part.id == id);

    test('finds it out of view and faded out, and how far it was moved', () {
      expect(find('there')?.part.id, 'there');
      expect(find('there')?.offset, const Offset(103, 204));
      expect(find('faded')?.offset, const Offset(100, 200));
      expect(find('list')?.offset, Offset.zero);
      expect(find('gone'), isNull);
    });

    test('takes the topmost of several', () {
      expect((find('here')?.part as OsdBox?)?.rect.left, 20);
    });
  });
}

/// The box an event of [renderScene] draws, as far as its clip shows it, and
/// the id its colour stands for.
({String id, Rect area}) _drawnBox(String event) {
  if (event.isEmpty) return (id: '', area: Rect.zero);
  final [x, y] = RegExp(r'\\pos\((.*?)\)')
      .firstMatch(event)![1]!
      .split(',')
      .map(double.parse)
      .toList();
  final corners = RegExp(r'\}m 0 0 l (\S+) 0 \S+ (\S+)').firstMatch(event)!;
  var area = Rect.fromLTWH(
    x,
    y,
    double.parse(corners[1]!),
    double.parse(corners[2]!),
  );
  final clip = RegExp(r'\\clip\((.*?)\)').firstMatch(event);
  if (clip != null) {
    final [left, top, right, bottom] = clip[1]!
        .split(',')
        .map(double.parse)
        .toList();
    area = area.intersect(Rect.fromLTRB(left, top, right, bottom));
  }
  // ASS puts blue first, and the id is in the blue.
  final color = RegExp(r'\\1c&H(..)').firstMatch(event)![1]!;
  return (id: '${int.parse(color, radix: 16)}', area: area);
}
