/// Where a TV's focus enters Home (plan 3E, Rulings 3E-5 and 3E-14):
/// [homeEntryStopOf], the stop Home's `InitialFocus` names; and where
/// Continue watching's remembered card is now, by its title
/// ([continuePlaceOf], Ruling 3E-64(a)), and the synced row's
/// ([syncedPlaceOf]; plan 3H, Ruling 3H-12).
library;

import 'dart:math' as math;

import 'package:sky_core/sky_core.dart' show titleKeyOf;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem, kContinueWatchingMax;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show kSyncedMaxItems;
import 'package:skystream/features/home/application/home_view_state.dart';

// The stops each body names, as Home's screen registers them
// (`home_states.dart`, and the hero's art, Task 3E-6). A rail's cards are
// `home-row.<k>.<i>`, the rail at index k, Continue watching's
// `home-continue.<i>` (Rulings 3E-9 and 3E-14; Task 3E-9a), and the synced
// row's `home-synced.<i>` (plan 3H, Ruling 3H-11), and "For you"'s
// `home-for-you.<i>`.
const String _heroArt = 'home-hero.art';
const String _addRepository = 'home-add-repository';
const String _selectProvider = 'home-select-provider';
const String _exploreTitles = 'home-explore-titles';
const String _chooseProvider = 'home-choose-provider';
const String _verify = 'home-verify';
const String _retry = 'home-retry';
const String _updateBrowser = 'home-update-browser';
const String _extensions = 'home-go-extensions';

/// A provider rail's card stop: `home-row.<k>.<i>`.
final RegExp _railCard = RegExp(r'^home-row\.(\d+)\.(\d+)$');

/// Continue watching's card stop: `home-continue.<i>`.
final RegExp _continueCard = RegExp(r'^home-continue\.(\d+)$');

/// The synced row's card stop: `home-synced.<i>`.
final RegExp _syncedCard = RegExp(r'^home-synced\.(\d+)$');

/// The card stop of "For you": `home-for-you.<i>`.
final RegExp _forYouCard = RegExp(r'^home-for-you\.(\d+)$');

/// The stop a TV's focus enters Home on when [view] shows, [remembered]
/// being the stop focused last on Home's route, if any (Rulings 3E-5 and
/// 3E-14): the stop Home's `InitialFocus` names, which reads it at each look
/// while it waits, so the stop of the state that lands is the one taken.
///
/// - **A remembered card past its rail's end:** a remembered
///   `home-row.<k>.<i>` whose rail is shown with no card `i` gives that
///   rail's first card, `home-row.<k>.0`; likewise `home-continue.<i>` while
///   Continue watching shows, `home-continue.0`, `home-synced.<i>` while
///   the synced row shows cards, `home-synced.0` (plan 3H, Ruling 3H-12), and
///   `home-for-you.<i>` while "For you" shows, `home-for-you.0`. A rail and
///   "For you" show their first [kHomeRailMaxItems] cards, Continue watching all
///   of its rows, and the synced row its first [kSyncedMaxItems]. A remembered
///   stop that is there is `InitialFocus`'s own to bring back, and anything
///   else leaves the body's own first stop.
/// - **The body's own first stop,** its primary (R3-69): the hero's art over
///   rows (`home-hero.art`); Continue watching's first card for None, and for
///   extensions without a page for Home, with its rows, which then show alone;
///   else the synced row's first card for either with its rows or its slot
///   reserved, which then show alone, the state held back while the slot waits
///   (M16), `InitialFocus` taking the card once it mounts; else the first card of
///   "For you" for either; first run's Add repository; Go to Extensions where every
///   provider is switched off; select's Select provider;
///   Explore titles for None and for extensions without a page; Choose provider when the provider isn't available
///   or has nothing to show; a check's Verify while a person can clear it or
///   its page opens, its Update while the device's browser is too old for it
///   and can be updated, else its Retry; a failure's Retry.
/// - **Loading** names the hero's art too: `InitialFocus` waits for it to
///   mount, or for a key to go down. So does a check that is tried by itself,
///   which has no button.
/// - **Off** (safe start) names none: focus parks on the rail's item, as on a
///   tab with no stop.
String? homeEntryStopOf(HomeViewState view, {String? remembered}) {
  if (remembered != null) {
    final back = _firstCardPastEnd(view, remembered);
    if (back != null) return back;
  }
  return switch (view.body) {
    HomeRowsBody() || HomeLoadingBody() => _heroArt,
    HomeCheckBody(:final check) => switch (check.state) {
      HostCheckState.checking => _heroArt,
      HostCheckState.opening => _verify,
      _ when check.canUpdate => _updateBrowser,
      final state => state.wantsPerson ? _verify : _retry,
    },
    HomeNothingBody() ||
    HomeNoPageBody() when view.continueWatching.isNotEmpty => 'home-continue.0',
    HomeNothingBody() || HomeNoPageBody()
        when view.synced.isNotEmpty || view.syncedReserved =>
      'home-synced.0',
    HomeNothingBody() ||
    HomeNoPageBody() when view.forYou.isNotEmpty => 'home-for-you.0',
    HomeFirstRunBody() => _addRepository,
    HomeAllOffBody() => _extensions,
    HomeSelectBody() => _selectProvider,
    HomeNothingBody() || HomeNoPageBody() => _exploreTitles,
    HomeUnavailableBody() || HomeEmptyBody() => _chooseProvider,
    HomeFailedBody() => _retry,
    HomeOffBody() => null,
  };
}

/// The index of Continue watching's card whose stop is [stopId],
/// `home-continue.<i>`, or null for any other stop, the row's end tile and
/// Clear all among them.
int? continueCardOf(String? stopId) {
  final card = stopId == null ? null : _continueCard.firstMatch(stopId);
  return card == null ? null : int.parse(card[1]!);
}

/// Where Continue watching's card of a title is now among [rows] (plan 3E,
/// Ruling 3E-64(a)): Ruling 3E-4's place rule, by the row's identity, its
/// history key (`HistoryEntry.titleUrl`), which names one title however the
/// rows are reordered. [title] is the history key of the card's title, the
/// card focused or remembered last at [index], or null when it isn't known.
///
/// The index of [title]'s row among the cards [rows] shows, while it is
/// there; else [index], the card now at that place, while [rows] shows a card
/// there; else 0, the first card, as when the title finished and its card
/// was the last. Continue watching shows its first [kContinueWatchingMax]
/// rows. [rows] has at least one row.
int continuePlaceOf(
  List<ContinueWatchingItem> rows, {
  required String? title,
  required int index,
}) {
  final cards = math.min(rows.length, kContinueWatchingMax);
  if (title != null) {
    for (var i = 0; i < cards; i++) {
      if (rows[i].row.titleUrl == title) return i;
    }
  }
  return index < cards ? index : 0;
}

/// The index of the synced row's card whose stop is [stopId],
/// `home-synced.<i>`, or null for any other stop, the row's own and its
/// band's among them (plan 3H, Ruling 3H-12).
int? syncedCardOf(String? stopId) {
  final card = stopId == null ? null : _syncedCard.firstMatch(stopId);
  return card == null ? null : int.parse(card[1]!);
}

/// Where the synced row's card of a title is now among [rows] (plan 3H,
/// Ruling 3H-12): [continuePlaceOf]'s rule, by the item's title key,
/// `titleKeyOf(item.target)`, which names one title however the rows are
/// reordered, and never by its name. [title] is that key of the card's title,
/// the card focused or remembered last at [index], or null when it isn't
/// known.
///
/// The index of [title]'s item among the cards [rows] shows, while it is
/// there; else [index], the card now at that place, while [rows] shows a card
/// there; else 0, the first card. The row shows its first [kSyncedMaxItems]
/// items.
int syncedPlaceOf(
  List<SyncedItem> rows, {
  required String? title,
  required int index,
}) {
  final cards = math.min(rows.length, kSyncedMaxItems);
  if (title != null) {
    for (var i = 0; i < cards; i++) {
      if (titleKeyOf(rows[i].target) == title) return i;
    }
  }
  return index < cards ? index : 0;
}

/// The first card of the rail [remembered] is a card of, when that rail
/// shows in [view] with cards and has no card at [remembered]'s place; else
/// null.
String? _firstCardPastEnd(HomeViewState view, String remembered) {
  final rail = _railCard.firstMatch(remembered);
  if (rail != null) {
    final body = view.body;
    final k = int.parse(rail[1]!);
    if (body is! HomeRowsBody || k >= body.rails.length) return null;
    final cards = math.min(body.rails[k].items.length, kHomeRailMaxItems);
    return int.parse(rail[2]!) >= cards ? 'home-row.$k.0' : null;
  }
  final card = _continueCard.firstMatch(remembered);
  if (card != null) {
    final rows = view.continueWatching.length;
    if (rows == 0) return null;
    return int.parse(card[1]!) >= rows ? 'home-continue.0' : null;
  }
  final synced = _syncedCard.firstMatch(remembered);
  if (synced != null) {
    final cards = math.min(view.synced.length, kSyncedMaxItems);
    if (cards == 0) return null;
    return int.parse(synced[1]!) >= cards ? 'home-synced.0' : null;
  }
  final forYou = _forYouCard.firstMatch(remembered);
  if (forYou != null) {
    final cards = math.min(view.forYou.length, kHomeRailMaxItems);
    if (cards == 0) return null;
    return int.parse(forYou[1]!) >= cards ? 'home-for-you.0' : null;
  }
  return null;
}
