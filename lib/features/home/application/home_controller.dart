/// Home's controller (plan 3E, Ruling 3E-7): Home's view state, made of what
/// Home's choice, the Home-providers view, the feed and Continue watching
/// say, and the synced feed with Home's synced-row hint (plan 3H, Ruling
/// 3H-12), and what a person does on Home.
library;

import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        ForYouGrid,
        ProviderSectionGrid,
        SettingsPage,
        sectionNameOf;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/provider_section_seeds.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState, searchableProvidersProvider;
import 'package:skystream/common/for_you/for_you.dart' show forYouProvider;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_starter.dart'
    show HomeStartState, homeStartProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/network_wait.dart' show NetworkWait;
import 'package:skystream/common/search/search_choice.dart' show ChosenProvider;
import 'package:skystream/common/search/search_handover.dart' show searchOnly;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedDropped,
        SyncedFailed,
        SyncedNotKnown,
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        SyncedWaiting,
        syncedProgressFeedProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/home/application/home_synced_hint.dart'
    show homeSyncedRowHintProvider;
import 'package:skystream/features/home/application/home_view_state.dart';

part 'home_controller.g.dart';

/// Home's state, and what a person does there (plan 3E, Ruling 3E-7).
///
/// ## What it hears
///
/// It listens, with `fireImmediately`, to Home's choice, the Home-providers
/// view, what Home's starter makes of it (plan 7B), the feed, Continue watching
/// and the synced feed (plan 3H), and keeps each last value; its state is [homeViewStateOf] of them, with the last
/// view it made that held rails as `previous`, so a rail's generation goes on
/// from the rails a screen may still hold (Ruling 3E-6, N2). A rail that
/// moves takes the next number of one counter, which only grows, so an index
/// never sees a number again (Ruling 3E-36, M2). It watches nothing, and
/// never reads its own state, which would flush what it listens to. A value
/// heard during [build] is only kept, as the Search tab's controller keeps
/// one (plan 2J), and [build] makes the view of them.
///
/// It hears "For you" as the feeds, and as its only listener: while it listens
/// the list is reckoned anew when that is due, and what was reckoned shows once
/// this Home has gone (`ForYou.homeGone`).
///
/// Its listen is the synced feed's only one: the feed takes an active
/// listener for Home showing (Ruling 3H-6), so nothing else listens to it or
/// watches it, and the controller keeps no listener off Home and no
/// keep-alive link. A remove reads the feed's notifier for a moment, which
/// the feed ignores.
///
/// It reads Home's synced-row hint as each view is made (`ref.read`, never a
/// watch), so a note made since its build counts, as after a drop under a
/// covering page (M17); and it notes the hint as the row settles, in a
/// microtask, a change alone: true once a list shows with rows, false once
/// the feed is signed out or a list shows none after Continue watching's
/// titles. A failure, a waiting or dropped feed, one not known yet, and a
/// loading Home note nothing (Ruling 3H-10).
///
/// It reads this launch's safe-start decision once, at its build
/// (`safeStartDecisionProvider`, which start-up settles before the first
/// frame), so that under safe start no pill shows from the first frame,
/// before the view has a value (Ruling 3E-36, M3).
///
/// A value heard after [build] is shown once the microtasks queued then have
/// run, the values of one turn in one view. A listener may be told during a
/// frame's build, where no provider may change its state: a covered Home
/// coming back after its feed dropped builds the feed again as its screen's
/// watch resumes with the route's tickers, and the feed tells its listeners
/// then. A microtask never runs inside a build.
///
/// A failed history read is logged once by its type, with no address, as it
/// fails and until Continue watching gives rows again (N8): Riverpod tries it
/// again ten times meanwhile, and Home goes on without the rail.
///
/// ## Its life
///
/// Auto-dispose: Home's unmount ends it. A page covering Home pauses it, as
/// Flutter builds the covered route with its tickers off and its screen's
/// watch pauses, so its own listens go inactive: the feed's `onCancel` cuts
/// its fetch (Ruling 3D-16), and the synced feed's cuts its sync (Ruling
/// 3H-6). It is still told of both meanwhile, a drop at a critical warning
/// among it, which reads as not known yet, and it reads nothing of either
/// while Home is hidden. Home's return decides a microtask on, in each feed
/// (Ruling 3D-37(a)).
///
/// While Home says that the device is offline, with nothing to show or over its
/// titles, it waits for the network ([NetworkWait]) and loads again by itself,
/// as its Retry does.
///
/// ## Its actions
///
/// Each reads its providers at the call, a person's press on a shown Home. A
/// synced card opens through [open], with no auto-play (Ruling 3H-8), and is
/// removed from Trakt through [removeSynced].
@riverpod
class HomeController extends _$HomeController {
  /// Home's choice, as last heard.
  HomeChoiceState _choice = const HomeUnchosen();

  /// The Home-providers view, as last heard.
  AsyncValue<HomeProviders> _view = const AsyncLoading();

  /// What Home's starter makes of the view, as last heard.
  HomeStartState _start = const HomeStartState();

  /// The feed, as last heard.
  HomeFeedState _feed = const HomeFeedIdle();

  /// Continue watching, as last heard.
  AsyncValue<List<ContinueWatchingItem>> _history = const AsyncLoading();

  /// The synced feed, as last heard (plan 3H).
  SyncedProgressState _synced = const SyncedNotKnown();

  /// What the profile is suggested, as last heard: null while nobody knows.
  List<ForYouTitle>? _forYou;

  /// The last view made that held rails: the generations go on from its
  /// rails. A view with none between two that hold them, a skeleton or a
  /// state, may never be drawn, and a screen's rails keep their elements
  /// across it, so the numbering never starts again at 0 over an element
  /// that holds another section's cards.
  HomeViewState? _railed;

  /// The number the next rail that moves takes: one above every generation
  /// a view of this controller has given, so it only grows (Ruling 3E-36,
  /// M2).
  int _nextGeneration = 0;

  /// Whether this launch leaves extensions out, as start-up decided it.
  bool _safeStart = false;

  /// Loads Home again once the network is back, while Home says that there is
  /// none.
  late NetworkWait _network;

  /// Whether a showing of what was heard is due, in a microtask.
  bool _due = false;

  /// Whether Continue watching held an error as last heard: its failure is
  /// logged once, as it begins.
  bool _historyFailing = false;

  @override
  HomeViewState build() {
    _safeStart = ref.read(safeStartDecisionProvider).skipExtensions;
    _network = NetworkWait(ref, onBack: retry);
    var building = true;
    void heard() {
      if (!building) _showSoon();
    }

    ref
      ..listen<HomeChoiceState>(homeChoiceProvider, (_, next) {
        _choice = next;
        heard();
      }, fireImmediately: true)
      ..listen<AsyncValue<HomeProviders>>(homeProvidersProvider, (_, next) {
        _view = next;
        heard();
      }, fireImmediately: true)
      ..listen<HomeStartState>(homeStartProvider, (_, next) {
        _start = next;
        heard();
      }, fireImmediately: true)
      ..listen<HomeFeedState>(homeFeedProvider, (_, next) {
        _feed = next;
        heard();
      }, fireImmediately: true)
      ..listen<AsyncValue<List<ContinueWatchingItem>>>(
        continueWatchingProvider,
        (_, next) {
          _heardHistory(next);
          heard();
        },
        fireImmediately: true,
      )
      ..listen<SyncedProgressState>(syncedProgressFeedProvider, (_, next) {
        _synced = next;
        heard();
      }, fireImmediately: true)
      ..listen<List<ForYouTitle>?>(forYouProvider, (_, next) {
        _forYou = next;
        heard();
      }, fireImmediately: true);
    final forYou = ref.read(forYouProvider.notifier);
    ref.onDispose(() => scheduleMicrotask(forYou.homeGone));
    building = false;
    return _made();
  }

  /// The feed's Retry: its `retry()`, a new load at `onScreen`.
  void retry() => ref.read(homeFeedProvider.notifier).retry();

  /// Asks the chosen provider for Home again: the Refresh button's press and a
  /// pull, one action (plan 3S, decision 14), the feed's `refresh`. Its future
  /// ends as the refresh does, and never fails. Continue watching and the synced
  /// row follow their own rules.
  Future<void> refresh() => ref.read(homeFeedProvider.notifier).refresh();

  /// The title of [rail] whose poster has yet to tell the shape of its cards,
  /// or null when there is nothing to ask: the feed's word at the call, since a
  /// shape told that leaves the rail as it is changes no state (plan 3I,
  /// decision 24).
  BrowseItem? toJudge(HomeRail rail) =>
      ref.read(homeFeedProvider.notifier).toJudge(rail.key);

  /// The poster at [picture] told the [shape] of [rail]'s cards.
  void judged(
    HomeRail rail, {
    required String picture,
    required RowShape shape,
  }) => ref
      .read(homeFeedProvider.notifier)
      .judged(rail.key, picture: picture, shape: shape);

  /// What the provider pill's picker answered, [pick]:
  /// - a provider, chosen, when it is ready: the picker offers ready entries
  ///   alone, and the choice refuses any other at the call (Ruling 3D-42(a)),
  ///   so another chooses nothing, never throwing at a person's press;
  /// - None, chosen;
  /// - Manage extensions, SkyStream's extension page (R3-7, HOME-12,
  ///   HOME-18).
  Future<void> pick(ProviderPick pick) async {
    switch (pick) {
      case PickedProvider(:final provider):
        if (provider.state != SearchableState.ready) return;
        await ref.read(homeChoiceProvider.notifier).choose(provider);
      case PickedNothing():
        await ref.read(homeChoiceProvider.notifier).chooseNothing();
      case PickedManage():
        ref.read(appNavigatorProvider).openSettings(SettingsPage.skystream);
    }
  }

  /// Shows [host]'s check to the person, who is waiting, and says whether it
  /// cleared (`HostChecks.verify`). A cleared check loads the feed again, by
  /// the feed's own handling (Ruling 3D-16). It isn't shown once they have left
  /// Home, or a page covers it.
  Future<bool> verify(String host) => ref
      .read(hostChecksProvider)
      .verify(host, stillWanted: () => ref.mounted && !ref.isPaused);

  /// Opens [seed]'s title page, which starts with what its card showed (plan
  /// 4A, contract 4), asked to play as it opens with [autoPlay], as the hero's
  /// Play does (R3-6).
  Future<void> open(TitleSeed seed, {bool autoPlay = false}) {
    ref.read(titleSeedsProvider).put(seed);
    return ref
        .read(appNavigatorProvider)
        .openTitle(seed.item.target, autoPlay: autoPlay);
  }

  /// Opens [rail]'s View all (Ruling 3E-16): the grid of the shown
  /// provider's section, `ProviderSectionGrid(provider, key, name: key)`,
  /// the key the rail's with every leading U+FEFF taken off, as a location
  /// drops one (M6), by the rule Home's sources share ([sectionNameOf];
  /// Ruling 3E-36, M4), so the page's target, restored or not, and the seed's
  /// are equal. The rail's items, its shape and where it goes on are put in the
  /// seeds under that target first, for the grid's page 0, its cards (plan 3I,
  /// decision 24) and the pages after it.
  /// Nothing opens while no view held rails.
  Future<void> openSection(HomeRail rail) {
    final rows = _railed?.body;
    if (rows is! HomeRowsBody) return Future<void>.value();
    final section = sectionNameOf(rail.key);
    final target = ProviderSectionGrid(rows.providerId, section, name: section);
    ref
        .read(providerSectionSeedsProvider)
        .put(target, rail.items, shape: rail.shape, paging: rail.paging);
    return ref.read(appNavigatorProvider).openGrid(target);
  }

  /// Opens the page of all that the profile is suggested.
  Future<void> openForYou() =>
      ref.read(appNavigatorProvider).openGrid(const ForYouGrid());

  /// Removes [item]'s title from the history, its episodes with it (R3-30).
  Future<void> removeFromHistory(ContinueWatchingItem item) =>
      ref.read(historyStoreProvider).remove(item.row.titleUrl);

  /// Clears the history: Continue watching's Clear all (R3-30).
  Future<void> clearHistory() => ref.read(historyStoreProvider).clear();

  /// Removes [item]'s title from the person's Trakt account, every paused
  /// entry of it: the synced feed's `remove`, answering what it answers,
  /// whether Trakt removed it (plan 3H, Ruling 3H-7). The card's confirm asks
  /// first (Ruling 3H-11).
  Future<bool> removeSynced(SyncedItem item) =>
      ref.read(syncedProgressFeedProvider.notifier).remove(item);

  /// Goes to the extensions in Settings (HOME-25).
  void openExtensions() =>
      ref.read(appNavigatorProvider).openSettings(SettingsPage.extensions);

  /// Goes to where a provider that Home could show is switched on again, once
  /// they are all off: its system's own page where only one has any.
  void openSwitches() => ref
      .read(appNavigatorProvider)
      .openSettings(
        ref
                .read(searchableProvidersProvider)
                .value
                ?.switchesPage(kHomeSystems) ??
            SettingsPage.extensions,
      );

  /// Goes to the form that adds a repository, on SkyStream's page in Settings
  /// (HOME-24, R3-7).
  void addRepository() =>
      ref.read(appNavigatorProvider).openSettings(SettingsPage.addRepository);

  /// Goes to Search for a new search of the chosen provider and of no other, by the
  /// [name] that Home's pill has: the press of the sign before it ([searchOnly]). A
  /// provider that still loads is searched once it is there.
  void searchProvider(String name) {
    final choice = _choice;
    if (choice is! HomeChosen) return;
    final id = choice.providerId;
    final origin = homeProviderOriginOf(id);
    if (origin == null) return;
    searchOnly(
      ref,
      ChosenProvider(
        id: id,
        plugin: origin.plugin,
        provider: origin.provider,
        name: name,
      ),
    );
  }

  /// Goes to Explore (SET-12).
  void exploreTitles() =>
      ref.read(appNavigatorProvider).goTab(AppDestination.explore);

  /// Keeps [next], Continue watching as heard, and logs its failure once, by
  /// its type, with no address, as it begins (N8).
  void _heardHistory(AsyncValue<List<ContinueWatchingItem>> next) {
    _history = next;
    final failing = next.hasError;
    if (failing && !_historyFailing) {
      talker.warning(
        'Home: Continue watching could not read the history '
        '(${next.error.runtimeType}); Home goes on without it',
      );
    }
    _historyFailing = failing;
  }

  /// Shows what was heard once the microtasks queued now have run: one view
  /// of the values of this turn, never inside a frame's build.
  void _showSoon() {
    if (_due) return;
    _due = true;
    scheduleMicrotask(() {
      _due = false;
      if (ref.mounted) state = _made();
    });
  }

  /// The view of the values heard last, its rails' generations going on from
  /// the last view that held rails, a rail that moves taking the counter's
  /// next number, and the synced slot reserved by the hint as it stands now
  /// (M17). The hint is then noted as the row settles ([_noteSoon]).
  HomeViewState _made() {
    final made = homeViewStateOf(
      choice: _choice,
      view: _view,
      feed: _feed,
      continueWatching: _history,
      previous: _railed,
      nextGeneration: _nextGeneration,
      safeStart: _safeStart,
      synced: _synced,
      syncedExpected: ref.read(homeSyncedRowHintProvider),
      start: _start,
      forYou: _forYou,
    );
    if (made.body case HomeRowsBody(:final rails)) {
      _railed = made;
      for (final rail in rails) {
        if (rail.generation >= _nextGeneration) {
          _nextGeneration = rail.generation + 1;
        }
      }
    }
    _noteSoon(made);
    _network.says(offline: made.body.isOffline);
    return made;
  }

  /// Notes Home's synced-row hint as [made] settles the row (Ruling 3H-10),
  /// once the microtasks queued now have run, never inside a build, where no
  /// provider may change another: true once a list shows with rows, false
  /// once the feed is signed out or a list shows none after Continue
  /// watching's titles. A failure, a waiting or dropped feed, one not known
  /// yet, and a loading Home note nothing. The hint is read as the microtask
  /// runs, and only a change is noted.
  void _noteSoon(HomeViewState made) {
    if (made.body is HomeLoadingBody) return;
    final bool shown;
    switch (_synced) {
      case SyncedShown():
        shown = made.synced.isNotEmpty;
      case SyncedSignedOut():
        shown = false;
      case SyncedNotKnown() ||
          SyncedWaiting() ||
          SyncedDropped() ||
          SyncedFailed():
        return;
    }
    scheduleMicrotask(() {
      if (!ref.mounted || ref.read(homeSyncedRowHintProvider) == shown) return;
      unawaited(ref.read(homeSyncedRowHintProvider.notifier).note(shown));
    });
  }
}
