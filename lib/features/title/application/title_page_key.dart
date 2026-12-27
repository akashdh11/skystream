import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:sky_core/sky_core.dart' show Episode, TitleTarget;
import 'package:skystream/features/title/application/title_addition.dart';
import 'package:skystream/features/title/application/title_addon_search.dart';
import 'package:skystream/features/title/application/title_bookmark.dart';
import 'package:skystream/features/title/application/title_checks.dart';
import 'package:skystream/features/title/application/title_download.dart';
import 'package:skystream/features/title/application/title_fillers.dart';
import 'package:skystream/features/title/application/title_finders.dart';
import 'package:skystream/features/title/application/title_first.dart';
import 'package:skystream/features/title/application/title_found_ids.dart';
import 'package:skystream/features/title/application/title_launch.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_marks.dart';
import 'package:skystream/features/title/application/title_names.dart';
import 'package:skystream/features/title/application/title_own_links.dart';
import 'package:skystream/features/title/application/title_plan.dart';
import 'package:skystream/features/title/application/title_press.dart';
import 'package:skystream/features/title/application/title_scores.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_selection.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_sources.dart';
import 'package:skystream/features/title/application/title_watch.dart';

/// One title page: the title it shows, the route it is on, and the pieces of
/// its state (plan 4B, 4B-R1). Each hears only those before it: the load, its
/// seasons, what was watched of them, what Play plays, and the shelf, which the
/// page is built from.
///
/// Two pages of one title can be open at once, one over the other or on two
/// tabs. Each has a load, a season and a play of its own; they share only what
/// belongs to the title itself, as its history does.
///
/// [routeKey] is `FocusMemory.routeKeyOf` of the page, as `GridPageController`
/// is keyed: one for each push, the same across a tab switch and a restore. The
/// page's frame reads it once and hands this on. A widget that read it would be
/// built again at every push over the page.
@immutable
final class TitlePageKey {
  const TitlePageKey(this.target, this.routeKey);

  /// The title the page shows.
  final TitleTarget target;

  /// The key of the route the page is on.
  final Object routeKey;

  /// The title as it loaded, or why there is none.
  TitleLoadProvider get load => titleLoadProvider(target, routeKey);

  /// Loads it again once the network is back.
  TitleWaitsForNetworkProvider get waitsForNetwork =>
      titleWaitsForNetworkProvider(target, routeKey);

  /// The site checks its load has met.
  TitleChecksProvider get checks => titleChecksProvider(target, routeKey);

  /// What it has of its seasons.
  TitleSeasonsProvider get seasons => titleSeasonsProvider(target, routeKey);

  /// What was watched of it.
  TitleWatchProvider get watch => titleWatchProvider(target, routeKey);

  /// What Play plays.
  TitlePlanProvider get plan => titlePlanProvider(target, routeKey);

  /// A press on Play that waits for that, or for a file; or one on an episode.
  TitlePressProvider get press => titlePressProvider(target, routeKey);

  /// Whether it is Play that waits, and which episode does.
  ProviderListenable<bool> get opensPlay =>
      press.select((it) => it != null && it.onCard == null);
  ProviderListenable<Episode?> get opensEpisode =>
      press.select((it) => it?.onCard);

  /// Whether a Stremio title has a Play of its own, and what its own add-on has.
  TitleOwnLinksProvider get own => titleOwnLinksProvider(target, routeKey);

  /// Its seasons and episodes, and the season open.
  TitleShelfProvider get shelf => titleShelfProvider(target, routeKey);

  /// Whether it is bookmarked.
  TitleBookmarkProvider get bookmark => titleBookmarkProvider(target, routeKey);

  /// The marks set on it by hand, and taking the last of them back.
  TitleMarksProvider get marks => titleMarksProvider(target, routeKey);

  /// The episodes ticked on it, while there are some to do something with.
  TitleSelectingProvider get selecting =>
      titleSelectingProvider(target, routeKey);

  /// Its downloads, and the one of a film's own button.
  TitleSavesProvider get saves => titleSavesProvider(target, routeKey);
  TitleOwnSaveProvider get ownSave => titleOwnSaveProvider(target, routeKey);

  /// Asks the page to open its sources panel.
  LinksWantedProvider get linksWanted => linksWantedProvider(target, routeKey);

  /// Which providers have it: a TMDB or an AniList title's.
  TitleSourcesProvider get sources => titleSourcesProvider(target, routeKey);

  /// The ids its source didn't send.
  TitleFoundIdsProvider get foundIds => titleFoundIdsProvider(target, routeKey);

  /// What TMDB adds to what a Stremio title's add-on sent.
  TitleAdditionProvider get addition => titleAdditionProvider(target, routeKey);

  /// TMDB's scores for its episodes that came without one.
  TitleScoresProvider get scores => titleScoresProvider(target, routeKey);

  /// The names and pictures found for its episodes that came without.
  TitleNamesProvider get names => titleNamesProvider(target, routeKey);

  /// Which of its episodes are filler or a recap.
  TitleFillersProvider get fillers => titleFillersProvider(target, routeKey);

  /// What "Search add-ons" on the page looks for.
  TitleAddonSearchProvider get addonSearch =>
      titleAddonSearchProvider(target, routeKey);

  /// Whether the person had begun it as the page opened, and which of its main
  /// buttons stand: a title's that no provider gave.
  TitleBegunProvider get begun => titleBegunProvider(target, routeKey);
  TitleFirstProvider get first => titleFirstProvider(target, routeKey);

  /// Whether something of it was saved as the page opened.
  TitleSavedBeforeProvider get savedBefore =>
      titleSavedBeforeProvider(target, routeKey);

  /// Who could find its direct links, and what stands for those.
  TitleFindersProvider get finders => titleFindersProvider(target, routeKey);
  DirectLinksProvider get directLinks => directLinksProvider(target, routeKey);

  /// Whether nobody else can have it, and whether its main button asks those.
  OnlyDirectLinksProvider get onlyDirectLinks =>
      onlyDirectLinksProvider(target, routeKey);
  TitleSearchesAddonsProvider get searchesAddons =>
      titleSearchesAddonsProvider(target, routeKey);

  /// Its plays.
  TitleLaunchProvider get launch => titleLaunchProvider(target, routeKey);

  @override
  bool operator ==(Object other) =>
      other is TitlePageKey &&
      other.target == target &&
      other.routeKey == routeKey;

  @override
  int get hashCode => Object.hash(TitlePageKey, target, routeKey);

  @override
  String toString() => 'TitlePageKey($target)';
}
