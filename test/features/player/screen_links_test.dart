/// Which links the screen asks for, and which one it opens: for the next
/// episode, for an episode that is saved on the device, after Retry, and with
/// a place to pick up from.
///
/// How a list is ordered and checked is `resolvePlayback`'s, and its tests pin
/// that. This is the screen's half: what it tells it, and when.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        StreamResult,
        SubtitleFile,
        kTmdbItemSource;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/sources/episode_links.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/source_row_status.dart'
    show sourceRowLabel;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/fake_episode_links.dart';
import '../../support/fake_title_downloads.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

StreamResult _link(String name, int height) => StreamResult(
  url: 'https://cdn.test/$name',
  source: '${height}p',
  quality: height,
  providerName: 'Alpha',
);

MultimediaItem _series({String? source, int? tmdbId}) => MultimediaItem(
  title: 'Show',
  url: 'https://site.test/show',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  source: source,
  tmdbId: tmdbId,
  episodes: [
    for (var number = 1; number <= 3; number++)
      Episode(
        name: 'Ep $number',
        url: 'https://site.test/show/$number',
        season: 1,
        episode: number,
      ),
  ],
);

/// A plugin that notes who asks, and answers as a test says.
class _Plugin extends SkyStreamProvider {
  _Plugin(this.answer);

  FutureOr<List<StreamResult>> Function(String url) answer;

  final asked = <({String url, CallScope scope})>[];

  @override
  String get name => 'Plugin';
  @override
  String get packageName => 'test.plugin';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async {
    asked.add((url: url, scope: scope));
    return answer(url);
  }
}

/// v2's downloads, with [file] saved of whatever is asked for.
class _V2Downloads extends DownloadService {
  _V2Downloads(super.ref, this.file);

  final File? file;

  @override
  Future<File?> getDownloadedFile(
    MultimediaItem item, {
    Episode? episode,
  }) async => file;
}

/// Continue Watching, as rows: which episode each write was for, and the link
/// it was playing from.
class _Rows extends MuteWatchHistory {
  final rows = <({String title, String? episode, String? link})>[];

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async =>
      rows.add((title: item.url, episode: lastEpisodeUrl, link: lastStreamUrl));
}

/// Every title was left ten minutes into twenty.
class _HalfWatched extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => episode == null
      ? (positionMs: 600000, durationMs: 1200000, updatedAtMs: 0)
      : null;
}

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  /// The addresses the engine was given to play, in order.
  List<String> opened() => [
    for (final open in engineOpens())
      if (open.plays) open.url,
  ];

  /// Runs [body] with every link a file that can be sought in, but those named
  /// in [fromStart], whose server ignores byte ranges.
  Future<void> online(
    Future<void> Function() body, {
    Set<String> fromStart = const <String>{},
  }) => http.runWithClient(
    body,
    () => MockClient((request) async {
      final whole = fromStart.contains(request.url.pathSegments.last);
      return http.Response(
        'x',
        whole ? 200 : 206,
        headers: {
          'content-type': 'video/mp4',
          if (!whole) 'content-range': 'bytes 0-1023/1048576',
        },
      );
    }),
  );

  /// The episode on the screen runs out, which starts the next one.
  Future<void> playOut(WidgetTester tester) async {
    await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
    await sendEvent(tester, snapshot(state: 'ended'));
    await settle(tester);
  }

  group('the next episode of a TMDB title', () {
    final show = _series(source: kTmdbItemSource, tmdbId: 1399);
    final [one, two, three] = show.episodes!;
    final watched = _link('one-1080.mkv', 1080);

    /// The first episode playing [link], which the title's page picked.
    Future<void> pumpShow(
      WidgetTester tester,
      FakeEpisodeLinks links, {
      StreamResult? link,
      PlayerSettings settings = const PlayerSettings(),
    }) async {
      await pumpPlayer(
        tester,
        item: show,
        episode: one,
        videoUrl: one.url,
        preloadedStreams: [link ?? watched],
        settings: settings,
        overrides: [
          episodeLinksProvider.overrideWithValue(links),
          downloadServiceProvider.overrideWith(
            (ref) => _V2Downloads(ref, null),
          ),
        ],
      );
      await sendFirstFrame(tester);
    }

    testWidgets(
      'opens the link closest to the one that was playing, and the one after '
      'it goes on from there',
      variant: texturePlatform,
      (tester) => online(() async {
        final found = [
          _link('two-2160.mkv', 2160),
          _link('two-1080.mkv', 1080),
        ];
        final links = FakeEpisodeLinks(found);
        await pumpShow(tester, links);
        expect(links.calls, isEmpty, reason: 'its links were handed over');

        await playOut(tester);

        expect(links.calls.single.item, same(show));
        expect(links.calls.single.episode, same(two));
        expect(links.calls.single.playing, same(watched));
        expect(opened().last, 'https://cdn.test/two-1080.mkv');

        await sendFirstFrame(tester);
        await playOut(tester);

        expect(links.calls.last.episode, same(three));
        expect(links.calls.last.playing, same(found.last));
        await tester.pumpWidget(const SizedBox());
      }),
    );

    void connectedVia(WidgetTester tester, String transport) =>
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          connectivityChannel,
          (call) async => <String>[transport],
        );

    final low = _link('one-720.mkv', 720);
    List<StreamResult> twoHeights() => [
      _link('two-1080.mkv', 1080),
      _link('two-720.mkv', 720),
    ];

    testWidgets(
      'keeps to a lower one that was picked by hand',
      variant: texturePlatform,
      (tester) => online(() async {
        final links = FakeEpisodeLinks(twoHeights());
        await pumpShow(tester, links, link: low);

        await playOut(tester);

        expect(links.calls.last.playing, same(low));
        expect(opened().last, 'https://cdn.test/two-720.mkv');
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'keeps to what mobile data allowed only while the device is on it',
      variant: texturePlatform,
      (tester) => online(() async {
        final links = FakeEpisodeLinks(twoHeights());
        connectedVia(tester, 'mobile');
        await pumpShow(
          tester,
          links,
          link: low,
          settings: const PlayerSettings(mobileQuality: QualityPreference.q720),
        );
        await playOut(tester);
        expect(links.calls.last.playing, same(low));
        expect(opened().last, 'https://cdn.test/two-720.mkv');
        await sendFirstFrame(tester);

        // Home, where the link has to be opened once more.
        connectedVia(tester, 'wifi');
        await sendConnectivity(tester, ['wifi']);
        final before = opened().length;
        await sendEvent(
          tester,
          snapshot(state: 'error', position: 0, duration: 1200000),
        );
        // Opened again once its server has answered.
        for (var i = 0; i < 10 && opened().length == before; i++) {
          await settle(tester);
          await tester.pump(const Duration(seconds: 1));
        }
        await settle(tester);
        expect(opened().skip(before), ['https://cdn.test/two-720.mkv']);
        await sendFirstFrame(tester);
        await playOut(tester);
        expect(links.calls.last.episode, same(three));
        expect(links.calls.last.playing?.quality, 1080);
        expect(opened().last, 'https://cdn.test/two-1080.mkv');
        await tester.pumpWidget(const SizedBox());
      }),
    );

    // Whoever watched at 1080p, since their line carries no more, is not to
    // get 4K because the network was away for a moment.
    testWidgets(
      'is still asked for by that link when Retry follows a failed ask',
      variant: texturePlatform,
      (tester) => online(() async {
        final links = FakeEpisodeLinks();
        await pumpShow(tester, links);
        final l10n = await english();
        await playOut(tester);
        expect(find.text(l10n.playerNoStreamsFound), findsOneWidget);

        links.onFind = (_, _) => [
          _link('two-2160.mkv', 2160),
          _link('two-1080.mkv', 1080),
        ];
        await tester.tap(find.text(l10n.playerStartupTryAgain));
        await settle(tester);

        // Beside the ask ahead, as the end came near.
        final asks = links.calls.where((ask) => !ask.ahead);
        expect(asks, hasLength(2));
        expect(asks.last.playing, same(watched));
        expect(opened().last, 'https://cdn.test/two-1080.mkv');
        await tester.pumpWidget(const SizedBox());
      }),
    );
  });

  group('the next episode of a series that is saved on the device', () {
    final show = _series();
    final [one, two, three] = show.episodes!;
    final subtitle = SubtitleFile(
      url: '/saved/two.en.srt',
      label: 'English',
      lang: 'en',
    );
    late _Plugin plugin;
    late _Rows history;
    setUp(() {
      plugin = _Plugin((_) => [_link('two.mkv', 1080)]);
      history = _Rows();
    });

    /// The first episode played to its end, with what is [saved] by the app's
    /// own downloads, null while it has none, and v2's [file] of the second.
    Future<void> playInto(
      WidgetTester tester, {
      FakeTitleDownloads? saved,
      File? file,
    }) async {
      await pumpPlayer(
        tester,
        item: show,
        episode: one,
        videoUrl: one.url,
        preloadedStreams: [_link('one.mkv', 720)],
        overrides: [
          activeProviderProvider.overrideWithValue(plugin),
          watchHistoryProvider.overrideWith(() => history),
          titleDownloadsProvider.overrideWithValue(saved),
          downloadServiceProvider.overrideWith(
            (ref) => _V2Downloads(ref, file),
          ),
        ],
      );
      await sendFirstFrame(tester);
      await playOut(tester);
    }

    FakeTitleDownloads savedCopy([String path = '/saved/two.mkv']) =>
        FakeTitleDownloads()..save(
          DownloadId.of(show, two),
          DownloadedCopy(path: path, subtitles: [subtitle]),
        );

    testWidgets(
      'plays the copy, called Downloaded, with the subtitles saved beside it, and '
      "the history keeps the episode's own address",
      variant: texturePlatform,
      (tester) => online(() async {
        await playInto(tester, saved: savedCopy(), file: File('/v2/two.mkv'));

        expect(opened().last, 'file:///saved/two.mkv');
        expect(plugin.asked, isEmpty);
        final panel = playerHooks(tester).debugPanelData.value;
        expect(panel.sources.single.subtitles, [subtitle]);
        // As the copy that Library plays is called, not by who it came from.
        expect(sourceRowLabel(panel.sources.single), 'Downloaded');

        history.rows.clear();
        await sendFirstFrame(tester);
        await sendEvent(tester, snapshot(position: 600000, duration: 1200000));
        expect(history.rows.single.title, show.url);
        expect(history.rows.single.episode, two.url);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    // A file says nothing about the links the viewer's line carries. The
    // setting would have 1080p here, as it does on every new device.
    testWidgets(
      'and the episode after the copy goes on from the link before it',
      variant: texturePlatform,
      (tester) => online(() async {
        await playInto(tester, saved: savedCopy());
        plugin.answer = (_) => [
          _link('three-1080.mkv', 1080),
          _link('three-720.mkv', 720),
        ];
        await sendFirstFrame(tester);
        await playOut(tester);

        expect(plugin.asked.single.url, three.url);
        expect(opened().last, 'https://cdn.test/three-720.mkv');
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      'without a copy it asks for links, and v2 is not asked for a file',
      variant: texturePlatform,
      (tester) => online(() async {
        await playInto(
          tester,
          saved: FakeTitleDownloads(),
          file: File('/v2/two.mkv'),
        );

        expect(plugin.asked.single.url, two.url);
        expect(opened().last, 'https://cdn.test/two.mkv');
        await tester.pumpWidget(const SizedBox());
      }),
    );

    testWidgets(
      "while the app has no downloads of its own, it plays v2's file",
      variant: texturePlatform,
      (tester) => online(() async {
        await playInto(tester, file: File('/v2/two.mkv'));

        expect(opened().last, 'file:///v2/two.mkv');
        expect(plugin.asked, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }),
    );

    // Its file was deleted after the player had asked for it, or the card with
    // it was pulled out. While the file is there, it may be all there is: a
    // copy is for when there is no network.
    for (final (what, there) in [
      ('asks for links once its file is gone', false),
      ('opens it again while its file is there', true),
    ]) {
      testWidgets(
        'Retry after the copy would not play $what',
        variant: texturePlatform,
        (tester) => online(() async {
          final folder = Directory.systemTemp.createTempSync('copy');
          addTearDown(() => folder.deleteSync(recursive: true));
          final file = File('${folder.path}/two.mkv');
          if (there) file.createSync();
          await playInto(tester, saved: savedCopy(file.path));
          await sendEvent(tester, snapshot(state: 'error', position: 0));
          await settle(tester);
          expect(opened().last, file.uri.toString());
          expect(plugin.asked, isEmpty);
          final before = opened().length;

          final l10n = await english();
          await tester.tap(find.text(l10n.playerStartupTryAgain));
          await settle(tester);

          expect(plugin.asked, there ? isEmpty : hasLength(1));
          expect(opened().skip(before), [
            there ? file.uri.toString() : 'https://cdn.test/two.mkv',
          ]);
          await tester.pumpWidget(const SizedBox());
        }),
      );
    }
  });

  final film = MultimediaItem(
    title: 'Film',
    url: 'https://site.test/film',
    posterUrl: '',
  );

  // In an address `#`, `?` and `%` mean something else.
  testWidgets(
    "a person's own file opens, whatever its name holds",
    variant: texturePlatform,
    (tester) async {
      const path = '/films/What? #1, 100%.mkv';
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'What?',
          url: path,
          posterUrl: '',
          provider: 'Local',
        ),
        videoUrl: path,
      );
      await settle(tester);

      expect(opened(), ['file:///films/What%3F%20%231,%20100%25.mkv']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Its own link is the history's to find. What was playing orders the links of
  // another episode.
  testWidgets(
    'Start over asks for the links of a film as the first time',
    variant: texturePlatform,
    (tester) => online(() async {
      final plugin = _Plugin((_) => [_link('film-720.mkv', 720)]);
      await pumpPlayer(
        tester,
        item: film,
        videoUrl: film.url,
        overrides: [activeProviderProvider.overrideWithValue(plugin)],
      );
      await sendFirstFrame(tester);
      await playOut(tester);
      plugin.answer = (_) => [
        _link('film-1080.mkv', 1080),
        _link('film-720.mkv', 720),
      ];
      final l10n = await english();
      await tester.tap(find.text(l10n.startOver));
      await settle(tester);

      expect(plugin.asked, hasLength(2));
      expect(opened().last, 'https://cdn.test/film-1080.mkv');
      await tester.pumpWidget(const SizedBox());
    }),
  );

  testWidgets(
    'Retry pressed twice gives the first ask up, and drops its answer',
    variant: texturePlatform,
    (tester) => online(() async {
      final plugin = _Plugin((_) => const []);
      await pumpPlayer(
        tester,
        item: film,
        videoUrl: film.url,
        overrides: [activeProviderProvider.overrideWithValue(plugin)],
      );
      final l10n = await english();
      final retry = find.text(l10n.playerStartupTryAgain);
      expect(retry, findsOneWidget);

      final answers = <Completer<List<StreamResult>>>[];
      plugin
        ..asked.clear()
        ..answer = (_) {
          final answer = Completer<List<StreamResult>>();
          answers.add(answer);
          return answer.future;
        };
      // Both before the next frame takes the button away.
      await tester.tap(retry);
      await tester.tap(retry);
      await tester.pump();
      expect(
        [for (final ask in plugin.asked) ask.scope.isCancelled],
        [true, false],
      );

      answers.first.complete([_link('first.mkv', 1080)]);
      await settle(tester);
      expect(opened(), isEmpty);
      answers.last.complete([_link('second.mkv', 1080)]);
      await settle(tester);
      expect(opened(), ['https://cdn.test/second.mkv']);
      await tester.pumpWidget(const SizedBox());
    }),
  );

  // Any engine starts a file over whose server ignores byte ranges.
  for (final (place, history, link) in [
    ('with a place to pick up from', _HalfWatched(), 'b.mkv'),
    ('with none', NoHistory(), 'a.mkv'),
  ]) {
    testWidgets(
      '$place, a link that plays only from its start '
      '${link == 'a.mkv' ? 'opens' : 'gives way to one that can seek'}',
      variant: texturePlatform,
      (tester) => online(fromStart: {'a.mkv'}, () async {
        await pumpPlayer(
          tester,
          item: film,
          videoUrl: film.url,
          preloadedStreams: [_link('a.mkv', 1080), _link('b.mkv', 1080)],
          overrides: [historyRepositoryProvider.overrideWithValue(history)],
        );
        expect(opened(), ['https://cdn.test/$link']);
        await tester.pumpWidget(const SizedBox());
      }),
    );
  }
}
