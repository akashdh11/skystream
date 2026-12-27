// What the tests of what is done with episodes by hand share (plan 4E, Tasks 4E-3
// and 4E-4): a series' page over the app's own stores, and what it says.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfMenuRow;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show TitleDownloads;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;

import 'page_view_support.dart';
import 'sources_fakes.dart';
import 'title_fakes.dart';
import 'watch_fakes.dart';

/// Two seasons of three.
final twoSeasons = skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: [...episodesOf(3), ...episodesOf(3, season: 2)],
);
final twoSeasonsUrl = twoSeasons.item.url;
final firstEpisode = twoSeasons.item.episodes!.first;

/// The focus stop of episode [n] of [season].
String episodeStopOf(int n, {int season = 1}) => 'title-episode-$season-$n';

/// A page over the app's own stores.
final class StoresPage {
  StoresPage(this.tester, this.open, this.db);

  final WidgetTester tester;
  final OpenPage open;
  final AppDatabase db;

  /// Lets the database's news reach the page, and what moves come to rest. A
  /// toast stays.
  Future<void> settle() async {
    // A mark reads and writes many times, and each answer needs a pump.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  /// Opens episode [n]'s menu as a finger does.
  Future<void> menuOf(int n, {int season = 1}) async {
    await tester.longPress(findStop(episodeStopOf(n, season: season)));
    await tester.pumpAndSettle();
  }

  /// The marks in the database. Read by a query: a store's stream says nothing
  /// while a widget test's clock stands still.
  Future<List<Object?>> markRows() =>
      db.customSelect('SELECT * FROM episode_watch_overrides').get();

  /// Opens season [n] by its chip, which may stand past the window's edge.
  Future<void> season(int n) async {
    await Scrollable.ensureVisible(
      tester.element(find.text('Season $n')),
      alignment: .5,
    );
    await tester.pump();
    await tester.tap(findStop(seasonStop(n)));
    await settle();
  }

  Future<void> pick(String label) async {
    await tester.tap(find.widgetWithText(NfMenuRow, label));
    await settle();
  }

  /// The page's words for Play.
  String get play => tester
      .widget<NfButton>(
        find.ancestor(
          of: findStop('title-play'),
          matching: find.byType(NfButton),
        ),
      )
      .label;

  /// What the card of episode [n] says of it.
  String? status(int n) => tester.widget<EpisodeCard>(cardOf(n)).look.status;

  Finder cardOf(int n, {int season = 1}) => find.ancestor(
    of: findStop(episodeStopOf(n, season: season)),
    matching: find.byType(EpisodeCard),
  );
}

/// The page of [loaded], else [twoSeasons], over real stores, landed. Its first
/// episode was left at [leftAt] of its length.
Future<StoresPage> openOverStores(
  WidgetTester tester, {
  LoadedTitle? loaded,
  double? leftAt,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? window,
  double textScale = 1,
  Locale? locale,
  EpisodeWatchStore Function(AppDatabase db)? marks,
  TitleDownloads? downloads,
  List<Override> more = const [],
}) async {
  final db = AppDatabase.memory();
  final history = HistoryStore(db);
  if (leftAt != null) {
    await history.saveProgress(
      rowOf(twoSeasonsUrl, firstEpisode, at: leftAt),
      episode: leftIn(twoSeasonsUrl, firstEpisode, at: leftAt),
    );
  }
  final open = await openTitle(
    tester,
    loaded ?? twoSeasons,
    stores: (history: history, marks: marks?.call(db) ?? EpisodeWatchStore(db)),
    preset: preset,
    window: window,
    textScale: textScale,
    locale: locale,
    downloads: downloads,
    more: more,
  );
  addTearDown(db.close);
  final page = StoresPage(tester, open, db);
  await open.land();
  await page.settle();
  // The page goes before the test ends, and the database's last timers with it.
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
  return page;
}
