// The title page on a TV (plan 4B, Task 4B-8): where its first screen stands and
// that nothing on it moves, what each state shows, where every key goes, Remove
// from History and the whole text in its panel. What each part says is its own
// test's, and the darkening the kit's nf_title_backdrop_test.dart's.
import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbNoKey;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, ExtensionNetworkFailed, ExtensionTimedOut;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, SearchableState;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/episode_card.dart'
    show EpisodeCard;
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show titleOrderStop;
import 'package:skystream/features/title/presentation/title_facts.dart';
import 'package:skystream/features/title/presentation/title_page_tv.dart';
import 'package:skystream/features/title/presentation/title_text_panel.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'support/bookmark_fakes.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _l10n = AppLocalizationsEn();

const _tv = FormFactorPreset.tv;
const _art = 'https://img.test/art.png';
const _poster = 'https://img.test/poster.png';
const _logo = 'https://img.test/logo.png';
const _host = 'vega.test';
const _slow = ExtensionTimedOut(skyPlugin, Duration(seconds: 90));
const _gone = ExtensionNetworkFailed(skyPlugin, 'no route to h.test');
const _check = ExtensionNeedsPerson(skyPlugin, _host);

/// A sentence, and one text of many lines.
const _line = 'A rescue pilot and a guide climb.';
final String _long =
    'A rescue pilot and a disgraced mountain guide climb. ' * 20;

/// A series of [seasons] seasons with [count] episodes each.
LoadedTitle _series({
  int seasons = 2,
  int count = 3,
  String name = 'Hollow Peak',
  String? text,
  String? backdropUrl = _art,
  String? posterUrl,
  String? logoUrl,
}) {
  final series = skyLoaded(
    title: name,
    type: MultimediaContentType.series,
    episodes: [
      for (var season = 1; season <= seasons; season++)
        ...episodesAt('https://site.test', count, season: season),
    ],
  );
  return LoadedTitle(
    series.item.copyWith(
      year: 2026,
      status: ShowStatus.ongoing,
      duration: 48,
      score: 7.8,
      description: text ?? _long,
      tags: const ['Drama', 'Adventure', 'Mystery'],
      bannerUrl: backdropUrl,
      posterUrl: posterUrl,
      logoUrl: logoUrl,
    ),
    series.origin,
  );
}

Future<OpenPage> _open(
  WidgetTester tester,
  LoadedTitle loaded, {
  FakeHistory? history,
  FakeBookmarks? bookmarks,
  Locale? locale,
  double textScale = 1,
  Size? window,
  bool lands = true,
  bool seeded = true,
  Stream<SearchableProviders>? views,
  void Function(OpenPage page)? prepare,
}) async {
  final page = await openTitle(
    tester,
    loaded,
    preset: _tv,
    prepare: prepare,
    window: window,
    locale: locale,
    textScale: textScale,
    history: history,
    bookmarks: bookmarks,
    views: views,
    seed: seeded
        ? seedOf(loaded, type: MultimediaContentType.series, year: 2026)
        : null,
  );
  if (lands) {
    await page.land();
    await tester.pumpAndSettle();
  }
  return page;
}

/// The history of [loaded], left in its first episode.
FakeHistory _begun(LoadedTitle loaded) =>
    FakeHistory(row: rowOf(loaded.item.url, loaded.item.episodes!.first));

/// The title's extension, or [addon], has just met a check of [host], or that
/// check now stands so, and the page has heard.
Future<void> _meets(
  WidgetTester tester,
  OpenPage page, {
  String host = _host,
  HostCheckState state = HostCheckState.needsPerson,
  ExtensionId? addon,
}) async {
  final now = clock.now();
  page.checks
    ..put(
      HostCheck(
        host: host,
        state: state,
        since: now,
        metAt: now,
        sources: addon == null ? page.checks.readSources.last! : {addon.label},
      ),
    )
    ..emit();
  await letLand(tester);
  await tester.pumpAndSettle();
}

final _play = findStop('title-play');
final _more = findStop(titleReadMoreStop);
final _forget = findStop(titleForgetStop);
final _name = find.byKey(const ValueKey<String>('title-name'));
final _row = find.byWidgetPredicate(
  (widget) => widget is FocusGroup && widget.id == 'title-actions',
);

ScrollPosition _positionOf(WidgetTester tester) => tester
    .stateList<ScrollableState>(find.byType(Scrollable))
    .firstWhere((it) => it.position.axis == Axis.vertical)
    .position;

/// Presses [keys] and lets the page come to rest.
Future<void> _go(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    'the button with the focus grows and lies over none beside it, in any '
    'language',
    (tester) async {
      final loaded = _series();
      for (final locale in const ['en', 'de', 'es', 'el', 'ar']) {
        await _open(
          tester,
          loaded,
          locale: Locale(locale),
          history: _begun(loaded),
        );
        final stops = [
          _play,
          findStop('title-bookmark'),
          findStop('title-menu'),
          _forget,
        ];
        Rect faceOf(Finder stop) => tester.getRect(
          find
              .descendant(
                of: find
                    .ancestor(of: stop, matching: find.byType(NfInteractive))
                    .first,
                matching: find.byKey(const ValueKey<String>('nf.surface')),
              )
              .first,
        );
        for (final (index, stop) in stops.indexed) {
          if (index > 0) await _go(tester, locale == 'ar' ? 'L' : 'R');
          final why = '$locale, button $index';
          final face = faceOf(stop);
          expect(
            face.width,
            greaterThan(tester.getSize(stop).width),
            reason: why,
          );
          for (final other in stops) {
            if (other == stop) continue;
            expect(
              face.inflate(3.9).overlaps(faceOf(other)),
              isFalse,
              reason: why,
            );
          }
        }
      }
    },
  );

  group('the first screen', () {
    testWidgets('its parts stand where the board has them', (tester) async {
      final loaded = _series();
      await _open(tester, loaded);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(_name).left, 48);
      expect(tester.getRect(_name).bottom, moreOrLessEquals(116, epsilon: 1));
      expect(tester.getRect(find.byType(TitleFacts)).top, 127);
      final play = tester.getRect(_play);
      expect((play.left, play.top, play.height), (48, 253, 36));
      expect(
        tester.getRect(find.byType(NfArtwork).first),
        const Rect.fromLTWH(192, 0, 768, 432),
      );
      // Three lines of the text, then Read more.
      final text = find.textContaining('A rescue pilot');
      final lines = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(lines.didExceedMaxLines, isTrue);
      expect(tester.widget<Text>(text).maxLines, 3);
      expect(tester.getRect(text).width, lessThanOrEqualTo(500));
      expect(
        tester.getRect(_more).top,
        greaterThan(tester.getRect(text).bottom),
      );
      expect(tester.getRect(_more).bottom, lessThan(play.top));
      final tags = find.descendant(
        of: find.byType(NfTags),
        matching: find.byType(DecoratedBox),
      );
      expect(
        tester.getRect(tags.first).center.dy,
        moreOrLessEquals(tester.getRect(_more).center.dy, epsilon: .6),
        reason: 'the tags are level with it',
      );
      // The first episodes look in from below.
      expect(tester.getRect(findStop('title-episode-1-1')).top, lessThan(540));
      expect(find.text('6 Episodes'), findsOneWidget);
      expect(findStop('title-back'), findsNothing);
    });

    testWidgets('with text twice as large no tag is cut, though it is higher '
        'than Read more', (tester) async {
      await _open(tester, _series(), textScale: 2);
      final row = tester.getRect(
        find
            .ancestor(of: find.byType(NfTags), matching: find.byType(ClipRect))
            .first,
      );
      final tag = tester.getRect(
        find
            .descendant(
              of: find.byType(NfTags),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(tag.top, greaterThanOrEqualTo(row.top - .1));
      expect(tag.bottom, lessThanOrEqualTo(row.bottom + .1));
    });

    testWidgets(
      'a poster stands there in its own shape when no picture comes, and ends '
      'over the episodes, whose names have no ground of their own',
      (tester) async {
        final loaded = _series(backdropUrl: null, posterUrl: _poster);
        final page = await _open(tester, loaded, lands: false);
        expect(page.pictures.asked, isEmpty);
        await page.land();
        await tester.pumpAndSettle();
        final poster = tester.getRect(find.byType(NfArtwork).first);
        expect(poster.top, 24);
        expect(poster.right, 960 - 48);
        expect(poster.height, closeTo(poster.width * 1.5, .01));
        expect(poster.height, greaterThan(260));
        expect(
          poster.bottom,
          lessThan(tester.getRect(find.byType(EpisodeCard).first).top - 24),
        );
      },
    );

    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets('a logo has a room of its own, however short the name: '
          '${locale.languageCode}', (tester) async {
        final page = await _open(
          tester,
          _series(name: 'Up', logoUrl: _logo),
          locale: locale,
        );
        await page.pictures.give(tester, _logo, size: const Size(800, 200));
        final logo = tester.getRect(
          find.byKey(const ValueKey<String>('title-logo')),
        );
        expect(logo.width, 320);
        expect(logo.height, greaterThanOrEqualTo(92));
        locale.languageCode == 'en'
            ? expect(logo.left, 48)
            : expect(logo.right, 960 - 48);
        expect(logo.bottom, 116);
      });
    }

    testWidgets('a text of twenty thousand characters is cut before it is laid '
        'out, and Read more has all of it', (tester) async {
      await _open(tester, _series(text: 'A long way up. ' * 1300));
      final text = tester.widget<Text>(find.textContaining('A long way up.'));
      expect(text.data!.length, 1200);
      expect(_more, findsOneWidget);
    });

    testWidgets('from right to left it is the mirror image', (tester) async {
      await _open(tester, _series(), locale: const Locale('ar'));
      expect(tester.getRect(_play).right, 960 - 48);
      expect(
        tester.getRect(find.byType(NfArtwork).first),
        const Rect.fromLTWH(0, 0, 768, 432),
      );
    });

    testWidgets('Play stands still from the first frame, whatever comes', (
      tester,
    ) async {
      Offset? place;
      void still(String when, [Finder? button]) {
        final now = tester.getTopLeft(button ?? _play);
        place ??= now;
        expect(now, place, reason: when);
      }

      for (final (text, seeded) in [
        ('', true),
        (_line, false),
        ('$_line\n$_line\n$_line', true),
        (_long, false),
      ]) {
        final loaded = _series(text: text, logoUrl: _logo);
        final page = await _open(
          tester,
          loaded,
          lands: false,
          seeded: seeded,
          history: _begun(loaded),
        );
        final what = '${text.length} letters';
        still('$what, the first frame');
        await page.fail(_slow);
        await tester.pumpAndSettle();
        still('$what, it failed', findStop('title-retry'));
        await _go(tester, 'O');
        still('$what, Retry');
        page.service.loads.last.answer(loaded);
        await letLand(tester);
        still('$what, the details');
        await tester.pumpAndSettle();
        await page.pictures.give(tester, _logo);
        await page.pictures.give(tester, _art);
        still('$what, the pictures');
        expect(_more, text == _long ? findsOneWidget : findsNothing);
        page.history.row.say(null);
        await letLand(tester);
        await tester.pumpAndSettle();
        still('$what, nothing watched');
      }
    });

    testWidgets('at rest it asks for no frame, also while it loads', (
      tester,
    ) async {
      final page = await _open(tester, _series(), lands: false);
      await tester.pump(const Duration(seconds: 1));
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
      await page.land();
      await tester.pumpAndSettle();
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    });

    testWidgets('a move of the focus builds no part of the page again', (
      tester,
    ) async {
      await _open(tester, _series());
      final built = <Type>{};
      debugOnRebuildDirtyWidget = (element, _) =>
          built.add(element.widget.runtimeType);
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      await press(tester, 'R L U D');
      debugOnRebuildDirtyWidget = null;
      expect(
        built.intersection({TitlePageTv, TitleFacts, NfTitleBackdrop, NfTags}),
        isEmpty,
      );
    });
  });

  group('states', () {
    testWidgets('no TMDB key: why in the place of the text; Find sources stays '
        'where it is, with the focus, and the way to a key is one press up', (
      tester,
    ) async {
      final page = await _open(tester, tmdbLoaded(), lands: false);
      final find_ = findStop('title-find-streams');
      final place = tester.getRect(find_);
      await page.fail(const TmdbNoKey());
      await tester.pumpAndSettle();
      expectFocus('title-find-streams');
      expect(tester.getRect(find_), place);
      expect(_play, findsNothing);
      expect(findStop(titleLeaveStop), findsNothing);
      final why = tester.getRect(
        find.byKey(const ValueKey<String>('title-notice')),
      );
      expect(why.top, greaterThan(127));
      expect(why.bottom, lessThan(place.top));
      await _go(tester, 'U');
      expectFocus('title-key');
      final key = tester.getRect(findStop('title-key'));
      // Right under the sentence, and clear of the filled button below it.
      expect(key.top, inInclusiveRange(why.bottom + 4, why.bottom + 8));
      expect(place.top - key.bottom, greaterThanOrEqualTo(11));
      await _go(tester, 'D');
      expectFocus('title-find-streams');
    });

    for (final (what, LoadedTitle Function() title, failure, stops) in [
      ('too slow', _series, _slow, ['title-retry']),
      (
        'a site check without a row',
        _series,
        _check,
        ['title-verify', 'title-retry'],
      ),
    ]) {
      testWidgets('$what: why in the place of the text, what helps in Play\'s, '
          'with the focus', (tester) async {
        final loaded = title();
        final page = await _open(tester, loaded, lands: false);
        final play = tester.getTopLeft(_play);
        await page.fail(failure);
        await tester.pumpAndSettle();
        expectFocus(stops.first);
        for (final stop in stops) {
          expect(findStop(stop), findsOneWidget);
        }
        expect(_play, findsNothing);
        expect(tester.getTopLeft(findStop(stops.first)), play);
        final why = tester.getRect(
          find.byKey(const ValueKey<String>('title-notice')),
        );
        expect(why.top, greaterThan(127));
        expect(why.bottom, lessThan(play.dy));
        // The ends stay.
        await _go(tester, 'R' * stops.length);
        expectFocus(stops.last);
        await _go(tester, 'L' * stops.length);
        expectFocus(stops.first);
      });
    }

    testWidgets('a page with nothing to press can be left', (tester) async {
      final page = await openTitle(
        tester,
        _series(),
        preset: _tv,
        views: Stream.value(const SearchableProviders([], safeStart: true)),
      );
      await tester.pumpAndSettle();
      expect(page.service.loads, isEmpty);
      expectFocus(titleLeaveStop);
      expect(find.text(_l10n.goBack), findsOneWidget);
    });

    testWidgets('without its extension it goes to the extensions', (
      tester,
    ) async {
      final page = await openTitle(
        tester,
        _series(),
        preset: _tv,
        views: Stream.value(
          viewOf([
            skyEntry('com.example.plugin', state: SearchableState.failed),
          ]),
        ),
      );
      await tester.pumpAndSettle();
      expectFocus('title-extensions');
      await _go(tester, 'O');
      expect(page.navigator.pages, [SettingsPage.skystream]);
    });

    testWidgets('without a network: Retry, and what plays without one', (
      tester,
    ) async {
      final page = await _open(tester, _series(), lands: false);
      page.network.say(isUp: false);
      await page.fail(_gone);
      await tester.pumpAndSettle();
      expectFocus('title-retry');
      await _go(tester, 'R O');
      expect(page.navigator.libraryTabs, [LibraryTab.downloads]);
    });

    testWidgets(
      'a title that is still to come has no Play, and says so there',
      (tester) async {
        final coming = _series();
        final loaded = LoadedTitle(
          coming.item.copyWith(comingSoon: true),
          coming.origin,
        );
        final page = await _open(tester, loaded, lands: false);
        final play = tester.getTopLeft(_play);
        expectFocus('title-play');
        await page.land();
        await tester.pumpAndSettle();
        expect(_play, findsNothing);
        expect(tester.getTopLeft(find.byType(NfUpcoming)), play);
        expect(tester.getSize(find.byType(NfUpcoming)).width, 300);
        expectFocus('title-bookmark');
      },
    );

    testWidgets(
      'an AniList title nobody here plays says why beside its sources',
      (tester) async {
        final page = await _open(
          tester,
          aniListLoaded(),
          lands: false,
          prepare: findsLinks,
        );
        await page.land();
        await tester.pumpAndSettle();
        final why = find.byKey(const ValueKey<String>('title-no-direct-links'));
        expect(why, findsOneWidget);
        expectFocus('title-find-streams');
        expect(
          tester.getRect(why).top,
          greaterThan(tester.getRect(findStop('title-bookmark')).bottom),
        );
      },
    );

    testWidgets('a series without an episode says so, and loads anew', (
      tester,
    ) async {
      final loaded = tmdbLoaded(kind: TmdbKind.tv);
      final page = await _open(tester, loaded);
      expect(find.text('No episodes found'), findsOneWidget);
      expectFocus('title-find-streams');
      await _go(tester, 'RRR');
      expectFocus('title-retry');
      await _go(tester, 'O');
      expect(page.service.loads, hasLength(2));
      expectFocus('title-find-streams');
    });

    testWidgets(
      'it says that it takes longer after eight seconds, under Play',
      (tester) async {
        final page = await _open(tester, _series(), lands: false);
        final slow = find.text(
          'Still loading. This one takes longer than usual.',
        );
        await tester.pump(const Duration(milliseconds: 7900));
        expect(slow, findsNothing);
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          tester.getRect(slow).top,
          greaterThan(tester.getRect(_play).bottom),
        );
        expect(find.byType(NfSkeleton), findsWidgets);
        await page.land();
        expect(slow, findsNothing);
        await tester.pumpAndSettle();
      },
    );
  });

  group('the keys', () {
    for (final (locale, on, back) in const [
      (null, 'R', 'L'),
      (Locale('ar'), 'L', 'R'),
    ]) {
      testWidgets('each goes where it should: ${locale ?? 'en'}', (
        tester,
      ) async {
        final loaded = _series();
        await _open(
          tester,
          loaded,
          history: _begun(loaded),
          locale: locale,
          // All buttons on one line: the tests' font draws a letter of Arabic
          // as wide as it is high, about twice what a device's does.
          textScale: locale == null ? 1 : .6,
        );
        Future<void> goes(String key, String from, String to) async {
          expectFocus(from);
          await _go(tester, key);
          expect(focusedStopId(), to, reason: '$key from $from');
        }

        const play = 'title-play', mark = 'title-bookmark';
        const menu = 'title-menu';
        const chip = 'title-season-1', episode = 'title-episode-1-1';
        await goes('U', play, titleReadMoreStop);
        await goes('U', titleReadMoreStop, titleReadMoreStop);
        await goes(back, titleReadMoreStop, titleReadMoreStop);
        await goes(on, titleReadMoreStop, titleReadMoreStop);
        await goes('D', titleReadMoreStop, play);
        await goes(back, play, play);
        await goes(on, play, mark);
        await goes('U', mark, titleReadMoreStop);
        await goes('D', titleReadMoreStop, play);
        await goes(on, play, mark);
        await goes(on, mark, menu);
        await goes(on, menu, titleForgetStop);
        await goes(on, titleForgetStop, titleForgetStop);
        await goes('D', titleForgetStop, chip);
        await goes('U', chip, play);
        await goes('D', play, chip);
        await goes('D', chip, titleOrderStop);
        await goes('D', titleOrderStop, episode);
        await goes('U', episode, titleOrderStop);
        await goes('U', titleOrderStop, chip);
        await goes('U', chip, play);
        expect(_positionOf(tester).pixels, 0);
      });
    }

    testWidgets('a button on a second line is one press Down, and Up comes '
        'back', (tester) async {
      final loaded = _series(backdropUrl: null, posterUrl: _poster);
      await _open(tester, loaded, textScale: 1.8, history: _begun(loaded));
      final play = tester.getRect(_play), forget = tester.getRect(_forget);
      expect(forget.top, greaterThan(play.top), reason: 'the test needs it');
      await _go(tester, 'D');
      expectFocus(titleForgetStop);
      await _go(tester, 'U');
      expectFocus('title-play');
      await _go(tester, 'D D');
      expectFocus('title-season-1');
    });

    testWidgets(
      'without Read more and chips: Play is the top, and Down goes to '
      'the episodes',
      (tester) async {
        await _open(tester, _series(seasons: 1, text: _line));
        expect(_more, findsNothing);
        await _go(tester, 'U');
        expectFocus('title-play');
        await _go(tester, 'D D');
        expectFocus('title-episode-1-1');
        await _go(tester, 'U U');
        expectFocus('title-play');
      },
    );

    testWidgets('OK in the first frame plays, once it is known what', (
      tester,
    ) async {
      final loaded = _series();
      final page = await _open(
        tester,
        loaded,
        lands: false,
        history: _begun(loaded),
      );
      expectFocus('title-play');
      await press(tester, 'O O');
      expect(page.navigator.launches, isEmpty);
      expect(find.text('Opening…'), findsOneWidget);
      await page.land();
      await tester.pumpAndSettle();
      expect(page.navigator.launches, hasLength(1));
      expect(page.bookmarks.writes, isEmpty);
    });
  });

  group('a site check of a Stremio title', () {
    /// The page of a begun film of [addonB]'s, which alone is asked for it.
    Future<OpenPage> open(WidgetTester tester) {
      final film = stremioLoaded(id: 'kitsu:1');
      return _open(
        tester,
        film,
        lands: false,
        history: FakeHistory(row: rowOf(film.item.url, null)),
        prepare: (page) {
          page.calls.switchOn(addons: 1);
          page.service.addons = [(id: addonB.id, name: 'Addon B')];
        },
      );
    }

    testWidgets('Play stays and keeps the focus, and Down goes to the box', (
      tester,
    ) async {
      final page = await open(tester);
      expectFocus('title-play');
      final place = tester.getRect(_play);
      await _meets(tester, page, addon: addonB.id);
      expectFocus('title-play');
      expect(tester.getRect(_play), place);
      await _go(tester, 'D');
      expectFocus('title-checks.verify');
      await _go(tester, 'U');
      expectFocus('title-play');
    });

    /// Its load has run out of time at the check, which has the focus now.
    Future<OpenPage> openFailed(WidgetTester tester) async {
      final page = await open(tester);
      await _meets(tester, page, addon: addonB.id);
      await page.fail(
        ExtensionTimedOut(addonB.id, const Duration(seconds: 40)),
      );
      await tester.pumpAndSettle();
      expectFocus('title-checks.verify');
      return page;
    }

    /// The check is passed, and the title loads by itself.
    Future<void> clears(WidgetTester tester, OpenPage page) async {
      await _meets(
        tester,
        page,
        addon: addonB.id,
        state: HostCheckState.cleared,
      );
      expect(page.service.loads, hasLength(2));
    }

    testWidgets('a load that ran out of time meanwhile says that the site '
        'wants one, and Play has the focus again as it clears', (tester) async {
      final page = await openFailed(tester);
      expect(find.text('$_host needs a quick check'), findsWidgets);
      expect(find.text('It took too long to answer'), findsNothing);
      await clears(tester, page);
      expectFocus('title-play');
    });

    testWidgets('Up from its box comes to Retry, not to the removal beside it, '
        'and Play has the focus once it clears', (tester) async {
      final page = await openFailed(tester);
      expect(_forget, findsOneWidget);
      await _go(tester, 'U');
      expectFocus('title-retry');
      await _go(tester, 'D');
      expectFocus('title-checks.verify');
      await clears(tester, page);
      expectFocus('title-play');
      page.service.loads.last.answer(page.loaded);
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus('title-play');
    });
  });

  group('a site check', () {
    testWidgets('it takes the focus while nobody has gone anywhere, and gives '
        'it back to Play', (tester) async {
      final page = await _open(tester, _series(), lands: false);
      expectFocus('title-play');
      await _meets(tester, page);
      expectFocus('title-checks.verify');
      await _meets(tester, page, state: HostCheckState.cleared);
      expectFocus('title-play');
    });

    testWidgets(
      'while its page opens and is open it keeps the focus, and gives '
      'it to Play as it is cleared',
      (tester) async {
        final page = await _open(tester, _series(), lands: false);
        await _meets(tester, page);
        await _go(tester, 'O');
        await _meets(tester, page, state: HostCheckState.opening);
        expectFocus('title-checks.verify');
        await _go(tester, 'O');
        expect(page.navigator.launches, isEmpty);

        // Another site wants one while the first one's page is open.
        final over = PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, _, _) => const Center(
            child: TestStop('over', autofocus: true, size: Size(200, 40)),
          ),
        );
        final navigator = Navigator.of(
          tester.element(find.byType(TitlePageTv)),
        );
        unawaited(navigator.push(over));
        await tester.pumpAndSettle();
        expectFocus('over');
        await _meets(tester, page, host: 'lyra.test');
        expectFocus('over');
        navigator.pop();
        await _meets(tester, page, state: HostCheckState.cleared);
        expect(focusedStopId(), startsWith('title-checks.'));
        await _meets(
          tester,
          page,
          host: 'lyra.test',
          state: HostCheckState.cleared,
        );
        expectFocus('title-play');
      },
    );

    testWidgets('one that is closed without being cleared keeps the focus', (
      tester,
    ) async {
      final page = await _open(tester, _series(), lands: false);
      await _meets(tester, page);
      await _go(tester, 'O');
      await _meets(tester, page, state: HostCheckState.opening);
      await _meets(tester, page, state: HostCheckState.stillNotCleared);
      expectFocus('title-checks.verify');
    });

    testWidgets('it leaves a person who has gone somewhere where they are', (
      tester,
    ) async {
      final page = await _open(tester, _series(), lands: false);
      await _go(tester, 'R');
      expectFocus('title-bookmark');
      await _meets(tester, page);
      expectFocus('title-bookmark');
      await _go(tester, 'D');
      expectFocus('title-checks.verify');
      await _go(tester, 'U');
      expectFocus('title-play');
    });

    testWidgets('who has gone to it has the focus on it until it goes with the '
        'load, and then on Play', (tester) async {
      final loaded = _series();
      final page = await _open(
        tester,
        loaded,
        lands: false,
        history: _begun(loaded),
      );
      await _go(tester, 'R');
      await _meets(tester, page);
      await _go(tester, 'D');
      expectFocus('title-checks.verify');
      await _meets(tester, page, state: HostCheckState.cleared);
      expectFocus('title-checks.sites');
      await page.land();
      await tester.pumpAndSettle();
      expect(findStop('title-checks.sites'), findsNothing);
      expect(_forget, findsOneWidget);
      expectFocus('title-play');
    });

    testWidgets(
      'a site that refuses the app says so, open, and the focus is on '
      'Retry',
      (tester) async {
        final page = await _open(tester, _series(), lands: false);
        await _meets(tester, page, state: HostCheckState.ineffective);
        await page.fail(_slow);
        await tester.pumpAndSettle();
        expect(find.textContaining('still refuses SkyStream'), findsOneWidget);
        expectFocus('title-retry');
        await _go(tester, 'D');
        expectFocus('title-checks.sites');
      },
    );

    testWidgets('a site that blocks takes no focus from Play, and its row can '
        'be tried once the load failed', (tester) async {
      final page = await _open(tester, _series(), lands: false);
      await _meets(tester, page, state: HostCheckState.blocked);
      expectFocus('title-play');
      await page.fail(_slow);
      await tester.pumpAndSettle();
      expectFocus('title-retry');
      await _go(tester, 'D');
      expectFocus('title-checks.sites');
      await _go(tester, 'D O');
      expectFocus('title-checks.0');
      expect(page.checks.verifyCalls, [_host]);
      page.checks.answer(_host, cleared: false);
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus('title-checks.0');
    });

    testWidgets(
      'a load that ended in it keeps the focus on it, with one Verify '
      'for each site, and Retry over them',
      (tester) async {
        final page = await _open(tester, _series(), lands: false);
        await _meets(tester, page);
        await page.fail(_check);
        await tester.pumpAndSettle();
        expectFocus('title-checks.verify');
        expect(findStop('title-verify'), findsNothing);
        await _go(tester, 'U');
        expectFocus('title-retry');
        await _go(tester, 'D O');
        expect(page.checks.verifyCalls, [_host]);
      },
    );
  });

  group('Remove from History', () {
    testWidgets(
      'it is there for a title in the history alone, takes it out, and '
      'the focus stays on the row',
      (tester) async {
        final loaded = _series();
        await _open(tester, loaded);
        expect(_forget, findsNothing);

        final page = await _open(tester, loaded, history: _begun(loaded));
        expect(find.textContaining('Resume'), findsWidgets);
        final row = tester.getTopLeft(findStop('title-bookmark'));
        await _go(tester, 'R R R');
        expectFocus(titleForgetStop);
        await press(tester, 'O');
        await letLand(tester);
        expect(page.history.removed, [loaded.item.url]);
        expect(find.text('Removed Hollow Peak from history'), findsOneWidget);
        expect(_forget, findsNothing);
        expectFocus('title-bookmark');
        expect(tester.getTopLeft(findStop('title-bookmark')), row);
        expect(find.textContaining('Resume'), findsNothing);
        await tester.pump(const Duration(seconds: 10));
      },
    );

    testWidgets('a store that fails leaves it there, and says so', (
      tester,
    ) async {
      final loaded = _series();
      final page = await _open(tester, loaded, history: _begun(loaded));
      page.history.failure = StateError('full');
      await _go(tester, 'R R R');
      await press(tester, 'O');
      await letLand(tester);
      expect(_forget, findsOneWidget);
      expect(find.text("Couldn't remove this title from history"), findsOne);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('the whole text', () {
    testWidgets('Read more opens it, and Back is on Read more again', (
      tester,
    ) async {
      final loaded = _series(text: 'A line of a very long text.\n' * 700);
      await _open(tester, loaded);
      await _go(tester, 'U O');
      expectFocus(titleTextStop);
      final panel = find.descendant(
        of: findStop(titleTextStop),
        matching: find.byType(SingleChildScrollView),
      );
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: panel, matching: find.byType(Scrollable)),
          )
          .position;
      expect(position.pixels, 0);
      await _go(tester, 'U');
      expect(position.pixels, 0);
      await _go(tester, 'D');
      expect(position.pixels, 3 * 18);
      await _go(tester, 'D D U');
      expect(position.pixels, 2 * 3 * 18);
      position.jumpTo(position.maxScrollExtent - 5);
      await _go(tester, 'D D');
      expect(position.pixels, position.maxScrollExtent);
      expect(find.text('Mystery').hitTestable(), findsOneWidget);
      expectFocus(titleTextStop);
      await _go(tester, 'B');
      expect(panel, findsNothing);
      expectFocus(titleReadMoreStop);
    });
  });

  for (final (locale, textScale, window) in const [
    (Locale('en'), 2.0, Size(960, 540)),
    (Locale('hi'), 2.0, Size(960, 540)),
    (Locale('kn'), 1.0, Size(960, 540)),
    (Locale('kn'), 1.3, Size(853, 480)),
    (Locale('en'), 1.0, Size(1280, 720)),
  ]) {
    testWidgets('${locale.languageCode} at $textScale in $window: the buttons '
        'are in sight and nothing is cut off', (tester) async {
      final l10n = lookupAppLocalizations(locale);
      final loaded = _series(name: 'The Long Way to the Hollow Peak Again');
      final page = await _open(
        tester,
        loaded,
        locale: locale,
        textScale: textScale,
        window: window,
        history: _begun(loaded),
      );
      expect(tester.takeException(), isNull);
      expect(find.text(l10n.showMore), findsOneWidget);
      for (final stop in ['title-play', 'title-bookmark', titleForgetStop]) {
        await tester.pump();
        expect(findStop(stop), findsOneWidget);
      }
      expect(tester.getRect(_play).bottom, lessThanOrEqualTo(window.height));
      expect(tester.getRect(_row).right, lessThanOrEqualTo(window.width));
      final stops = [
        'title-play',
        'title-bookmark',
        'title-menu',
        titleForgetStop,
      ];
      for (final (at, stop) in stops.indexed.skip(1)) {
        final isUnder =
            tester.getTopLeft(findStop(stop)).dy >
            tester.getTopLeft(findStop(stops[at - 1])).dy;
        await _go(tester, isUnder ? 'D' : 'R');
        if (isUnder && focusedStopId() != stop) await _go(tester, 'L');
        expectFocus(stop);
      }

      final failed = await _open(
        tester,
        loaded,
        locale: locale,
        textScale: textScale,
        window: window,
        lands: false,
      );
      await failed.fail(_slow);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expectFocus('title-retry');
      expect(page.navigator.launches, isEmpty);

      final keyless = await _open(
        tester,
        tmdbLoaded(),
        locale: locale,
        textScale: textScale,
        window: window,
        lands: false,
      );
      await keyless.fail(const TmdbNoKey());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final key = tester.getRect(findStop('title-key'));
      final why = find.byKey(const ValueKey<String>('title-notice'));
      expect(key.top, greaterThanOrEqualTo(tester.getRect(why).bottom));
      expect(
        key.bottom,
        lessThanOrEqualTo(tester.getRect(findStop('title-find-streams')).top),
      );
    });
  }

  for (final (what, keys, failure, locale) in const [
    ('ltr', '', null, null),
    ('rtl', '', null, Locale('ar')),
    ('text', 'U O', null, null),
    ('failed', '', _slow, null),
  ]) {
    testWidgets('title page golden: tv $what', (tester) async {
      final loaded = _series(count: 6);
      final page = await _open(
        tester,
        loaded,
        locale: locale,
        history: _begun(loaded),
        lands: failure == null,
      );
      if (failure != null) {
        await page.fail(failure);
        await tester.pumpAndSettle();
      } else {
        await page.pictures.give(tester, _art, color: const Color(0xFFB0524A));
        await _go(tester, keys);
      }
      await expectLater(
        find.byType(WidgetsApp).last,
        matchesGoldenFile('goldens/title_page_tv_$what.png'),
      );
    }, skip: skipGoldens);
  }
}
