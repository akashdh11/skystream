// The title page and its sources panel together (plan 4A, Task 4A-7b): Play
// opens a film's sources and a row its episode's, and what is picked there
// plays, with every other link of the panel behind it. The panel by itself is
// in sources_panel_open_test.dart and the files beside it.
//
// The runtimes are faked at the seam and the player at the navigator. Every
// address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/app_golden.dart';
import '../developer/support/fakes.dart';
import 'support/play_fakes.dart' show handedOver;
import 'support/sources_fakes.dart';
import 'support/watch_fakes.dart' show begunAt;

/// Stremio's answer: [streams], all of them add-on A's.
StremioStreamsProgress _addons(List<StremioStream> streams) =>
    StremioStreamsProgress(
      streams: streams,
      statuses: [stremioStatus(addonA, StremioQueryOutcome.links)],
    );

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("an episode's row opens its own sources, and a pick plays that "
      'episode', (tester) async {
    final calls = FakeSourcesCalls(nuvioActive: false);
    final navigator = FakeNavigator();
    final series = stremioLoaded(
      type: 'series',
      id: 'tt0944947',
      videos: const [
        StremioVideo(id: 'tt0944947:1:1', title: 'One', season: 1, episode: 1),
        StremioVideo(id: 'tt0944947:1:2', title: 'Two', season: 1, episode: 2),
      ],
    );
    await pumpLoadedTitle(
      tester,
      loaded: series,
      calls: calls,
      navigator: navigator,
      more: debridOverrides(debridOff, FakeDebridService()),
    );
    await tester.tap(findStop('title-episode-1-2'));
    await tester.pumpAndSettle();
    expect(sourcesPanels, findsOneWidget);
    expect(calls.stremioCalls.single.request.videoId, 'tt0944947:1:2');

    calls.stremioCalls.single.send(
      _addons([
        stremioStream(addonA, 'https://cdn.test/1.m3u8'),
        stremioStream(addonA, 'https://cdn.test/2.m3u8', name: '720p'),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.tap(findStop(linkStop(1)));
    await tester.pumpAndSettle();
    expect(sourcesPanels, findsNothing);
    final launch = navigator.launches.single;
    expect(launch.episode, series.item.episodes![1]);
    expect(launch.videoUrl, 'tt0944947:1:2');
    expect(handedOver(launch), [
      'https://cdn.test/1.m3u8',
      'https://cdn.test/2.m3u8',
    ]);
  });

  testWidgets("Play opens a film's sources, and a pick plays that link first, "
      'then every other one of both systems, the best before the rest', (
    tester,
  ) async {
    final calls = FakeSourcesCalls();
    final navigator = FakeNavigator();
    final film = tmdbLoaded();
    await pumpLoadedTitle(
      tester,
      loaded: film,
      calls: calls,
      navigator: navigator,
      history: begunAt(film.item.url),
      more: debridOverrides(debridOff, FakeDebridService()),
    );
    await tester.tap(findStop('title-play'));
    await tester.pumpAndSettle();
    calls.stremioCalls.single.send(
      _addons([
        stremioStream(addonA, 'https://cdn.test/1080.m3u8'),
        stremioStream(addonA, 'https://cdn.test/480.m3u8', name: '480p'),
      ]),
    );
    await tester.pumpAndSettle();
    calls.nuvioCalls.single.send(
      NuvioStreamsProgress(
        streams: [
          nuvioStream(scraperOne, 'https://n.test/720.m3u8', quality: '720p'),
        ],
        statuses: [nuvioStatus(scraperOne, NuvioRunOutcome.links)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(findStop(linkStop(2)));
    await tester.pumpAndSettle();
    await tester.tap(findStop(linkStop(2)));
    await tester.pumpAndSettle();
    final launch = navigator.launches.single;
    expect(launch.episode, isNull);
    expect(launch.videoUrl, film.item.url);
    expect(handedOver(launch), [
      'https://cdn.test/480.m3u8',
      'https://cdn.test/1080.m3u8',
      'https://n.test/720.m3u8',
    ]);
  });

  testWidgets("the system's Back closes the panel and ends its calls, and the "
      'page is there', (tester) async {
    final calls = FakeSourcesCalls();
    await pumpLoadedTitle(
      tester,
      loaded: tmdbLoaded(),
      calls: calls,
      history: begunAt(tmdbLoaded().item.url),
      more: debridOverrides(debridOff, FakeDebridService()),
    );
    await tester.tap(findStop('title-play'));
    await tester.pumpAndSettle();
    expect(calls.scopes, hasLength(2));
    expect(calls.scopes.where((scope) => scope.isCancelled), isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(sourcesPanels, findsNothing);
    expect(find.byType(TitleScreen), findsOneWidget);
    expect(calls.scopes.every((scope) => scope.isCancelled), isTrue);
  });
}
