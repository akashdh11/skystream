// Plan 3E's fakes for Home's controller and screen (Task 3E-2b), which Home's
// tests share: the feed, the choice and Continue watching held at what a test
// gives, the overrides that put Home in a state, builders of its data, and
// Continue watching's two shapes that only Riverpod makes, loading with what
// it held; and the devices Home's TV-low cases run on (plan 3E's levers,
// Ruling 3E-24). Plan 3H's (Task 3H-5): the synced feed and Home's synced-row
// hint held at what a test gives, and a synced item. Every package, provider,
// title and address is made up.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, AsyncError, AsyncLoading, AsyncValue, ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        ProviderTitle,
        SafeStartDecision,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show BookmarkStore, ForYouTitle, HistoryEntry, HistoryStore;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider, historyStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupTimeline, startupTimelineProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/for_you/for_you.dart'
    show ForYou, forYouProvider;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/playback/other_player.dart'
    show OtherPlayer, otherPlayerProvider;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedProgressFeed,
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        syncedProgressFeedProvider;
import 'package:skystream/features/home/application/home_picker_kind.dart';
import 'package:skystream/features/home/application/home_synced_hint.dart';

import '../../../common/home/support/home_fakes.dart'
    show alphaBase, checkWanted, homeSection;
import '../../developer/support/fakes.dart' show FakeNavigator;

/// Home's feed held at what a test gives: [build] gives the state it was made
/// with, and [emit] another, as the feed's own changes do. Its [retry],
/// [refresh], [refreshIfStale] and [release] are each noted in [calls], and do
/// nothing else; a refresh ends when a test completes what [holdRefresh] gave, or
/// at once without one.
base class FixedHomeFeed extends HomeFeed {
  FixedHomeFeed(this._initial);

  final HomeFeedState _initial;

  /// Each call of `retry`, `refresh`, `refreshIfStale` and `release`, by its
  /// name, in order.
  final calls = <String>[];

  Completer<void>? _refreshing;

  /// Holds every [refresh] from now on until what it gives is completed.
  Completer<void> holdRefresh() => _refreshing = Completer<void>();

  @override
  HomeFeedState build() => _initial;

  /// Gives [next], as the feed's own changes do.
  void emit(HomeFeedState next) => state = next;

  @override
  void retry() => calls.add('retry');

  @override
  Future<void> refresh() {
    calls.add('refresh');
    return _refreshing?.future ?? Future<void>.value();
  }

  @override
  void refreshIfStale() => calls.add('refreshIfStale');

  @override
  void release() => calls.add('release');
}

/// Home's choice held at what a test gives: [build] gives the state it was
/// made with. A choice made through it is noted in [calls], as
/// `choose <id>` or `chooseNothing`, and then held, as the real choice holds
/// it; nothing is written.
///
/// Like the real choice, [choose] throws an [ArgumentError] at the call for an
/// entry that isn't ready (Ruling 3D-42(a)), noting nothing and holding what
/// it held.
final class FixedHomeChoice extends HomeChoice {
  FixedHomeChoice(this._initial);

  final HomeChoiceState _initial;

  /// Each choice made through it, in order: `choose <id>` or `chooseNothing`.
  final calls = <String>[];

  @override
  HomeChoiceState build() => _initial;

  @override
  Future<void> choose(HomeProvider provider) {
    if (provider.state != SearchableState.ready) {
      throw ArgumentError.value(
        provider,
        'provider',
        'not ready (${provider.state.name}): a picker offers ready entries '
            'alone',
      );
    }
    calls.add('choose ${provider.id}');
    state = HomeChosen(provider.id);
    return Future<void>.value();
  }

  @override
  Future<void> chooseNothing() {
    calls.add('chooseNothing');
    state = const HomeShowsNothing();
    return Future<void>.value();
  }
}

/// Continue watching held at what a test gives (Ruling 3D-39(d): a notifier
/// factory, never a stream function): a list ([FixedContinueWatching.new]),
/// no value ([FixedContinueWatching.none]), as before the data layer is
/// ready, or an error with no value ([FixedContinueWatching.failing]), as a
/// history read that failed and is no longer retried.
///
/// Each is there from its build: it sets its value then, and its stream gives
/// nothing. [give] and [fail] set another. [reload] builds it again, as the
/// drop's invalidation, or Riverpod's retry, does: it then holds what it held
/// as loading, a list or an error with it, until [give] or [fail].
final class FixedContinueWatching extends ContinueWatching {
  /// Continue watching holding [items].
  FixedContinueWatching(List<ContinueWatchingItem> items)
    : _initial = AsyncData(items);

  /// Continue watching with no value: not known yet.
  FixedContinueWatching.none() : _initial = null;

  /// Continue watching that failed with [error], with no value before it.
  FixedContinueWatching.failing(Object error)
    : _initial = AsyncError(error, StackTrace.empty);

  final AsyncValue<List<ContinueWatchingItem>>? _initial;

  /// Whether the next build is [reload]'s, which keeps what Riverpod carries.
  bool _reloading = false;

  @override
  Stream<List<ContinueWatchingItem>> build() {
    final held = StreamController<List<ContinueWatchingItem>>();
    ref.onDispose(held.close);
    final initial = _initial;
    if (!_reloading && initial != null) state = initial;
    _reloading = false;
    return held.stream;
  }

  /// Holds [items].
  void give(List<ContinueWatchingItem> items) => state = AsyncData(items);

  /// Holds [error], with whatever list it held before as its value.
  void fail(Object error) => state = AsyncError(error, StackTrace.empty);

  /// Builds it again: from its next flush it holds what it held as loading,
  /// as Riverpod carries a value or an error across a rebuild.
  void reload() {
    _reloading = true;
    ref.invalidateSelf();
  }
}

/// The synced feed held at what a test gives (plan 3H, Task 3H-5): [build]
/// gives the state it was made with, and [give] another, as the feed's own
/// changes do. Its build is its own: it starts no sync and reads no secure
/// store, client, idle scheduler or client id, the real feed's life being
/// Task 3H-3b's.
///
/// - [builds] counts its builds. The feed is kept alive, so a tab's return
///   builds it no more (M8).
/// - [remove] notes its item in [removeCalls], then answers the first of
///   [removeAnswers], taken as it is asked, or true when none is queued. A
///   test holds a remove open by queuing a future it completes later. An
///   answer of true gives the list that shows without the item's title, by
///   its target's kind and id, its `fetchedAt` kept, as the feed's own
///   remove does.
/// - [life] notes each `ref.onCancel` and `ref.onResume`, in order, as
///   `cancel` and `resume`: the feed left with no active listener, as when
///   Home is left, and given one back (Ruling 3H-6).
final class FixedSyncedProgress extends SyncedProgressFeed {
  FixedSyncedProgress(this._initial);

  final SyncedProgressState _initial;

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// How many times it was built: what the double recorded, for a test to
  /// read, never the feed's state. Hence the ignore above this comment, where
  /// the diagnostic starts; an analyzer plugin's diagnostics are filtered only
  /// by an ignore that names the plugin.
  int builds = 0;

  /// What each remove answers, in order, each taken as it is asked: true,
  /// every playback id gone, or false, the title left as it was.
  final removeAnswers = <FutureOr<bool>>[];

  /// Each item a remove was asked for, in order.
  final removeCalls = <SyncedItem>[];

  /// Each `ref.onCancel` and `ref.onResume`, in order: `cancel` and `resume`.
  final life = <String>[];

  @override
  SyncedProgressState build() {
    builds++;
    ref
      ..onCancel(() => life.add('cancel'))
      ..onResume(() => life.add('resume'));
    return _initial;
  }

  /// Gives [next], as the feed's own changes do.
  void give(SyncedProgressState next) => state = next;

  @override
  Future<bool> remove(SyncedItem item) async {
    removeCalls.add(item);
    // Taken at the call, so the answers go to the removes in their order.
    final next = removeAnswers.isEmpty ? true : removeAnswers.removeAt(0);
    final answer = await next;
    if (!answer || !ref.mounted) return answer;
    if (state case SyncedShown(:final items, :final fetchedAt)) {
      final target = item.target;
      state = SyncedShown(
        items: List.unmodifiable([
          for (final shown in items)
            if (shown.target.kind != target.kind ||
                shown.target.id != target.id)
              shown,
        ]),
        fetchedAt: fetchedAt,
      );
    }
    return answer;
  }
}

/// The kind Home's provider picker shows, held at what a test gives (plan 3I,
/// Task 3I-4): nothing is read or written.
final class FixedHomePickerKind extends HomePickerKind {
  FixedHomePickerKind(this._initial);

  final ProviderKind? _initial;

  @override
  ProviderKind? build() => _initial;

  @override
  Future<void> choose(ProviderKind? kind) async => state = kind;
}

/// Home's synced-row hint held at what a test gives (plan 3H, Task 3H-5):
/// [build] gives the value it was made with. Each note is noted in [notes],
/// in order, and held, as the real hint holds it; nothing is read or
/// written.
final class FixedSyncedRowHint extends HomeSyncedRowHint {
  FixedSyncedRowHint(this._initial);

  final bool _initial;

  /// Each note made through it, in order.
  final notes = <bool>[];

  @override
  bool build() => _initial;

  @override
  Future<void> note(bool shown) {
    notes.add(shown);
    state = shown;
    return Future<void>.value();
  }
}

/// "For you" held at what a test gives (batch 2, part E): nothing is read, and
/// nothing is reckoned. "Not interested" and its Undo take a title out and put it
/// back, and fail all the same once a test has it [refuse], as the preferences do.
/// Each is noted in [calls], as Home's leaving is.
final class FixedForYou extends ForYou {
  FixedForYou(this._initial);

  final List<ForYouTitle>? _initial;
  late List<ForYouTitle>? _all = _initial;

  final calls = <String>[];

  Object? _refusal;

  /// Has each write fail with [error] from now on.
  void refuse(Object error) => _refusal = error;

  @override
  List<ForYouTitle>? build() => _initial;

  /// Holds [titles].
  void give(List<ForYouTitle>? titles) => state = _all = titles;

  @override
  Future<List<ForYouTitle>> known() async => state ?? const [];

  @override
  Future<void> notInterested(TmdbTitle title) =>
      _write('not', title, out: true);

  @override
  Future<void> interestedAgain(TmdbTitle title) =>
      _write('again', title, out: false);

  Future<void> _write(String name, TmdbTitle title, {required bool out}) async {
    calls.add('$name ${title.kind.name}/${title.id}');
    state = [
      for (final one in _all ?? const <ForYouTitle>[])
        if (!out || one.id != title.id) one,
    ];
    if (_refusal case final refusal?) throw refusal;
  }

  @override
  void homeGone() => calls.add('gone');
}

/// A synced item, made up (plan 3H, Task 3H-5): the title [title], the TMDB
/// title [kind] [id] its target (`TmdbTitle(kind, id, name: title)`), watched
/// to [progress], at [season] and [episode] for an episode, with
/// [playbackIds], [posterUrl] and [imdbId], paused at [pausedAt], else at
/// 10:00 UTC on 2026-11-26.
SyncedItem syncedItem({
  int id = 1,
  TmdbKind kind = TmdbKind.movie,
  String title = 'Stand-in Film 1',
  double progress = 0.5,
  int? season,
  int? episode,
  List<int> playbackIds = const [100],
  String? posterUrl,
  String? imdbId,
  DateTime? pausedAt,
}) => SyncedItem(
  target: TmdbTitle(kind, id, name: title),
  title: title,
  playbackIds: playbackIds,
  posterUrl: posterUrl,
  progress: progress,
  season: season,
  episode: episode,
  imdbId: imdbId,
  pausedAt: pausedAt ?? DateTime.utc(2026, 11, 26, 10),
);

/// The overrides that put Home in a state, for its controller's and its
/// screen's tests:
/// - the choice held at [choice] ([FixedHomeChoice]);
/// - the Home-providers view at [view], or with no value, as before the data
///   layer is ready;
/// - the feed at [feed] ([FixedHomeFeed]), else at what the feed's own build
///   gives for [choice] before the data layer is ready: idle, idle on None,
///   or restoring;
/// - Continue watching holding [continueWatching], or with no value
///   ([FixedContinueWatching]);
/// - the app's navigator, [navigator] or a [FakeNavigator];
/// - the bookmark and history stores, [bookmarks] and [history], when given;
/// - this launch's safe-start decision, as start-up settles it before the
///   first frame: one that leaves extensions out when [safeStart], else a
///   launch as usual (Ruling 3E-36, M3);
/// - this launch's start-up timeline, [timeline] or a new one, as start-up
///   makes it before the first frame: Home marks its first frame of saved
///   rows there (plan 3E, Ruling 3E-22);
/// - the device's facts, [facts], as start-up reads them before the first
///   frame: [homePhoneFacts] unless a case gives others, a device no TV-low
///   rule of Home's takes for TV-low (plan 3E's levers, Ruling 3E-24), so a
///   TV preset lays Home out as a TV of another class does;
/// - the synced feed at [synced] ([FixedSyncedProgress]), signed out unless
///   a case gives another, as a build with no client id is: no sync starts
///   and no secure store is read (plan 3H, Task 3H-5);
/// - Home's synced-row hint at [syncedExpected] ([FixedSyncedRowHint]):
///   false, a fresh install's, unless a case gives true, as Home that showed
///   the row last has it; no preference is read or written;
/// - "For you" at [forYou] ([FixedForYou]): no title, unless a case gives some, and
///   nothing is reckoned;
/// - the player every play goes to, [otherPlayer], or the app's own, which the
///   hero's button reads for its word: no preference is read for it either.
List<Override> homeScreenOverrides({
  HomeChoiceState choice = const HomeUnchosen(),
  AsyncValue<HomeProviders>? view,
  Stream<HomeProviders>? views,
  HomeFeedState? feed,
  List<ContinueWatchingItem>? continueWatching,
  FakeNavigator? navigator,
  BookmarkStore? bookmarks,
  HistoryStore? history,
  bool safeStart = false,
  StartupTimeline? timeline,
  DeviceFacts facts = homePhoneFacts,
  SyncedProgressState synced = const SyncedSignedOut(),
  bool syncedExpected = false,
  List<ForYouTitle>? forYou = const [],
  ProviderKind? pickerKind,
  OtherPlayer? otherPlayer,
}) => [
  homeChoiceProvider.overrideWith(() => FixedHomeChoice(choice)),
  if (views != null)
    homeProvidersProvider.overrideWith((_) => views)
  else
    homeProvidersProvider.overrideWithValue(
      view ?? const AsyncLoading<HomeProviders>(),
    ),
  homeFeedProvider.overrideWith(() => FixedHomeFeed(feed ?? _feedOf(choice))),
  continueWatchingProvider.overrideWith(
    () => continueWatching == null
        ? FixedContinueWatching.none()
        : FixedContinueWatching(continueWatching),
  ),
  appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
  if (bookmarks != null) bookmarkStoreProvider.overrideWithValue(bookmarks),
  if (history != null) historyStoreProvider.overrideWithValue(history),
  safeStartDecisionProvider.overrideWithValue(
    safeStart ? _leavesExtensionsOut : SafeStartDecision.normal,
  ),
  startupTimelineProvider.overrideWithValue(timeline ?? StartupTimeline()),
  deviceFactsProvider.overrideWithValue(facts),
  syncedProgressFeedProvider.overrideWith(() => FixedSyncedProgress(synced)),
  homeSyncedRowHintProvider.overrideWith(
    () => FixedSyncedRowHint(syncedExpected),
  ),
  forYouProvider.overrideWith(() => FixedForYou(forYou)),
  homePickerKindProvider.overrideWith(() => FixedHomePickerKind(pickerKind)),
  otherPlayerProvider.overrideWithValue(otherPlayer),
];

/// A phone of 4 GB, of the middle RAM class: the device [homeScreenOverrides]
/// gives Home unless a case gives another.
const homePhoneFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// TV-low (plan 3E, Ruling 3E-24): a TV stick of 1 GB, a TV of the low RAM
/// class, where Home builds no rail beyond its view (lever 1) and its hero
/// decodes its backdrops at ¾ (lever 2).
const tvLowFacts = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: true,
  totalRamMb: 1024,
);

/// A TV of 4 GB, of the middle class: a TV that is not TV-low.
const tvMidFacts = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A phone of 1 GB: of the low class, and no TV, so not TV-low.
const phoneLowFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 1024,
);

/// A launch that leaves extensions out, after three that never finished
/// starting.
const _leavesExtensionsOut = SafeStartDecision(
  skipExtensions: true,
  failedStarts: 3,
);

/// What the feed's own build gives for [choice] before the data layer is
/// ready.
HomeFeedState _feedOf(HomeChoiceState choice) => switch (choice) {
  HomeUnchosen() => const HomeFeedIdle(),
  HomeShowsNothing() => const HomeFeedIdle(nothing: true),
  HomeChosen(:final providerId) => HomeFeedShown(
    providerId: providerId,
    name: homeProviderNameOf(providerId),
    phase: HomeFeedPhase.restoring,
  ),
};

/// [provider]'s home as it shows: [sections] sections of [items] titles
/// each, keyed `Section 1` up, as [homeSection] makes them, live unless
/// [live] is false, at [phase], a load showing as [load], with [failure], and with [checkHost]'s check,
/// which wants a person.
///
/// With no [posters], its titles carry no poster: Home's rails draw a
/// card's poster through an `NfArtworkScope` (Task 3E-7), which the real
/// router's harness has none of (Ruling 3B-33, M3), so a case over it gives
/// titles with none.
HomeFeedShown rowsFeed({
  int sections = 3,
  int items = 20,
  HomeProvider provider = alphaBase,
  bool live = true,
  bool posters = true,
  HomeFeedPhase phase = HomeFeedPhase.loaded,
  HomeLoad load = HomeLoad.shown,
  FailureReason? failure,
  String? checkHost,
}) => HomeFeedShown(
  providerId: provider.id,
  name: provider.name,
  provider: provider,
  sections: [
    for (var s = 1; s <= sections; s++)
      switch (homeSection('Section $s', items, of: provider, live: live)) {
        final section when posters => section,
        final section => HomeSection(section.key, [
          for (final item in section.items)
            BrowseItem(
              title: item.title,
              target: item.target,
              type: item.type,
              year: item.year,
            ),
        ], live: section.live),
      },
  ],
  phase: phase,
  load: load,
  failure: failure,
  check: checkWanted(checkHost),
);

/// A card of Continue watching: a movie of [provider]'s, played [at] minutes
/// past 10:00 on 2026-11-26, `Watched <at>` unless [title] is given, its
/// target the provider's title at its address, labelled with the provider's
/// name. A SkyStream base provider's row, as its history stamps it.
ContinueWatchingItem continueItem({
  int at = 1,
  String? title,
  HomeProvider provider = alphaBase,
  int positionMs = 600000,
}) {
  final name = title ?? 'Watched $at';
  final row = HistoryEntry(
    titleUrl: 'https://home.test/watched/$at',
    title: name,
    posterUrl: 'https://img.home.test/watched/$at.jpg',
    contentType: 'movie',
    provider: provider.plugin.id,
    positionMs: positionMs,
    durationMs: 3600000,
    updatedAtMs: DateTime(2026, 11, 26, 10, at).millisecondsSinceEpoch,
  );
  return ContinueWatchingItem(
    row,
    ProviderTitle(
      provider.plugin,
      row.titleUrl,
      provider: provider.provider,
      name: name,
    ),
    providerLabel: provider.name,
  );
}

/// A SkyStream plugin's base provider called [name], ready: its package
/// `dev.skystream.home.<name>`, lowercased, at its first registration.
HomeProvider readyEntry(String name) {
  final package = 'dev.skystream.home.${name.toLowerCase()}';
  return HomeProvider(
    id: 'skystream:$package',
    plugin: ExtensionId(ExtensionSystem.skystream, package),
    name: name,
    registration: '1',
    state: SearchableState.ready,
  );
}

/// Continue watching as Riverpod holds it once built again after it held
/// [previous]: loading, with [previous] as its value and no error (M5: the
/// drop's `[]` carried across its rebuild).
AsyncValue<List<ContinueWatchingItem>> continueWatchingReloaded(
  List<ContinueWatchingItem> previous,
) {
  final container = ProviderContainer(
    overrides: [
      continueWatchingProvider.overrideWith(
        () => FixedContinueWatching(previous),
      ),
    ],
  );
  try {
    container.listen(continueWatchingProvider, (_, _) {});
    (container.read(continueWatchingProvider.notifier) as FixedContinueWatching)
        .reload();
    return container.read(continueWatchingProvider);
  } finally {
    container.dispose();
  }
}

/// Continue watching as Riverpod's default retry holds a history read that
/// failed with [error], an exception (Riverpod retries no `Error`): loading,
/// with that error, for about 38 s over its ten tries (Ruling 3E-29, S1).
AsyncValue<List<ContinueWatchingItem>> continueWatchingRetrying(
  Exception error,
) {
  final container = ProviderContainer(
    overrides: [
      continueWatchingProvider.overrideWith(() => _ThrowingHistory(error)),
    ],
  );
  try {
    return container.listen(continueWatchingProvider, (_, _) {}).read();
  } finally {
    // Its retry's timer goes with it.
    container.dispose();
  }
}

/// Continue watching whose build fails with [error].
final class _ThrowingHistory extends ContinueWatching {
  _ThrowingHistory(this.error);

  final Exception error;

  @override
  Stream<List<ContinueWatchingItem>> build() => throw error;
}
