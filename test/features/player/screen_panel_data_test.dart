/// When the screen publishes what the side panel shows.
///
/// The panel is a route of its own over the player and knows only what is
/// published for it, so a publication that goes missing or comes late leaves
/// its tick on a source that is dead. What the panel makes of the data is
/// pinned in screen_panel_test.dart. This is the screen's half: each
/// publication, in its order, and what had happened by then.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/data/source_reader.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/registry/addon_meta.dart'
    show kAddonItemSource;

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.m3u8', source: 'A', providerName: 'A'),
  StreamResult(url: 'https://b.test/film.m3u8', source: 'B', providerName: 'B'),
];

/// Every source's playlist: 720p and 480p, and 1080p from A alone.
class _Playlists extends Fake implements SourceReader {
  @override
  Future<Stream<List<int>>?> open(
    Uri url,
    Map<String, String> headers, {
    required Duration patience,
  }) async => Stream.value(
    utf8.encode(
      [
        '#EXTM3U',
        if (url.host == 'a.test') ...[
          '#EXT-X-STREAM-INF:BANDWIDTH=6000000,RESOLUTION=1920x1080',
          'fhd.m3u8',
        ],
        '#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1280x720',
        'hd.m3u8',
        '#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=848x480',
        'sd.m3u8',
      ].join('\n'),
    ),
  );
}

class _Plugin extends SkyStreamProvider {
  _Plugin(this.links);

  final Future<List<StreamResult>> Function() links;

  @override
  String get name => 'Plugin';
  @override
  String get packageName => 'test.plugin';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) => links();
}

/// Listens to what the screen publishes. Each call of the answer gives what
/// came since the last: one line for each publication, saying what it changed.
List<String> Function() _listen(WidgetTester tester) {
  final panel = playerHooks(tester).debugPanelData;
  var last = panel.value;
  var lines = <String>[];
  panel.addListener(() {
    final data = panel.value;
    lines.add(
      <String>[
        if (!identical(data.sources, last.sources))
          'list of ${data.sources.length}',
        if (!mapEquals(data.probes, last.probes))
          'checks ${data.probes.map((i, found) => MapEntry(i, found.name))}',
        if (!setEquals(data.failedSources, last.failedSources))
          'failed ${data.failedSources}',
        if (data.currentSourceIndex != last.currentSourceIndex)
          'now ${data.currentSourceIndex}',
        if (!setEquals(data.playedSources, last.playedSources))
          'played ${data.playedSources}',
        if (!listEquals(data.qualityLadder, last.qualityLadder))
          'heights ${data.qualityLadder}',
      ].join(', '),
    );
    last = data;
  });
  return () {
    final since = lines;
    lines = <String>[];
    return since;
  };
}

void main() => onEveryEngine(_cases);

void _cases() {
  /// What the plugin answers when it is asked for the links.
  late Future<List<StreamResult>> links;

  /// The server's answer to the check recovery makes of a source that failed.
  late Completer<CheckResult> check;

  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// The player on its way to [links], and everything it publishes from here.
  Future<List<String> Function()> open(WidgetTester tester) async {
    await pumpPlayer(
      tester,
      item: MultimediaItem(
        title: 'Film',
        url: 'https://site.test/film',
        posterUrl: '',
      ),
      videoUrl: 'https://site.test/film',
      overrides: [
        activeProviderProvider.overrideWithValue(_Plugin(() => links)),
        sourceReaderProvider.overrideWithValue(_Playlists()),
        sourceCheckProvider.overrideWithValue(
          (stream) => (check = Completer<CheckResult>()).future,
        ),
      ],
    );
    return _listen(tester);
  }

  /// The first of [sources] on screen with its heights read, and everything
  /// published after that.
  Future<List<String> Function()> play(
    WidgetTester tester,
    List<StreamResult> sources,
  ) async {
    links = Future.value(sources);
    final published = await open(tester);
    await sendFirstFrame(tester);
    await settle(tester);
    tellHeights(const [1080, 720, 480]);
    await settle(tester);
    expect(published(), ['played {0}', 'heights [1080, 720, 480]']);
    return published;
  }

  /// Its server says that the link is gone, both times that it is asked.
  Future<void> gone(WidgetTester tester) async {
    check.complete(goneCheck(_two.first));
    await settle(tester);
    await waitGone(tester);
    check.complete(goneCheck(_two.first));
    await settle(tester);
  }

  /// The source playing dies, and its server says that the link is gone.
  Future<void> die(WidgetTester tester) async {
    await sendEvent(tester, snapshot(state: 'error'));
    await settle(tester);
    await gone(tester);
  }

  testWidgets(
    "the seasons' own names come with the episodes",
    variant: texturePlatform,
    (tester) async {
      links = Future.value(_two);
      const names = [SeasonName(season: 1, name: 'The Valley')];
      Episode episode(int season) => Episode(
        name: 'Part $season',
        url: 'https://site.test/$season',
        season: season,
        episode: 1,
      );
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Series',
          url: 'https://site.test/series',
          posterUrl: '',
          contentType: MultimediaContentType.series,
          episodes: [episode(1), episode(2)],
          seasonNames: names,
        ),
        episode: episode(1),
        videoUrl: 'https://site.test/1',
        overrides: [
          activeProviderProvider.overrideWithValue(_Plugin(() => links)),
          sourceReaderProvider.overrideWithValue(_Playlists()),
          sourceCheckProvider.overrideWithValue(goneCheck),
        ],
      );
      await settle(tester);
      final data = playerHooks(tester).debugPanelData.value;
      expect(data.episodes, hasLength(2));
      expect(data.seasonNames, same(names));
    },
  );

  for (final (what, source, seasons, hasThem) in [
    ("an add-on's", kAddonItemSource, const [0, 1], true),
    (
      "an add-on's that has no other season",
      kAddonItemSource,
      const [0],
      false,
    ),
    ("a plugin's, which only names no season", null, const [0, 1], false),
  ]) {
    testWidgets(
      'an episode without a season is a special or is not: $what',
      variant: texturePlatform,
      (tester) async {
        links = Future.value(const []);
        final episodes = [
          for (final season in seasons)
            Episode(
              name: 'Episode',
              url: 'https://site.test/$season',
              season: season,
              episode: 1,
            ),
        ];
        await pumpPlayer(
          tester,
          item: MultimediaItem(
            title: 'Series',
            url: 'https://site.test/series',
            posterUrl: '',
            source: source,
            contentType: MultimediaContentType.series,
            episodes: episodes,
          ),
          episode: episodes.first,
          videoUrl: episodes.first.url,
          preloadedStreams: const [
            StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
          ],
          overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
        );
        await settle(tester);
        expect(playerHooks(tester).debugPanelData.value.hasSpecials, hasThem);
      },
    );
  }

  testWidgets(
    'the links, each check and the source that opens are published as they '
    'come',
    variant: texturePlatform,
    (tester) async {
      final found = Completer<List<StreamResult>>();
      links = found.future;
      final checks = <String, Completer<http.Response>>{
        'a.test': Completer<http.Response>(),
        'b.test': Completer<http.Response>(),
      };
      final published = await http.runWithClient(
        () => open(tester),
        () => MockClient((request) => checks[request.url.host]!.future),
      );

      found.complete(_two);
      await settle(tester);
      expect(published(), [
        'list of 2',
        'checks {0: trying}',
        'checks {0: trying, 1: trying}',
      ]);

      checks['b.test']!.complete(
        http.Response('', 206, headers: {'content-type': 'video/mp2t'}),
      );
      await settle(tester);
      expect(published(), [
        'checks {0: trying, 1: healthy}',
      ], reason: 'the first link outranks it and may still answer');

      final opened = holdNextOpen();
      checks['a.test']!.complete(http.Response('', 404));
      await settle(tester);
      expect(published(), [
        'checks {0: gone, 1: healthy}',
        // Nothing has opened yet: this is where the last attempt was, or the
        // first row when there was none.
        'now 0',
        'now 1',
      ], reason: 'told before the engine has taken the source');

      opened.complete();
      await settle(tester);
      await sendFirstFrame(tester);
      await settle(tester);
      tellHeights(const [720, 480]);
      await settle(tester);
      expect(published(), ['played {1}', 'heights [720, 480]']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a failover publishes the new source as playing and the old one as failed',
    variant: texturePlatform,
    (tester) async {
      final published = await play(tester, _two);

      await sendEvent(tester, snapshot(state: 'error'));
      await settle(tester);
      expect(
        published(),
        isEmpty,
        reason: 'its server is asked first: it may only have to be reopened',
      );

      final opened = holdNextOpen();
      await gone(tester);
      expect(published(), [
        'failed {0}',
        'now 1, heights []',
      ], reason: 'told before the engine has taken the next source');

      opened.complete();
      await settle(tester);
      await sendFirstFrame(tester);
      await settle(tester);
      tellHeights(const [720, 480]);
      await settle(tester);
      expect(published(), ['played {0, 1}', 'heights [720, 480]']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the failed screen publishes no source as playing, and a pick there only '
    'once the engine has it',
    variant: texturePlatform,
    (tester) async {
      final published = await play(tester, [_two.first]);

      await die(tester);
      expect(published(), ['failed {0}', 'now -1, heights []']);

      final opened = holdNextOpen();
      playerHooks(tester).debugPickSource(0);
      await settle(tester);
      expect(published(), ['failed {}']);

      opened.complete();
      await settle(tester);
      expect(published(), ['now 0, heights [1080, 720, 480]']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  // The last links go with the tap, and with them what was known of each. No
  // tick goes back on the source that failed.
  testWidgets(
    'Retry publishes no source until the links are found again',
    variant: texturePlatform,
    (tester) async {
      final published = await play(tester, [_two.first]);
      await die(tester);
      published();

      final found = Completer<List<StreamResult>>();
      links = found.future;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(published(), ['checks {}, failed {}, played {}']);

      found.complete([_two.first]);
      await settle(tester);
      expect(published(), [
        'list of 1',
        'checks {0: trying}',
        'checks {0: unhealthy}',
        'now 0',
      ]);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
