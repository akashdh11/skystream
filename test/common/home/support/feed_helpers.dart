// The helpers plan 3D's three feed test files share (Ruling 3D-36):
// home_feed_test.dart, home_feed_write_test.dart and home_feed_life_test.dart.
// The clock, a case's testWidgets, settling, the choice, the view a case
// gives, a listener of the feed, sections, snapshots and the view's entries.
// Every package, plugin, provider, title and address is made up.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ProviderTitle;
import 'package:sky_data/sky_data.dart'
    show HomeSnapshot, HomeSnapshotItem, HomeSnapshotSection, Preferences;
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedShown, HomeFeedState, HomeSection, homeFeedProvider;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeProviders;

import '../../../app/support/test_preferences.dart';
import 'home_fakes.dart';

/// 2026-11-26 10:00: the clock in every feed case, at its start.
final ten = DateTime(2026, 11, 26, 10);

/// 9:00 that day: when the snapshots a case stores first were saved.
final nine = DateTime(2026, 11, 26, 9);

/// The feed's case [description]: a testWidgets whose [body] runs with the
/// clock fixed at 10:00.
void feedTest(
  String description,
  Future<void> Function(WidgetTester tester) body,
) => testWidgets(
  description,
  (tester) => withClock(Clock.fixed(ten), () => body(tester)),
);

/// The feed's case [description] whose clock the case moves: [body] runs
/// with the clock at 10:00 until it calls its `at` with another time.
void feedTestMoving(
  String description,
  Future<void> Function(WidgetTester tester, void Function(DateTime) at) body,
) => testWidgets(description, (tester) {
  var now = ten;
  return withClock(Clock(() => now), () => body(tester, (next) => now = next));
});

/// Lets what is in flight land: the microtasks, and the zero-time timers the
/// providers rebuild and the view makes at, a few turns. A pump with no
/// duration runs microtasks alone.
Future<void> settle(WidgetTester tester) async {
  for (var turn = 0; turn < 6; turn++) {
    await tester.pump(Duration.zero);
  }
}

/// Preferences holding [provider] as Home's choice, and [name] as its stored
/// name when given.
Future<Preferences> chosen(HomeProvider provider, {String? name}) =>
    testPreferences({
      'active_provider_id': provider.id,
      'active_provider_name': ?name,
    });

/// A Home-providers view the case gives, closed after it: not waited for,
/// since a stream nobody listened to never delivers its end.
StreamController<HomeProviders> homeViews() {
  final views = StreamController<HomeProviders>();
  addTearDown(() => unawaited(views.close()));
  return views;
}

/// Each state the feed gives, from its first, as a listener hears them.
List<HomeFeedState> listenToFeed(ProviderContainer container) {
  final states = <HomeFeedState>[];
  container.listen(
    homeFeedProvider,
    (_, next) => states.add(next),
    fireImmediately: true,
  );
  return states;
}

/// The feed's state, shown.
HomeFeedShown shownIn(ProviderContainer container) =>
    container.read(homeFeedProvider) as HomeFeedShown;

/// [provider]'s section [key] of [count] titles, as its snapshot shows it.
HomeSection storedSection(String key, HomeProvider provider, [int count = 3]) =>
    homeSection(key, count, of: provider);

/// [provider]'s section [key] of [count] titles, as it lands live.
HomeSection liveSection(String key, HomeProvider provider, [int count = 2]) =>
    homeSection(key, count, of: provider, live: true);

/// The snapshot of [provider] holding [sections], saved [at] (9:00 unless
/// given): each title's words and addresses, and no header.
HomeSnapshot snapshotOf(
  HomeProvider provider,
  List<HomeSection> sections, {
  DateTime? at,
}) => HomeSnapshot(
  providerId: provider.id,
  plugin: provider.plugin.key,
  savedAtMs: (at ?? nine).millisecondsSinceEpoch,
  sections: [
    for (final section in sections)
      HomeSnapshotSection(section.key, [
        for (final item in section.items)
          HomeSnapshotItem(
            address: (item.target as ProviderTitle).address,
            title: item.title,
            posterUrl: item.posterUrl,
            backdropUrl: item.backdropUrl,
            logoUrl: item.logoUrl,
            type: item.type?.name,
            year: item.year,
            score: item.score,
          ),
      ], wide: _wideOf(section.shape)),
  ],
);

/// [shape] as the stored home has it: null for a section not judged yet.
bool? _wideOf(RowShape? shape) => shape == null ? null : shape == RowShape.wide;

/// [provider] as the view lists it, with any of [name], [registration] and
/// [state] changed.
HomeProvider entryOf(
  HomeProvider provider, {
  String? name,
  String? registration,
  SearchableState? state,
}) => HomeProvider(
  id: provider.id,
  plugin: provider.plugin,
  provider: provider.provider,
  name: name ?? provider.name,
  pluginName: provider.pluginName,
  repositoryName: provider.repositoryName,
  registration: registration ?? provider.registration,
  state: state ?? provider.state,
);

/// The view's one plugin-wide entry for [provider]'s plugin, pending: the
/// plugin is still loading, as at start-up, or when CloudStream is switched
/// back on.
HomeProvider pendingOf(HomeProvider provider) => HomeProvider(
  id: provider.provider == null || provider.id.startsWith('skystream:')
      ? provider.plugin.key
      : 'cloudstream:${provider.plugin.id}',
  plugin: provider.plugin,
  name: provider.pluginName ?? provider.name,
  state: SearchableState.pending,
);
