import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/hero/hero_layout.dart'
    show HeroFrame, HeroLayout, HeroPlaces;
import 'package:sky_test/sky_test.dart';

import '../../support/artwork_fixtures.dart';
import '../../support/contrast.dart' show DrawnPixels;
import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';

// The owner, 26 December 2026: "home carousel image is not showing most of the
// time". Most providers give a title a poster and no backdrop, so the hero shows
// that: over the whole art where it stands upright, and anywhere else its light
// over the art and the poster itself at the end.

const String _poster = 'https://img.example/poster-0.png';
const String _poster1 = 'https://img.example/poster-1.png';
const String _backdrop = 'https://img.example/backdrop-0.png';
const Map<String, String> _headers = {'Referer': 'https://nimbus.example/'};

const NfHeroSlide _postered = NfHeroSlide(
  key: 'glass-harbor',
  title: 'Glass Harbor',
  posterUrl: _poster,
  posterHeaders: _headers,
  type: 'Movie',
);
const List<NfHeroSlide> _slides = [
  _postered,
  NfHeroSlide(key: 'b', title: 'Night Tide', posterUrl: _poster1),
  NfHeroSlide(key: 'c', title: 'Low Water', posterUrl: _poster),
  NfHeroSlide(key: 'd', title: 'Salt Line', posterUrl: _poster1),
  NfHeroSlide(key: 'e', title: 'Paper Moon', posterUrl: _poster),
];

const List<FormFactorPreset> _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.tabletLandscape,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

Finder _part(String name) => find.byKey(ValueKey<String>('nf.hero.$name'));

/// The artworks of the slot that shows, which paints last.
Finder _drawn(WidgetTester tester) {
  final slot = find.byElementPredicate((element) {
    final key = element.widget.key;
    return (key == const ValueKey<String>('nf.hero.slot.0') ||
            key == const ValueKey<String>('nf.hero.slot.1')) &&
        (element.widget as FadeTransition).opacity.value == 1;
  });
  return find.descendant(of: slot, matching: find.byType(NfArtwork));
}

/// Shows [slides], or those that [anew] holds, whose new ones the hero is given.
Future<FakeArtworkCacheManager> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  List<NfHeroSlide> slides = _slides,
  ValueNotifier<List<NfHeroSlide>>? anew,
}) async {
  final held = anew ?? ValueNotifier(slides);
  if (anew == null) addTearDown(held.dispose);
  final cache = FakeArtworkCacheManager(
    files: {
      for (final url in [_poster, _poster1])
        url: [await pngFile(tester, 200, 300, color: const Color(0xFFD0A040))],
      _backdrop: [await pngFile(tester, 320, 180)],
    },
  );
  await pumpKit(
    tester,
    Material(
      type: MaterialType.transparency,
      child: Align(
        alignment: Alignment.topCenter,
        child: ValueListenableBuilder(
          valueListenable: held,
          builder: (context, slides, _) => NfHero(
            id: 'hero',
            slides: slides,
            positionLabel: (number, count) => '$number of $count',
            queueLabel: 'Up Next',
            pauseLabel: 'Pause',
            playLabel: 'Play',
            actionsFor: (_) => [
              NfHeroAction(
                id: 'play',
                label: 'Play',
                kind: NfHeroActionKind.primary,
                icon: NfIcons.play,
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    ),
    preset: preset,
    around: (navigator) => NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: cache,
      child: navigator,
    ),
  );
  await settle(tester);
  await tester.pump(const Duration(seconds: 1));
  expect(tester.takeException(), isNull);
  return cache;
}

Future<HeroLayout> _layoutOn(
  WidgetTester tester,
  FormFactorPreset preset, {
  Size? window,
  double topInset = 0,
}) async {
  HeroLayout? layout;
  final page = Builder(
    builder: (context) {
      layout = HeroLayout.of(context, meta: true, next: 6, topInset: topInset);
      return const SizedBox.shrink();
    },
  );
  await pumpKit(tester, page, preset: preset);
  if (window != null) {
    tester.view.physicalSize = window * tester.view.devicePixelRatio;
    await tester.pump();
  }
  return layout!;
}

void main() {
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  testWidgets(
    'on a phone held upright a poster covers the art; on any other device its light does, and the poster stands at the end, clear of the words, the queue and the buttons, whole',
    (tester) async {
      for (final preset in _presets) {
        final why = preset.name;
        final cache = await _pump(tester, preset: preset);
        final art = tester.getRect(_part('art'));
        final drawn = [
          for (final it in tester.widgetList<NfArtwork>(_drawn(tester)))
            (it.kind, it.url),
        ];
        final places = [
          for (final element in _drawn(tester).evaluate())
            tester.getRect(find.byElementPredicate((it) => it == element)),
        ];
        expect(places.first.size, art.size, reason: why);
        if (preset == FormFactorPreset.phonePortrait) {
          expect(drawn, [(ArtworkKind.poster, _poster)], reason: why);
        } else {
          expect(drawn, [
            (ArtworkKind.posterLight, _poster),
            (ArtworkKind.poster, _poster),
          ], reason: why);
          final card = places.last;
          expect(card.width / card.height, closeTo(2 / 3, .01), reason: why);
          expect(card.height, greaterThanOrEqualTo(120), reason: why);
          expect(art.contains(card.topLeft), isTrue, reason: why);
          expect(art.contains(card.bottomRight), isTrue, reason: why);
          for (final other in [
            _part('title'),
            _part('meta'),
            _part('discs'),
            find.byType(NfHeroQueue),
          ]) {
            if (other.evaluate().isEmpty) continue;
            expect(
              tester.getRect(other).overlaps(card),
              isFalse,
              reason: '$why: $other',
            );
          }
        }
        // One download for both, with the headers its site wants.
        final asked = cache.requests.where((it) => it.url == _poster);
        expect(asked, isNotEmpty, reason: why);
        expect(asked.first.headers, _headers, reason: why);
      }
    },
  );

  testWidgets(
    'a slide with a backdrop shows that alone, and one with neither the surface',
    (tester) async {
      for (final (slide, kinds) in const [
        (
          NfHeroSlide(
            key: 'a',
            title: 'Glass Harbor',
            backdropUrl: _backdrop,
            posterUrl: _poster,
          ),
          [(ArtworkKind.backdrop, _backdrop)],
        ),
        (
          // A blank address is none.
          NfHeroSlide(
            key: 'a',
            title: 'Glass Harbor',
            backdropUrl: '',
            posterUrl: _poster,
          ),
          [(ArtworkKind.posterLight, _poster), (ArtworkKind.poster, _poster)],
        ),
        (
          NfHeroSlide(key: 'a', title: 'Glass Harbor'),
          [(ArtworkKind.backdrop, '')],
        ),
      ]) {
        final cache = await _pump(tester, slides: [slide]);
        expect([
          for (final it in tester.widgetList<NfArtwork>(_drawn(tester)))
            (it.kind, it.url ?? ''),
        ], kinds);
        expect(cache.requestedUrls.toSet(), {
          for (final (_, url) in kinds)
            if (url.isNotEmpty) url,
        });
      }
    },
  );

  // A provider was found whose backdrops all lead nowhere, beside posters that
  // show (26 December 2026).
  testWidgets(
    "a backdrop that can't be had gives way to the slide's poster, in the art "
    'and in the queue, with no sign of a failure, and is asked for no more',
    (tester) async {
      String gone(int slide) => 'https://img.example/gone-$slide.png';
      final slides = [
        for (final (index, poster) in const [
          _poster,
          _poster1,
          _poster,
        ].indexed)
          NfHeroSlide(
            key: '$index',
            title: 'Title $index',
            backdropUrl: gone(index),
            posterUrl: poster,
          ),
      ];
      for (final preset in _presets) {
        final why = preset.name;
        final cache = await _pump(tester, preset: preset, slides: slides);
        List<(ArtworkKind, String?)> drawn() => [
          for (final it in tester.widgetList<NfArtwork>(_drawn(tester)))
            (it.kind, it.url),
        ];
        List<(ArtworkKind, String?)> posterOf(String url) => [
          if (preset != FormFactorPreset.phonePortrait)
            (ArtworkKind.posterLight, url),
          (ArtworkKind.poster, url),
        ];
        expect(drawn(), posterOf(_poster), reason: why);
        // The next slide's is found out while it is hidden, so its turn starts
        // with its poster. Twice round.
        for (final url in [_poster1, _poster, _poster, _poster1]) {
          await tester.pump(const Duration(seconds: 5));
          // The turn waits for the next picture, which is decoded in real time.
          bool turned() => listEquals(drawn(), posterOf(url));
          for (var frame = 0; frame < 6 || !turned() && frame < 100; frame++) {
            await settle(tester);
            await tester.pump(const Duration(milliseconds: 16));
            expect(find.byIcon(NfIcons.imageOff), findsNothing, reason: why);
          }
          await tester.pump(const Duration(seconds: 1));
          expect(drawn(), posterOf(url), reason: why);
        }
        for (final thumb in tester.widgetList<NfArtwork>(
          find.descendant(
            of: find.byType(NfHeroQueue),
            matching: find.byType(NfArtwork),
          ),
        )) {
          expect(thumb.kind, ArtworkKind.poster, reason: why);
        }
        for (var slide = 0; slide < slides.length; slide++) {
          expect(
            cache.requestedUrls.where((url) => url == gone(slide)),
            hasLength(1),
            reason: '$why: slide $slide',
          );
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    },
  );

  for (final poster in [_poster, null]) {
    testWidgets(
      'backdrops that failed are asked for again when the hero is given its slides anew, the same ones too: the one that shows at once, the next before its turn (${poster == null ? 'no poster' : 'a poster stood in'})',
      (tester) async {
        String late(int slide) => 'https://img.example/late-$slide.png';
        List<NfHeroSlide> loaded() => [
          for (var slide = 0; slide < 3; slide++)
            NfHeroSlide(
              key: '$slide',
              title: 'Title $slide',
              backdropUrl: late(slide),
              posterUrl: poster,
            ),
        ];
        final slides = ValueNotifier(loaded());
        addTearDown(slides.dispose);
        final cache = await _pump(tester, anew: slides);
        List<String?> drawn() => [
          for (final it in tester.widgetList<NfArtwork>(_drawn(tester))) it.url,
        ];
        int asked(int slide) =>
            cache.requestedUrls.where((url) => url == late(slide)).length;
        expect(drawn(), poster == null ? [late(0)] : [poster, poster]);
        // The one that shows, and the next one, in its precache.
        final before = [asked(0), asked(1)];
        expect(before, everyElement(greaterThan(0)));
        // Without a load of Home's nothing is asked for again.
        await tester.pump(const Duration(seconds: 1));
        expect([asked(0), asked(1)], before);

        // The connection is back, and Home loads.
        for (var slide = 0; slide < 3; slide++) {
          cache.files[late(slide)] = [await pngFile(tester, 320, 180)];
        }
        slides.value = loaded();
        await tester.pump();
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(drawn(), [late(0)]);
        expect(asked(0), greaterThan(before[0]));
        expect(asked(1), greaterThan(before[1]), reason: 'before its turn');
        expect(
          find.descendant(
            of: _drawn(tester),
            matching: find.byIcon(NfIcons.imageOff),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: _drawn(tester), matching: find.byType(RawImage)),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    "a backdrop that can't be had is marked so where the slide has no poster",
    (tester) async {
      await _pump(
        tester,
        slides: const [
          NfHeroSlide(
            key: 'a',
            title: 'Glass Harbor',
            backdropUrl: 'https://img.example/gone.png',
          ),
        ],
      );
      expect(find.byIcon(NfIcons.imageOff), findsOneWidget);
    },
  );

  testWidgets(
    'the light of a poster is a few pixels in the memory, however large the window',
    (tester) async {
      await _pump(tester, slides: const [_postered]);
      // The poster itself, at the size it is drawn at, and 48 by 72 pixels.
      final card = tester.getSize(_drawn(tester).last);
      final whole = card.width * card.height * 4;
      expect(imageCache.currentSizeBytes, lessThan(whole * 1.25 + 48 * 72 * 4));
      expect(imageCache.currentSizeBytes, greaterThan(48 * 72 * 4));
    },
  );

  testWidgets(
    'no poster is drawn small, nor blown up: with less room than 120 dp over '
    'the queue only its light shows, and it is 480 dp high at the most',
    (tester) async {
      final layout = await _layoutOn(
        tester,
        FormFactorPreset.desktop,
        window: const Size(1280, 480),
        topInset: 90,
      );
      expect(layout.places.card, isNull);
      expect(layout.places.posterFills, isFalse);
      // Nor larger than most of them are, on the largest monitor.
      final monitor = await _layoutOn(
        tester,
        FormFactorPreset.desktop,
        window: const Size(3840, 2160),
      );
      expect(monitor.places.card!.size, const Size(320, 480));
    },
  );

  testWidgets(
    'a backdrop covers the art, but in a window so wide and low that little would be left of it: there it is 3.2 times as wide as the art is high, at the end',
    (tester) async {
      for (final (window, isWhole) in const [
        (Size(1280, 720), true),
        (Size(1920, 1080), true),
        (Size(2560, 1440), true),
        (Size(3008, 1692), true),
        (Size(3840, 2160), true),
        (Size(1080, 1920), true),
        (Size(2560, 1080), false),
        (Size(3440, 1440), false),
        (Size(3840, 1080), false),
        (Size(5120, 1440), false),
      ]) {
        final layout = await _layoutOn(
          tester,
          FormFactorPreset.desktop,
          window: window,
        );
        final HeroPlaces(:art, :backdrop) = layout.places;
        expect(art, layout.art, reason: '$window');
        expect(backdrop.height, art.height, reason: '$window');
        expect(
          backdrop.width,
          isWhole ? art.width : closeTo(art.height * 3.2, .01),
          reason: '$window',
        );
      }
      // No other device has such a window.
      for (final preset in _presets) {
        final layout = await _layoutOn(tester, preset);
        if (layout.frame == HeroFrame.large) continue;
        expect(layout.places.backdrop, layout.art, reason: preset.name);
      }
    },
  );

  testWidgets(
    'where a backdrop ends before the art does it comes out of the black with no edge',
    (tester) async {
      final shot = GlobalKey();
      final cache = FakeArtworkCacheManager(
        files: {
          _backdrop: [
            await pngFile(tester, 320, 180, color: const Color(0xFFFFFFFF)),
          ],
        },
      );
      await pumpKit(
        tester,
        Material(
          type: MaterialType.transparency,
          child: Align(
            alignment: Alignment.topCenter,
            child: RepaintBoundary(
              key: shot,
              child: NfHero(
                id: 'hero',
                slides: const [
                  NfHeroSlide(key: 'a', title: 'A', backdropUrl: _backdrop),
                ],
                positionLabel: (number, count) => '$number of $count',
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
        around: (navigator) => NfArtworkScope(
          resolver: const PassThroughArtworkUrlResolver(),
          cacheManager: cache,
          child: navigator,
        ),
      );
      tester.view.physicalSize = const Size(3840, 1080);
      await tester.pump();
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.renderObject(find.byKey(shot)),
        isA<RenderRepaintBoundary>(),
      );
      final drawn = await DrawnPixels.of(tester, find.byKey(shot));
      final art = tester.getSize(_part('art'));
      final from = art.width - art.height * 3.2;
      var before = 0.0;
      for (var x = from.floor() - 4; x < art.width - 1; x++) {
        final light = drawn.at(x, 40).r;
        if (x < from) expect(light, 0, reason: '$x');
        expect((light - before).abs(), lessThan(.02), reason: '$x');
        before = light;
      }
      expect(before, greaterThan(.98));
    },
  );
}
