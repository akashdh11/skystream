/// Home's view state (plan 3E, Rulings 3E-6 and 3E-8): what Home shows, made
/// by one pure function, [homeViewStateOf], from Home's choice, the
/// Home-providers view, the feed and Continue watching, and the synced feed
/// with Home's synced-row hint (plan 3H, Ruling 3H-12); the hero's titles
/// ([homeHeroOf]); the synced row's titles ([syncedRowOf]) and what they say of
/// Continue watching's ([withPlacesElsewhere]); and what the provider pill's
/// picker answers ([ProviderPick]).
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show AsyncValue, AsyncValueExtensions;
import 'package:sky_core/sky_core.dart'
    show
        TmdbKind,
        kCompletedFraction,
        kMinResumeFraction,
        redactAddresses,
        titleKeyOf;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem;
import 'package:skystream/common/home/home_check.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_starter.dart' show HomeStartState;
import 'package:skystream/common/home/section_paging.dart';
import 'package:skystream/common/home/watched_words.dart'
    show isEpisodicRow, isLiveRow;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedDropped,
        SyncedFailed,
        SyncedNotKnown,
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        SyncedWaiting;

/// The most cards a provider rail shows before its end (Ruling 3E-9): 20.
const int kHomeRailMaxItems = 20;

/// The most slides the hero shows (Ruling 3E-8): 7.
const int kHomeHeroSlides = 7;

/// What Home shows (Ruling 3E-6): its body, the provider pill in its header,
/// Continue watching's rows, and the synced row's, with whether its slot is
/// reserved (plan 3H, Ruling 3H-12).
///
/// Hand-written values (Ruling 2J-11), equal by every field, each list item
/// by item. Each `toString` names kinds, ids, names, keys, counts,
/// generations, the synced slot's reservation and a host, every address cut
/// to its host: never a title, nor an address's path or query.
@immutable
final class HomeViewState {
  const HomeViewState({
    required this.body,
    this.pill,
    this.continueWatching = const [],
    this.synced = const [],
    this.syncedReserved = false,
    this.forYou = const [],
  });

  /// What fills Home under its header.
  final HomeBody body;

  /// The provider pill in Home's header, or null for none.
  final HomePill? pill;

  /// Continue watching's rows, newest first: none under a loading body, and
  /// none for a history that failed to read (N8). The screen shows its rail
  /// when there are any.
  final List<ContinueWatchingItem> continueWatching;

  /// The synced row's items, "Synced from Trakt", newest paused first, less
  /// the titles Continue watching shows ([syncedRowOf]): none under a loading
  /// body, and none while the synced feed holds no list (plan 3H, Ruling
  /// 3H-10). The screen shows the row when there are any.
  final List<SyncedItem> synced;

  /// Whether the synced row's slot is reserved: Home showed the row at its
  /// last showing, by its hint, and the synced feed has yet to land a list,
  /// not known, waiting or dropped. Never under a loading body. The screen
  /// holds the slot with its skeleton row until the list lands (plan 3H,
  /// Ruling 3H-10).
  final bool syncedReserved;

  /// What the profile is suggested, "For you", the best first: none under a loading
  /// body. The screen shows the row when there are any.
  final List<ForYouTitle> forYou;

  @override
  bool operator ==(Object other) =>
      other is HomeViewState &&
      other.body == body &&
      other.pill == pill &&
      listEquals(other.continueWatching, continueWatching) &&
      listEquals(other.synced, synced) &&
      other.syncedReserved == syncedReserved &&
      listEquals(other.forYou, forYou);

  @override
  int get hashCode => Object.hash(
    body,
    pill,
    Object.hashAll(continueWatching),
    Object.hashAll(synced),
    syncedReserved,
    Object.hashAll(forYou),
  );

  @override
  String toString() =>
      'HomeViewState($body, pill: $pill, continue watching: '
      '${continueWatching.length}, synced: ${synced.length}, reserved: '
      '$syncedReserved, for you: ${forYou.length})';
}

/// The provider pill in Home's header (Ruling 3E-6): it names the chosen
/// provider, or asks the person to choose one.
@immutable
sealed class HomePill {
  const HomePill();
}

/// The pill names the chosen provider, [name].
final class HomePillNamed extends HomePill {
  const HomePillNamed(this.name);

  /// What the chosen provider is called.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is HomePillNamed && other.name == name;

  @override
  int get hashCode => Object.hash(HomePillNamed, name);

  @override
  String toString() => 'HomePillNamed(${redactAddresses(name)})';
}

/// The pill asks the person to choose a provider.
final class HomePillChoose extends HomePill {
  const HomePillChoose();

  @override
  bool operator ==(Object other) => other is HomePillChoose;

  @override
  int get hashCode => (HomePillChoose).hashCode;

  @override
  String toString() => 'HomePillChoose()';
}

/// What fills Home under its header (Ruling 3E-6), told apart by type
/// (R3-71).
@immutable
sealed class HomeBody {
  const HomeBody();

  /// Whether Home says that the device has no connection, with nothing to show
  /// or over its titles.
  bool get isOffline => switch (this) {
    HomeFailedBody(reason: FailureReason.offline) ||
    HomeRowsBody(status: HomeStatus(kind: HomeStatusKind.offline)) => true,
    _ => false,
  };
}

/// Not known yet: the skeleton, until the data layer, the view, the feed and
/// Continue watching say what Home holds.
final class HomeLoadingBody extends HomeBody {
  const HomeLoadingBody();

  @override
  bool operator ==(Object other) => other is HomeLoadingBody;

  @override
  int get hashCode => (HomeLoadingBody).hashCode;

  @override
  String toString() => 'HomeLoadingBody()';
}

/// Nothing installed and nothing chosen: the first run.
final class HomeFirstRunBody extends HomeBody {
  const HomeFirstRunBody();

  @override
  bool operator ==(Object other) => other is HomeFirstRunBody;

  @override
  int get hashCode => (HomeFirstRunBody).hashCode;

  @override
  String toString() => 'HomeFirstRunBody()';
}

/// Something is installed, and none of it has a page for Home: Stremio add-ons
/// alone, for one. Home says so, and where their titles are.
final class HomeNoPageBody extends HomeBody {
  const HomeNoPageBody();

  @override
  bool operator ==(Object other) => other is HomeNoPageBody;

  @override
  int get hashCode => (HomeNoPageBody).hashCode;

  @override
  String toString() => 'HomeNoPageBody()';
}

/// Every provider there is was switched off by the person: Home says so, and
/// where to switch one on.
final class HomeAllOffBody extends HomeBody {
  const HomeAllOffBody();

  @override
  bool operator ==(Object other) => other is HomeAllOffBody;

  @override
  int get hashCode => (HomeAllOffBody).hashCode;

  @override
  String toString() => 'HomeAllOffBody()';
}

/// Providers installed, none chosen: the person is asked to choose one.
final class HomeSelectBody extends HomeBody {
  const HomeSelectBody();

  @override
  bool operator ==(Object other) => other is HomeSelectBody;

  @override
  int get hashCode => (HomeSelectBody).hashCode;

  @override
  String toString() => 'HomeSelectBody()';
}

/// None is chosen: Home shows no provider (R3-67). v2's bare `'__NONE__'`
/// reads so too, so it claims no choice (M16(a)).
final class HomeNothingBody extends HomeBody {
  const HomeNothingBody();

  @override
  bool operator ==(Object other) => other is HomeNothingBody;

  @override
  int get hashCode => (HomeNothingBody).hashCode;

  @override
  String toString() => 'HomeNothingBody()';
}

/// This launch leaves extensions out (safe start): Home's provider is off.
final class HomeOffBody extends HomeBody {
  const HomeOffBody();

  @override
  bool operator ==(Object other) => other is HomeOffBody;

  @override
  int get hashCode => (HomeOffBody).hashCode;

  @override
  String toString() => 'HomeOffBody()';
}

/// The chosen provider, [name], can't be shown: failed, removed, switched
/// off, or no longer serving its home.
final class HomeUnavailableBody extends HomeBody {
  const HomeUnavailableBody(this.name);

  /// What the chosen provider is called.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is HomeUnavailableBody && other.name == name;

  @override
  int get hashCode => Object.hash(HomeUnavailableBody, name);

  @override
  String toString() => 'HomeUnavailableBody(${redactAddresses(name)})';
}

/// The chosen provider, [name], loaded and has nothing to show.
final class HomeEmptyBody extends HomeBody {
  const HomeEmptyBody(this.name);

  /// What the chosen provider is called.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is HomeEmptyBody && other.name == name;

  @override
  int get hashCode => Object.hash(HomeEmptyBody, name);

  @override
  String toString() => 'HomeEmptyBody(${redactAddresses(name)})';
}

/// The [check] of a site the chosen provider, [name], met stands in the way of
/// its home, with nothing shown: while it loads, and once the load ended on it
/// (plan 3I, decision 23).
final class HomeCheckBody extends HomeBody {
  const HomeCheckBody(this.name, this.check);

  /// What the chosen provider is called.
  final String name;

  /// Where the check stands.
  final HomeCheck check;

  @override
  bool operator ==(Object other) =>
      other is HomeCheckBody && other.name == name && other.check == check;

  @override
  int get hashCode => Object.hash(HomeCheckBody, name, check);

  @override
  String toString() => 'HomeCheckBody(${redactAddresses(name)}, $check)';
}

/// The chosen provider, [name], failed to load with nothing shown, for
/// [reason].
final class HomeFailedBody extends HomeBody {
  const HomeFailedBody(this.name, this.reason);

  /// What the chosen provider is called.
  final String name;

  /// Why it failed.
  final FailureReason reason;

  @override
  bool operator ==(Object other) =>
      other is HomeFailedBody && other.name == name && other.reason == reason;

  @override
  int get hashCode => Object.hash(HomeFailedBody, name, reason);

  @override
  String toString() =>
      'HomeFailedBody(${redactAddresses(name)}, ${reason.name})';
}

/// The chosen provider's home, as it shows: the provider [providerId],
/// called [name], its [hero], a rail for every section of it, the hero's
/// included ([rails]), and the [status] over them, if any.
final class HomeRowsBody extends HomeBody {
  const HomeRowsBody({
    required this.providerId,
    required this.name,
    required this.hero,
    required this.rails,
    this.status,
  });

  /// The chosen provider's id in the Home-providers view.
  final String providerId;

  /// What it is called.
  final String name;

  /// The hero's section and titles ([homeHeroOf]).
  final HomeHero hero;

  /// A rail for every section, in the feed's order.
  final List<HomeRail> rails;

  /// What the header says over the rows while a fetch runs or after one
  /// failed, or null for nothing.
  final HomeStatus? status;

  @override
  bool operator ==(Object other) =>
      other is HomeRowsBody &&
      other.providerId == providerId &&
      other.name == name &&
      other.hero == hero &&
      listEquals(other.rails, rails) &&
      other.status == status;

  @override
  int get hashCode =>
      Object.hash(providerId, name, hero, Object.hashAll(rails), status);

  @override
  String toString() =>
      'HomeRowsBody(${redactAddresses(providerId)}, ${redactAddresses(name)}, '
      '$hero, $rails, status: $status)';
}

/// The hero (Ruling 3E-8): the titles of the section [sectionKey], 1 to
/// [kHomeHeroSlides] of them, in the section's order.
@immutable
final class HomeHero {
  const HomeHero({
    required this.sectionKey,
    required this.items,
    this.wide = false,
    this.fetchedAt,
  });

  /// The section's key, as the provider wrote it (R3-13).
  final String sectionKey;

  /// Its titles the hero shows.
  final List<BrowseItem> items;

  /// Whether the section's pictures are wide, and so no posters: what the page
  /// of one of its titles is told, as its row's cards tell it ([HomeRail.shape]).
  final bool wide;

  /// When Home last loaded whole ([HomeFeedShown.fetchedAt]). Then the hero is a new
  /// one, whatever its titles, so that a picture which failed with no connection is
  /// asked for again.
  final DateTime? fetchedAt;

  @override
  bool operator ==(Object other) =>
      other is HomeHero &&
      other.sectionKey == sectionKey &&
      other.wide == wide &&
      other.fetchedAt == fetchedAt &&
      listEquals(other.items, items);

  @override
  int get hashCode =>
      Object.hash(sectionKey, wide, fetchedAt, Object.hashAll(items));

  @override
  String toString() =>
      'HomeHero(${redactAddresses(sectionKey)}, ${items.length} titles'
      '${wide ? ', wide' : ''})';
}

/// A provider rail (Ruling 3E-9): the section [key]'s titles, whole, of
/// which the rail shows the first [kHomeRailMaxItems]; whether it landed
/// [live]; the [shape] of its cards; and its [generation], which moves whenever
/// the section at its index changes, or its shape (Ruling 3E-6, N2).
@immutable
final class HomeRail {
  const HomeRail({
    required this.key,
    required this.items,
    required this.live,
    required this.generation,
    this.shape = RowShape.posters,
    this.paging,
  });

  /// The section's key, as the provider wrote it.
  final String key;

  /// The section's titles, in the provider's order.
  final List<BrowseItem> items;

  /// Whether the section landed live, rather than from Home's snapshot.
  final bool live;

  /// The cards' generation at the rail's index (`NfRail.generation`).
  final int generation;

  /// The shape of its cards: posters while nothing has told it (plan 3I,
  /// decision 24).
  final RowShape shape;

  /// Where its View all goes on after the first page, as the section says it.
  final SectionPaging? paging;

  @override
  bool operator ==(Object other) =>
      other is HomeRail &&
      other.key == key &&
      listEquals(other.items, items) &&
      other.live == live &&
      other.generation == generation &&
      other.shape == shape &&
      other.paging == paging;

  @override
  int get hashCode =>
      Object.hash(key, Object.hashAll(items), live, generation, shape, paging);

  @override
  String toString() =>
      'HomeRail(${redactAddresses(key)}, ${items.length} titles'
      '${live ? ', live' : ''}, generation $generation'
      '${shape == RowShape.wide ? ', wide' : ''})';
}

/// What the header says over shown rows (Ruling 3E-6): a fetch that runs, or
/// how the last one failed, with the [host] of a check that wants a person.
@immutable
final class HomeStatus {
  const HomeStatus(this.kind, {this.host});

  /// What it says.
  final HomeStatusKind kind;

  /// The host whose check wants a person, with [HomeStatusKind.check]; else
  /// null. A host, never an address.
  final String? host;

  @override
  bool operator ==(Object other) =>
      other is HomeStatus && other.kind == kind && other.host == host;

  @override
  int get hashCode => Object.hash(kind, host);

  @override
  String toString() {
    final host = this.host;
    return 'HomeStatus(${kind.name}'
        '${host == null ? '' : ', ${redactAddresses(host)}'})';
  }
}

/// What the status over shown rows says.
enum HomeStatusKind {
  /// A fetch runs.
  loading,

  /// The device has no connection.
  offline,

  /// The last fetch timed out, failed otherwise, or was ended by something else
  /// (Ruling 3D-33(b)).
  updateFailed,

  /// A site wants a person to pass its check.
  check,
}

/// What the provider pill's picker answers (Ruling 3E-7).
@immutable
sealed class ProviderPick {
  const ProviderPick();
}

/// A provider, [provider], an entry the picker offers: a ready one alone
/// (Ruling 3D-42(a)).
final class PickedProvider extends ProviderPick {
  const PickedProvider(this.provider);

  /// The entry picked.
  final HomeProvider provider;

  @override
  bool operator ==(Object other) =>
      other is PickedProvider && other.provider == provider;

  @override
  int get hashCode => Object.hash(PickedProvider, provider);

  @override
  String toString() => 'PickedProvider($provider)';
}

/// None: Home shows no provider (R3-67).
final class PickedNothing extends ProviderPick {
  const PickedNothing();

  @override
  bool operator ==(Object other) => other is PickedNothing;

  @override
  int get hashCode => (PickedNothing).hashCode;

  @override
  String toString() => 'PickedNothing()';
}

/// Manage extensions: SkyStream's extension page (R3-7, HOME-12, HOME-18).
final class PickedManage extends ProviderPick {
  const PickedManage();

  @override
  bool operator ==(Object other) => other is PickedManage;

  @override
  int get hashCode => (PickedManage).hashCode;

  @override
  String toString() => 'PickedManage()';
}

/// What Home shows of [choice], [view], [feed] and [continueWatching]
/// (Ruling 3E-6), and of [synced] and [syncedExpected] (plan 3H, Ruling
/// 3H-12): pure. [previous] is the view made before, whose rails'
/// generations carry over by position, and [nextGeneration] the number a
/// rail that moves takes. [safeStart] is this launch's own safe-start
/// decision, which start-up settles before the first frame. [synced] is the
/// synced feed's state, and [syncedExpected] Home's synced-row hint, whether
/// Home showed the row at its last showing; their defaults, a feed signed out
/// and no hint, make 3E's view. [start] is what Home's starter makes of [view]
/// (plan 7B); its default, a starter that hasn't begun, asks at once.
///
/// **The table,** first match wins, and no row shows a pill under safe start
/// (M8): the launch's decision, known before the view has a value, or the
/// view's value (Ruling 3E-36, M3):
///
/// | Inputs | Body | Pill |
/// |---|---|---|
/// | Continue watching or [forYou] not known yet, or the feed [HomeFeedDropped] | loading | by the choice |
/// | the feed [HomeFeedOff], or safe start | off | none |
/// | nothing chosen, or None, the view no value | loading | none |
/// | nothing chosen, every provider switched off | all off | none |
/// | nothing chosen, the view empty but for others | no page | none |
/// | nothing chosen, the view empty | first run | none |
/// | nothing chosen, the starter may still choose | loading | choose |
/// | nothing chosen | select | choose |
/// | the feed [HomeFeedIdle] on None | nothing | choose |
/// | the feed [HomeFeedUnavailable], every provider switched off | all off | named |
/// | the feed [HomeFeedUnavailable] | not available, named | named |
/// | the feed [HomeFeedShown] with sections | rows | named |
/// | shown, no section, loading or failed on a site's check | the check | named |
/// | shown, no section, restoring, waiting or loading | loading | named |
/// | shown, no section, a load that was stopped | failed, as any other | named |
/// | shown, no section, loaded | empty, named | named |
/// | shown, no section, failed | failed, by its reason | named |
/// | the feed idle while the choice names a provider or None | loading | by the choice |
///
/// The last row is the feed not having followed the choice yet: between a
/// choice's change and the feed's rebuild, the feed is not known yet.
///
/// - **Continue watching not known yet** is one loading with no error: no
///   value yet, or its value carried across a rebuild, as the drop's `[]`
///   is (M5). One with an error, given with no value (N8) or held as loading
///   while Riverpod retries a failed read (Ruling 3E-29, S1), counts as no
///   rows: Home goes on without its rail, never holding its skeleton.
/// - **The pill by the choice:** a chosen provider named by the feed's name
///   for it when it has one, else by its id ([homeProviderNameOf]); None's
///   choose once the view has a value; nothing chosen's none until the view
///   says whether it is first run, then choose but at first run.
/// - **The status over rows:** a check with its host once it wants a person,
///   and while its page opens, so that Verify stays under a remote's focus;
///   else loading while a load runs and shows ([HomeLoad]), or the check one
///   ended on is still tried; offline or update failed after any other failure,
///   a check's bad end among them, and while a load shows as offline or stopped;
///   none under a quiet load, at waiting and loaded.
/// - **Continue watching's rows** are its value, or none for an error with
///   no value, under every body but loading, which has none; each with its
///   place on another device where that is the newer one
///   ([withPlacesElsewhere]).
/// - **The synced row** (plan 3H, Ruling 3H-10), under every body but
///   loading, as Continue watching's rows are: [synced]'s list less the
///   titles Continue watching shows ([syncedRowOf]) when it is
///   [SyncedShown], else none; and its slot reserved when [syncedExpected]
///   while [synced] is [SyncedNotKnown], [SyncedWaiting] or [SyncedDropped].
///   Loading has neither: the list never holds Home's skeleton, since it
///   comes from the network at an idle moment, seconds after Home shows.
/// - **"For you"** is [forYou] under every body but loading. It is kept on the
///   device, so Home waits for it as for Continue watching, null until then, and
///   its row never comes in later.
/// - **A rail's generation, by position** (I2, N2): the rail at index i keeps
///   [previous]'s generation at index i while that index holds the same key,
///   with items equal by every field of each, the same live flag and the same
///   shape. Any other change at index i, and an index [previous] lacks, takes a
///   new number: [nextGeneration], the next of one counter that the caller
///   keeps and that only grows, and never one at or below a generation
///   [previous] holds. So an index never sees again a number it had for another
///   section, as one dropped and back within a frame would (Ruling 3E-36, M2,
///   which amends Ruling 3E-6's start at 0).
HomeViewState homeViewStateOf({
  required HomeChoiceState choice,
  required AsyncValue<HomeProviders> view,
  required HomeFeedState feed,
  required AsyncValue<List<ContinueWatchingItem>> continueWatching,
  HomeViewState? previous,
  int nextGeneration = 0,
  bool safeStart = false,
  SyncedProgressState synced = const SyncedSignedOut(),
  bool syncedExpected = false,
  HomeStartState start = const HomeStartState(),
  List<ForYouTitle>? forYou = const [],
}) {
  final providers = view.value;
  // The launch's decision says it from the first frame, before the data
  // layer is ready; the view says it once it has a value (M3).
  final skipsExtensions = safeStart || (providers?.safeStart ?? false);
  HomeViewState loading() => HomeViewState(
    body: const HomeLoadingBody(),
    pill: skipsExtensions ? null : _pillByChoice(choice, providers, feed),
  );
  if (_notKnown(continueWatching) ||
      forYou == null ||
      feed is HomeFeedDropped) {
    return loading();
  }
  final rows = _rowsOf(continueWatching);
  final (watched, syncedRows) = switch (synced) {
    SyncedShown(:final items) => (
      withPlacesElsewhere(rows, items),
      syncedRowOf(items, rows),
    ),
    _ => (rows, const <SyncedItem>[]),
  };
  final reserved = syncedExpected && _awaitsList(synced);
  // A body that shows, with both rows beside it and the synced slot.
  HomeViewState shown(HomeBody body, {HomePill? pill}) => HomeViewState(
    body: body,
    pill: pill,
    continueWatching: watched,
    synced: syncedRows,
    syncedReserved: reserved,
    forYou: forYou,
  );
  if (feed is HomeFeedOff || skipsExtensions) return shown(const HomeOffBody());
  switch (choice) {
    case HomeUnchosen() || HomeShowsNothing() when providers == null:
      return const HomeViewState(body: HomeLoadingBody());
    case HomeUnchosen() when providers!.allOff:
      return shown(const HomeAllOffBody());
    case HomeUnchosen() when providers!.hasOthers:
      return shown(const HomeNoPageBody());
    case HomeUnchosen() when providers!.isEmpty:
      return shown(const HomeFirstRunBody());
    case HomeUnchosen() when start.mayChooseFrom(providers!):
      return loading();
    case HomeUnchosen():
      return shown(const HomeSelectBody(), pill: const HomePillChoose());
    case HomeShowsNothing() || HomeChosen():
      break;
  }
  switch (feed) {
    case HomeFeedIdle(nothing: true):
      return shown(const HomeNothingBody(), pill: const HomePillChoose());
    case HomeFeedUnavailable(:final name) when providers?.allOff ?? false:
      return shown(const HomeAllOffBody(), pill: HomePillNamed(name));
    case HomeFeedUnavailable(:final name):
      return shown(HomeUnavailableBody(name), pill: HomePillNamed(name));
    case HomeFeedShown(:final sections) when sections.isNotEmpty:
      return shown(
        HomeRowsBody(
          providerId: feed.providerId,
          name: feed.name,
          hero: homeHeroOf(sections, fetchedAt: feed.fetchedAt)!,
          rails: _railsOf(sections, previous, nextGeneration),
          status: _statusOf(feed),
        ),
        pill: HomePillNamed(feed.name),
      );
    case HomeFeedShown(:final name, check: final check?):
      return shown(HomeCheckBody(name, check), pill: HomePillNamed(name));
    case HomeFeedShown(:final name, :final phase):
      return switch (phase) {
        // Something else ended its calls and nothing will resume them
        // ([HomeLoad.stopped]): a skeleton would stay for good.
        HomeFeedPhase.loading when feed.load == HomeLoad.stopped => shown(
          HomeFailedBody(name, FailureReason.other),
          pill: HomePillNamed(name),
        ),
        HomeFeedPhase.restoring ||
        HomeFeedPhase.waiting ||
        HomeFeedPhase.loading => HomeViewState(
          body: const HomeLoadingBody(),
          pill: HomePillNamed(name),
        ),
        HomeFeedPhase.loaded => shown(
          HomeEmptyBody(name),
          pill: HomePillNamed(name),
        ),
        HomeFeedPhase.failed => shown(
          HomeFailedBody(name, feed.failure ?? FailureReason.other),
          pill: HomePillNamed(name),
        ),
      };
    case HomeFeedIdle() || HomeFeedOff() || HomeFeedDropped():
      // The feed idle while the choice names a provider or None: it has not
      // followed the choice yet. Off and dropped were taken above.
      return loading();
  }
}

/// The synced row's titles of [items], the synced feed's list: those
/// [continueWatching] doesn't show, in order (plan 3H, Ruling 3H-10). Pure.
///
/// A title is left out when a row of Continue watching matches it by any of:
/// - the row's history key (`titleUrl`) equal to the item's,
///   `titleKeyOf(item.target)`, the key the player writes the title's row
///   under;
/// - the row's `tmdbId` equal to the target's id, with its kind: a
///   `contentType` of `movie` for a film, `series` or `anime` for a series,
///   so a film and a series of one id are two titles;
/// - the row's `imdbId`, when not blank, equal to the item's.
///
/// Titles are never matched by name: two titles of one name are two.
///
/// Left out too is what was only looked into there, or is finished: as in
/// Continue watching, that is before [kMinResumeFraction] of it, and from
/// [kCompletedFraction] on.
List<SyncedItem> syncedRowOf(
  List<SyncedItem> items,
  List<ContinueWatchingItem> continueWatching,
) => List.unmodifiable([
  for (final item in items)
    if (item.progress >= kMinResumeFraction &&
        item.progress < kCompletedFraction &&
        !continueWatching.any((watched) => _sameTitle(watched, item)))
      item,
]);

/// [continueWatching], each of its rows with the place of [items] that is newer
/// than its own, for the same film or the same episode (plan 6E, Ruling
/// 6E-R19). Pure: it is for the eye, and nothing is written.
///
/// It is where a press on the card goes on, so it goes by the player's rule
/// (`resolveResumePoint`): a row without a place counts as none, however new it
/// is, and what is before [kMinResumeFraction] of a title is no place.
List<ContinueWatchingItem> withPlacesElsewhere(
  List<ContinueWatchingItem> continueWatching,
  List<SyncedItem> items,
) => List.unmodifiable([
  for (final watched in continueWatching)
    switch (items
        .where((item) => _sameTitle(watched, item) && _isNewer(item, watched))
        .firstOrNull) {
      null => watched,
      final item => watched.withElsewhere(item.progress),
    },
]);

/// Whether [item]'s place is that of [watched]'s own film or episode, and newer.
bool _isNewer(SyncedItem item, ContinueWatchingItem watched) {
  final row = watched.row;
  if (item.progress < kMinResumeFraction || isLiveRow(row)) return false;
  if (isEpisodicRow(row) &&
      (row.episode == null ||
          row.season != item.season ||
          row.episode != item.episode)) {
    return false;
  }
  return row.positionMs <= 0 ||
      row.updatedAtMs < item.pausedAt.millisecondsSinceEpoch;
}

/// Whether [watched], a row of Continue watching, is [item]'s title, by
/// [syncedRowOf]'s three matches.
bool _sameTitle(ContinueWatchingItem watched, SyncedItem item) {
  final row = watched.row;
  final target = item.target;
  final key = titleKeyOf(target);
  if (key != null && row.titleUrl == key) return true;
  if (row.tmdbId == target.id && _tmdbKindOf(row.contentType) == target.kind) {
    return true;
  }
  final imdbId = row.imdbId;
  return imdbId != null && imdbId.trim().isNotEmpty && imdbId == item.imdbId;
}

/// The TMDB kind a history row's [contentType] names: a film for `movie`, a
/// series for `series` or `anime`; none for anything else, such as a
/// livestream's.
TmdbKind? _tmdbKindOf(String contentType) => switch (contentType) {
  'movie' => TmdbKind.movie,
  'series' || 'anime' => TmdbKind.tv,
  _ => null,
};

/// Whether [synced] has yet to land a list: not known, waiting, or dropped,
/// where the synced row's slot waits for one (Ruling 3H-10).
bool _awaitsList(SyncedProgressState synced) => switch (synced) {
  SyncedNotKnown() || SyncedWaiting() || SyncedDropped() => true,
  SyncedSignedOut() || SyncedShown() || SyncedFailed() => false,
};

/// Whether [continueWatching] is not known yet: loading with no error, with
/// no value yet or one carried across a rebuild (M5). One with an error,
/// loading or not, is known: no rows (N8; Ruling 3E-29, S1).
bool _notKnown(AsyncValue<List<ContinueWatchingItem>> continueWatching) =>
    !continueWatching.hasError &&
    (continueWatching.isLoading || !continueWatching.hasValue);

/// Continue watching's rows: its value, or none for an error with no value.
List<ContinueWatchingItem> _rowsOf(
  AsyncValue<List<ContinueWatchingItem>> continueWatching,
) => continueWatching.value ?? const [];

/// The pill while Home is loading, by [choice]: a chosen provider named by
/// [feed]'s name for it when it has one, else by its id; None's choose once
/// the view has a value ([providers] not null); nothing chosen's none until
/// the view says whether it is first run, then choose but at first run.
HomePill? _pillByChoice(
  HomeChoiceState choice,
  HomeProviders? providers,
  HomeFeedState feed,
) => switch (choice) {
  HomeChosen(:final providerId) => HomePillNamed(
    _feedNameOf(feed, providerId) ?? homeProviderNameOf(providerId),
  ),
  HomeShowsNothing() => providers == null ? null : const HomePillChoose(),
  HomeUnchosen() =>
    providers == null || providers.isEmpty ? null : const HomePillChoose(),
};

/// The name [feed] holds for the provider [providerId], or null when it
/// holds none, or holds another provider's.
String? _feedNameOf(HomeFeedState feed, String providerId) => switch (feed) {
  HomeFeedShown(providerId: final id, :final name) when id == providerId =>
    name,
  HomeFeedUnavailable(providerId: final id, :final name)
      when id == providerId =>
    name,
  _ => null,
};

/// Whether [check] waits on a person: it wants one, or its page opens for one.
bool _waitsOnPerson(HomeCheck? check) =>
    check != null &&
    (check.state.wantsPerson || check.state == HostCheckState.opening);

/// The status over [feed]'s rows: a check with its host while it waits on a
/// person; as a load that runs shows ([HomeLoad]), none under a quiet one;
/// loading while the check one ended on is still tried; after another failure,
/// offline or update failed; none at waiting and loaded.
HomeStatus? _statusOf(HomeFeedShown feed) => switch (feed.phase) {
  HomeFeedPhase.loading || HomeFeedPhase.failed
      when _waitsOnPerson(feed.check) =>
    HomeStatus(HomeStatusKind.check, host: feed.check!.host),
  HomeFeedPhase.loading => switch (feed.load) {
    HomeLoad.quiet => null,
    HomeLoad.shown => const HomeStatus(HomeStatusKind.loading),
    HomeLoad.offline => const HomeStatus(HomeStatusKind.offline),
    HomeLoad.stopped => const HomeStatus(HomeStatusKind.updateFailed),
  },
  HomeFeedPhase.failed when feed.check?.state == HostCheckState.checking =>
    const HomeStatus(HomeStatusKind.loading),
  HomeFeedPhase.failed => HomeStatus(
    feed.failure == FailureReason.offline
        ? HomeStatusKind.offline
        : HomeStatusKind.updateFailed,
  ),
  HomeFeedPhase.restoring ||
  HomeFeedPhase.waiting ||
  HomeFeedPhase.loaded => null,
};

/// A rail for each of [sections], in order, its generation by position
/// against [previous]'s rails (I2, N2), a rail that moves taking
/// [nextGeneration], or one above every generation [previous] holds when
/// that is more (Ruling 3E-36, M2).
List<HomeRail> _railsOf(
  List<HomeSection> sections,
  HomeViewState? previous,
  int nextGeneration,
) {
  final before = switch (previous?.body) {
    HomeRowsBody(:final rails) => rails,
    _ => const <HomeRail>[],
  };
  var fresh = nextGeneration;
  for (final rail in before) {
    if (rail.generation >= fresh) fresh = rail.generation + 1;
  }
  return List.unmodifiable([
    for (final (index, section) in sections.indexed)
      HomeRail(
        key: section.key,
        items: section.items,
        live: section.live,
        generation: _generationAt(index, section, before, fresh),
        shape: _shapeOf(section),
        paging: section.paging,
      ),
  ]);
}

/// The shape of [section]'s cards: posters while nothing has told it.
RowShape _shapeOf(HomeSection section) => section.shape ?? RowShape.posters;

/// The generation of the rail of [section] at [index], against [before], the
/// rails of the view made before: theirs at [index] while it holds the same
/// key, items, live flag and shape; else [fresh], a number no rail had, as for
/// an index they lack.
int _generationAt(
  int index,
  HomeSection section,
  List<HomeRail> before,
  int fresh,
) {
  if (index >= before.length) return fresh;
  final old = before[index];
  final same =
      old.key == section.key &&
      old.live == section.live &&
      old.shape == _shapeOf(section) &&
      listEquals(old.items, section.items);
  return same ? old.generation : fresh;
}

/// The hero of a home of [sections] (Ruling 3E-8): the section whose key,
/// trimmed, equals "trending" ignoring case, else the first; its first
/// [kHomeHeroSlides] titles with a backdrop that isn't blank, in order; when it
/// has none, as most providers' rows, its first with a poster, which stands in
/// for it (`NfHeroSlide.posterUrl`), and else its first. Null for no section. Its
/// section key is the section's key as the provider wrote it (R3-13). [fetchedAt] is
/// when the home was last loaded whole.
HomeHero? homeHeroOf(List<HomeSection> sections, {DateTime? fetchedAt}) {
  if (sections.isEmpty) return null;
  final section = sections.firstWhere(
    (section) => section.key.trim().toLowerCase() == 'trending',
    orElse: () => sections.first,
  );
  Iterable<BrowseItem> having(String? Function(BrowseItem) picture) =>
      section.items.where((item) => picture(item)?.trim().isNotEmpty ?? false);
  final items = [
    having((item) => item.backdropUrl),
    having((item) => item.posterUrl),
    section.items,
  ].firstWhere((items) => items.isNotEmpty, orElse: () => const []);
  return HomeHero(
    sectionKey: section.key,
    items: List.unmodifiable(items.take(kHomeHeroSlides)),
    wide: _shapeOf(section) == RowShape.wide,
    fetchedAt: fetchedAt,
  );
}
