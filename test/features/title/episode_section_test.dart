// The episodes of a title page as cards (plan 4C, Task 4C-2; 4C-R6): how many
// stand side by side, what is built, what is built again, and that the episode
// in view stays there when the window changes.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart' show NfSkeleton;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_section.dart';

import '../../support/app_golden.dart';
import 'support/episode_card_support.dart';

void main() {
  setUpAll(loadAppTestFonts);
  // The page's own languages bring it; the words are made before any page is.
  setUpAll(initializeDateFormatting);

  Rect cardAt(WidgetTester tester, int number) =>
      tester.getRect(findStop('title-episode-1-$number'));

  /// How many cards begin as high as the first.
  int columns(WidgetTester tester) => [
    for (var n = 1; n <= 16; n++)
      // Rows far down aren't built.
      if (findStop('title-episode-1-$n').evaluate().isNotEmpty)
        cardAt(tester, n).top,
  ].where((top) => top == cardAt(tester, 1).top).length;

  testWidgets('has as many cards side by side as have 360 each, '
      'their pictures under the gutter', (tester) async {
    await pumpCards(tester, looksOf(16), preset: FormFactorPreset.desktop);
    for (final (width, count) in [
      (320.0, 1),
      (811.0, 1),
      (812.0, 2),
      (1199.0, 3),
      (1183.0, 2),
      (1600.0, 4),
      (2400.0, 6),
      (3840.0, 10),
      (5120.0, 13),
    ]) {
      await resize(tester, Size(width, 2000));
      expect(columns(tester), count, reason: '$width');
      expect(tester.getRect(partOf(1, 'picture')).left, 48);
      final picture = tester.getSize(partOf(1, 'picture'));
      expect(picture, count < 3 ? const Size(128, 72) : const Size(160, 90));
      expect(cardAt(tester, count).right, closeTo(width - 40, 0.1));
    }
  });

  testWidgets('on a phone and a tablet held upright', (tester) async {
    await pumpCards(tester, looksOf(16));
    await resize(tester, const Size(390, 2000));
    expect(columns(tester), 1);
    expect(cardAt(tester, 1).left, 12);
    await pumpCards(
      tester,
      looksOf(16),
      preset: FormFactorPreset.tabletPortrait,
    );
    expect(columns(tester), 2);
  });

  testWidgets('builds the cards in view and near it, and no others', (
    tester,
  ) async {
    final page = await pumpCards(tester, looksOf(100));
    expect(builtCards(tester).length, inInclusiveRange(6, 14));
    page.scroll.jumpTo(page.scroll.position.maxScrollExtent);
    await tester.pump();
    expect(builtCards(tester).length, inInclusiveRange(3, 14));
  });

  testWidgets('a mark builds one card again', (tester) async {
    final page = await pumpCards(
      tester,
      looksOf(12),
      preset: FormFactorPreset.desktop,
    );
    Future<List<int>> changed(VoidCallback change) async {
      final before = builtCards(tester);
      page.show(change);
      await tester.pump();
      final now = builtCards(tester);
      expect(now, hasLength(before.length));
      return [
        for (final (index, card) in now.indexed)
          if (!identical(card, before[index])) card.look.episode.episode,
      ];
    }

    expect(
      await changed(
        () => page.looks = [
          for (final look in page.looks)
            look.episode.episode == 5
                ? lookAt(5, standing: const EpisodeWatched())
                : look,
        ],
      ),
      [5],
    );
    expect(await changed(() {}), isEmpty);
  });

  testWidgets('a scroll builds no card anew', (tester) async {
    final page = await pumpCards(tester, looksOf(30));
    final before = builtCards(tester);
    page.scroll.jumpTo(3);
    await tester.pump();
    page.scroll.jumpTo(9);
    await tester.pump();
    final now = builtCards(tester);
    expect(identical(now.first, before.first), isTrue);
  });

  testWidgets('the first episode in view stays there when a window grows and '
      'shrinks through its columns', (tester) async {
    final page = await pumpCards(
      tester,
      looksOf(60),
      preset: FormFactorPreset.desktop,
      head: 500,
    );
    await resize(tester, const Size(700, 800));
    // Thirty is at the top, a little of it over the edge.
    page.scroll.jumpTo(
      500 + 29 * (cardAt(tester, 2).top - cardAt(tester, 1).top) + 10,
    );
    await tester.pump();
    expect(cardAt(tester, 30).top, closeTo(-10, 1));
    for (final (width, count) in [
      (900.0, 2),
      (1300.0, 3),
      (1700.0, 4),
      (900.0, 2),
      (700.0, 1),
    ]) {
      await resize(tester, Size(width, 800));
      // Bounded: a row that isn't built is looked for in three frames.
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump();
      }
      expect(columns30(tester), count, reason: '$width');
      expect(cardAt(tester, 30).top, closeTo(-10, 1), reason: '$width');
    }
  });

  testWidgets('with its first row in view, a new width moves nothing', (
    tester,
  ) async {
    final page = await pumpCards(
      tester,
      looksOf(40),
      preset: FormFactorPreset.desktop,
      head: 500,
    );
    await resize(tester, const Size(700, 800));
    page.scroll.jumpTo(300);
    await tester.pump();
    await resize(tester, const Size(1300, 800));
    await tester.pump();
    expect(page.scroll.offset, 300);
  });

  testWidgets(
    'back at the top in one step, the page stands there also when the '
    'cards have grown meanwhile',
    (tester) async {
      final page = await pumpCards(tester, looksOf(20), head: 2000);
      page.scroll.jumpTo(page.scroll.position.maxScrollExtent);
      await tester.pump();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      page.scroll.jumpTo(0);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(page.scroll.offset, 0);
    },
  );

  testWidgets('the keys walk the grid as it lies', (tester) async {
    await pumpCards(tester, looksOf(16), preset: FormFactorPreset.desktop);
    await press(tester, 'D');
    expectFocus('title-episode-1-1');
    await press(tester, 'R');
    expectFocus('title-episode-1-2');
    await press(tester, 'D');
    expectFocus('title-episode-1-5');
    await press(tester, 'D');
    expectFocus('title-episode-1-8');
    await press(tester, 'U');
    expectFocus('title-episode-1-5');
  });

  group('a season that loads', () {
    Future<void> pumpLoading(WidgetTester tester, FormFactorPreset preset) =>
        pumpAppScreen(
          tester,
          const CustomScrollView(slivers: [EpisodeSkeletons()]),
          preset: preset,
        );

    testWidgets('has still places of the cards\' size, six at most', (
      tester,
    ) async {
      await pumpLoading(tester, FormFactorPreset.tabletPortrait);
      final pictures = find.byWidgetPredicate(
        (widget) => widget is NfSkeleton && widget.height == 72,
      );
      expect(pictures, findsNWidgets(6));
      expect(tester.getTopLeft(pictures.first).dx, 32);
      expect(find.byType(EpisodeCard), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('has one whole row of them in a window that holds more', (
      tester,
    ) async {
      await pumpLoading(tester, FormFactorPreset.desktop);
      for (final (width, count) in [
        (1183.0, 6),
        (1920.0, 4),
        (2400.0, 6),
        (3840.0, 10),
      ]) {
        await resize(tester, Size(width, 1000));
        final places = find.byWidgetPredicate(
          (widget) =>
              widget is NfSkeleton &&
              (widget.height == 72 || widget.height == 90),
        );
        expect(places, findsNWidgets(count), reason: '$width');
      }
    });

    testWidgets('says so once to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await pumpLoading(tester, FormFactorPreset.phonePortrait);
        expect(
          tester.getSemantics(
            find.byKey(const ValueKey<String>('title-season-loading')),
          ),
          isSemantics(label: 'Loading…', isLiveRegion: true),
        );
        expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });
  });
}

/// How many cards stand in the row of episode 30.
int columns30(WidgetTester tester) {
  final top = tester.getRect(findStop('title-episode-1-30')).top;
  return builtCards(tester)
      .where((card) => tester.getRect(findStop(card.stopId)).top == top)
      .length;
}
