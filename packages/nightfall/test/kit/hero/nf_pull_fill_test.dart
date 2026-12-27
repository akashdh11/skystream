import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show TransformLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/over_art.dart' show drawFine, expectReadsOverArt;
import 'package:sky_test/sky_test.dart';

import '../../support/artwork_fixtures.dart';
import '../../support/contrast.dart';
import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';

// The picture at the top of a page fills what opens over it where the page is pulled
// down past its start, as on an iPhone and with a Mac's trackpad (the owner, 29
// December 2026): Home's and Explore's, and a title's page with one column. A wide
// title page's is in `nf_title_backdrop_test.dart`.

const Color _white = Color(0xFFFFFFFF);
const Color _brown = Color(0xFF201406);
const String _picture = 'https://img.example/white.png';
const _art = ValueKey<String>('art');
const _name = ValueKey<String>('name');
const _shot = ValueKey<String>('shot');

const _slides = [
  NfHeroSlide(
    key: 'glass-harbor',
    title: 'Glass Harbor',
    backdropUrl: _picture,
    provider: 'Nimbus',
    type: 'Movie',
    genres: 'Sci-Fi · Drama',
    year: '2024',
    rating: '7.9',
  ),
  NfHeroSlide(key: 'b', title: 'Night Tide', backdropUrl: _picture),
];

/// The systems whose pages go down past their start, and the others.
const _pulled = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.macOS,
});
const _others = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.linux,
  TargetPlatform.windows,
});

Widget _home() => NfHero(
  id: 'hero',
  slides: _slides,
  positionLabel: (number, count) => '$number of $count',
);

/// A title's page with one column, over its own [ground].
Widget _title(ValueNotifier<Color> ground) => Builder(
  builder: (context) => NfTitleHero(
    art: const ColoredBox(key: _art, color: _white),
    ground: ground,
    artHeight: 500,
    name: Text(
      'Hollow Peak',
      key: _name,
      style: context.nf.typography.display.copyWith(
        color: context.nf.colors.text1,
      ),
    ),
    facts: const NfFactsRow(children: [NfFact('2026'), NfFact('48m')]),
    story: const SizedBox(height: 200),
    gutter: const EdgeInsetsDirectional.symmetric(horizontal: 20),
  ),
);

late FakeArtworkCacheManager _cache;

/// Pumps a page that begins with [top] and goes on for long, over [ground], the soft
/// colour from [foot] down.
Future<ScrollPosition> _pump(
  WidgetTester tester,
  Widget top, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  ValueNotifier<Color>? ground,
  double foot = 0,
}) async {
  _cache = FakeArtworkCacheManager(
    files: {
      _picture: [await pngFile(tester, 320, 180, color: _white)],
    },
  );
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  await pumpKit(
    tester,
    RepaintBoundary(
      key: _shot,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            if (ground != null)
              Positioned.fill(
                child: NfTitleGround(color: ground, foot: foot, scroll: scroll),
              ),
            CustomScrollView(
              controller: scroll,
              slivers: [
                SliverToBoxAdapter(child: top),
                const SliverToBoxAdapter(child: SizedBox(height: 3000)),
              ],
            ),
          ],
        ),
      ),
    ),
    preset: preset,
    direction: direction,
    around: (navigator) => NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: _cache,
      child: navigator,
    ),
  );
  await drawFine(tester);
  await settle(tester);
  // Past the picture's own fade.
  await tester.pump(const Duration(seconds: 1));
  return scroll.position;
}

/// Pulls the page down as the system's own hand does, and holds it there. Answers what
/// lets go of it.
Future<Future<void> Function()> _pull(WidgetTester tester) async {
  final from = tester.getCenter(find.byType(CustomScrollView));
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(from);
    for (var moved = 20.0; moved <= 260; moved += 20) {
      await pad.panZoomUpdate(from, pan: Offset(0, moved));
      await tester.pump(const Duration(milliseconds: 16));
    }
    return pad.panZoomEnd;
  }
  final finger = await tester.startGesture(from);
  for (var moved = 20.0; moved <= 260; moved += 20) {
    await finger.moveBy(const Offset(0, 20));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return finger.up;
}

/// No step of the light down [x], from the screen's top to [to], is one that an eye
/// finds as an edge.
void _expectNoEdge(DrawnPixels pixels, int x, int to, {required String why}) {
  for (var y = 1; y <= to; y++) {
    expect(
      (pixels.at(x, y).r - pixels.at(x, y - 1).r).abs(),
      lessThan(.04),
      reason: '$why at $x, $y',
    );
  }
}

RenderObject _fill(WidgetTester tester) =>
    tester.renderObject(find.byType(NfPullFill).first);

void main() {
  // The image cache outlives a test.
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  for (final direction in TextDirection.values) {
    testWidgets(
      'Home\'s picture fills what a pull opens over it, and the words go down with the page and read as ever: ${direction.name}',
      (tester) async {
        final preset = defaultTargetPlatform == TargetPlatform.macOS
            ? FormFactorPreset.desktop
            : FormFactorPreset.phonePortrait;
        final page = await _pump(
          tester,
          _home(),
          preset: preset,
          direction: direction,
        );
        final art = find.byKey(const ValueKey<String>('nf.hero.art'));
        final picture = find.byType(NfArtwork).first;
        final title = find.text('Glass Harbor');
        final artBefore = tester.getRect(art);
        final before = tester.getRect(picture);
        final titleBefore = tester.getRect(title);
        expect(before.top, 0);

        final letGo = await _pull(tester);
        final pull = -page.pixels;
        expect(pull, greaterThan(40));
        // The page's own things go with it, and the picture's foot too. Its top stays.
        expect(tester.getRect(title), titleBefore.shift(Offset(0, pull)));
        expect(tester.getRect(art), artBefore.shift(Offset(0, pull)));
        final after = tester.getRect(picture);
        expect(after.top, moreOrLessEquals(0, epsilon: .01));
        expect(after.bottom, moreOrLessEquals(before.bottom + pull));
        // As a picture grows: to both sides alike, and as much as it does down.
        expect(after.center.dx, moreOrLessEquals(before.center.dx));
        expect(
          after.width / before.width,
          moreOrLessEquals(after.height / before.height),
        );
        await expectReadsOverArt(
          tester,
          find.byType(NfHero),
          reason: 'pulled ${pull.round()}',
        );
        final pixels = await DrawnPixels.of(tester, find.byKey(_shot));
        final width = preset.logicalSize.width.toInt();
        // Where no words stand, past the page's gutter.
        final x = direction == TextDirection.ltr ? width - 4 : 4;
        expect(pixels.at(x, 1).computeLuminance(), greaterThan(.4));
        _expectNoEdge(
          pixels,
          x,
          (artBefore.bottom + pull).ceil() + 20,
          why: direction.name,
        );

        await letGo();
        await tester.pumpAndSettle();
        expect(tester.getRect(picture), before);
        expect(_fill(tester).debugLayer, isNull);
      },
      variant: _pulled,
    );
  }

  testWidgets(
    'a title\'s picture fills it too, its shade with it, and it goes into the page\'s soft colour without an edge',
    (tester) async {
      final ground = ValueNotifier(_brown);
      addTearDown(ground.dispose);
      final page = await _pump(
        tester,
        _title(ground),
        ground: ground,
        foot: 500,
      );
      final before = tester.getRect(find.byKey(_art));
      final nameBefore = tester.getRect(find.byKey(_name));
      final letGo = await _pull(tester);
      final pull = -page.pixels;
      expect(pull, greaterThan(40));
      expect(
        tester.getRect(find.byKey(_name)),
        nameBefore.shift(Offset(0, pull)),
      );
      final after = tester.getRect(find.byKey(_art));
      expect(after.top, moreOrLessEquals(0, epsilon: .01));
      expect(after.bottom, moreOrLessEquals(500 + pull));
      expect(after.center.dx, moreOrLessEquals(before.center.dx));
      await expectReadsOverArt(
        tester,
        find.byType(NfTitleHero),
        reason: 'pulled ${pull.round()}',
      );
      final pixels = await DrawnPixels.of(tester, find.byKey(_shot));
      for (final x in [4, 386]) {
        expect(pixels.at(x, 1).computeLuminance(), greaterThan(.6));
        _expectNoEdge(pixels, x, 500 + pull.ceil() + 60, why: 'a title');
        final foot = pixels.at(x, 500 + pull.ceil() + 1);
        expect(foot.r, closeTo(_brown.r, .02));
        expect(foot.b, closeTo(_brown.b, .02));
      }

      await letGo();
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(_art)), before);
    },
    variant: _pulled,
  );

  testWidgets(
    'a page that nobody pulls has no layer for it and draws nothing for a scroll, and a pull builds nothing',
    (tester) async {
      var builds = 0;
      final page = await _pump(
        tester,
        NfPullFill(
          child: Builder(
            builder: (context) {
              builds++;
              // With a layer of its own, as a picture has: what moves such a one
              // needs a layer too.
              return const RepaintBoundary(
                child: SizedBox(key: _art, height: 400),
              );
            },
          ),
        ),
      );
      final fill = _fill(tester);
      expect(fill.debugLayer, isNull);
      for (final to in [1.0, 120.0, 380.0, 60.0, 0.0]) {
        page.jumpTo(to);
        expect(fill.debugNeedsPaint, isFalse, reason: '$to');
        await tester.pump();
        expect(fill.debugLayer, isNull, reason: '$to');
      }
      final letGo = await _pull(tester);
      expect(fill.debugLayer, isA<TransformLayer>());
      await letGo();
      await tester.pumpAndSettle();
      expect(fill.debugLayer, isNull);
      expect(builds, 1);
      // Nothing of it still listens once it has gone.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
    variant: _pulled,
  );

  testWidgets('it follows another scroll of its page', (tester) async {
    final first = ScrollController(), second = ScrollController();
    final scroll = ValueNotifier(first);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    addTearDown(scroll.dispose);
    await pumpKit(
      tester,
      ValueListenableBuilder(
        valueListenable: scroll,
        builder: (context, scroll, child) => CustomScrollView(
          controller: scroll,
          slivers: [
            SliverToBoxAdapter(child: child),
            const SliverToBoxAdapter(child: SizedBox(height: 3000)),
          ],
        ),
        child: const NfPullFill(child: SizedBox(key: _art, height: 400)),
      ),
    );
    scroll.value = second;
    await tester.pump();
    second.jumpTo(-50);
    await tester.pump();
    expect(tester.getRect(find.byKey(_art)).top, moreOrLessEquals(0));
    expect(tester.getRect(find.byKey(_art)).bottom, moreOrLessEquals(450));
    await tester.pumpAndSettle();
  }, variant: _pulled);

  testWidgets('where no page goes past its start there is nothing of it', (
    tester,
  ) async {
    await _pump(
      tester,
      const NfPullFill(child: SizedBox(key: _art, height: 400)),
    );
    expect(_fill(tester), same(tester.renderObject(find.byKey(_art))));
  }, variant: _others);

  testWidgets('nor is there out of a page that scrolls', (tester) async {
    await pumpKit(
      tester,
      const NfPullFill(child: SizedBox(key: _art, height: 400)),
    );
    expect(_fill(tester), same(tester.renderObject(find.byKey(_art))));
  }, variant: _pulled);

  testWidgets('a TV\'s card has none', (tester) async {
    await _pump(tester, _home(), preset: FormFactorPreset.tv);
    expect(find.byType(NfHero), findsOneWidget);
    expect(find.byType(NfPullFill), findsNothing);
  });
}
