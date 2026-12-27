import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show nodesWhere, withSemantics;
import '../../support/probes.dart';

const FormFactorPreset _tv = FormFactorPreset.tv;

final Finder _page = find.byType(NfTextPage);

/// A log of [count] entries, each of one short line.
List<NfTextPart> _entries(int count) => [
  for (var i = 0; i < count; i++) NfTextPart('entry $i'),
];

/// Entries of one line, and every seventh of twelve.
List<NfTextPart> _uneven(int count) => [
  for (var i = 0; i < count; i++)
    NfTextPart(
      i % 7 == 0
          ? ['entry $i', for (var l = 1; l < 12; l++) 'at frame $l'].join('\n')
          : 'entry $i',
    ),
];

NfTextPage _of(
  List<NfTextPart> parts, {
  bool mono = false,
  bool autofocus = false,
}) => NfTextPage(
  parts: parts,
  label: 'Logs',
  mono: mono,
  autofocus: autofocus,
  stopId: 'text',
);

ScrollPosition _at(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _page, matching: find.byType(Scrollable)),
    )
    .position;

TextStyle _styleOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

/// The numbers of the entries that show, whole or in part.
List<int> _shown(WidgetTester tester) {
  final box = tester.getRect(_page);
  return [
    for (final element in find.byType(Text).evaluate())
      if ((element.widget as Text).data case final data?
          when tester.getRect(find.byWidget(element.widget)).overlaps(box))
        if (RegExp(r'^entry (\d+)').firstMatch(data) case final match?)
          int.parse(match[1]!),
  ]..sort();
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// The page for a log and for licences (plan 6F, R3).
void main() {
  group('the text', () {
    for (final (preset, size, line) in const [
      (FormFactorPreset.phonePortrait, 12.0, 18.0),
      (FormFactorPreset.tabletLandscape, 12.0, 18.0),
      (FormFactorPreset.desktop, 13.0, 20.0),
      (_tv, 11.0, 16.0),
    ]) {
      testWidgets('${preset.name}: $size on a line of $line', (tester) async {
        for (final mono in [false, true]) {
          await pumpKit(tester, _of(_entries(3), mono: mono), preset: preset);
          final style = _styleOf(tester, 'entry 0');
          expect(style.fontSize, size);
          expect(style.fontSize! * style.height!, moreOrLessEquals(line));
          expect(
            [style.fontFamily, ...?style.fontFamilyFallback],
            mono
                ? ['monospace', 'Menlo', 'Consolas']
                : [NfFonts.qualifiedFamily, ...NfFonts.fallback],
          );
          expectColor(style.color!, 0xFFABABAB);
          expectColor(surfaceColor(tester, _page)!, 0xFF141414);
          expect(tester.getSize(find.text('entry 0')).height, line);
        }
      });
    }

    testWidgets('a heading, a warning and an error have their colours', (
      tester,
    ) async {
      await pumpKit(
        tester,
        _of(const [
          NfTextPart('22 December 2026', tone: NfTextTone.heading),
          NfTextPart('Warning: slow', tone: NfTextTone.warning),
          NfTextPart('Error: gone', tone: NfTextTone.error),
        ], mono: true),
      );
      final heading = _styleOf(tester, '22 December 2026');
      expect(heading.fontWeight, FontWeight.w600);
      expect(heading.fontFamily, NfFonts.qualifiedFamily);
      expectColor(heading.color!, 0xFFF5F5F5);
      expectColor(_styleOf(tester, 'Warning: slow').color!, 0xFFFFC107);
      expectColor(_styleOf(tester, 'Error: gone').color!, 0xFFFF8A8A);
    });

    testWidgets('a part is set in by its steps, and a line parts two texts', (
      tester,
    ) async {
      await pumpKit(
        tester,
        _of(const [
          NfTextPart('one'),
          NfTextPart('two', indent: 2),
          NfTextPart('three'),
          NfTextPart('four', divided: true),
        ]),
      );
      double top(String text) => tester.getRect(find.text(text)).top;
      double left(String text) => tester.getRect(find.text(text)).left;
      expect(left('one'), left('three'));
      expect(left('two') - left('one'), 32);
      final apart = top('three') - top('two');
      expect(top('four') - top('three'), greaterThan(apart));
      // The first part of all has no line over it, whatever it says.
      await pumpKit(tester, _of(const [NfTextPart('one', divided: true)]));
      expect(
        tester.getRect(find.text('one')).top - tester.getRect(_page).top,
        12,
      );
    });

    testWidgets('it goes from left to right in a right-to-left app, and the '
        'thumb stands at the left', (tester) async {
      await pumpKit(tester, _of(_entries(200)), direction: TextDirection.rtl);
      final page = tester.getRect(_page);
      final text = tester.renderObject<RenderParagraph>(find.text('entry 0'));
      expect(text.textDirection, TextDirection.ltr);
      expect(tester.getRect(find.text('entry 0')).left, page.left + 14);
      expect(scrollThumb(tester)!.center.dx, lessThan(page.left + 14));
    });

    testWidgets('at 200 % it wraps earlier, and nothing is cut off', (
      tester,
    ) async {
      final long = 'word ' * 60;
      await pumpKit(
        tester,
        _of([NfTextPart(long)]),
        preset: FormFactorPreset.phonePortrait,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final text = tester.renderObject<RenderParagraph>(find.text(long));
      expect(text.didExceedMaxLines, isFalse);
      expect(text.size.width, lessThanOrEqualTo(390 - 28));
      expect(text.size.height % 36, 0);
      expect(text.size.height, greaterThan(36 * 5));
    });
  });

  group('a long text', () {
    testWidgets('of thousands of parts builds those in sight alone', (
      tester,
    ) async {
      await pumpKit(tester, _of(_entries(4000)), preset: _tv);
      expect(find.byType(Text).evaluate().length, lessThan(60));
      expect(scrollThumb(tester), isNotNull);
    });

    testWidgets(
      'a part of 50,000 characters is drawn in pieces, and none of it '
      'is lost or doubled',
      (tester) async {
        // An emoji of several, an accent of its own and a letter outside the
        // first plane, so that a cut by the count would fall into one.
        const word = '👩‍👩‍👧e\u0301𝒳abc';
        final unbroken = word * (50000 ~/ word.length);
        final spaced = '$word ' * (6000 ~/ (word.length + 1));
        final lined = '$word $word\n' * (6000 ~/ (2 * word.length + 2));
        for (final text in [unbroken, spaced, lined]) {
          await pumpKit(
            tester,
            OverflowBox(
              alignment: Alignment.topCenter,
              maxHeight: 200000,
              child: _of([const NfTextPart('before'), NfTextPart(text)]),
            ),
            preset: FormFactorPreset.desktop,
          );
          final pieces = [
            for (final element in find.byType(Text).evaluate())
              (element.widget as Text).data!,
          ].sublist(1);
          expect(pieces.length, greaterThanOrEqualTo(text.length / 2000));
          for (final piece in pieces) {
            expect(piece.length, lessThanOrEqualTo(2000));
            expect(piece.characters.first, isNot(startsWith('\u200D')));
            // A letter that was cut in two would begin or end in half a pair.
            expect(piece.codeUnitAt(0) & 0xFC00, isNot(0xDC00));
            expect(piece.codeUnitAt(piece.length - 1) & 0xFC00, isNot(0xD800));
          }
          // The break that a piece was cut at stands between it and the next.
          final joined = pieces.join(identical(text, lined) ? '\n' : '');
          expect(joined.trimRight(), text.trimRight());
          // They stand together, as one part does.
          final rects = [
            // By their place: pieces of the same words look alike.
            for (var at = 1; at <= 3; at++)
              tester.getRect(find.byType(Text).at(at)),
          ];
          expect(rects[1].top, rects[0].bottom);
        }
      },
    );

    testWidgets('another list is another text', (tester) async {
      await pumpKit(tester, _of(const [NfTextPart('one')]));
      await pumpKit(tester, _of(const [NfTextPart('two')]));
      expect(find.text('one'), findsNothing);
      expect(find.text('two'), findsOneWidget);
    });

    testWidgets('it keeps its place when the device is turned', (tester) async {
      await pumpKit(
        tester,
        _of(_uneven(600)),
        preset: FormFactorPreset.phonePortrait,
      );
      _at(tester).jumpTo(4000);
      await tester.pumpAndSettle();
      final first = _shown(tester).first;
      expect(first, greaterThan(20));
      tester.view.physicalSize = FormFactorPreset.phoneLandscape.physicalSize;
      await tester.pumpAndSettle();
      expect(_shown(tester), contains(first));
    });
  });

  group('the keys', () {
    /// The page with a stop at its left and one over it.
    Widget between(List<NfTextPart> parts) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: AlignmentDirectional.topEnd,
          child: TestStop('over', size: Size(200, 40)),
        ),
        Expanded(
          child: Row(
            children: [
              const TestStop('beside', size: Size(100, 40)),
              Expanded(child: _of(parts, autofocus: true)),
            ],
          ),
        ),
      ],
    );

    testWidgets('on a TV an arrow moves three lines, and both ends stay', (
      tester,
    ) async {
      await pumpKit(tester, between(_entries(200)), preset: _tv);
      await tester.pumpAndSettle();
      expectFocus('text');
      await press(tester, 'U');
      expectFocus('text');
      expect(_at(tester).pixels, 0);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(_at(tester).pixels, 48);
      await press(tester, 'O');
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expect(_at(tester).pixels, 48);
      expectFocus('text');
      _at(tester).jumpTo(_at(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      _at(tester).jumpTo(_at(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      final end = _at(tester).pixels;
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(_at(tester).pixels, end);
      expectFocus('text');
      await press(tester, 'L');
      expectFocus('beside');
    });

    testWidgets('no press is lost while the last one still glides', (
      tester,
    ) async {
      await pumpKit(tester, _of(_entries(200), autofocus: true), preset: _tv);
      await tester.pumpAndSettle();
      await press(tester, 'DDDU', between: const Duration(milliseconds: 30));
      expect(_at(tester).isScrollingNotifier.value, isTrue);
      await tester.pumpAndSettle();
      expect(_at(tester).pixels, 96);
    });

    testWidgets('held it moves with each repeat, and stops with the key', (
      tester,
    ) async {
      await pumpKit(tester, _of(_entries(400), autofocus: true), preset: _tv);
      await tester.pumpAndSettle();
      await hold(tester, 'D', repeats: 10);
      expect(_at(tester).pixels, 11 * 48);
      expect(_at(tester).isScrollingNotifier.value, isFalse);
      // Held on at the top it stays in the text on every device.
      await hold(tester, 'U', repeats: 20);
      expect(_at(tester).pixels, 0);
      expectFocus('text');
    });

    testWidgets(
      'on a desktop ↑ at the top leaves, though not while it is held',
      (tester) async {
        await pumpKit(
          tester,
          between(_entries(200)),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(_at(tester).pixels, 60);
        await hold(tester, 'U', repeats: 5);
        expect(_at(tester).pixels, 0);
        expectFocus('text');
        await press(tester, 'U');
        expectFocus('over');
      },
    );

    testWidgets('a keyboard turns pages and goes to both ends', (tester) async {
      await pumpKit(
        tester,
        _of(_uneven(1500), autofocus: true),
        preset: FormFactorPreset.desktop,
      );
      final view = _at(tester).viewportDimension;
      await _key(tester, LogicalKeyboardKey.pageDown);
      expect(_at(tester).pixels, view - 20);
      await _key(tester, LogicalKeyboardKey.space);
      expect(_at(tester).pixels, 2 * (view - 20));
      await _key(tester, LogicalKeyboardKey.pageUp);
      expect(_at(tester).pixels, view - 20);
      await _key(tester, LogicalKeyboardKey.end);
      expect(_shown(tester).last, 1499);
      expect(_at(tester).pixels, _at(tester).maxScrollExtent);
      expect(
        tester.getRect(find.text('entry 1499')).bottom,
        moreOrLessEquals(tester.getRect(_page).bottom - 12, epsilon: 1),
      );
      await _key(tester, LogicalKeyboardKey.home);
      expect(_at(tester).pixels, 0);
      expect(_shown(tester).first, 0);
    });

    testWidgets('End is the end also where each part is longer than the last', (
      tester,
    ) async {
      await pumpKit(
        tester,
        _of([
          for (var i = 0; i < 200; i++)
            NfTextPart(
              [
                'entry $i',
                for (var l = 0; l < i; l++) 'at frame $l',
              ].join('\n'),
            ),
        ], autofocus: true),
        preset: FormFactorPreset.desktop,
      );
      await _key(tester, LogicalKeyboardKey.end);
      expect(_shown(tester).last, 199);
      expect(_at(tester).pixels, _at(tester).maxScrollExtent);
      // A long part is laid out in pieces: this is in the last one.
      expect(
        tester.getRect(find.textContaining('at frame 198')).bottom,
        moreOrLessEquals(tester.getRect(_page).bottom - 12, epsilon: 1),
      );
    });

    testWidgets('a key with Ctrl is a shortcut of somebody else', (
      tester,
    ) async {
      await pumpKit(
        tester,
        _of(_entries(200), autofocus: true),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(_at(tester).pixels, 0);
    });

    testWidgets('under Reduce Motion nothing glides', (tester) async {
      await pumpKit(
        tester,
        _of(_entries(200), autofocus: true),
        preset: _tv,
        reduceMotion: true,
      );
      await tester.pumpAndSettle();
      await press(tester, 'D');
      expect(_at(tester).pixels, 48);
    });
  });

  group('the focus', () {
    testWidgets('shows as an edge for keys, and not for a click, which gives '
        'the text the keys', (tester) async {
      await pumpKit(
        tester,
        _of(_entries(200)),
        preset: FormFactorPreset.desktop,
      );
      expect(ringVisible(tester, _page), isFalse);
      await tester.tapAt(
        tester.getCenter(_page),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expectFocus('text');
      expect(ringVisible(tester, _page), isFalse);
      await _key(tester, LogicalKeyboardKey.pageDown);
      expect(_at(tester).pixels, greaterThan(0));
      await press(tester, 'D');
      expect(ringVisible(tester, _page), isTrue);
    });

    testWidgets('a finger that scrolls takes no focus', (tester) async {
      await pumpKit(tester, _of(_entries(200)));
      await tester.drag(_page, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_at(tester).pixels, greaterThan(0));
      expect(focusedStopId(), isNot('text'));
    });

    testWidgets('its edge comes without building the text again', (
      tester,
    ) async {
      await pumpKit(tester, _of(_entries(200)), preset: _tv);
      await tester.pumpAndSettle();
      final before = tester.widget<Text>(find.text('entry 0'));
      stopNode('text')!.requestFocus();
      await tester.pumpAndSettle();
      expect(ringVisible(tester, _page), isTrue);
      expect(tester.widget<Text>(find.text('entry 0')), same(before));
    });
  });

  testWidgets('a screen reader hears what it is, then part by part', (
    tester,
  ) async {
    await withSemantics(tester, () async {
      await pumpKit(
        tester,
        _of(const [
          NfTextPart('Today', tone: NfTextTone.heading),
          NfTextPart('first entry'),
          NfTextPart('second entry'),
        ]),
        preset: FormFactorPreset.desktop,
      );
      expect(
        tester.getSemantics(_page),
        isSemantics(label: 'Logs', isFocusable: true),
      );
      expect(
        tester.getSemantics(find.text('Today')),
        isSemantics(label: 'Today', isHeader: true),
      );
      for (final entry in ['first entry', 'second entry']) {
        expect(nodesWhere(tester, (label) => label == entry), 1);
      }
    });
  });

  kitGolden(
    'nf_text_page',
    () => SizedBox(
      width: 360,
      height: 300,
      child: _of(const [
        NfTextPart('22 December 2026', tone: NfTextTone.heading),
        NfTextPart('20:14:03  Player: ready in 812 ms'),
        NfTextPart(
          '20:14:01  Warning: the first server gave no answer, going on with '
          'the second',
          tone: NfTextTone.warning,
        ),
        NfTextPart(
          '20:13:58  Error: the file ended early\n#0  open (reader:12)\n'
          '#1  play (session:40)',
          tone: NfTextTone.error,
        ),
        NfTextPart(
          'Permission is hereby granted, free of charge, to any person '
          'obtaining a copy',
          divided: true,
        ),
        NfTextPart('to deal in the Software without restriction', indent: 1),
        NfTextPart(
          'THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY '
          'KIND, EXPRESS OR IMPLIED',
        ),
        NfTextPart(
          'The end of it, which lies below the box and has to be '
          'scrolled to',
        ),
      ], autofocus: true),
    ),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      _tv,
    ],
  );
}
