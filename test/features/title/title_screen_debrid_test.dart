// Plan 4A, Task 4A-9b: a torrent picked on the title page with debrid set up
// goes through it while the panel is open, and plays once that has gone. A page
// that goes meanwhile takes the panel along, and nothing plays after.
//
// The debrid key is made up, and so is every address.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_data/sky_data.dart' show SecureStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        StremioQueryOutcome,
        StremioStream,
        StremioStreamsProgress,
        StremioVideo;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_service.dart'
    show debridServiceProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/sources/source_list.dart' show SourceList;
import 'package:skystream/features/title/title.dart';

import '../../support/app_golden.dart';
import '../../support/memory_preferences.dart';
import '../developer/support/fakes.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/title_screen_support.dart';

/// A Stremio series of [count] episodes, all in season 1, named "Episode 1",
/// "Episode 2" and on.
LoadedTitle _stremioSeries(int count) => stremioLoaded(
  type: 'series',
  id: 'tt0944947',
  videos: [
    for (var number = 1; number <= count; number++)
      StremioVideo(
        id: 'tt0944947:1:$number',
        title: 'Episode $number',
        season: 1,
        episode: number,
      ),
  ],
);

/// Picks [stream], add-on A's, in the page's sources panel: a tap on the stop
/// [from], Play or an episode, opens the panel, the add-on answers [stream],
/// and its row is tapped, which closes the panel, unless it waits on debrid, and
/// hands the pick to the page.
Future<void> _pickInPanel(
  WidgetTester tester,
  FakeSourcesCalls calls,
  StremioStream stream, {
  String from = 'title-find-streams',
}) async {
  await tester.tap(findStop(from));
  await tester.pumpAndSettle();
  _sendLink(calls, stream);
  await tester.pumpAndSettle();
  await tester.tap(findStop(linkStop(1)));
  await tester.pumpAndSettle();
}

/// Add-on A answers the panel that is open with [stream].
void _sendLink(FakeSourcesCalls calls, StremioStream stream) =>
    calls.stremioCalls.single.send(
      StremioStreamsProgress(
        streams: [stream],
        statuses: [stremioStatus(addonA, StremioQueryOutcome.links)],
        completedCount: 1,
        totalCount: 1,
      ),
    );

/// A secure store whose every read fails, as a locked keyring's does. It
/// counts the reads.
final class _LockedStore implements SecureStore {
  int reads = 0;

  @override
  Future<String?> read(String key) async {
    reads++;
    throw StateError('locked');
  }

  @override
  Future<void> write(String key, String value) async =>
      throw StateError('locked');

  @override
  Future<void> delete(String key) async => throw StateError('locked');
}

void main() {
  setUpAll(loadAppTestFonts);

  // -- Debrid (plan 4A, Task 4A-9b) ------------------------------------------

  // How the panel says it, and what ends it, is sources_panel_debrid_test.dart's.
  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets('${preset.name}: a torrent picked for an episode goes through '
        'debrid while the panel is there, and its link plays then', (
      tester,
    ) async {
      final calls = FakeSourcesCalls(nuvioActive: false);
      final service = FakeDebridService();
      final navigator = FakeNavigator();
      await pumpLoadedTitle(
        tester,
        loaded: _stremioSeries(20),
        calls: calls,
        navigator: navigator,
        preset: preset,
        more: debridOverrides(debridOn, service),
      );
      const stop = 'title-episode-1-3';
      final torrent = stremioTorrent(addonA);
      if (preset == FormFactorPreset.tv) {
        expectFocus('title-find-streams');
        // The order's button, then the first row's third card.
        await press(tester, 'DDRR');
        expectFocus(stop);
        await press(tester, 'O');
        await tester.pumpAndSettle();
        _sendLink(calls, torrent);
        await tester.pumpAndSettle();
        expectFocus(linkStop(1));
        await press(tester, 'O');
        await tester.pumpAndSettle();
      } else {
        await _pickInPanel(tester, calls, torrent, from: stop);
      }
      expect(find.byType(SourceList), findsOneWidget);
      expect(find.text('Checking debrid…'), findsOneWidget);
      expect(service.asked, [torrent.magnetUri]);
      expect(service.asks.single.isEpisode, isTrue);
      expect(navigator.launches, isEmpty, reason: 'the play waits on debrid');

      service.answer(debridLink);
      await tester.pumpAndSettle();
      expect(find.byType(SourceList), findsNothing);
      final launch = navigator.launches.single;
      expect(launch.episode?.episode, 3);
      expect(
        [for (final link in launch.preloadedStreams!) link.url],
        [debridLink.url, torrent.magnetUri],
      );
      if (preset == FormFactorPreset.tv) expectFocus(stop);
    });
  }

  testWidgets('a page that goes while debrid answers takes the panel along, '
      'and nothing plays when debrid answers', (tester) async {
    final calls = FakeSourcesCalls(nuvioActive: false);
    final service = FakeDebridService();
    final navigator = FakeNavigator();
    final titles = FakeTitleService();
    final loaded = stremioLoaded();
    final (:target, :view) = targetOf(loaded);
    // The title page is pushed over a page, as the app pushes it over the
    // shell, so there is something under it.
    final under = find.byKey(const ValueKey<String>('under'));
    await pumpAppScreen(
      tester,
      const SizedBox.expand(key: ValueKey<String>('under')),
      overrides: [
        ...titleOverrides(service: titles, views: Stream.value(view)),
        ...sourcesOverrides(calls),
        ...debridOverrides(debridOn, service),
        appNavigatorProvider.overrideWithValue(navigator),
      ],
    );
    unawaited(
      Navigator.of(tester.element(under)).push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => TitleScreen(target: target),
        ),
      ),
    );
    await tester.pumpAndSettle();
    titles.loads.single.answer(loaded);
    await tester.pumpAndSettle();
    await _pickInPanel(tester, calls, stremioTorrent(addonA));
    expect(service.asked, hasLength(1));

    // As a link from another app takes it.
    final page = pageKeyOf(tester);
    Navigator.of(tester.element(find.byType(TitleScreen)))
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen), findsNothing);
    expect(find.byType(SourceList), findsNothing);
    final app = containerOf(tester, under);
    expect(app.read(page.load.exists), isFalse);
    expect(app.read(page.shelf.exists), isFalse);
    expect(app.read(page.launch.exists), isFalse);
    expect(service.asks.single.scope.isCancelled, isTrue);

    service.answer(debridLink);
    await tester.pumpAndSettle();
    expect(navigator.launches, isEmpty);
    expect(tester.takeException(), isNull);
  });

  // The final review's M2: a Stremio torrent's pick waits for debrid's
  // settings' first read, with nothing on screen, debrid set up or not. The
  // panel's open starts that read, so a pick made after it meets no wait.
  testWidgets("debrid's settings start their first read as a Stremio title's "
      'panel opens, and a torrent picked after it meets no wait', (
    tester,
  ) async {
    // A slow secure store: its read takes 5 s from its start.
    const reading = Duration(seconds: 5);
    final calls = FakeSourcesCalls(nuvioActive: false);
    final service = FakeDebridService();
    final navigator = FakeNavigator();
    await pumpLoadedTitle(
      tester,
      loaded: stremioLoaded(),
      calls: calls,
      navigator: navigator,
      more: debridOverrides(debridOn, service, readTime: reading),
    );
    await tester.tap(findStop('title-find-streams'));
    await tester.pumpAndSettle();
    // The store answers while the panel is open, then the add-on does.
    await tester.pump(reading);
    final torrent = stremioTorrent(addonA);
    calls.stremioCalls.single.send(
      StremioStreamsProgress(
        streams: [torrent],
        statuses: [stremioStatus(addonA, StremioQueryOutcome.links)],
        completedCount: 1,
        totalCount: 1,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(findStop(linkStop(1)));
    await tester.pumpAndSettle();
    expect(service.asked, [
      torrent.magnetUri,
    ], reason: 'debrid is asked at once: the read has ended');
    expect(find.text('Checking debrid…'), findsOneWidget);

    service.answer(debridLink);
    await tester.pumpAndSettle();
    expect(
      navigator.launches.single.preloadedStreams!.first.url,
      debridLink.url,
    );
  });

  // Ruling 2I-23, I5, on the panel's read: a store that fails gives debrid
  // off at once, so a torrent picked then plays as it is.
  testWidgets("a secure store that fails as the panel's open reads it gives "
      'debrid off: a torrent picked plays as it is, at once', (tester) async {
    // The settings log the failure by its type; the console stays quiet. Put
    // back inside the body, since flutter_test checks the debug variables
    // before the tear-downs run (1E Ruling 26).
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    try {
      final store = _LockedStore();
      final calls = FakeSourcesCalls(nuvioActive: false);
      final service = FakeDebridService();
      final navigator = FakeNavigator();
      await pumpLoadedTitle(
        tester,
        loaded: stremioLoaded(),
        calls: calls,
        navigator: navigator,
        more: [
          // Without debrid's mark the store is asked, once (plan 6G, R14).
          preferencesProvider.overrideWithValue(MemoryPreferences()),
          secureStoreProvider.overrideWithValue(store),
          debridServiceProvider.overrideWithValue(service),
        ],
      );
      expect(store.reads, 0, reason: 'nothing reads it before the panel');
      await tester.tap(findStop('title-find-streams'));
      await tester.pumpAndSettle();
      expect(store.reads, 1, reason: "the panel's open reads it, once");

      final torrent = stremioTorrent(addonA);
      calls.stremioCalls.single.send(
        StremioStreamsProgress(
          streams: [torrent],
          statuses: [stremioStatus(addonA, StremioQueryOutcome.links)],
          completedCount: 1,
          totalCount: 1,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(findStop(linkStop(1)));
      await tester.pumpAndSettle();
      expect(
        navigator.launches.single.preloadedStreams!.first.url,
        torrent.magnetUri,
      );
      expect(service.asked, isEmpty, reason: 'debrid is off');
      expect(store.reads, 1, reason: 'never read again, never retried');
      expect(tester.takeException(), isNull);
    } finally {
      debugPrint = printing;
    }
  });
}
