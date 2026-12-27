/// The bands of Explore's page and the stops in them, read from its view alone
/// (plan 3F, Rulings 3F-19 and 3F-47, R1): what a TV's key rule, the page's
/// entry and its return go by, whatever the page has built.
library;

import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart' show kSignInStop;
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_header.dart'
    show exploreAddonsStop, exploreSearchStop;
import 'package:skystream/features/explore/presentation/explore_header_layout.dart'
    show exploreFiltersStop;

/// The stops of the buttons in the page's states.
const String exploreAnimeStop = 'explore-state.anime';
const String exploreStremioStop = 'explore-state.stremio';
const String exploreKeyStop = 'explore-state.key';
const String exploreRetryStop = 'explore-state.retry';

/// The stop of the button to the Wi-Fi's sign-in, with that one beside it.
const String exploreSignInStop = '$exploreRetryStop$kSignInStop';
const String exploreStateAddonsStop = 'explore-state.addons';

/// The hero's one stop on a TV, its card's.
const String exploreHeroStop = 'explore-hero.art';

/// The page's bands above its rows, top down, as a TV's key rule numbers
/// them (`RowWalk`): the header's and the hero's. The rows follow, numbered
/// from 0. A TV has no chips (plan 3S, decision 12).
const int exploreHeaderBand = -2;
const int exploreHeroBand = -1;

/// The focus group of the row of [mode]'s page that is called [id],
/// `explore-<mode>.<id>`: its rail's, or its skeletons' or its Retry's
/// (`explore_rows.dart`).
String exploreRowGroupOf(ExploreMode mode, String id) =>
    'explore-${mode.name}.$id';

/// Whether the band [band] of [view]'s page holds a stop on a TV (Ruling
/// 3F-19): the header always; the hero while it shows a slide, or its Retry or
/// its Clear, since its skeleton has none; and a row unless it is empty: a
/// failed row holds its Retry, and a loading row its first skeleton (Ruling
/// 3F-34).
bool exploreHoldsStop(ExploreViewState view, int band) {
  final body = view.body;
  return switch (band) {
    exploreHeaderBand => true,
    exploreHeroBand =>
      body is ExplorePage && !body.hero.loading && body.hero.hasAction,
    _ =>
      body is ExplorePage &&
          band < body.rows.length &&
          body.rows[band].status != ExploreRowStatus.empty,
  };
}

/// The first band after the band [from] of [view]'s page that holds a stop,
/// [step] down the page (1) or up it (-1), in the page's order, or null when
/// none does: the header, the hero, then the rows by their states (Ruling
/// 3F-19; Ruling 3F-47, R1).
int? exploreNextBandOf(ExploreViewState view, int from, int step) {
  final body = view.body;
  final rows = body is ExplorePage ? body.rows.length : 0;
  for (
    var band = from + step;
    band >= exploreHeaderBand && band < rows;
    band += step
  ) {
    if (exploreHoldsStop(view, band)) return band;
  }
  return null;
}

/// The page's row 1, whose reveal keeps the hero in view on a TV
/// (`rowRevealOf`): the first row that isn't empty, or null when every row is.
int? exploreRowOneOf(ExploreViewState view) =>
    exploreNextBandOf(view, exploreHeroBand, 1);

/// Whether [view]'s page waits for its hero, which has no stop until it lands.
bool exploreHeroLoads(ExploreViewState view) => switch (view.body) {
  ExplorePage(:final hero) => hero.loading,
  _ => false,
};

/// The band of the row of [view]'s page that is called [id], or null when the
/// page has none: a page's rows move as add-ons come and go.
int? exploreRowBandOf(ExploreViewState view, String id) {
  final body = view.body;
  if (body is! ExplorePage) return null;
  final band = body.rows.indexWhere((row) => row.id == id);
  return band < 0 ? null : band;
}

/// A stop of a row of a mode's page, `explore-<mode>.<id>.<tail>`: the mode's
/// name, what the row is called, and the stop's tail, a card's index, `end`,
/// `retry` or `verify`.
final RegExp _rowStop = RegExp(r'^explore-(\w+)\.(\w+)\.(.+)$');

/// What the row of [mode]'s page is called that the stop [stop] is one of, or
/// null when it is none of a row's. The page may have that row no longer.
String? exploreRowOfStop(String? stop, ExploreMode mode) {
  final place = stop == null ? null : _rowStop.firstMatch(stop);
  return place == null || place[1] != mode.name ? null : place[2];
}

/// Whether [row] still holds its stop [tail]: a loading row its first
/// skeleton's, `0`; a shown row its cards' and its end tile's, its first
/// card taking the first skeleton's id; a failed row its buttons'; and an
/// empty row none.
bool _rowKeeps(ExploreRowView row, String tail) => switch (row.status) {
  ExploreRowStatus.loading => tail == '0',
  ExploreRowStatus.shown => tail != 'retry' && tail != 'verify',
  ExploreRowStatus.failed =>
    tail == 'retry' || (tail == 'verify' && row.host != null),
  ExploreRowStatus.empty => false,
};

/// Whether [view] has the stop [stop], the one focused last on Explore's
/// route: a row's while its row holds it ([_rowKeeps]), the hero's while the
/// hero does, a state's button in that state, and the header's by what it
/// shows; its source always.
bool exploreHasStop(ExploreViewState view, String stop) {
  final body = view.body;
  if (_rowStop.firstMatch(stop) case final place?) {
    if (body is! ExplorePage || place[1] != view.mode.name) return false;
    final band = exploreRowBandOf(view, place[2]!);
    return band != null && _rowKeeps(body.rows[band], place[3]!);
  }
  final stremio = view.mode == ExploreMode.stremio;
  return switch (stop) {
    exploreHeroStop => exploreHoldsStop(view, exploreHeroBand),
    exploreAnimeStop ||
    exploreStremioStop ||
    exploreKeyStop => body is ExploreNeedsKey,
    exploreRetryStop || exploreSignInStop =>
      body is ExploreFailed ||
          body == const ExploreNoCatalogs(ExploreNoRows.allEmpty),
    exploreStateAddonsStop =>
      body == const ExploreNoCatalogs(ExploreNoRows.noAddons) ||
          body == const ExploreNoCatalogs(ExploreNoRows.noCatalogs),
    exploreSearchStop => view.searches,
    exploreFiltersStop => !stremio && body is! ExploreNeedsKey,
    exploreAddonsStop => stremio,
    _ => true,
  };
}

/// The stop that [row] of [mode]'s page is entered on, as its band enters it
/// (`FocusEntry.first`): its Retry when it failed, else its first card, or its
/// first skeleton while it loads.
String exploreFirstStopOf(ExploreMode mode, ExploreRowView row) =>
    '${exploreRowGroupOf(mode, row.id)}.'
    '${row.status == ExploreRowStatus.failed ? 'retry' : '0'}';
