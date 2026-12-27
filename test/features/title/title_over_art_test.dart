// What stands on the title's picture reads whatever that shows (the owner's point
// 11 of 26 December: its shade is only as dark as its words need, and they have no
// outline): each word and sign at the page's top is measured as it is drawn, over a
// plain white picture, and so is what a see-through button says. Every address is
// synthetic.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/drawn_contrast.dart';
import 'package:sky_test/over_art.dart' show drawFine;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/watch_fakes.dart';

const _text =
    'When the harbour freezes for the first time in a century, a lighthouse '
    'keeper finds a boat that nobody has reported missing. What she takes out '
    'of it changes the town, its three families and the winter that follows. '
    'A slow, warm film about what people owe each other when nobody is looking, '
    'and about why the light has to stay on through the whole of the night.';

const _art = 'https://img.test/back.png';
const _poster = 'https://img.test/poster.png';

/// The soft colour of a picture under the page, as light as one ever is, though the
/// picture is white where the words are: the worst there can be.
const _tint = Color(0xFF201406);

/// A film of TMDB's: what is under its picture comes from everywhere.
final _film = () {
  final film = tmdbLoaded(title: 'The Lantern at the End of the Harbour');
  return LoadedTitle(
    film.item.copyWith(
      description: _text,
      year: 2024,
      score: 7.8,
      duration: 128,
      contentRating: 'PG-13',
      tags: const ['Drama', 'Mystery'],
      bannerUrl: _art,
      posterUrl: _poster,
    ),
    film.origin,
    facts: const TitleFacts(
      source: TmdbSource(),
      tagline: 'Every winter keeps something.',
      status: 'Released',
      directors: ['Mara Okafor'],
    ),
  );
}();

/// A provider's series, whose episodes come next on a wide page.
final _series = () {
  final series = skyLoaded(
    title: 'Hollow Peak',
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 26),
  );
  return LoadedTitle(
    series.item.copyWith(
      description: _text,
      year: 2024,
      score: 7.8,
      bannerUrl: _art,
      posterUrl: _poster,
      tags: const ['Drama'],
    ),
    series.origin,
  );
}();

/// The series without a word about it: what follows comes up to the picture.
final _bare = LoadedTitle(
  _series.item.copyWith(description: '', tags: const []),
  _series.origin,
);

/// A film of a Stremio add-on's.
final _addonFilm = () {
  final film = stremioLoaded();
  return LoadedTitle(
    film.item.copyWith(description: _text, bannerUrl: _art),
    film.origin,
  );
}();

/// What the system draws at the top of the window: an iPhone's, a tablet's.
double _barOf(FormFactorPreset preset) => switch (preset) {
  FormFactorPreset.phonePortrait => 47,
  FormFactorPreset.tabletPortrait || FormFactorPreset.tabletLandscape => 24,
  _ => 0,
};

void _putBar(WidgetTester tester, double height) {
  final bar = FakeViewPadding(top: height * tester.view.devicePixelRatio);
  tester.view
    ..padding = bar
    ..viewPadding = bar;
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
}

/// Whether [element] has a ground of its own under it that hides the picture. That
/// of a button on the picture doesn't ([NfArtGround]), but for the white one.
bool _hasGround(Element element) {
  var has = false;
  element.visitAncestorElements((above) {
    final isButton = switch (above.widget) {
      NfButton() || NfIconButton() => true,
      _ => false,
    };
    has =
        above.widget is NfArtwork ||
        isButton && (_isWhite(above.widget) || _groundOf(above) == null);
    return !has && !isButton;
  });
  return has;
}

bool _isWhite(Widget button) =>
    button is NfButton && button.style == NfButtonStyle.filled;

/// What the page puts under the buttons round [element], or null for their own.
Color? _groundOf(Element element) => element.widget is NfArtGround
    ? (element.widget as NfArtGround).color
    : element.findAncestorWidgetOfExactType<NfArtGround>()?.color;

/// Where [words] stand in the window: each line, a stretch of it at a time, since
/// the shade isn't the same all along it.
Iterable<Rect> _stretchesOf(RenderParagraph words) sync* {
  final lines = <double, Rect>{};
  final all = TextSelection(
    baseOffset: 0,
    extentOffset: words.text.toPlainText().length,
  );
  for (final box in words.getBoxesForSelection(all)) {
    final line = box.toRect().intersect(Offset.zero & words.size);
    if (line.width <= 0 || line.height <= 0) continue;
    lines.update(
      line.center.dy.roundToDouble(),
      (seen) => seen.expandToInclude(line),
      ifAbsent: () => line,
    );
  }
  for (final line in lines.values) {
    final parts = (line.width / 120).ceil();
    for (var part = 0; part < parts; part++) {
      final box = Rect.fromLTWH(
        line.left + line.width * part / parts,
        line.top,
        line.width / parts,
        line.height,
      );
      yield MatrixUtils.transformRect(words.getTransformTo(null), box);
    }
  }
}

Finder _pictureOf(String url) =>
    find.byWidgetPredicate((it) => it is NfArtwork && it.url == url);

/// How much of the picture is seen at its own brightness, 0 to 1, beside the
/// title's poster where that lies on it.
double _seen(WidgetTester tester, DrawnWindow drawn, Size window) {
  final art = tester.getRect(_pictureOf(_art)).intersect(Offset.zero & window);
  final poster = _pictureOf(_poster).evaluate().isEmpty
      ? Rect.zero
      : tester.getRect(_pictureOf(_poster));
  var all = 0, seen = 0;
  for (var y = art.top + 2; y < art.bottom - 2; y += 6) {
    for (var x = art.left + 2; x < art.right - 2; x += 6) {
      if (poster.contains(Offset(x, y))) continue;
      all++;
      if (drawn.luminanceAt(Offset(x, y)) > .85) seen++;
    }
  }
  if (const bool.fromEnvironment('SHOW')) {
    // ignore: avoid_print
    print('SEEN ${(seen / all).toStringAsFixed(2)} of $art');
  }
  return seen / all;
}

/// What in the window reads worse than it has to.
List<String> _poor(WidgetTester tester, DrawnWindow drawn, Size window) {
  final poor = <String>[];
  void look(String what, Rect place, double needs) {
    if (!(Offset.zero & window).contains(place.topLeft) ||
        !(Offset.zero & window).contains(place.bottomRight)) {
      return;
    }
    final has = drawn.contrastIn(place);
    if (const bool.fromEnvironment('SHOW')) {
      // ignore: avoid_print
      print('READ ${has.toStringAsFixed(1)} of $needs $what $place');
    }
    if (has < needs) poor.add('$what: ${has.toStringAsFixed(2)}, $place');
  }

  for (final element in find.byType(Text).evaluate()) {
    if (_hasGround(element)) continue;
    final one = find.byElementPredicate((it) => it == element);
    final style = (element.widget as Text).style;
    final size = MediaQuery.textScalerOf(element).scale(style?.fontSize ?? 14);
    final isLarge =
        size >= 24 || size >= 18.66 && (style?.fontWeight?.value ?? 400) >= 700;
    final words = tester.renderObject<RenderParagraph>(
      find.descendant(of: one, matching: find.byType(RichText)),
    );
    final text = words.text.toPlainText();
    for (final place in _stretchesOf(words)) {
      look('"$text"', place, isLarge ? 3 : 4.5);
    }
  }
  for (final element in find.byType(Icon).evaluate()) {
    if (_hasGround(element)) continue;
    look(
      'the sign ${(element.widget as Icon).icon?.codePoint.toRadixString(16)}',
      tester.getRect(find.byElementPredicate((it) => it == element)),
      3,
    );
  }
  return poor;
}

void main() {
  setUpAll(loadAppTestFonts);
  setUpAll(initializeDateFormatting);

  for (final (name, title) in [
    ('a film', _film),
    ('a series', _series),
    ('a series without a text', _bare),
  ]) {
    for (final (preset, window) in <(FormFactorPreset, Size?)>[
      (FormFactorPreset.phonePortrait, null),
      (FormFactorPreset.phoneLandscape, null),
      (FormFactorPreset.tabletPortrait, null),
      (FormFactorPreset.tabletLandscape, null),
      (FormFactorPreset.desktop, const Size(800, 600)),
      (FormFactorPreset.desktop, const Size(1280, 720)),
      (FormFactorPreset.desktop, const Size(1920, 1080)),
      (FormFactorPreset.desktop, const Size(3840, 1080)),
      (FormFactorPreset.tv, null),
    ]) {
      final size = window ?? preset.logicalSize;
      testWidgets('over a white picture $name reads: ${preset.name} '
          '${size.width.round()} by ${size.height.round()}', (tester) async {
        for (final (textScale, tint) in [
          (1.0, null),
          (1.0, _tint),
          if (preset != FormFactorPreset.tv) (2.0, _tint),
        ]) {
          final page = await openTitle(
            tester,
            title,
            preset: preset,
            window: window,
            textScale: textScale,
            prepare: (page) {
              if (identical(title, _film)) findsLinks(page);
              if (tint != null) page.tints.colors[_art] = tint;
            },
          );
          await drawFine(tester);
          final bar = _barOf(preset);
          _putBar(tester, bar);
          await page.land();
          await page.pictures.give(tester, _art, size: const Size(1280, 720));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<NfTitleGround>(find.byType(NfTitleGround))
                .color
                .value,
            tint ?? const Color(0xFF000000),
          );
          final drawn = await DrawnWindow.of(tester);
          expect(
            _poor(tester, drawn, size),
            isEmpty,
            reason: 'text x$textScale, $tint',
          );
          // The system's signs, which are white, stand in the middle of its bar.
          for (final down in [
            if (bar > 0) ...[.2, .5, .8],
          ]) {
            expect(
              contrast(
                1,
                drawn.luminanceAt(Offset(size.width * .4, bar * down)),
              ),
              greaterThanOrEqualTo(3),
              reason: 'text x$textScale, $down down the bar',
            );
          }
          // It is the white picture that was measured, and it is seen as it is:
          // the least of it on a phone, where the shade under the system's signs and
          // that of the words each run out softly, and in large text, where the
          // words stand on nearly all of it.
          expect(
            _seen(tester, drawn, size),
            greaterThan(
              textScale == 1 && preset != FormFactorPreset.phonePortrait
                  ? .2
                  : .15,
            ),
            reason: 'text x$textScale',
          );
        }
      });
    }
  }

  // What the button at the stop is drawn on.
  Color? fillOf(WidgetTester tester, String stop) {
    final surface = find.descendant(
      of: findStop(stop),
      matching: find.byKey(const ValueKey<String>('nf.surface')),
    );
    return switch (tester.widget<DecoratedBox>(surface.first).decoration) {
      BoxDecoration(:final color) || ShapeDecoration(:final color) => color,
      _ => null,
    };
  }

  const own = Color(0xFF232323);

  testWidgets(
    'no word and no sign on the page has a shadow, and the facts lie on no '
    'ground of their own, the name of who has the title among them',
    (tester) async {
      for (final (preset, window) in <(FormFactorPreset, Size?)>[
        (FormFactorPreset.phonePortrait, null),
        (FormFactorPreset.phoneLandscape, null),
        (FormFactorPreset.desktop, const Size(1920, 1080)),
        (FormFactorPreset.tv, null),
      ]) {
        final page = await openTitle(
          tester,
          _film,
          preset: preset,
          window: window,
          prepare: findsLinks,
        );
        await page.land();
        final all = tester.allRenderObjects
            .whereType<RenderParagraph>()
            .toList();
        expect(all.length, greaterThan(8));
        for (final words in all) {
          words.text.visitChildren((span) {
            expect(
              span.style?.shadows ?? const <Shadow>[],
              isEmpty,
              reason: '${preset.name}: ${words.text.toPlainText()}',
            );
            return true;
          });
        }
        final facts = find.byType(NfFactsRow);
        expect(
          find.descendant(of: facts, matching: find.text('TMDB')),
          findsOneWidget,
          reason: preset.name,
        );
        expect(
          find.descendant(of: facts, matching: find.byType(DecoratedBox)),
          findsNothing,
          reason: preset.name,
        );
      }
    },
  );

  testWidgets(
    'the shade behind the words begins where they do, also where a long '
    'name in large text comes down from the header',
    (tester) async {
      final long = LoadedTitle(
        _series.item.copyWith(
          title:
              'The Lantern at the End of the Harbour and the Long Way Down '
              'to the Other Valley',
        ),
        _series.origin,
      );
      for (final (preset, window) in <(FormFactorPreset, Size?)>[
        (FormFactorPreset.phoneLandscape, null),
        (FormFactorPreset.tabletLandscape, const Size(1024, 768)),
        (FormFactorPreset.desktop, const Size(1100, 700)),
        (FormFactorPreset.desktop, const Size(1280, 720)),
      ]) {
        for (final textScale in [1.0, 2.0]) {
          final page = await openTitle(
            tester,
            long,
            preset: preset,
            window: window,
            textScale: textScale,
          );
          _putBar(tester, 24);
          await page.land();
          final shade = tester
              .widget<NfTitleBackdrop>(find.byType(NfTitleBackdrop))
              .nameTop!;
          final name = tester
              .getRect(find.byKey(const ValueKey<String>('title-name')))
              .top;
          expect(
            shade,
            // A line of the name may be a little lower than the ramp says.
            inInclusiveRange(name - 6, name + 2),
            reason: '$window, text x$textScale',
          );
        }
      }
    },
  );

  for (final (name, preset, window) in <(String, FormFactorPreset, Size?)>[
    ('a phone', FormFactorPreset.phonePortrait, null),
    ('a low phone', FormFactorPreset.phoneLandscape, null),
    ('a tablet', FormFactorPreset.tabletPortrait, null),
    ('a wide window', FormFactorPreset.desktop, const Size(1920, 1080)),
  ]) {
    testWidgets('on $name the picture is seen through Back, which has its own '
        'ground once there is none', (tester) async {
      final page = await openTitle(
        tester,
        _series,
        preset: preset,
        window: window,
        seed: seedOf(_series, backdropUrl: _art),
      );
      await page.land();
      expect(fillOf(tester, 'title-back'), NfOverArt.control);
      // These stand where the picture has gone into the page's black, or, on an
      // upright phone, under it, on the page's colour.
      expect(
        fillOf(tester, 'title-bookmark'),
        preset == FormFactorPreset.phonePortrait
            ? own.withValues(alpha: own.r, red: 1, green: 1, blue: 1)
            : own,
      );

      await page.pictures.refuse(tester, _art);
      // A page without the poster beside its words tries that.
      if (preset != FormFactorPreset.phonePortrait) {
        await page.pictures.refuse(tester, _poster);
      }
      expect(fillOf(tester, 'title-back'), isNot(NfOverArt.control));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('in the bar Back has its own ground', (tester) async {
    final page = await openTitle(
      tester,
      _series,
      preset: FormFactorPreset.phonePortrait,
    );
    await page.land();
    expect(fillOf(tester, 'title-back'), NfOverArt.control);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(findStop('title-bar-bookmark'), findsOneWidget);
    expect(fillOf(tester, 'title-back'), isNot(NfOverArt.control));
    expect(fillOf(tester, 'title-bar-bookmark'), isNot(NfOverArt.control));
  });

  testWidgets('where the picture begins beside it Back has its own ground', (
    tester,
  ) async {
    for (final (width, isSeenThrough) in [(2590.0, true), (2600.0, false)]) {
      final page = await openTitle(
        tester,
        _series,
        preset: FormFactorPreset.desktop,
        window: Size(width, 1080),
      );
      await page.land();
      expect(
        fillOf(tester, 'title-back') == NfOverArt.control,
        isSeenThrough,
        reason: '$width',
      );
    }
    // A poster stands beside it too.
    final poster = LoadedTitle(
      _series.item.copyWith(bannerUrl: ''),
      _series.origin,
    );
    final page = await openTitle(
      tester,
      poster,
      preset: FormFactorPreset.desktop,
      window: const Size(1920, 1080),
    );
    await page.land();
    expect(_pictureOf(_poster), findsOneWidget);
    expect(fillOf(tester, 'title-back'), isNot(NfOverArt.control));
  });

  // On a TV the picture lies behind these too.
  for (final (name, line, title, history, prepare)
      in <
        (
          String,
          String?,
          LoadedTitle,
          FakeHistory? Function(),
          void Function(OpenPage)?,
        )
      >[
        (
          'how much of it is left',
          null,
          _series,
          () => FakeHistory(
            row: rowOf(_series.item.url, _series.item.episodes!.first),
          ),
          null,
        ),
        (
          'who is asked for a film of an add-on',
          'title-asked-addons',
          _addonFilm,
          () => null,
          (page) => page.calls.switchOn(scrapers: 1, addons: 1),
        ),
        ('that it is still loading', 'title-slow', _series, () => null, null),
      ]) {
    testWidgets('over a white picture a TV says readably $name', (
      tester,
    ) async {
      final isLoading = line == 'title-slow';
      final page = await openTitle(
        tester,
        title,
        preset: FormFactorPreset.tv,
        history: history(),
        seed: seedOf(title, backdropUrl: _art),
        prepare: prepare,
      );
      await drawFine(tester);
      if (isLoading) {
        await tester.pump(const Duration(seconds: 9));
      } else {
        await page.land();
      }
      await page.pictures.give(tester, _art, size: const Size(1280, 720));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        line == null
            ? find.byKey(const ValueKey<String>('nf.button.progress'))
            : find.byKey(ValueKey<String>(line)),
        findsOneWidget,
      );
      final drawn = await DrawnWindow.of(tester);
      expect(_poor(tester, drawn, FormFactorPreset.tv.logicalSize), isEmpty);
    });
  }
}
