import 'dart:math' as math;
import 'dart:typed_data' show ByteData;

import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../flutter_test_config.dart' show findMaterialIconsFont;
import '../../support/kit_harness.dart';

// Plan 3S, Task 3S-1a, decisions 2 and 3 (the program lead's second
// condition): the words over the art as text grows, off a TV. What goes when
// they don't fit, and in which order; that the buttons and the dashes are
// always whole; titles of one line and of two; right-to-left text; and a
// phone's cutout. `hero_layout_test.dart` holds the arithmetic, and this reads
// what is laid out.

const String _long = 'The Long Way Round the Lighthouse at Glass Harbor';

NfHeroSlide _slide(
  String key, {
  String title = 'Glass Harbor',
  bool words = true,
}) => NfHeroSlide(
  key: key,
  title: title,
  provider: words ? 'Nimbus' : null,
  type: words ? 'Movie' : null,
  genres: words ? 'Sci-Fi · Drama · Mystery' : null,
  year: words ? '2024' : null,
  rating: words ? '7.9' : null,
);

/// More info and Bookmark: a button of each shape.
List<NfHeroAction> _actions(int slide) => [
  NfHeroAction(
    id: 'info',
    label: 'More info',
    onPressed: () {},
    icon: NfIcons.info,
  ),
  NfHeroAction(
    id: 'bookmark',
    label: 'Bookmark',
    onPressed: () {},
    kind: NfHeroActionKind.icon,
    icon: NfIcons.bookmark,
  ),
];

/// The hero as a page's first band, which may be taller than the window.
Widget _hero(
  List<NfHeroSlide> slides, {
  int initialSlide = 0,
  double contentTopInset = 0,
}) => SingleChildScrollView(
  child: NfHero(
    id: 'hero',
    slides: slides,
    positionLabel: (number, count) => '$number of $count',
    actionsFor: _actions,
    initialSlide: initialSlide,
    contentTopInset: contentTopInset,
  ),
);

Finder _part(String name) => find.byKey(ValueKey<String>('nf.hero.$name'));

final Finder _art = _part('art');
final Finder _content = _part('content');
final Finder _title = _part('title');
final Finder _meta = _part('meta');
final Finder _buttons = _part('actions');
final Finder _dashes = _part('dashes');

/// Pumps [hero] on [preset]'s device, in [window] when it isn't the preset's.
Future<void> _pump(
  WidgetTester tester,
  Widget hero, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? window,
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
}) async {
  await pumpKit(
    tester,
    hero,
    preset: preset,
    textScale: textScale,
    direction: direction,
  );
  if (window != null) {
    tester.view.physicalSize = window * preset.devicePixelRatio;
    await tester.pump();
  }
}

/// The parts on screen, from the top down: none lies over the next, every one
/// is inside the art and under [topInset], and the buttons and the dashes are
/// there, whole.
List<String> _shown(
  WidgetTester tester, {
  double topInset = 0,
  required String why,
}) {
  expect(tester.takeException(), isNull, reason: why);
  final art = tester.getRect(_art);
  final shown = <String>[];
  var above = topInset;
  for (final (name, part) in [
    ('title', _title),
    ('meta', _meta),
    ('buttons', _buttons),
    ('dashes', _dashes),
  ]) {
    if (part.evaluate().isEmpty) continue;
    final box = tester.getRect(part);
    expect(box.top, greaterThanOrEqualTo(above - .01), reason: '$why: $name');
    expect(box.left, greaterThanOrEqualTo(art.left), reason: '$why: $name');
    expect(box.right, lessThanOrEqualTo(art.right), reason: '$why: $name');
    above = box.bottom;
    shown.add(name);
  }
  expect(above, lessThan(art.bottom), reason: why);
  expect(shown, containsAllInOrder(['title', 'buttons', 'dashes']));
  expect(
    [
      tester.getSize(find.byType(NfButton)).height,
      tester.getSize(find.byType(NfIconButton)).height,
      tester.getSize(_dashes).height,
    ],
    [tester.getSize(_buttons).height, tester.getSize(_buttons).height, 4],
    reason: why,
  );
  return shown;
}

void main() {
  testWidgets(
    'at 200 % text the title\'s third line goes first, which a short window has none of, then the meta row, and the title\'s second line last; the buttons and the dashes stay whole (plan 7C)',
    (tester) async {
      const all = ['title', 'meta', 'buttons', 'dashes'];
      const bare = ['title', 'buttons', 'dashes'];
      for (final (preset, window) in const [
        (FormFactorPreset.phonePortrait, null),
        (FormFactorPreset.phonePortrait, Size(360, 640)),
        (FormFactorPreset.phonePortrait, Size(320, 568)),
        (FormFactorPreset.phoneLandscape, null),
        (FormFactorPreset.phoneLandscape, Size(640, 360)),
        (FormFactorPreset.tabletLandscape, null),
        (FormFactorPreset.tabletLandscape, Size(1024, 768)),
        (FormFactorPreset.tabletPortrait, null),
        (FormFactorPreset.desktop, null),
        (FormFactorPreset.desktop, Size(1280, 720)),
        (FormFactorPreset.desktopNarrow, null),
      ]) {
        final height = (window ?? preset.logicalSize).height;
        final short = height < 480;
        final seen = <(int, List<String>)>[];
        // What a screen lays over the art's top takes more and more of it, as
        // far as the hero grows with it.
        final most = math.max(560, height * .75);
        for (var topInset = 0.0; topInset <= most; topInset += 20) {
          final why =
              '${preset.name} ${window ?? preset.logicalSize} under $topInset';
          await _pump(
            tester,
            _hero([
              _slide('a', title: _long),
              _slide('b'),
            ], contentTopInset: topInset),
            preset: preset,
            window: window,
            textScale: 2,
          );
          final shown = _shown(tester, topInset: topInset, why: why);
          final lines = tester
              .widget<Text>(
                find.descendant(of: _title, matching: find.byType(Text)),
              )
              .maxLines!;
          if (seen.isEmpty ||
              seen.last.$1 != lines ||
              seen.last.$2.length != shown.length) {
            seen.add((lines, shown));
          }
        }
        // Where a window starts depends on its height, and the order doesn't.
        final order = [if (!short) (3, all), (2, all), (2, bare), (1, bare)];
        final from = order.length - seen.length;
        expect(
          [for (final (lines, parts) in seen) '$lines $parts'],
          [for (final (lines, parts) in order.skip(from)) '$lines $parts'],
          reason: '${preset.name} ${window ?? preset.logicalSize}',
        );
      }
    },
  );

  testWidgets(
    'a title whose letters come from another font, as in Kannada, has higher lines in large text: a line of it or the meta row goes for them, none starts over the inset, and the hero is as high as with any title (plan 7C)',
    (tester) async {
      // No font for Kannada is here. The icons' own stands in for it: it is set
      // higher on its line too. The letters that Instrument Sans has none for
      // are looked for in this family first.
      await tester.runAsync(() async {
        final bytes = await findMaterialIconsFont()!.readAsBytes();
        final loader = FontLoader(NfFonts.fallback.first)
          ..addFont(Future.value(ByteData.sublistView(bytes)));
        await loader.load();
      });
      final title = _long.replaceAll(' ', '\ue037 ');
      for (final (preset, window) in const [
        (FormFactorPreset.phonePortrait, null),
        (FormFactorPreset.phonePortrait, Size(360, 640)),
        (FormFactorPreset.phoneLandscape, null),
        (FormFactorPreset.tabletPortrait, null),
        (FormFactorPreset.desktopNarrow, null),
      ]) {
        final height = (window ?? preset.logicalSize).height;
        for (final scale in const [1.5, 2.0]) {
          for (var topInset = 0.0; topInset <= height * .4; topInset += 20) {
            final why =
                '${preset.name} ${window ?? preset.logicalSize} at $scale under $topInset';
            Future<double> pump(String title) async {
              await _pump(
                tester,
                _hero([
                  _slide('a', title: title),
                  _slide('b'),
                ], contentTopInset: topInset),
                preset: preset,
                window: window,
                textScale: scale,
              );
              _shown(tester, topInset: topInset, why: why);
              return tester.getSize(_art).height;
            }

            final usual = await pump(_long);
            final line =
                tester.getSize(_title).height /
                tester
                    .widget<Text>(
                      find.descendant(of: _title, matching: find.byType(Text)),
                    )
                    .maxLines!;
            expect(await pump(title), usual, reason: why);
            final lines = tester
                .widget<Text>(
                  find.descendant(of: _title, matching: find.byType(Text)),
                )
                .maxLines!;
            expect(
              tester.getSize(_title).height / lines,
              greaterThan(line + 1),
              reason: '$why: its lines are higher, or this tests nothing',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'a title of one line leaves no hole: the words stand on the buttons, whose place is the same on every slide, in both directions',
    (tester) async {
      final slides = [
        _slide('a'),
        _slide('b', title: _long),
        _slide('c', words: false),
      ];
      for (final (preset, line, gaps, actions) in const [
        (FormFactorPreset.phonePortrait, 37.4, 12.0, 16.0),
        (FormFactorPreset.phoneLandscape, 37.4, 10.0, 10.0),
        (FormFactorPreset.tabletPortrait, 48.4, 12.0, 16.0),
        (FormFactorPreset.desktop, 48.4, 14.0, 18.0),
      ]) {
        for (final direction in TextDirection.values) {
          final rtl = direction == TextDirection.rtl;
          Rect? buttons;
          for (final (slide, lines) in const [(0, 1), (1, 2), (2, 1)]) {
            final why = '${preset.name} ${direction.name}, slide $slide';
            await _pump(
              tester,
              _hero(slides, initialSlide: slide),
              preset: preset,
              direction: direction,
            );
            final shown = _shown(tester, why: why);
            expect(
              shown,
              slide == 2
                  ? ['title', 'buttons', 'dashes']
                  : ['title', 'meta', 'buttons', 'dashes'],
              reason: why,
            );
            final title = tester.getRect(_title);
            expect(
              title.height,
              moreOrLessEquals(lines * line, epsilon: 1.2),
              reason: why,
            );
            // Each line stands on the next.
            expect(
              tester.getRect(_buttons).top -
                  tester.getRect(slide == 2 ? _title : _meta).bottom,
              moreOrLessEquals(actions),
              reason: why,
            );
            if (slide != 2) {
              expect(
                tester.getRect(_meta).top - title.bottom,
                moreOrLessEquals(gaps),
                reason: why,
              );
            }
            // Every line starts where the words do.
            final content = tester.getRect(_content);
            for (final part in [_meta, _buttons, _dashes]) {
              if (part.evaluate().isEmpty) continue;
              final box = tester.getRect(part);
              expect(
                rtl ? box.right : box.left,
                moreOrLessEquals(rtl ? content.right : content.left),
                reason: '$why: $part',
              );
            }
            buttons ??= tester.getRect(_buttons);
            expect(tester.getRect(_buttons).top, buttons.top, reason: why);
          }
        }
      }
      // So too as one hero pages from one title to the next.
      await _pump(tester, _hero(slides));
      for (final lines in [1, 2, 1, 2]) {
        expect(
          tester.getSize(_title).height,
          moreOrLessEquals(lines * 37.4, epsilon: 1.2),
        );
        await tester.fling(
          find.ancestor(of: _art, matching: find.byType(NfInteractive)).first,
          Offset(lines == 1 ? -300 : 300, 0),
          1500,
        );
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'the words, the buttons and the dashes keep clear of a 59 dp cutout on either side of a phone held sideways, with the art under it',
    (tester) async {
      tester.view.viewPadding = const FakeViewPadding(
        left: 59 * 3,
        right: 59 * 3,
      );
      addTearDown(tester.view.resetViewPadding);
      for (final window in const [Size(844, 390), Size(640, 360)]) {
        for (final direction in TextDirection.values) {
          final why = '$window ${direction.name}';
          await _pump(
            tester,
            _hero([_slide('a', title: _long), _slide('b')]),
            preset: FormFactorPreset.phoneLandscape,
            window: window,
            direction: direction,
          );
          _shown(tester, why: why);
          final art = tester.getRect(_art);
          expect([art.left, art.right], [0, window.width], reason: why);
          for (final part in [_title, _meta, _buttons, _dashes]) {
            final box = tester.getRect(part);
            expect(box.left, greaterThanOrEqualTo(79), reason: '$why: $part');
            expect(
              window.width - box.right,
              greaterThanOrEqualTo(79),
              reason: '$why: $part',
            );
          }
        }
      }
    },
  );
}
