/// Home's feed (plan 3D, Rulings 3D-14 and 3D-15): what Home shows of the
/// chosen provider's home, its snapshot first and then live, in states told
/// apart by type. [HomeSection] is one section of it, as Home's sources give
/// it (`home_sources.dart`).
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart'
    show immutable, listEquals, setEquals, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbTitle,
        redactAddresses;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionPluginStore,
        HomeSnapshot,
        HomeSnapshotItem,
        HomeSnapshotSection,
        HomeSnapshotStore,
        PrefKeys,
        Preferences,
        ProfilePreferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCancelled,
        ExtensionFailure,
        ExtensionNeedsPerson,
        kHomeFeedMaxItems,
        kHomeFeedMaxSections;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        dataReadyProvider,
        extensionPluginStoreProvider,
        homeSnapshotStoreProvider,
        preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show
        HostCheck,
        HostCheckState,
        HostChecks,
        checkSourceOfProvider,
        hostChecksProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;
import 'package:skystream/common/home/home_check.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart'
    show HomeAnswer, HomeSources, homeSourcesProvider;
import 'package:skystream/common/home/section_paging.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/lifecycle/pressure_drop.dart'
    show PressureDrop, PressureDropHolder;
import 'package:skystream/common/net/offline_probe.dart';

part 'home_feed.g.dart';

/// One section of a provider's home: its key and its titles, in the
/// provider's order, and the shape of its cards.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its titles one
/// by one. Its [toString] holds its key, any address in it cut to its host,
/// its count, its shape and whether it is live: no title and no address.
@immutable
final class HomeSection {
  const HomeSection(
    this.key,
    this.items, {
    this.live = false,
    this.shape,
    this.judgedBy,
    this.paging,
  });

  /// The section's key: its name, as the provider's home names it, and never
  /// another section's of the same home. A section's own grid is matched by
  /// it.
  final String key;

  /// Its titles, in the provider's order. As Home's sources give them: 40 at
  /// most, each with an address.
  final List<BrowseItem> items;

  /// Whether the provider gave it live, as Home's sources give every section,
  /// rather than it being shown from what Home stored.
  final bool live;

  /// The shape of its cards, or null while nothing has told it (plan 3I,
  /// decision 24): its source, or the picture at [judgedBy].
  final RowShape? shape;

  /// The address of the picture that [shape] holds for: [shapeTitleOf]'s poster
  /// when it was told. Null when there was none, and for a shape of before,
  /// which a new first picture has yet to confirm.
  final String? judgedBy;

  /// Where its View all goes on after its first page, or null where nobody has
  /// said: a SkyStream home has no pages, and a stored row doesn't know.
  final SectionPaging? paging;

  /// The title whose poster has yet to tell this section's shape, or null when
  /// there is nothing to ask: it has told, or no title has one.
  BrowseItem? get toJudge => switch (shapeTitleOf(items)) {
    final title? when title.posterUrl != judgedBy => title,
    _ => null,
  };

  /// This section in [shape], as the picture at [judgedBy] tells it.
  HomeSection _shaped(RowShape? shape, String? judgedBy) => HomeSection(
    key,
    items,
    live: live,
    shape: shape,
    judgedBy: judgedBy,
    paging: paging,
  );

  @override
  bool operator ==(Object other) =>
      other is HomeSection &&
      other.key == key &&
      listEquals(other.items, items) &&
      other.live == live &&
      other.shape == shape &&
      other.judgedBy == judgedBy &&
      other.paging == paging;

  @override
  int get hashCode =>
      Object.hash(key, Object.hashAll(items), live, shape, judgedBy, paging);

  @override
  String toString() =>
      'HomeSection(${redactAddresses(key)}, ${items.length} titles'
      '${live ? ', live' : ''}${shape == null ? '' : ', ${shape!.name}'})';
}

/// Where a shown feed stands (Ruling 3D-14).
enum HomeFeedPhase {
  /// Before the snapshot has been read: from the choice until the data layer
  /// is ready and its snapshot read has ended.
  restoring,

  /// The snapshot, if any, shows; the chosen provider is not ready yet, or
  /// Home was hidden when it became ready, so nothing is asked: Home's return
  /// loads (Ruling 3D-16).
  waiting,

  /// A load runs: the first after the snapshot, a Retry's, or a cut one's
  /// resumed.
  loading,

  /// The last fetch ended with its sections shown, or with nothing to show.
  loaded,

  /// The last load ended with no section landed, and the device has no
  /// connection, a call failed, or a site's check is in the way:
  /// [HomeFeedShown.failure] says why, and what showed stays.
  failed,
}

/// How a load shows over the titles Home has already
/// ([HomeFeedShown.load]).
enum HomeLoad {
  /// As a load that runs.
  shown,

  /// Not yet: it began by itself, and most are over before a word of it could
  /// be read. It shows once it has run for [kHomeQuietLoad].
  quiet,

  /// As a device with no connection: it said so as the load began. The load
  /// runs on, since what it asks may be in the house, and shows once a title
  /// lands.
  offline,

  /// As a load that failed: something else ended its calls, and nothing asks
  /// again by itself (Ruling 3D-33(b)).
  stopped,
}

/// What Home's feed holds (Ruling 3D-14): told apart by type (R3-71).
///
/// Hand-written values (Ruling 2J-11): equal by kind and every field. Each
/// [toString] holds ids, names, keys, counts and a host, any address cut to
/// its host.
@immutable
sealed class HomeFeedState {
  const HomeFeedState();
}

/// No provider is chosen ([nothing] false), or the person chose None
/// ([nothing] true): nothing shows, and nothing is read or asked.
final class HomeFeedIdle extends HomeFeedState {
  const HomeFeedIdle({this.nothing = false});

  /// Whether the person chose None, rather than nothing being chosen yet.
  final bool nothing;

  @override
  bool operator ==(Object other) =>
      other is HomeFeedIdle && other.nothing == nothing;

  @override
  int get hashCode => Object.hash(HomeFeedIdle, nothing);

  @override
  String toString() => 'HomeFeedIdle(${nothing ? 'nothing' : ''})';
}

/// This launch leaves extensions out (safe start): the feed is off.
final class HomeFeedOff extends HomeFeedState {
  const HomeFeedOff();

  @override
  bool operator ==(Object other) => other is HomeFeedOff;

  @override
  int get hashCode => (HomeFeedOff).hashCode;

  @override
  String toString() => 'HomeFeedOff()';
}

/// The chosen provider [providerId] cannot be shown: it failed, was removed
/// or switched off, or no longer serves its home. [name] names it (Ruling
/// 3D-9); its snapshot is not shown.
final class HomeFeedUnavailable extends HomeFeedState {
  const HomeFeedUnavailable({required this.providerId, required this.name});

  /// The chosen provider's id in the Home-providers view.
  final String providerId;

  /// What it is called.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is HomeFeedUnavailable &&
      other.providerId == providerId &&
      other.name == name;

  @override
  int get hashCode => Object.hash(HomeFeedUnavailable, providerId, name);

  @override
  String toString() =>
      'HomeFeedUnavailable(${redactAddresses(providerId)}, '
      '${redactAddresses(name)})';
}

/// The chosen provider [providerId]'s home, as it shows: [sections], from its
/// snapshot and its live answers, at [phase].
final class HomeFeedShown extends HomeFeedState {
  const HomeFeedShown({
    required this.providerId,
    required this.name,
    this.provider,
    this.sections = const [],
    required this.phase,
    this.load = HomeLoad.shown,
    this.failure,
    this.check,
    this.fetchedAt,
  });

  /// The chosen provider's id in the Home-providers view.
  final String providerId;

  /// What it is called: its entry's name once the view lists it ready, else
  /// the stored name, else a name made from its id.
  final String name;

  /// Its entry in the Home-providers view while the view resolves it ready;
  /// null before then, and while its plugin is loading again.
  final HomeProvider? provider;

  /// What shows, 24 sections at most, each of 40 titles at most: those of
  /// the snapshot (not live) and those that landed live, each in its place
  /// (Ruling 3D-15).
  final List<HomeSection> sections;

  /// Where it stands.
  final HomeFeedPhase phase;

  /// How the load shows, at [HomeFeedPhase.loading]; else [HomeLoad.shown].
  final HomeLoad load;

  /// Why the last load failed, at [HomeFeedPhase.failed]; else null.
  final FailureReason? failure;

  /// The check of a site its provider met that stands in the way, or null (plan
  /// 3I, decision 23):
  /// - at [HomeFeedPhase.loading], the newest one met since the load began that
  ///   hasn't cleared, from [kHomeCheckAfter] after it began;
  /// - at [HomeFeedPhase.failed], the one the load ended on: with
  ///   [FailureReason.needsCheck] while it may still clear ([HomeCheck.open]),
  ///   with the failure's own reason once it ended badly.
  final HomeCheck? check;

  /// When the last fetch that ended with its sections, or with nothing to
  /// show, ended; null before one has.
  final DateTime? fetchedAt;

  @override
  bool operator ==(Object other) =>
      other is HomeFeedShown &&
      other.providerId == providerId &&
      other.name == name &&
      other.provider == provider &&
      listEquals(other.sections, sections) &&
      other.phase == phase &&
      other.load == load &&
      other.failure == failure &&
      other.check == check &&
      other.fetchedAt == fetchedAt;

  @override
  int get hashCode => Object.hash(
    providerId,
    name,
    provider,
    Object.hashAll(sections),
    phase,
    load,
    failure,
    check,
    fetchedAt,
  );

  @override
  String toString() {
    final shown = [
      for (final section in sections)
        '${redactAddresses(section.key)} (${section.items.length}'
            '${section.live ? ', live' : ''})',
    ];
    return 'HomeFeedShown(${redactAddresses(providerId)}, '
        '${redactAddresses(name)}, ${phase.name}, [${shown.join(', ')}]'
        '${provider == null ? '' : ', ready'}'
        '${load == HomeLoad.shown ? '' : ', ${load.name}'}'
        '${failure == null ? '' : ', ${failure!.name}'}'
        '${check == null ? '' : ', $check'}'
        '${fetchedAt == null ? '' : ', fetched ${fetchedAt!.toIso8601String()}'})';
  }
}

/// The drop's own state (Ruling 3D-16, N8): set only by the drop at a
/// critical memory warning and by [HomeFeed.release], and never returned by
/// `build()`. It says "dropped, not known yet", never "no choice", which
/// `homeChoiceProvider` alone tells. Whatever reaches the feed next builds
/// it again, the snapshot first, and Home's return loads it live: a
/// watcher's return, a read, or a covered Home's rebuild, the last two while
/// Home is hidden ([PressureDrop]'s priming).
final class HomeFeedDropped extends HomeFeedState {
  const HomeFeedDropped();

  @override
  bool operator ==(Object other) => other is HomeFeedDropped;

  @override
  int get hashCode => (HomeFeedDropped).hashCode;

  @override
  String toString() => 'HomeFeedDropped()';
}

/// Home's feed (Rulings 3D-14 and 3D-15): the chosen provider's home, from
/// its snapshot first and then live, as Home shows it. The app's, for the
/// session (keep-alive).
///
/// - **By the choice** (watched): no choice is [HomeFeedIdle], None is
///   `HomeFeedIdle(nothing: true)`, and neither reads or asks anything. A
///   chosen provider starts at [HomeFeedPhase.restoring].
/// - **After the data layer** (Ruling 3D-20, I5): it watches
///   `dataReadyProvider`, and until that has completed, its value there and
///   not loading, it stays restoring and reads nothing: no snapshot, no
///   plugin row, no view. While the data layer fails it stays there;
///   start-up's Retry, which invalidates the data layer, builds it again
///   (M11(d)).
/// - **Then, in order:** it reads the chosen provider's snapshot and shows
///   its sections (a read that fails is no snapshot, M11(e)); waits while
///   the Home-providers view, which it listens to and never watches, does
///   not resolve the choice ready; then loads at `onScreen`, never before the
///   snapshot's read has ended.
/// - **Its fetches** land their sections in place, never past 24 sections
///   (Ruling 3D-15): a *load* shows [HomeFeedPhase.loading] (the first, a
///   Retry's); a *refresh* keeps what shows and its phase (a new
///   registration's, at `background`). A fetch asks with the registration of
///   the entry it resolved, and keeps the requests answered and the sections
///   landed, so that one cut part-way resumes where it stopped (Ruling
///   3D-16).
/// - **The view's transitions** are Ruling 3D-14's table: no view yet, or
///   waiting, before the first ready is waiting, never not available; ready
///   to ready with the same entry asks nothing, a new name changing only the
///   name; a new registration refreshes at `background` once the running
///   fetch ends; ready to waiting keeps what shows and its phase, and the next
///   ready resumes a cut fetch; ready to unavailable stops the fetch: not
///   available, named by Ruling 3D-9; and unavailable to waiting or ready
///   starts again at restoring. Safe start is [HomeFeedOff]; an error of the
///   view changes nothing.
/// - **A stop** is no longer listening to the fetch, which ends its walk with
///   no failure, then its scope cancelled; never a scope cancelled while the
///   fetch is listened to (Ruling 3D-29(c)). So an `ExtensionCancelled` the
///   feed hears is one it didn't ask for: the fetch is cut, and the choice
///   resolved again.
/// - **Its writes** (Ruling 3D-14): after a fetch that landed a section, a
///   load's or a refresh's, the sections landed in it are the provider's
///   snapshot, in live order, stamped with the clock's time, a failed
///   section's copy not among them (M16(d)); an empty answer, or a fetch that
///   landed nothing, leaves it. At the first resolution of the choice,
///   whenever the plugins the view lists change, and at each save, the
///   snapshots of the plugins with no installed row go, and a plugin-row read
///   that fails, or finds none installed, deletes nothing (M16(c), Ruling
///   3D-35(b)). The stored name follows the name the view lists the chosen
///   entry under while it is ready (Rulings 3D-9 and 3D-35(a)). A write that
///   fails changes nothing on screen, and its error reaches no zone (M11(e)).
/// - **The shape of its rows** (plan 3I, decision 24; [HomeSection.shape]): a
///   section's source tells it, or the first poster of it once the row has
///   asked for it ([toJudge], [judged]). A section that lands anew keeps the
///   shape it had, and is judged again only when its first poster is another.
///   The stored home keeps the shapes; those learnt after its write are written
///   with it once more, [kHomeShapesSaveAfter] after the last or as Home is
///   left.
/// - **A write after an await** lands only while its build is current and
///   the feed not closed, and a build's fetch is stopped when the build is
///   disposed, so a changed choice's old answers never land.
/// - **Its life** (Ruling 3D-16): Home shows while the feed has an active
///   listener, from its first listen or an `onResume` to the next
///   `onCancel`, and the feed asks nothing while Home is hidden.
///   - *Leaving Home* (`ref.onCancel`: a tab switch, or a page covering Home
///     with its tickers off) cuts the running fetch, so it holds no lane
///     while another screen shows; what landed stays.
///   - *The view* is listened to from the container, so it stays active while
///     the feed lives: a hidden feed hears each of its values and notes what
///     it must (Ruling 3D-37(a)).
///   - *Coming back* (`ref.onResume`) runs one fetch at most, deciding a
///     microtask on, so a read's momentary listen asks nothing: a load due or
///     a cut load at `onScreen`; else a stale feed's refresh at `onScreen`;
///     else a new registration's refresh, or a cut one's, at `background`. A
///     cut fetch resumes where it stopped, or asks again whole at a newer
///     registration.
///   - *A stale feed* ([kHomeFeedMaxAge]) refreshes through [refreshIfStale]:
///     at Home's return, and at the app's return to the foreground while Home
///     shows.
///   - *Low memory:* at a critical warning a feed Home doesn't show drops
///     now, and one it shows once Home is left; [release] drops it now. The
///     drop's state is [HomeFeedDropped].
///   - *A site's check* (plan 3I, decision 23): while a load runs, the feed
///     hears the checks its provider meets, and shows the newest that hasn't
///     cleared ([HomeFeedShown.check]). While the last load failed on one, it
///     follows that one, and its host's clear asks again at `onScreen`, at
///     Home's return when it cleared while Home was hidden. At no other time
///     does it listen.
///   - *No connection* (plan 3I, decision 22): a load that landed nothing asks
///     the device before it ends ([OfflineProbe]), and shows as loading until
///     the answer. Offline wins over a check, an error and an empty answer. A
///     refresh asks nothing. Over titles Home has already, a load asks as it
///     begins too, and says at once that there is none ([HomeLoad.offline]):
///     its calls may take half a minute to fail.
///   - *A load over titles* Home has already says nothing for its first
///     [kHomeQuietLoad] when it is a start's own ([HomeLoad.quiet]), and says
///     at once that it runs when a person asked for it or it follows a failure.
@Riverpod(keepAlive: true)
class HomeFeed extends _$HomeFeed
    with PressureDrop<_Feed, HomeFeedState, HomeFeedState> {
  /// The current build's feed: none while no provider is chosen, while the
  /// data layer is not ready, and once the feed has dropped.
  _Feed? get _feed => holder;

  @override
  HomeFeedState build() {
    holdNone();
    final String providerId;
    switch (ref.watch(homeChoiceProvider)) {
      case HomeUnchosen():
        return const HomeFeedIdle();
      case HomeShowsNothing():
        return const HomeFeedIdle(nothing: true);
      case HomeChosen(providerId: final chosen):
        providerId = chosen;
    }
    final ready = ref.watch(dataReadyProvider);
    final prefs = ref.read(preferencesProvider);
    final restoring = HomeFeedShown(
      providerId: providerId,
      name: _storedNameIn(prefs) ?? homeProviderNameOf(providerId),
      phase: HomeFeedPhase.restoring,
    );
    if (ready is! AsyncData<void> || ready.isLoading) {
      // The data layer is not ready: nothing is read yet.
      return restoring;
    }
    final built = ref;
    final feed = _Feed(
      providerId: providerId,
      name: restoring.name,
      sources: ref.read(homeSourcesProvider),
      checks: ref.read(hostChecksProvider),
      probe: ref.read(offlineProbeProvider),
      snapshots: ref.read(homeSnapshotStoreProvider),
      plugins: ref.read(extensionPluginStoreProvider),
      prefs: prefs,
      // Home shows while the feed has an active listener (Ruling 3D-16).
      shown: () => built.mounted && !built.isPaused,
      emit: (next) {
        if (built.mounted) state = next;
      },
    );
    // The app's return to the foreground runs the staleness check while Home
    // shows (Ruling 3D-16).
    final foreground = ref.read(appLifecycleControllerProvider).foreground;
    void onForeground() {
      if (foreground.value) feed.refreshIfStale();
    }

    foreground.addListener(onForeground);
    // The view, listened to from the container rather than by this element,
    // whose own subscriptions Riverpod deactivates while Home is hidden, which
    // would pause the view: so the view stays active while the feed lives,
    // and the hidden feed hears it and notes what it must (Ruling 3D-37(a)).
    // An error of the view, or its loading again, changes nothing.
    final view = ref.container.listen<AsyncValue<HomeProviders>>(
      homeProvidersProvider,
      (_, next) {
        if (next case AsyncData(:final value)) feed.view(value);
      },
      fireImmediately: true,
    );
    // The sync brings the choice and its name one after the other.
    final names = prefs
        .changesOf(const [PrefKeys.activeProviderName])
        .listen((_) => feed.nameStored());
    ref
      ..onDispose(feed.close)
      ..onDispose(view.close)
      ..onDispose(names.cancel)
      ..onDispose(() => foreground.removeListener(onForeground));
    // The low-memory drop: the feed held as this build's, registered on the
    // memory-pressure bus, and its leave at `ref.onCancel` (Ruling 3D-16, I1);
    // its return primed, should this build be made unwatched (Ruling 3G-119).
    holdForDrop(
      feed,
      listenOnce: () => built.container
          .listen<HomeFeedState>(homeFeedProvider, (_, _) {})
          .close(),
    );
    ref.onResume(feed.back);
    feed.start();
    return restoring;
  }

  /// A person's Retry, in [HomeFeedShown] alone: a new load at `onScreen`,
  /// the fetch that runs stopped. While the choice doesn't resolve ready,
  /// nothing is asked until it does, and while Home is hidden nothing until
  /// its return; then the load runs (M11(c)). It never throws into its
  /// caller: sources that throw at the call end the load failed (the final
  /// review's M1).
  void retry() => _feed?.retry();

  /// A person's refresh, the Refresh button's and a pull's alike: the provider
  /// is asked again, whatever the age of what shows (plan 3S, decision 14). It
  /// does as [retry] does: the sections stay on screen under
  /// [HomeFeedPhase.loading], each new one landing in place, and a failure says
  /// so over them.
  ///
  /// While a fetch runs, whoever asked for it, it asks nothing: the person now
  /// waits for that one, so it shows as a load from here on, and says how it
  /// ends.
  ///
  /// The future ends as the fetch does: with the provider's answer, its
  /// failure, or a stop, as at a pick, a Retry, or Home left. It never fails,
  /// and it ends after [kHomeRefreshMost] at the latest, for a provider that
  /// never answers; what still comes then lands all the same. With nothing to
  /// ask, no provider chosen or it isn't ready, it is done at once.
  Future<void> refresh() => _feed?.refresh() ?? Future<void>.value();

  /// When the last fetch ended at least [kHomeFeedMaxAge] ago, by
  /// package:clock, and none runs, a refresh at `onScreen`, since a person is
  /// looking at Home (Ruling 3D-16, M12): the sections stay on screen, each
  /// new one landing in place, and a cut refresh resumes where it stopped.
  /// Called while Home is hidden, it asks nothing: Home's return runs the
  /// same check (N4). The app's return to the foreground while Home shows
  /// runs it too.
  void refreshIfStale() => _feed?.refreshIfStale();

  /// The title of the section [key] whose poster has yet to tell the shape of
  /// its cards (plan 3I, decision 24), as the feed holds it now: null when the
  /// section has gone, when its shape is known, and when no title of it has a
  /// poster. A row asks here, not of the section it shows: a judgement that
  /// changes nothing on screen sends no new state.
  BrowseItem? toJudge(String key) => _feed?.toJudge(key);

  /// The poster at [picture] told the [shape] of the section [key]'s cards. It
  /// is kept, and stored with the home, so that the next start shows the row in
  /// it from its first frame.
  ///
  /// It counts only while that picture is the one the section waits for
  /// ([toJudge]): an answer for a section that has gone, or that shows another
  /// first poster by now, is dropped.
  void judged(String key, {required String picture, required RowShape shape}) =>
      _feed?.judged(key, picture, shape);

  /// Drops the feed now, as a critical warning drops a feed Home doesn't
  /// show (Ruling 3D-16, I1): [HomeFeedDropped], the feed's references
  /// cleared, and whatever reaches it next builds it again, its snapshot
  /// first ([droppedState]). Call it only while Home isn't shown.
  void release() => dropNow();

  /// The sections the feed holds for its build, as it shows them: none once
  /// it has dropped (Ruling 3D-16, I1). For tests only.
  @visibleForTesting
  int get debugHeldSections => _feed?._sections.length ?? 0;

  /// The drop's own state (Ruling 3D-16, I1), which [PressureDrop] sets at a
  /// critical warning: at once while Home doesn't show the feed, else once
  /// Home is left, when [_Feed.leave] has cut its fetch; `background`, no
  /// sign the process goes, keeps it. The drop, in this order:
  /// 1. the minimal state, [HomeFeedDropped], which `build()` never returns
  ///    (N8);
  /// 2. the feed's own references cleared: its sections, its snapshot, its
  ///    fetch's scope and what a resume would need;
  /// 3. `ref.invalidateSelf()`, which on a paused provider runs its disposers
  ///    and schedules no rebuild, so the element keeps only that minimal
  ///    state until something builds it again, the snapshot from drift
  ///    first: Home's return, which then loads live; or, while Home is
  ///    hidden, a read or a covered Home's rebuild, a build [PressureDrop]
  ///    primes so that Home's return still loads.
  @override
  HomeFeedState get droppedState => const HomeFeedDropped();
}

/// How old the last fetch's sections may grow before Home refreshes them
/// (Ruling 3D-16): 30 minutes, by package:clock, from the end of the fetch
/// that set [HomeFeedShown.fetchedAt].
const Duration kHomeFeedMaxAge = Duration(minutes: 30);

/// How long a person's refresh may show as running ([HomeFeed.refresh]): a
/// provider that never answers leaves no spinner turning.
const Duration kHomeRefreshMost = Duration(seconds: 30);

/// How long a start's own load over the titles Home has already runs before it
/// shows ([HomeLoad.quiet]).
const Duration kHomeQuietLoad = Duration(seconds: 2);

/// How long after the last shape a row told the stored home is written with it
/// ([HomeFeed.judged]): rows tell one after the other as they come into view,
/// and a write is of the whole home.
const Duration kHomeShapesSaveAfter = Duration(seconds: 2);

/// An estimate of the memory [sections] hold, in bytes (Ruling 3D-14, M7),
/// which the device suite reports against D7's resident row: for each title,
/// 2 bytes per UTF-16 unit of its own strings (its title, and its poster,
/// backdrop and logo addresses), of each art header's name and value, and of
/// every address and word its target holds, plus 160 bytes; for each
/// section, 2 bytes per unit of its key, plus 64.
int homeFeedBytesOf(List<HomeSection> sections) {
  var units = 0;
  var objects = 0;
  for (final section in sections) {
    units += section.key.length;
    objects += 64;
    for (final item in section.items) {
      units +=
          item.title.length +
          (item.posterUrl?.length ?? 0) +
          (item.backdropUrl?.length ?? 0) +
          (item.logoUrl?.length ?? 0);
      for (final MapEntry(:key, :value)
          in item.artHeaders?.entries ?? const <MapEntry<String, String>>[]) {
        units += key.length + value.length;
      }
      units += _unitsOf(item.target);
      objects += 160;
    }
  }
  return 2 * units + objects;
}

/// The UTF-16 units of every address and word [target] holds: a provider
/// title's plugin id, address, provider and name; a Stremio title's type,
/// id, add-on ref and name; a TMDB or an AniList title's name.
int _unitsOf(TitleTarget target) => switch (target) {
  ProviderTitle(:final plugin, :final address, :final provider, :final name) =>
    plugin.id.length +
        address.length +
        (provider?.length ?? 0) +
        (name?.length ?? 0),
  StremioTitle(:final type, :final id, :final addonRef, :final name) =>
    type.length + id.length + (addonRef?.length ?? 0) + (name?.length ?? 0),
  TmdbTitle(:final name) || AniListTitle(:final name) => name?.length ?? 0,
};

/// The stored name of the chosen provider (`activeProviderName`), or null
/// when there is none or it is blank.
String? _storedNameIn(Preferences prefs) {
  final name = prefs.peek(PrefKeys.activeProviderName);
  return name == null || name.trim().isEmpty ? null : name;
}

/// What a state of the feed is: one of its provider's home, not available,
/// or off.
enum _Mode { shown, unavailable, off }

/// What a request of a fetch answered: its sections' keys, and the names of
/// those Home's sources left out (Ruling 3D-31(b)).
typedef _Answered = ({List<String> keys, Set<String> skipped});

/// A home as the store has it: its plugin's key, its time, and its sections.
typedef _Stored = ({String plugin, int atMs, List<HomeSection> sections});

/// Where a section landed in live order: its request, and its place in that
/// request's answer.
typedef _Place = (int request, int index);

/// Whether [a] comes before [b] in live order.
bool _before(_Place a, _Place b) =>
    a.$1 < b.$1 || (a.$1 == b.$1 && a.$2 < b.$2);

/// One fetch of the chosen provider's home (Ruling 3D-14): a load or a
/// refresh, what it asked with, and what it has had so far, which a cut
/// fetch's resume reads (Ruling 3D-16).
final class _Fetch {
  _Fetch({
    required this.provider,
    required this.load,
    required this.priority,
    required this.startedAt,
    required this.scope,
    required Map<int, _Answered> answered,
    required Map<String, _Place> landed,
    this.again = false,
    Completer<void>? over,
  }) : answered = {...answered},
       landed = {...landed},
       _over = over ?? Completer<void>();

  /// The entry it resolved, whose registration it asked with.
  final HomeProvider provider;

  /// Whether it is a load, shown as [HomeFeedPhase.loading]; else a refresh,
  /// which keeps the phase, until a person asks for it too ([HomeFeed.refresh]).
  bool load;

  /// What it asked at.
  final CallPriority priority;

  /// When it started: a check met since then counts for it.
  final DateTime startedAt;

  /// Its calls' scope, a child of the feed's.
  final CallScope scope;

  /// Its subscription to Home's sources, while it listens.
  StreamSubscription<HomeAnswer>? subscription;

  /// What each request that answered gave, by request.
  final Map<int, _Answered> answered;

  /// The sections landed in it, by key, each at its place in live order.
  final Map<String, _Place> landed;

  /// Whether its calls ended, while the device is asked for its connection:
  /// nothing they still give counts.
  bool ended = false;

  /// Whether it is a load asked again, as a check in the last one's way cleared
  /// before that one ended ([_Feed._loadsAgain]).
  final bool again;

  final Completer<void> _over;

  /// Done once it ended or was stopped.
  Future<void> get over => _over.future;

  /// Says that it ended, or was stopped.
  void end() {
    if (!_over.isCompleted) _over.complete();
  }
}

/// The feed of one build of [HomeFeed]: the chosen provider [providerId],
/// once the data layer is ready, until the build is disposed ([close]) or
/// the feed drops ([drop]). Everything it reads it was given at the build,
/// so it reads no `ref` after it: whether Home shows it reads through its
/// `shown`, each state it makes goes out through its `emit`, and each write
/// through the snapshot store and the preferences it was given (Ruling
/// 3D-14). Its life (Ruling 3D-16) is what it notes while Home is hidden and
/// does at Home's return; its low-memory drop is [PressureDrop]'s.
final class _Feed extends PressureDropHolder {
  _Feed({
    required this.providerId,
    required String name,
    required HomeSources sources,
    required HostChecks checks,
    required OfflineProbe probe,
    required HomeSnapshotStore snapshots,
    required ExtensionPluginStore plugins,
    required Preferences prefs,
    required bool Function() shown,
    required void Function(HomeFeedState next) emit,
  }) : _name = name,
       _sources = sources,
       _checks = checks,
       _probe = probe,
       _snapshots = snapshots,
       _plugins = plugins,
       _prefs = prefs,
       _isShown = shown,
       _emitted = emit;

  /// The chosen provider's id in the Home-providers view.
  final String providerId;

  final HomeSources _sources;
  final HostChecks _checks;
  final OfflineProbe _probe;
  final HomeSnapshotStore _snapshots;
  final ExtensionPluginStore _plugins;
  final Preferences _prefs;
  final void Function(HomeFeedState next) _emitted;

  /// Whether Home shows: the feed has an active listener (Ruling 3D-16).
  final bool Function() _isShown;

  // -- What shows ------------------------------------------------------------

  _Mode _mode = _Mode.shown;
  String _name;
  HomeProvider? _provider;
  List<HomeSection> _sections = const [];

  /// The request that last gave each section, by its key; none for one of the
  /// snapshot that hasn't landed since.
  final Map<String, int> _requestOf = {};
  HomeFeedPhase _phase = HomeFeedPhase.restoring;
  HomeLoad _loadShows = HomeLoad.shown;
  FailureReason? _failure;
  HomeCheck? _check;
  DateTime? _fetchedAt;

  // -- The view --------------------------------------------------------------

  /// The view's newest value, and the choice's resolution in it: null before
  /// its first value.
  HomeProviders? _view;
  HomeResolution? _resolution;

  /// The plugins the view listed when the plugins were last kept, each by
  /// its `ExtensionId.key`, of an entry of any state: null before the first
  /// resolution (Ruling 3D-35(b)).
  Set<String>? _keptFor;

  // -- Its course ------------------------------------------------------------

  /// Whether its build has ended: a resolution heard before is only noted.
  bool _started = false;
  bool _closed = false;

  /// One more at each start again (unavailable to waiting or ready), so that
  /// a read or a write begun before lands nothing after.
  int _epoch = 0;

  /// One more at each naming of the provider not available, so that a
  /// plugin-row read begun for an earlier one never names over a later one
  /// (Ruling 3D-34).
  int _naming = 0;

  /// Whether this start's snapshot read has ended: no load starts before.
  bool _snapshotRead = false;

  /// Whether this start's first load has been asked.
  bool _loadAsked = false;

  /// Whether a load waits: a Retry's, or one a cleared check asks for, until
  /// the choice resolves ready while Home shows, or until Home's return.
  bool _loadDue = false;

  /// Whether a fetch has been asked, and the registration the last one asked
  /// with.
  bool _asked = false;
  String? _askedWith;

  /// The scope of the build's fetches, cancelled when it is disposed.
  final CallScope _scope = CallScope();

  /// The fetch that runs, and one cut part-way, which a resume continues.
  _Fetch? _fetch;
  _Fetch? _cutFetch;

  /// The home as the store has it, with the shapes learnt since; null before
  /// one was read or written.
  _Stored? _stored;

  /// Runs while a quiet load has yet to show, or one that something else ended
  /// may still be resumed ([_loadWaited]).
  Timer? _loadWait;

  /// Runs while a shape learnt waits to be written.
  Timer? _learnt;

  // -- Its life (Ruling 3D-16) -----------------------------------------------

  /// Whether Home has come back and its return, a microtask on, hasn't run
  /// yet: until it runs, the view's values are noted and nothing is asked,
  /// so that the return alone decides, one fetch at most.
  bool _returning = false;

  /// One more at each return, so that a return a leave or a later return
  /// overtook asks nothing.
  int _returns = 0;

  /// While a load runs, or the last one failed on a check: the listen to the
  /// host checks' changes, and when that load started, since which its checks
  /// count.
  StreamSubscription<void>? _checkWatch;
  DateTime? _checkSince;

  /// While a load runs with a check in its way: when the first such check
  /// began, and the wait until one shows.
  DateTime? _checkBegan;
  Timer? _checkWait;

  /// Whether it is closed: its build disposed, or the feed dropped.
  @override
  bool get closed => _closed;

  /// Whether Home shows this open feed.
  bool get shown => !_closed && _isShown();

  /// Whether something watches the feed, for the drop: Home shows it
  /// ([shown]).
  @override
  bool get watched => shown;

  /// Whether a fetch may be asked now: Home shows it, and no return is
  /// pending, as one is while Home's return, a microtask on, hasn't run yet.
  bool get _asking => shown && !_returning;

  /// Begins, at the end of its build: the snapshot's read, and the writes of
  /// a view heard before.
  void start() {
    _started = true;
    unawaited(_readSnapshot(_epoch));
    if (_view case final view?) _resolved(view);
  }

  /// The view's newest value: the choice resolved in it, the transition that
  /// makes (Ruling 3D-14's table), and the writes of a resolution. Before
  /// [start], only noted.
  void view(HomeProviders view) {
    if (_closed) return;
    final previous = _resolution;
    _view = view;
    _resolution = view.resolve(providerId);
    if (!_started) return;
    _apply(previous, _resolution!);
    _resolved(view);
  }

  void _apply(HomeResolution? previous, HomeResolution next) {
    switch (next) {
      case HomeOff():
        if (_mode == _Mode.off) return;
        _stopAll();
        _mode = _Mode.off;
        _clear();
        _emit(const HomeFeedOff());
      case HomeUnavailable():
        if (_mode != _Mode.unavailable) {
          _stopAll();
          _mode = _Mode.unavailable;
          _clear();
        }
        _nameUnavailable();
      case HomeWaiting():
        if (_mode != _Mode.shown) return _startAgain();
        // Ready to waiting keeps what shows and its phase; so does waiting
        // before the first ready, the snapshot showing.
        _provider = null;
        _emitShown();
      case HomeReady(:final provider):
        if (_mode != _Mode.shown) return _startAgain();
        _provider = provider;
        _name = provider.name;
        if (!_snapshotRead) return _emitShown();
        _onReady(previous, provider);
    }
  }

  /// The choice resolved ready, once the snapshot's read has ended. While
  /// Home is hidden, or its return waits, the entry is only noted: the
  /// return reads what is due (Ruling 3D-16).
  void _onReady(HomeResolution? previous, HomeProvider provider) {
    if (!_asking) return _emitShown();
    if (_loadDue || !_loadAsked) return _load(provider);
    final renewed = provider.registration != _askedWith;
    _emitShown();
    if (_cutFetch != null) {
      // The next ready resumes a cut fetch, as a return would; a new
      // registration's ready resumes it too, asking whole (N9).
      if (previous is! HomeReady || renewed) resume();
      return;
    }
    // A new registration refreshes once no fetch runs; one that runs is
    // followed by it (_afterFetch). The same entry asks nothing.
    if (renewed && _fetch == null) {
      _fetchHome(provider, load: false, priority: CallPriority.background);
    }
  }

  /// Starts again at restoring (unavailable to waiting or ready): the
  /// snapshot read anew, then live once ready.
  void _startAgain() {
    _epoch++;
    _mode = _Mode.shown;
    _clear();
    if (_resolution case HomeReady(:final provider)) {
      _provider = provider;
      _name = provider.name;
    }
    _snapshotRead = false;
    _loadAsked = false;
    _emitShown();
    unawaited(_readSnapshot(_epoch));
  }

  /// Reads the snapshot of [epoch]'s start, shows it, and acts on the
  /// choice's resolution as it stands. A read that fails is no snapshot
  /// (M11(e)).
  Future<void> _readSnapshot(int epoch) async {
    HomeSnapshot? snapshot;
    try {
      snapshot = await _snapshots.read(providerId);
    } on Object {
      snapshot = null;
    }
    if (_closed || epoch != _epoch || _mode != _Mode.shown) return;
    final origin = homeProviderOriginOf(providerId);
    if (snapshot != null && origin != null) {
      _sections = _sectionsOf(snapshot, origin);
      _stored = (
        plugin: snapshot.plugin,
        atMs: snapshot.savedAtMs,
        sections: _sections,
      );
    } else {
      _sections = const [];
    }
    _snapshotRead = true;
    switch (_resolution) {
      case HomeReady(:final provider):
        _provider = provider;
        _name = provider.name;
        if (_asking) {
          _load(provider);
        } else {
          // Home is hidden, or its return waits: the return loads.
          _phase = HomeFeedPhase.waiting;
          _emitShown();
        }
      case HomeUnavailable():
        _mode = _Mode.unavailable;
        _clear();
        _nameUnavailable();
      case HomeOff():
        _mode = _Mode.off;
        _clear();
        _emit(const HomeFeedOff());
      case HomeWaiting() || null:
        _phase = HomeFeedPhase.waiting;
        _emitShown();
    }
  }

  /// A person's Retry ([HomeFeed.retry]): a load now, or, while the choice
  /// doesn't resolve ready or Home is hidden, a load due.
  void retry() {
    if (_closed || _mode != _Mode.shown || !_snapshotRead) return;
    _stopFetch();
    _cutFetch = null;
    if (_resolution case HomeReady(:final provider) when _asking) {
      return _load(provider);
    }
    _loadDue = true;
    _phase = HomeFeedPhase.waiting;
    _failure = null;
    _dropCheck();
    _setLoad(HomeLoad.shown);
    _emitShown();
  }

  /// [HomeFeed.refresh]: joins the fetch that runs, else asks. One that began
  /// with no connection is asked anew, as [retry] does: what it waits for may
  /// never answer, though the connection is back.
  Future<void> refresh() {
    if (_closed || _mode != _Mode.shown || !_snapshotRead || !_asking) {
      return Future<void>.value();
    }
    final running = _fetch;
    if (running == null || _loadShows == HomeLoad.offline) {
      retry();
    } else if (!running.load) {
      running.load = true;
      _phase = HomeFeedPhase.loading;
      _failure = null;
      _dropCheck();
      _setLoad(HomeLoad.shown);
      _emitShown();
      _watchChecks(running.startedAt);
      _askConnection(running);
    } else {
      _showLoad(HomeLoad.shown);
    }
    return _fetch?.over.timeout(kHomeRefreshMost, onTimeout: () {}) ??
        Future<void>.value();
  }

  /// A load of [provider]'s home at `onScreen`, asked whole; [after] a load
  /// that ended with nothing, in its place, so who waits for that one waits on.
  ///
  /// Over titles Home has already, a start's own begins quiet. One after a load
  /// with no connection shows as that one did until the device has answered, so
  /// that a Retry with none leaves Retry where it is.
  void _load(HomeProvider provider, {_Fetch? after}) {
    final own = !_loadAsked && !_loadDue;
    final offline =
        _failure == FailureReason.offline || _loadShows == HomeLoad.offline;
    _setLoad(switch (_sections) {
      [] => HomeLoad.shown,
      _ when own => HomeLoad.quiet,
      _ when offline => HomeLoad.offline,
      _ => HomeLoad.shown,
    });
    _stopFetch();
    _cutFetch = null;
    _loadAsked = true;
    _loadDue = false;
    _phase = HomeFeedPhase.loading;
    _failure = null;
    _dropCheck();
    _emitShown();
    _fetchHome(
      provider,
      load: true,
      priority: CallPriority.onScreen,
      again: after != null,
      over: after?._over,
    );
  }

  /// Asks [provider]'s home through Home's sources, from request [from] with
  /// [taken], the keys given before it, and [skipped], the names skipped
  /// before it; what a cut fetch had ([answered], [landed], [startedAt])
  /// carried on when it resumes.
  ///
  /// Sources that throw at the call end the fetch with that error, as a
  /// failure their stream gives ends it (the final review's M1): a load ends
  /// failed, and nothing escapes to the caller, a view's listener, a return's
  /// microtask or a Retry.
  void _fetchHome(
    HomeProvider provider, {
    required bool load,
    required CallPriority priority,
    int from = 0,
    Set<String> taken = const {},
    Set<String> skipped = const {},
    Map<int, _Answered> answered = const {},
    Map<String, _Place> landed = const {},
    DateTime? startedAt,
    bool again = false,
    Completer<void>? over,
  }) {
    final fetch = _fetch = _Fetch(
      provider: provider,
      load: load,
      priority: priority,
      startedAt: startedAt ?? clock.now(),
      scope: CallScope(parent: _scope),
      answered: answered,
      landed: landed,
      again: again,
      over: over,
    );
    _asked = true;
    _askedWith = provider.registration;
    if (load) {
      _watchChecks(fetch.startedAt);
      // One resumed shows as it did, but one that had stopped runs again.
      _showLoad(_loadShows == HomeLoad.stopped ? HomeLoad.shown : _loadShows);
      _askConnection(fetch);
    }
    final Stream<HomeAnswer> answers;
    try {
      answers = _sources.sections(
        provider,
        scope: fetch.scope,
        priority: priority,
        from: from,
        taken: taken,
        skipped: skipped,
      );
    } on Object catch (error) {
      _onEnd(fetch, error);
      return;
    }
    fetch.subscription = answers.listen(
      (answer) => _onAnswer(fetch, answer),
      onError: (Object error) => _onEnd(fetch, error),
      onDone: () => _onEnd(fetch, null),
    );
  }

  /// [answer] lands, each of its sections in its place (Ruling 3D-15).
  void _onAnswer(_Fetch fetch, HomeAnswer answer) {
    if (!_runs(fetch) || fetch.ended) return;
    fetch.answered[answer.request] = (
      keys: [for (final section in answer.sections) section.key],
      skipped: answer.skipped,
    );
    for (final (index, section) in answer.sections.indexed) {
      _land(fetch, section, (answer.request, index));
    }
    if (_loadShows == HomeLoad.offline && fetch.landed.isNotEmpty) {
      _setLoad(HomeLoad.shown);
    }
    _emitShown();
  }

  /// Lands [section] of [fetch] at [place] in live order (Ruling 3D-15):
  /// in its namesake's place, in its shape too when it brings none of its own
  /// ([HomeSection.shape]); else after the last section landed in this
  /// fetch that comes before it in live order, else first. In a list of 24,
  /// the last section not landed in this fetch leaves first (I3, N3); one
  /// landed in it never gives way.
  void _land(_Fetch fetch, HomeSection section, _Place place) {
    final shown = [..._sections];
    final namesake = shown.indexWhere((s) => s.key == section.key);
    if (namesake >= 0) {
      final before = shown[namesake];
      shown[namesake] = section.shape == null
          ? section._shaped(before.shape, before.judgedBy)
          : section;
    } else {
      if (shown.length >= kHomeFeedMaxSections) {
        final leaves = shown.lastIndexWhere(
          (s) => !fetch.landed.containsKey(s.key),
        );
        // Every place holds a section landed in this fetch: none gives way.
        // Defensive: the seam stops at the 24th section, the keys taken
        // counted, and a resume carries only the answers before its first
        // unanswered request (Ruling 3D-34), so this is never reached.
        if (leaves < 0) return;
        shown.removeAt(leaves);
      }
      var at = 0;
      for (var i = shown.length - 1; i >= 0; i--) {
        final landed = fetch.landed[shown[i].key];
        if (landed != null && _before(landed, place)) {
          at = i + 1;
          break;
        }
      }
      shown.insert(at, section);
    }
    fetch.landed[section.key] = place;
    _requestOf[section.key] = place.$1;
    _sections = List.unmodifiable(shown);
  }

  /// [fetch]'s calls ended: with [error], or with none. A load that landed
  /// nothing asks the device whether it has a connection first, and shows as
  /// loading until then: cut, stopped or replaced meanwhile, the answer is
  /// nobody's.
  void _onEnd(_Fetch fetch, Object? error) {
    if (!_runs(fetch) || fetch.ended) return;
    if (error is ExtensionCancelled) {
      // Not the feed's stop, which no longer listens: a cancel it didn't ask
      // for, as when a plugin's slot closes mid-call. The fetch is cut, and
      // the choice resolved again.
      cut();
      _hideLeftCheck();
      _resolveAgain();
      if (_fetch == null && _phase == HomeFeedPhase.loading) _waitLoad();
      return;
    }
    if (!fetch.load || fetch.landed.isNotEmpty) {
      return _end(fetch, error, offline: false);
    }
    fetch.ended = true;
    unawaited(
      _probe.isOffline().then((offline) {
        if (_runs(fetch)) _end(fetch, error, offline: offline);
      }),
    );
  }

  /// [fetch] is over: what it landed, or why it landed nothing, shows.
  void _end(_Fetch fetch, Object? error, {required bool offline}) {
    _fetch = null;
    fetch.scope.detach();
    if (!offline && _loadsAgain(fetch)) return;
    if (fetch.landed.isNotEmpty) {
      _endLanded(fetch, failed: error != null);
    } else {
      _endEmpty(fetch, error, offline: offline);
    }
    fetch.end();
    _afterFetch();
  }

  /// Whether [fetch], over with nothing landed, is asked again at once, as a
  /// load of its own: a check in a load's way cleared before it ended, while it
  /// ran or while the device was asked. What the site refused before then isn't
  /// sent again by itself, so its nothing says nothing of the provider. Once,
  /// so a site that refuses what it has just let through makes no loop.
  ///
  /// While the choice doesn't resolve ready, a load is due instead.
  bool _loadsAgain(_Fetch fetch) {
    if (!fetch.load || fetch.again || fetch.landed.isNotEmpty) return false;
    final met = _checksOf(fetch);
    if (met.isEmpty || met.any((c) => c.state != HostCheckState.cleared)) {
      return false;
    }
    if (_resolution case HomeReady(:final provider) when _asking) {
      _load(provider, after: fetch);
      return true;
    }
    _loadDue = true;
    return false;
  }

  /// A fetch that landed a section ends: with no failure, what shows becomes
  /// what landed, in live order (rule 3); with one, a section not landed
  /// stays as it was until the next fetch (rule 4), unless the request that gave it
  /// answered without it: the provider gives it no more. Either way loaded, and
  /// the sections landed in it, in live order, saved as the snapshot: a
  /// failed section's copy, which shows, is not saved (M16(d)).
  void _endLanded(_Fetch fetch, {required bool failed}) {
    final landed = [
      for (final section in _sections)
        if (fetch.landed.containsKey(section.key)) section,
    ];
    landed.sort((a, b) {
      final at = fetch.landed[a.key]!;
      final bt = fetch.landed[b.key]!;
      return _before(at, bt) ? -1 : (_before(bt, at) ? 1 : 0);
    });
    _sections = List.unmodifiable(
      !failed
          ? landed
          : _sections.where(
              (section) =>
                  fetch.landed.containsKey(section.key) ||
                  !fetch.answered.containsKey(_requestOf[section.key]),
            ),
    );
    final now = clock.now();
    _save(fetch.provider, landed, at: now);
    _phase = HomeFeedPhase.loaded;
    _failure = null;
    _dropCheck();
    _setLoad(HomeLoad.shown);
    _fetchedAt = now;
    _emitShown();
  }

  /// A fetch that landed nothing ends, with [error] or with none. A load:
  /// with the device [offline], so; else on a site's check that hasn't cleared,
  /// which it follows from here ([_followCheck]); else with a failure, its
  /// reason; each way failed, what showed staying (R3-71). With none of them,
  /// loaded with nothing to show, the stored snapshot left stored. A refresh
  /// that fails changes nothing.
  void _endEmpty(_Fetch fetch, Object? error, {required bool offline}) {
    final met = _newestCheck(fetch);
    final check = switch (error) {
      _ when offline => null,
      ExtensionNeedsPerson(:final host) when met?.host != host => HomeCheck(
        host,
        HostCheckState.needsPerson,
      ),
      _ => met == null ? null : HomeCheck.of(met),
    };
    if (!fetch.load && (error != null || check != null)) return;
    if (offline || check != null || error != null) {
      _phase = HomeFeedPhase.failed;
      _failure = reasonOnceAsked(
        error is ExtensionFailure
            ? failureReasonOf(error)
            : FailureReason.other,
        offline: offline,
      );
    } else {
      _sections = const [];
      _phase = HomeFeedPhase.loaded;
      _failure = null;
      _fetchedAt = clock.now();
    }
    _dropCheck();
    _setLoad(HomeLoad.shown);
    _check = check;
    _emitShown();
    if (check != null) _watchChecks(fetch.startedAt);
  }

  /// The newest check a request of [fetch]'s provider met since it started that
  /// hasn't cleared, or null: with two sites checked at once, the one that
  /// still stands in the way.
  HostCheck? _newestCheck(_Fetch fetch) {
    HostCheck? newest;
    for (final check in _checksOf(fetch)) {
      if (check.state == HostCheckState.cleared) continue;
      if (newest == null || !check.metAt.isBefore(newest.metAt)) newest = check;
    }
    return newest;
  }

  /// The checks a request of [fetch]'s provider met since it started.
  List<HostCheck> _checksOf(_Fetch fetch) {
    final HomeProvider(:plugin, :provider) = fetch.provider;
    return _checks.since(
      fetch.startedAt,
      sources: {checkSourceOfProvider(plugin, provider)},
    );
  }

  /// After a fetch ended: a refresh at `background` when the choice's entry
  /// is at another registration than the fetch asked with (Ruling 3D-14),
  /// none running and Home showing.
  void _afterFetch() {
    if (_resolution case HomeReady(:final provider)
        when _mode == _Mode.shown &&
            _asked &&
            _fetch == null &&
            _asking &&
            provider.registration != _askedWith) {
      _fetchHome(provider, load: false, priority: CallPriority.background);
    }
  }

  /// After a fetch was cut by a cancel the feed didn't ask for: the choice
  /// resolved again in the view's newest value. A ready entry at another
  /// registration than the cut fetch asked with resumes it, asking whole
  /// (N9); otherwise the next ready resumes it, as Home's return does (Ruling
  /// 3D-33(b)), so a provider its runtime no longer serves is not asked
  /// again and again.
  void _resolveAgain() {
    _resolution = _view?.resolve(providerId) ?? _resolution;
    final cut = _cutFetch;
    if (_resolution case HomeReady(:final provider)
        when cut != null &&
            _asking &&
            provider.registration != cut.provider.registration) {
      resume();
    }
  }

  /// Cuts the fetch that runs (Ruling 3D-16): it stops, by no longer
  /// listening first, then its scope cancelled (Ruling 3D-29(c)); what
  /// landed stays, and the phase, and what a resume needs is kept. Leaving
  /// Home cuts it ([leave]), and so does a cancel the feed didn't ask for. It
  /// touches neither `ref` nor `state`.
  void cut() {
    _loadWait?.cancel();
    final fetch = _fetch;
    if (fetch == null) return;
    _fetch = null;
    _stop(fetch);
    _cutFetch = fetch;
    if (fetch.load) _unwatchChecks();
  }

  /// Resumes the cut fetch, at the entry the view resolves ready (Ruling
  /// 3D-16): CloudStream's at its first unanswered request, `from:` that
  /// request, `taken:` the keys of the answers before it, and `skipped:`
  /// their skipped names, apart from the keys (Rulings 3D-31(b) and
  /// 3D-33(a)), so the walk names the rest as a whole walk does and stops
  /// where it stops.
  ///
  /// Only the answers before `from` carry over (Ruling 3D-34): a section
  /// landed from them is still landed in the resumed fetch (Ruling 3D-15);
  /// one that landed before the cut at or after `from` stays shown, not
  /// landed, so it gives way first in a full list and lands again in place
  /// when the walk gives it. Rule 3 then reads what landed from the answers
  /// before `from` and after the resume as one answer, as a whole walk would.
  ///
  /// SkyStream's one call, which lands whole or not at all, is asked again
  /// whole; and either is asked again whole when the entry's registration
  /// differs from the one it asked with, so no index or name of the old walk
  /// carries over (N9). It is the cut fetch's kind, at [priority], else at
  /// its own. Home's return ([_comeBack]) and the next ready call it. It
  /// touches neither `ref` nor `state`. Whether it asked.
  bool resume({CallPriority? priority}) {
    final cut = _cutFetch;
    final resolution = _resolution;
    if (_closed ||
        cut == null ||
        _fetch != null ||
        _mode != _Mode.shown ||
        resolution is! HomeReady) {
      return false;
    }
    _cutFetch = null;
    final provider = resolution.provider;
    final at = priority ?? cut.priority;
    if (provider.plugin.system != ExtensionSystem.cloudstream ||
        provider.registration != cut.provider.registration) {
      _fetchHome(provider, load: cut.load, priority: at, again: cut.again);
      return true;
    }
    var from = 0;
    while (cut.answered.containsKey(from)) {
      from++;
    }
    final answered = {
      for (final MapEntry(key: request, value: answer) in cut.answered.entries)
        if (request < from) request: answer,
    };
    final landed = {
      for (final MapEntry(:key, value: place) in cut.landed.entries)
        if (place.$1 < from) key: place,
    };
    _fetchHome(
      provider,
      load: cut.load,
      priority: at,
      again: cut.again,
      from: from,
      taken: {for (final answer in answered.values) ...answer.keys},
      skipped: {for (final answer in answered.values) ...answer.skipped},
      answered: answered,
      landed: landed,
      startedAt: cut.startedAt,
    );
    return true;
  }

  /// The stored name has changed: a provider that isn't available may go by it.
  void nameStored() {
    if (_mode == _Mode.unavailable) _nameUnavailable();
  }

  /// Names the provider not available (Ruling 3D-9): the view's entry while
  /// it lists it, a failed one; else the stored name; else, for a SkyStream
  /// base provider, its plugin row's name when not blank, which an uninstall
  /// keeps; else [homeProviderNameOf]. A row read that fails names nothing,
  /// and one that ends after a later naming names nothing either (Ruling
  /// 3D-34).
  void _nameUnavailable() {
    final epoch = _epoch;
    final naming = ++_naming;
    void name(String name) {
      if (_closed ||
          epoch != _epoch ||
          naming != _naming ||
          _mode != _Mode.unavailable) {
        return;
      }
      _emit(HomeFeedUnavailable(providerId: providerId, name: name));
    }

    for (final entry in _view?.providers ?? const <HomeProvider>[]) {
      if (entry.id == providerId) {
        name(entry.name);
        return;
      }
    }
    if (_storedNameIn(_prefs) case final stored?) {
      name(stored);
      return;
    }
    final origin = homeProviderOriginOf(providerId);
    if (origin == null ||
        origin.plugin.system != ExtensionSystem.skystream ||
        origin.provider != null) {
      name(homeProviderNameOf(providerId));
      return;
    }
    unawaited(
      _rowNameOf(origin.plugin)
          .then((row) => name(row ?? homeProviderNameOf(providerId))),
    );
  }

  /// [plugin]'s plugin row's name, or null for none, a blank one, or a read
  /// that fails.
  Future<String?> _rowNameOf(ExtensionId plugin) async {
    try {
      for (final row in await _plugins.list(plugin.system)) {
        if (row.id != plugin) continue;
        final name = row.name;
        return name == null || name.trim().isEmpty ? null : name;
      }
    } on Object {
      return null;
    }
    return null;
  }

  // -- Its writes (Ruling 3D-14) ---------------------------------------------

  /// The writes of a resolution of the choice in [view]: the stored name;
  /// and the plugins kept at the first resolution after [start], and
  /// whenever the plugins [view] lists differ from those at the last that
  /// kept them, so a value with the same plugins reads no row (Ruling
  /// 3D-35(b)).
  void _resolved(HomeProviders view) {
    _storeName(view);
    final plugins = {for (final entry in view.providers) entry.plugin.key};
    final kept = _keptFor;
    if (kept != null && setEquals(kept, plugins)) return;
    _keptFor = plugins;
    unawaited(_retain());
  }

  /// Writes the stored name when [view] lists the chosen entry ready under a
  /// name other than the stored one (Rulings 3D-9 and 3D-35(a)), so that the
  /// not-available state can name the provider once it has left the view. A
  /// pending or failed entry writes nothing: while listed, it names the
  /// provider itself. A write the platform refuses is let go: the preferences
  /// hold the name for this run all the same, and the next launch writes it
  /// again.
  void _storeName(HomeProviders view) {
    if (view.resolve(providerId) case HomeReady(:final provider)
        when provider.name != _prefs.peek(PrefKeys.activeProviderName)) {
      unawaited(
        _quietly(() => _prefs.set(PrefKeys.activeProviderName, provider.name)),
      );
    }
  }

  /// Saves [sections], the sections a fetch of [provider] landed, in live
  /// order, as the chosen provider's snapshot, stamped [at] (Ruling 3D-14):
  /// each title's words and art addresses as they landed, and no header (D5).
  /// Then the plugins kept. A save that fails changes nothing on screen, and
  /// its error reaches no zone (M11(e)); the next fetch that lands saves
  /// again.
  void _save(
    HomeProvider provider,
    List<HomeSection> sections, {
    required DateTime at,
  }) {
    _write((
      plugin: provider.plugin.key,
      atMs: at.millisecondsSinceEpoch,
      sections: sections,
    ));
    unawaited(_retain());
  }

  /// Writes [stored] as the chosen provider's snapshot, and with it every shape
  /// learnt so far.
  void _write(_Stored stored) {
    _forgetLearnt();
    _stored = stored;
    final snapshot = HomeSnapshot(
      providerId: providerId,
      plugin: stored.plugin,
      savedAtMs: stored.atMs,
      sections: [
        for (final section in stored.sections) _snapshotSectionOf(section),
      ],
    );
    unawaited(_quietly(() => _snapshots.save(snapshot)));
  }

  // -- The shape of its rows (plan 3I, decision 24) --------------------------

  /// [HomeFeed.toJudge].
  BrowseItem? toJudge(String key) {
    for (final section in _sections) {
      if (section.key == key) return section.toJudge;
    }
    return null;
  }

  /// [HomeFeed.judged].
  void judged(String key, String picture, RowShape shape) {
    if (_closed) return;
    final at = _sections.indexWhere((section) => section.key == key);
    if (at < 0) return;
    final section = _sections[at];
    if (section.toJudge?.posterUrl != picture) return;
    _sections = List.unmodifiable(
      [..._sections]..[at] = section._shaped(shape, picture),
    );
    _learn(key, picture, shape);
    if ((section.shape ?? RowShape.posters) != shape) _emitShown();
  }

  /// Notes for the stored home that [picture], [key]'s, tells [shape], and has
  /// what was learnt written once [kHomeShapesSaveAfter] has passed with
  /// nothing more, or as Home is left. A section that isn't stored as it shows
  /// is written with the fetch that runs.
  void _learn(String key, String picture, RowShape shape) {
    final stored = _stored;
    if (stored == null) return;
    final at = stored.sections.indexWhere(
      (section) => section.key == key && section.toJudge?.posterUrl == picture,
    );
    if (at < 0) return;
    _stored = (
      plugin: stored.plugin,
      atMs: stored.atMs,
      sections: [...stored.sections]
        ..[at] = stored.sections[at]._shaped(shape, picture),
    );
    _learnt?.cancel();
    _learnt = Timer(kHomeShapesSaveAfter, _writeLearnt);
  }

  /// Writes the shapes learnt since the stored home was written, if any: the
  /// same home, with the time it had.
  void _writeLearnt() {
    final stored = _stored;
    if (_learnt == null || stored == null) return;
    _write(stored);
  }

  void _forgetLearnt() {
    _learnt?.cancel();
    _learnt = null;
  }

  /// Keeps the snapshots of the plugins with an installed row, SkyStream's
  /// and CloudStream's, each row's key formed as a snapshot's `plugin`
  /// (`ExtensionId.key`), so a removed plugin's snapshot goes (D5). A read
  /// that fails, either system's, or rows with none installed, keep nothing:
  /// never `retainPlugins({})`, and never a set of one system's rows (M16(c)).
  /// It keeps them only while this feed is open and its start current.
  Future<void> _retain() async {
    final epoch = _epoch;
    final Set<String> installed;
    try {
      final (skyStream, cloudStream) = await (
        _plugins.list(ExtensionSystem.skystream),
        _plugins.list(ExtensionSystem.cloudstream),
      ).wait;
      installed = {
        for (final row in [...skyStream, ...cloudStream])
          if (row.installed) row.id.key,
      };
    } on Object {
      return;
    }
    if (installed.isEmpty || _closed || epoch != _epoch) return;
    await _quietly(() => _snapshots.retainPlugins(installed));
  }

  /// Whether [fetch] is the one that runs.
  bool _runs(_Fetch fetch) => !_closed && identical(_fetch, fetch);

  /// Stops [fetch]: it is no longer listened to, which ends its walk and its
  /// calls still running with no failure, and then its scope is cancelled,
  /// harmless by then. Never a scope cancelled while its fetch is listened to
  /// (Ruling 3D-29(c)).
  void _stop(_Fetch fetch) {
    final subscription = fetch.subscription;
    fetch.subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    fetch.scope.cancel();
    fetch.end();
  }

  /// Stops the fetch that runs, keeping nothing of it.
  void _stopFetch() {
    final fetch = _fetch;
    if (fetch == null) return;
    _fetch = null;
    _stop(fetch);
  }

  /// Stops everything asked or noted: the provider is no longer shown.
  void _stopAll() {
    _stopFetch();
    _cutFetch = null;
    _loadDue = false;
  }

  /// Forgets what showed.
  void _clear() {
    _provider = null;
    _sections = const [];
    _requestOf.clear();
    _phase = HomeFeedPhase.restoring;
    _failure = null;
    _dropCheck();
    _setLoad(HomeLoad.shown);
    _fetchedAt = null;
    _forgetLearnt();
    _stored = null;
  }

  void _emitShown() {
    if (_mode != _Mode.shown) return;
    _emit(
      HomeFeedShown(
        providerId: providerId,
        name: _name,
        provider: _provider,
        sections: _sections,
        phase: _phase,
        load: _loadShows,
        failure: (_check?.open ?? false) && _phase == HomeFeedPhase.failed
            ? FailureReason.needsCheck
            : _failure,
        check: _check,
        fetchedAt: _fetchedAt,
      ),
    );
  }

  void _emit(HomeFeedState next) {
    if (!_closed) _emitted(next);
  }

  /// Ends with its build: the shapes learnt are written, the fetch that runs
  /// stops, and the build's scope is cancelled after; a check's watch ends with
  /// it.
  void close() {
    if (_closed) return;
    _closed = true;
    _writeLearnt();
    _stopFetch();
    _cutFetch = null;
    _scope.cancel();
    _unwatchChecks();
    _loadWait?.cancel();
  }

  /// The drop's second step (Ruling 3D-16, I1): closed, its fetch stopped
  /// and its scope cancelled, and its own references cleared: the sections it
  /// shows, the snapshot's among them, the cut fetch a resume would need, and
  /// the view.
  @override
  void drop() {
    close();
    _clear();
    _view = null;
    _resolution = null;
  }

  // -- Its life (Ruling 3D-16) -----------------------------------------------

  /// Home was left (`ref.onCancel`): the fetch that runs is cut, so nothing
  /// of Home's holds a lane while another screen shows; what landed stays. A
  /// return not run yet asks nothing, and the shapes learnt are written. It
  /// touches neither `ref` nor `state`.
  @override
  void leave() {
    _returning = false;
    _writeLearnt();
    cut();
  }

  /// Home came back (`ref.onResume`, at a pop's start or the tab's return):
  /// its return decides a microtask on (Ruling 3D-37(a)). The view, which
  /// the feed keeps active while it lives, has given the hidden feed every
  /// value meanwhile, so the return decides on the view as it stands. The
  /// microtask lets a read, whose momentary listen resumes and cancels the
  /// feed within one call, ask nothing; and it leaves no timer. It touches
  /// neither `ref` nor `state`.
  void back() {
    if (_closed) return;
    _returning = true;
    final at = ++_returns;
    scheduleMicrotask(() {
      if (at != _returns) return;
      _returning = false;
      if (shown) _comeBack();
    });
  }

  /// Home's return (Ruling 3D-16, with Ruling 3D-35(d)): one fetch at most,
  /// the first that applies:
  /// 1. a load due (a Retry's, a check cleared while Home was hidden, or this
  ///    start's first load), or a cut load, whatever cut it (Ruling 3D-33(b)):
  ///    a load at `onScreen`, a cut one resumed where it stopped;
  /// 2. else, when what shows is stale, a refresh at `onScreen`, resuming a
  ///    cut refresh, since a cut refresh leaves `fetchedAt` as it was
  ///    (M11(b)); it answers a [refreshIfStale] called while Home was hidden
  ///    (N4), asking with the entry's registration as it stands;
  /// 3. else a cut registration refresh, or a new registration since the
  ///    last fetch asked: a refresh at `background`, the cut one resumed
  ///    where it stopped.
  /// A cut fetch asks again whole at a newer registration (N9).
  void _comeBack() {
    _hideLeftCheck();
    final provider = _readyToFetch;
    if (provider == null) return;
    final cut = _cutFetch;
    if (_loadDue || !_loadAsked) {
      _load(provider);
    } else if (cut != null && cut.load) {
      resume(priority: CallPriority.onScreen);
    } else if (_stale) {
      _refresh(provider, CallPriority.onScreen);
    } else if (cut != null) {
      resume(priority: CallPriority.background);
    } else if (provider.registration != _askedWith) {
      _fetchHome(provider, load: false, priority: CallPriority.background);
    }
  }

  /// [HomeFeed.refreshIfStale]: while Home shows, a refresh at `onScreen`
  /// when what shows is stale and the choice resolves ready with no fetch
  /// running, resuming a cut refresh. While Home is hidden, or its return
  /// waits, nothing: the return runs the same check (N4).
  void refreshIfStale() {
    if (!_asking || !_stale) return;
    if (_readyToFetch case final provider?) {
      _refresh(provider, CallPriority.onScreen);
    }
  }

  /// The chosen entry while a fetch may start: the provider shown, its
  /// snapshot read, the view resolving it ready, and no fetch running.
  HomeProvider? get _readyToFetch => switch (_resolution) {
    HomeReady(:final provider)
        when !_closed &&
            _mode == _Mode.shown &&
            _snapshotRead &&
            _fetch == null =>
      provider,
    _ => null,
  };

  /// A refresh of [provider] at [priority]: the cut one resumed where it
  /// stopped, else a new one, asking with the entry's registration as it
  /// stands.
  void _refresh(HomeProvider provider, CallPriority priority) {
    if (_cutFetch != null) {
      resume(priority: priority);
    } else {
      _fetchHome(provider, load: false, priority: priority);
    }
  }

  /// Whether what shows is stale: it shows loaded, and the fetch that set
  /// [_fetchedAt] ended at least [kHomeFeedMaxAge] ago, by package:clock.
  bool get _stale {
    final fetchedAt = _fetchedAt;
    return _phase == HomeFeedPhase.loaded &&
        fetchedAt != null &&
        !clock.now().isBefore(fetchedAt.add(kHomeFeedMaxAge));
  }

  // -- How a load shows ------------------------------------------------------

  /// The load that runs, or begins, shows as [next] from here on, a quiet one
  /// for [kHomeQuietLoad] at most; or none runs, and it is [HomeLoad.shown].
  void _setLoad(HomeLoad next) {
    _loadShows = next;
    _loadWait?.cancel();
    if (next == HomeLoad.quiet) _waitLoad();
  }

  /// [_setLoad], said where it changes anything.
  void _showLoad(HomeLoad next) {
    final before = _loadShows;
    _setLoad(next);
    if (next != before) _emitShown();
  }

  /// Says in [kHomeQuietLoad] how the load stands by then.
  void _waitLoad() => _loadWait = Timer(kHomeQuietLoad, _loadWaited);

  /// The load has run for [kHomeQuietLoad] and shows; or something else ended
  /// its calls that long ago, and nothing has resumed it: with the choice
  /// ready, nothing will by itself ([_resolveAgain]), so it shows as stopped.
  void _loadWaited() => _showLoad(
    _fetch == null && _resolution is HomeReady
        ? HomeLoad.stopped
        : HomeLoad.shown,
  );

  /// Asks the device, as the load [fetch] begins over titles Home has already,
  /// whether it has a connection (plan 3I, decision 22). What lands meanwhile,
  /// or the load's end, says more than the answer.
  void _askConnection(_Fetch fetch) {
    if (_sections.isEmpty) return;
    unawaited(
      _probe.isOffline().then((offline) {
        if (!_runs(fetch) || fetch.ended || fetch.landed.isNotEmpty) return;
        if (offline) {
          _showLoad(HomeLoad.offline);
        } else if (_loadShows == HomeLoad.offline) {
          _showLoad(HomeLoad.shown);
        }
      }),
    );
  }

  // -- A site's check (plan 3I, decision 23) ---------------------------------

  /// Listens to the host checks' changes while a load runs that started at
  /// [since], or after it failed on a check, and reads them once right after:
  /// before the checks are ready each read of their changes is a stream of its
  /// own, which forwards only from readiness on, so a check that changed before
  /// the listen reached them still counts (Ruling 3D-32).
  void _watchChecks(DateTime since) {
    _unwatchChecks();
    _checkSince = since;
    _checkWatch = _checks.changes.listen((_) => _onCheckChange());
    _onCheckChange();
  }

  void _onCheckChange() {
    final since = _checkSince;
    if (_closed || since == null) return;
    if (_phase == HomeFeedPhase.failed) return _followCheck(since);
    if (_fetch case final fetch? when fetch.load) _meetCheck(fetch);
  }

  /// A change of the host checks while the load [fetch] runs: the newest check
  /// in its way shows, the first of them once it has lasted [kHomeCheckAfter]
  /// ([waited]); with none in its way, none.
  void _meetCheck(_Fetch fetch, {bool waited = false}) {
    _checkWait?.cancel();
    _checkWait = null;
    final met = _newestCheck(fetch);
    if (met == null) {
      _checkBegan = null;
      return _showCheck(null);
    }
    final began = _checkBegan ??= met.since;
    if (_check == null && !waited) {
      final left = kHomeCheckAfter - clock.now().difference(began);
      if (left > Duration.zero) {
        _checkWait = Timer(
          left < kHomeCheckAfter ? left : kHomeCheckAfter,
          () => _meetCheck(fetch, waited: true),
        );
        return;
      }
    }
    _showCheck(HomeCheck.of(met));
  }

  /// A change of the host checks after the last load, which started at [since],
  /// failed on [_check]: where it stands now shows; once it has cleared, a load
  /// at `onScreen` (R3-72). While Home is hidden, or its return waits, the
  /// clear is noted, and the load runs at the return (M11(a)).
  void _followCheck(DateTime since) {
    final shown = _check;
    if (shown == null) return _unwatchChecks();
    HostCheck? latest;
    for (final check in _checks.since(since)) {
      if (check.host != shown.host) continue;
      if (latest == null || !check.metAt.isBefore(latest.metAt)) {
        latest = check;
      }
    }
    if (latest == null) return;
    if (latest.state != HostCheckState.cleared) {
      return _showCheck(HomeCheck.of(latest));
    }
    _unwatchChecks();
    if (_resolution case HomeReady(:final provider) when _asking) {
      return _load(provider);
    }
    _loadDue = true;
  }

  void _showCheck(HomeCheck? check) {
    if (check == _check) return;
    _check = check;
    _emitShown();
  }

  /// Takes back the check a load showed when it was cut: nothing follows it any
  /// more. A resumed load shows it again, at once, while it stands.
  void _hideLeftCheck() {
    if (_phase == HomeFeedPhase.loading && _fetch == null) _showCheck(null);
  }

  /// Stops listening to the host checks' changes.
  void _unwatchChecks() {
    final watch = _checkWatch;
    _checkWatch = null;
    _checkSince = null;
    _checkBegan = null;
    _checkWait?.cancel();
    _checkWait = null;
    if (watch != null) unawaited(watch.cancel());
  }

  /// Stops listening, and holds no check.
  void _dropCheck() {
    _unwatchChecks();
    _check = null;
  }
}

/// [snapshot]'s sections as the feed shows them (Ruling 3D-15, not live):
/// each title's target made again of [origin] and its address (Ruling 3D-5);
/// a title with a blank address left out, then 40 kept; a section left with
/// none, or of a key seen already, left out; 24 at most. Each in the shape it
/// was stored in, told by the poster it shows unless it was to be judged again.
List<HomeSection> _sectionsOf(HomeSnapshot snapshot, ProviderOrigin origin) {
  final sections = <HomeSection>[];
  final keys = <String>{};
  for (final section in snapshot.sections) {
    if (keys.contains(section.key)) continue;
    final items = <BrowseItem>[];
    for (final item in section.items) {
      if (item.address.trim().isEmpty) continue;
      items.add(_itemOf(item, origin));
      if (items.length == kHomeFeedMaxItems) break;
    }
    if (items.isEmpty) continue;
    keys.add(section.key);
    final shape = switch (section.wide) {
      null => null,
      true => RowShape.wide,
      false => RowShape.posters,
    };
    sections.add(
      HomeSection(
        section.key,
        List.unmodifiable(items),
        shape: shape,
        judgedBy: shape == null || section.judgeAgain
            ? null
            : shapeTitleOf(items)?.posterUrl,
      ),
    );
    if (sections.length == kHomeFeedMaxSections) break;
  }
  return List.unmodifiable(sections);
}

/// [section] as a snapshot keeps it (Ruling 3D-5): its key, and each title's
/// address, name, art addresses, type, year and score exactly as they
/// landed, with no header, which a snapshot keeps none of (D5), and its shape,
/// if known. A title whose target is no provider's, which Home's sources never
/// give, is left out.
HomeSnapshotSection _snapshotSectionOf(HomeSection section) =>
    HomeSnapshotSection(
      section.key,
      [
        for (final item in section.items)
          if (item.target case ProviderTitle(:final address))
            HomeSnapshotItem(
              address: address,
              title: item.title,
              posterUrl: item.posterUrl,
              backdropUrl: item.backdropUrl,
              logoUrl: item.logoUrl,
              type: item.type?.name,
              year: item.year,
              score: item.score,
            ),
      ],
      wide: section.shape == null ? null : section.shape == RowShape.wide,
      judgeAgain: section.shape != null && section.toJudge != null,
    );

/// Runs [write], one of the feed's writes, and lets it fail: its error,
/// thrown at once or its future's, reaches no zone, and the write changes
/// nothing (M11(e)).
Future<void> _quietly(Future<Object?> Function() write) async {
  try {
    await write();
  } on Object {
    // A write that fails changes nothing on screen: the next one writes
    // again.
  }
}

/// [item] of [origin]'s home as a [BrowseItem]: its target
/// `ProviderTitle(origin.plugin, address, provider: origin.provider, name:
/// title)`, its art as stored, and no header, which the snapshot keeps none
/// of (D5).
BrowseItem _itemOf(HomeSnapshotItem item, ProviderOrigin origin) => BrowseItem(
  title: item.title,
  target: ProviderTitle(
    origin.plugin,
    item.address,
    provider: origin.provider,
    name: item.title,
  ),
  posterUrl: item.posterUrl,
  backdropUrl: item.backdropUrl,
  logoUrl: item.logoUrl,
  type: _contentTypes[item.type],
  year: item.year,
  score: item.score,
);

/// The content types by name, as a snapshot stores them.
final Map<String, MultimediaContentType> _contentTypes = MultimediaContentType
    .values
    .asNameMap();
