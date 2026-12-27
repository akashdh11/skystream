// The soft colour that a title's page has under its picture (the owner, 27 December
// 2026): it comes from the picture once that shows, moves nothing, is there from the
// first frame of a page that is opened again, and a page without a picture, or with a
// grey one, is as black as ever. Every address is synthetic.
import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/bar_ground.dart';
import 'package:skystream/features/title/application/title_tints.dart'
    show TitleTints;

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

const _art = 'https://img.test/back.png';
const _other = 'https://img.test/other.png';
const _poster = 'https://img.test/poster.png';
const _headers = {'Referer': 'https://site.test/'};

const _black = Color(0xFF000000);
const _brown = Color(0xFF201406);
const _blue = Color(0xFF08182A);

LoadedTitle _titled({String? banner = _art, String? poster, int episodes = 0}) {
  final title = episodes == 0
      ? skyLoaded(title: 'Hollow Peak')
      : skyLoaded(
          title: 'Hollow Peak',
          episodes: episodesAt('https://site.test', episodes),
        );
  return LoadedTitle(
    title.item.copyWith(
      bannerUrl: banner,
      posterUrl: poster ?? '',
      headers: _headers,
      description: List.filled(
        60,
        'A pilot and a guide look for a boat.',
      ).join(' '),
    ),
    title.origin,
  );
}

Color _colorOf(WidgetTester tester) =>
    tester.widget<NfTitleGround>(find.byType(NfTitleGround)).color.value;

/// The picture has shown, and its colour is asked for.
Future<void> _untilAsked(OpenPage page) async {
  for (var i = 0; i < 5 && page.tints.asked.isEmpty; i++) {
    await page.tester.pump();
  }
  expect(page.tints.asked, hasLength(1));
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final (name, preset, window) in <(String, FormFactorPreset, Size?)>[
    ('a phone', FormFactorPreset.phonePortrait, null),
    ('a low phone', FormFactorPreset.phoneLandscape, null),
    ('a tablet', FormFactorPreset.tabletPortrait, null),
    ('a wide window', FormFactorPreset.desktop, const Size(1920, 1080)),
    ('a TV', FormFactorPreset.tv, null),
  ]) {
    testWidgets('on $name the colour of the picture comes once that shows, and '
        'moves nothing', (tester) async {
      final page = await openTitle(
        tester,
        _titled(),
        preset: preset,
        window: window,
        prepare: (page) => page.tints.colors[_art] = _brown,
      );
      await page.land();
      expect(_colorOf(tester), _black);
      expect(page.tints.asked, isEmpty);
      final before = standing(tester);

      await page.pictures.give(tester, _art);
      await tester.pumpAndSettle();
      expect(_colorOf(tester), _brown);
      final (:url, :kind, :size, :headers) = page.tints.asked.single;
      expect((url, kind, headers), (_art, ArtworkKind.backdrop, _headers));
      expect(size.shortestSide, greaterThan(100));
      expectStill(tester, before, 'the colour came');

      // The picture goes into the very colour that the page has under it.
      final ground = tester.widget<NfTitleGround>(find.byType(NfTitleGround));
      final backdrop = find.byType(NfTitleBackdrop).evaluate();
      expect(
        backdrop.isEmpty
            ? tester.widget<NfTitleHero>(find.byType(NfTitleHero)).ground
            : (backdrop.single.widget as NfTitleBackdrop).ground,
        same(ground.color),
      );
      final art = tester.getRect(
        find.byWidgetPredicate((it) => it is NfArtwork && it.url == _art),
      );
      expect(ground.foot, inInclusiveRange(art.height * .5, art.bottom));
    });
  }

  testWidgets('it comes softly, and at once with less motion and on a TV', (
    tester,
  ) async {
    for (final (preset, reduceMotion, isSoft) in [
      (FormFactorPreset.phonePortrait, false, true),
      (FormFactorPreset.phonePortrait, true, false),
      (FormFactorPreset.tv, false, false),
    ]) {
      final held = Completer<void>();
      final page = await openTitle(
        tester,
        _titled(),
        preset: preset,
        reduceMotion: reduceMotion,
        prepare: (page) => page.tints
          ..colors[_art] = _brown
          ..held = held,
      );
      await page.land();
      await page.pictures.give(tester, _art);
      await _untilAsked(page);
      expect(_colorOf(tester), _black);
      held.complete();
      // The answer, and the first frame of the change.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        _colorOf(tester),
        isSoft ? isNot(anyOf(_black, _brown)) : _brown,
        reason: '${preset.name}, $reduceMotion',
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(_colorOf(tester), _brown);
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'a picture without a colour, one that can\'t be read and one that '
    'never comes leave the page as it is',
    (tester) async {
      for (final (tint, comes) in [
        (_black, true),
        (null, true),
        (null, false),
      ]) {
        final page = await openTitle(
          tester,
          _titled(),
          prepare: (page) {
            if (tint != null) page.tints.colors[_art] = tint;
          },
        );
        await page.land();
        comes
            ? await page.pictures.give(tester, _art)
            : await page.pictures.refuse(tester, _art);
        await tester.pumpAndSettle();
        if (comes) {
          expect(_colorOf(tester), _black);
        } else {
          expect(find.byType(NfTitleGround), findsNothing);
          expect(page.tints.asked, isEmpty);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'the title\'s own picture in the card\'s place brings its own colour',
    (tester) async {
      final title = _titled();
      final page = await openTitle(
        tester,
        title,
        seed: seedOf(title, posterUrl: _other, landscape: true),
        prepare: (page) =>
            page.tints.colors.addAll({_art: _brown, _other: _blue}),
      );
      await page.pictures.give(tester, _other);
      await tester.pumpAndSettle();
      expect(_colorOf(tester), _blue);

      await page.land();
      // The old one stays until the new one is known.
      expect(_colorOf(tester), _blue);
      await page.pictures.give(tester, _art);
      await tester.pumpAndSettle();
      expect(_colorOf(tester), _brown);
    },
  );

  testWidgets('a page without a backdrop has the colour of its poster', (
    tester,
  ) async {
    for (final (preset, window) in [
      (FormFactorPreset.desktop, const Size(1920, 1080)),
      (FormFactorPreset.phonePortrait, null),
      (FormFactorPreset.tv, null),
    ]) {
      final page = await openTitle(
        tester,
        _titled(banner: '', poster: _poster),
        preset: preset,
        window: window,
        prepare: (page) => page.tints.colors[_poster] = _blue,
      );
      await page.land();
      await page.pictures.give(tester, _poster, size: const Size(200, 300));
      await tester.pumpAndSettle();
      expect(_colorOf(tester), _blue, reason: preset.name);
      expect(page.tints.asked.single.kind, ArtworkKind.poster);
    }
  });

  testWidgets('a phone\'s page has its poster\'s once its picture has failed, '
      'though the poster showed before that', (tester) async {
    final page = await openTitle(
      tester,
      _titled(poster: _poster),
      prepare: (page) =>
          page.tints.colors.addAll({_art: _brown, _poster: _blue}),
    );
    await page.land();
    await page.pictures.give(tester, _poster, size: const Size(200, 300));
    await tester.pumpAndSettle();
    expect(page.tints.asked, isEmpty, reason: 'the picture may still come');
    expect(_colorOf(tester), _black);
    await page.pictures.refuse(tester, _art);
    await tester.pumpAndSettle();
    expect(page.tints.asked.single.url, _poster);
    expect(_colorOf(tester), _blue);
  });

  testWidgets('two that ask while a picture is read share one reading, and one '
      'that told nothing is read again', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (it) {
          context = it;
          return const SizedBox.shrink();
        },
      ),
    );
    final answers = <Completer<Color?>>[];
    final tints = TitleTints(
      (context, {required url, required kind, required size, headers}) =>
          (answers..add(Completer())).last.future,
    );
    Future<Color?> ask() => tints.read(
      context,
      url: _art,
      kind: ArtworkKind.backdrop,
      size: const Size(160, 90),
    );

    final both = Future.wait([ask(), ask()]);
    answers.single.complete(null);
    expect(await both, [null, null]);
    expect(tints.of(_art), isNull);

    final again = ask();
    answers.last.complete(_brown);
    expect(await again, _brown);
    expect(await ask(), _brown);
    expect(tints.of(_art), _brown);
    expect(answers, hasLength(2));
  });

  testWidgets(
    'a page that has gone when the colour comes hears nothing of it',
    (tester) async {
      final held = Completer<void>();
      final page = await openTitle(
        tester,
        _titled(),
        prepare: (page) => page.tints
          ..colors[_art] = _brown
          ..held = held,
      );
      await page.land();
      await page.pictures.give(tester, _art);
      await _untilAsked(page);
      page.isOpen.value = false;
      await tester.pumpAndSettle();
      held.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // It is known now, and not asked for again.
      page.isOpen.value = true;
      await tester.pump();
      await tester.pump();
      page.service.loads.last.answer(page.loaded);
      await letLand(tester);
      await tester.pumpAndSettle();
      expect(_colorOf(tester), _brown);
      expect(page.tints.asked, hasLength(1));
      await tester.pumpAndSettle();
    },
  );

  for (final (preset, window) in [
    (FormFactorPreset.phonePortrait, null),
    (FormFactorPreset.desktop, const Size(1440, 900)),
  ]) {
    testWidgets(
      'the bar over a page that has scrolled is as the page behind it, '
      'also where that is black again: ${preset.name}',
      (tester) async {
        final page = await openTitle(
          tester,
          _titled(episodes: 60),
          preset: preset,
          window: window,
          prepare: (page) => page.tints.colors[_art] = _brown,
        );
        await page.land();
        await page.pictures.give(tester, _art);
        await tester.pumpAndSettle();
        final ground = tester.widget<NfTitleGround>(find.byType(NfTitleGround));
        final height = tester.getSize(find.byType(NfTitleGround)).height;
        final bar = find.byWidgetPredicate(
          (it) => it is CustomPaint && it.painter is BarGround,
        );
        final position = ground.scroll.position;
        final seen = <Color>[];
        for (final to in [
          ground.foot + 40,
          ground.foot + height / 3,
          ground.foot + height,
          ground.foot + 2 * height,
          ground.foot + height / 3,
        ]) {
          position.jumpTo(to);
          await tester.pump();
          await tester.pump();
          final behind = NfTitleGround.colorAt(
            tester.getSize(bar).height + to - ground.foot,
            color: _brown,
            base: _black,
            height: height,
          );
          seen.add(behind);
          expect(
            tester.renderObject(bar),
            paints..rect(color: behind),
            reason: '$to',
          );
        }
        expect(seen[0].r, greaterThan(_brown.r * .8));
        expect(seen[1].r, inExclusiveRange(_brown.r * .3, _brown.r * .8));
        expect(seen.sublist(2, 4), everyElement(_black));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (preset, window) in [
    (FormFactorPreset.phonePortrait, null),
    (FormFactorPreset.phoneLandscape, null),
    (FormFactorPreset.tabletLandscape, null),
    (FormFactorPreset.desktop, const Size(1920, 1080)),
    (FormFactorPreset.tv, null),
  ]) {
    testWidgets(
      'nothing solid and nearly black lies on it but what stands on the '
      'picture: ${preset.name}',
      (tester) async {
        final page = await openTitle(
          tester,
          _titled(episodes: 8),
          preset: preset,
          window: window,
          prepare: (page) => page.tints.colors[_art] = _brown,
        );
        Iterable<String> solid() => [
          for (final element
              in find
                  .byWidgetPredicate(
                    (it) =>
                        it is ColoredBox ||
                        it is DecoratedBox && it.decoration is BoxDecoration,
                  )
                  .evaluate())
            if (element.findAncestorWidgetOfExactType<NfTintedGround>()?.isOn ??
                false)
              if (switch (element.widget) {
                    ColoredBox(:final color) => color,
                    DecoratedBox(decoration: BoxDecoration(:final color)) =>
                      color,
                    _ => null,
                  }
                  case final color?
                  when color.a == 1 &&
                      color.r == color.b &&
                      color.r > 0 &&
                      color.r < .12)
                '$color in ${element.debugGetCreatorChain(9)}',
        ];
        expect(find.byType(NfSkeleton), findsWidgets);
        expect(solid(), isEmpty, reason: 'while it loads');
        await page.land();
        await tester.pumpAndSettle();
        expect(solid(), isEmpty, reason: 'while its pictures load');
        await page.pictures.give(tester, _art);
        await tester.pumpAndSettle();
        expect(_colorOf(tester), _brown);
        expect(solid(), isEmpty);
      },
    );
  }
}
