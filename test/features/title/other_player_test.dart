// Plan 4E, Task 4E-11b (4E-R12): every play goes to the player the person has
// chosen in the settings, through the page's own plays and the app's one
// PlayerGate; what that player can't have, and what it couldn't be started for,
// plays in ours, and nobody is asked twice. Every address and every key is
// synthetic, and no player is started.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, BuildContext, Builder, SizedBox, ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfToastController, NfToastHost;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_players.dart';
import 'package:skystream/common/playback/external_start.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, playerSettingsProvider;
import 'package:skystream/features/title/application/other_player.dart';
import 'package:skystream/features/title/application/provider_links.dart';
import 'package:skystream/features/title/presentation/play_elsewhere.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/app_golden.dart' show pumpAppScreen;
import '../developer/support/fakes.dart';
import 'support/page_support.dart' show HeldPage;
import 'support/play_fakes.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// The player [id] as it is started on [platform].
OtherPlayer _player(String id, TargetPlatform platform) {
  final player = externalPlayerById(id)!;
  return OtherPlayer(player, player.starts[platform]!);
}

/// Sends every header on, and goes on at a place.
final _mpv = _player('mpv', TargetPlatform.linux);

/// Nobody knows which headers it reads.
final _vlc = _player('vlc', TargetPlatform.android);

/// The pick of the link at [index] of [links].
PickedLink _picked(List<StreamResult> links, [int index = 0]) => (
  link: links[index],
  label: 'A label',
  all: ProviderLinks(links),
  isChosen: true,
);

StreamResult _link(String url, {Map<String, String>? headers, String? key}) =>
    StreamResult(url: url, source: 'Auto', headers: headers, drmKey: key);

final _film = skyLoaded(type: MultimediaContentType.movie);
final _request = SourcesRequest(title: _film);

/// The film's page in an app whose plays go to [other].
Future<({HeldPage page, FakeNavigator navigator, FakeStarter starter})> _open({
  OtherPlayer? other,
  ExternalOutcome outcome = ExternalOutcome.started,
  LoadedTitle? title,
  PlayerUp? up,
}) async {
  final navigator = FakeNavigator();
  final starter = FakeStarter(outcome);
  final page = await loadedPage(
    title ?? _film,
    config: debridOff,
    service: FakeDebridService(),
    navigator: navigator,
    otherPlayer: other ?? _mpv,
    up: up,
    more: [externalStarterProvider.overrideWithValue(starter)],
  );
  return (page: page, navigator: navigator, starter: starter);
}

/// The film's page in an app whose plays go to its own player.
Future<({HeldPage page, FakeNavigator navigator, FakeStarter starter})>
_openOurs() async {
  final navigator = FakeNavigator();
  final starter = FakeStarter(ExternalOutcome.started);
  final page = await loadedPage(
    _film,
    config: debridOff,
    service: FakeDebridService(),
    navigator: navigator,
    more: [externalStarterProvider.overrideWithValue(starter)],
  );
  return (page: page, navigator: navigator, starter: starter);
}

/// The addresses that the player was opened with, in their order.
List<List<String>> _opened(FakeNavigator navigator) => [
  for (final launch in navigator.launches)
    [
      for (final link in launch.preloadedStreams ?? const <StreamResult>[])
        link.url,
    ],
];

void main() {
  final first = _link('https://cdn.test/1.m3u8');
  final second = _link('https://cdn.test/2.m3u8');

  group('a play', () {
    test("goes to the person's player, at its place, and ours stays "
        'closed', () async {
      final (:page, :navigator, :starter) = await _open();
      final prompts = FakePrompts(_picked([first, second], 1));
      await page.launch.playProvider(
        _request,
        prompts: prompts,
        at: const Duration(minutes: 31),
      );
      expect(prompts.asked, [_request]);
      expect(
        (starter.calls.single as CommandCall).arguments,
        containsAll([
          '--start=1860',
          '--force-media-title=${_film.item.title}',
          'https://cdn.test/2.m3u8',
        ]),
      );
      expect(navigator.launches, isEmpty);
      expect(prompts.told, isEmpty);
    });

    for (final (outcome, note) in [
      (ExternalOutcome.notInstalled, OtherPlayerNote.notInstalled),
      (ExternalOutcome.failed, OtherPlayerNote.failed),
    ]) {
      test(
        'that ends ${outcome.name} plays the picked link in ours first, with '
        'the others behind it, and says why once that has closed',
        () async {
          final (:page, :navigator, :starter) = await _open(outcome: outcome);
          final closed = navigator.gate = Completer();
          final prompts = FakePrompts(_picked([first, second], 1));
          final play = page.launch.playProvider(_request, prompts: prompts);
          await pumpEventQueue();
          // The app draws no toast over its own player.
          expect(navigator.launches, hasLength(1));
          expect(prompts.told, isEmpty);
          closed.complete();
          await play;
          expect(starter.calls, hasLength(1));
          expect(prompts.told, [(note, 'mpv')]);
          expect(prompts.asked, hasLength(1), reason: 'asked once');
          expect(_opened(navigator), [
            ['https://cdn.test/2.m3u8', 'https://cdn.test/1.m3u8'],
          ]);
        },
      );
    }

    test('that the person gives up opens nothing', () async {
      final (:page, :navigator, :starter) = await _open();
      await page.launch.playProvider(_request, prompts: FakePrompts());
      expect(starter.calls, isEmpty);
      expect(navigator.launches, isEmpty);
    });

    test(
      'of a link that player can not have opens ours, with no word',
      () async {
        final (:page, :navigator, :starter) = await _open();
        final prompts = FakePrompts(
          _picked([_link('https://cdn.test/p.mpd', key: 'made-up')]),
        );
        await page.launch.playProvider(_request, prompts: prompts);
        expect(starter.calls, isEmpty);
        expect(prompts.told, isEmpty);
        expect(_opened(navigator), [
          ['https://cdn.test/p.mpd'],
        ]);
      },
    );

    test(
      'says that a link may not play where its headers may not arrive',
      () async {
        final (:page, :navigator, :starter) = await _open(other: _vlc);
        final prompts = FakePrompts(
          _picked([
            _link(
              'https://cdn.test/h.mp4',
              headers: {'Referer': 'https://site.test/'},
            ),
          ]),
        );
        await page.launch.playProvider(_request, prompts: prompts);
        expect(starter.calls, hasLength(1));
        expect(navigator.launches, isEmpty);
        expect(prompts.told, [(OtherPlayerNote.mayNotPlay, 'VLC')]);
      },
    );

    test('whose page went while the person picked opens nothing', () async {
      await quietly(() async {
        final (:page, :navigator, :starter) = await _open();
        final prompts = FakePrompts(_picked([first]))..gate = Completer();
        final playing = page.launch.playProvider(_request, prompts: prompts);
        await pumpEventQueue();
        expect(prompts.asked, hasLength(1));
        page.close();
        await pumpEventQueue();
        prompts.gate!.complete();
        await playing;
        expect(starter.calls, isEmpty);
        expect(navigator.launches, isEmpty);
      });
    });

    test('pressed again while the first one waits asks nothing more', () async {
      await quietly(() async {
        final (:page, :navigator, :starter) = await _open();
        final prompts = FakePrompts(_picked([first]))..gate = Completer();
        final playing = page.launch.playProvider(_request, prompts: prompts);
        await pumpEventQueue();
        await page.launch.playProvider(_request, prompts: prompts);
        expect(prompts.asked, hasLength(1));
        expect(refusals(), hasLength(1));
        prompts.gate!.complete();
        await playing;
        expect(starter.calls, hasLength(1));
        expect(navigator.launches, isEmpty);
      });
    });

    test('picked in the panel goes there too, with the link ours would open '
        'first, and nobody is asked', () async {
      final (:page, :navigator, :starter) = await _open();
      final prompts = FakePrompts();
      final shown = linksOf([firstStream, secondStream]);
      await page.launch.play(
        _request,
        pickOf(shown[1], shown),
        prompts: prompts,
      );
      expect(
        (starter.calls.single as CommandCall).arguments,
        contains(secondStream.url),
      );
      expect(prompts.asked, isEmpty);
      expect(navigator.launches, isEmpty);
    });

    test(
      'picked in the panel that fails there plays in ours as ever',
      () async {
        final (:page, :navigator, starter: _) = await _open(
          outcome: ExternalOutcome.failed,
        );
        final prompts = FakePrompts();
        final shown = linksOf([firstStream, secondStream]);
        await page.launch.play(
          _request,
          pickOf(shown[1], shown),
          prompts: prompts,
        );
        expect(prompts.told, [(OtherPlayerNote.failed, 'mpv')]);
        expect(_opened(navigator), [
          [secondStream.url, firstStream.url],
        ]);
      },
    );

    group('of a torrent picked in the panel', () {
      final film = stremioLoaded();
      final request = SourcesRequest(title: film);
      final torrent = stremioTorrent(addonA);
      final shown = linksOf([
        torrent,
        stremioStream(addonB, 'https://b.test/v/1.mp4'),
      ]);
      final pick = pickOf(shown.first, shown);

      test('its debrid link goes there', () async {
        final (:page, :navigator, :starter) = await _open(title: film);
        await page.launch.play(
          request,
          pick.through(StreamResult(url: debridLink.url, source: 'A')),
          prompts: const NoPrompts(),
        );
        expect(
          (starter.calls.single as CommandCall).arguments,
          contains(debridLink.url),
        );
        expect(navigator.launches, isEmpty);
      });

      // Nothing serves it here (`ExternalTorrent`): `other_player_torrent_test`
      // has where something does.
      test('plays in ours when debrid has no link for it, and says '
          'why', () async {
        final (:page, :navigator, :starter) = await _open(title: film);
        final prompts = FakePrompts();
        await page.launch.play(request, pick, prompts: prompts);
        expect(starter.calls, isEmpty);
        expect(prompts.told, [(OtherPlayerNote.torrentStays, 'mpv')]);
        expect(_opened(navigator).single.first, torrent.magnetUri);
      });
    });
  });

  group('a saved copy', () {
    final copy = DownloadedCopy(
      path: '/media/Films/dune.mkv',
      subtitles: [
        SubtitleFile(url: '/media/Films/dune.en.srt', label: 'English'),
      ],
    );

    test('plays in ours as the title, from the file alone', () async {
      final (:page, :navigator, :starter) = await _openOurs();
      await page.launch.playCopy(
        _request,
        copy,
        sourceName: 'Downloaded',
        prompts: const NoPrompts(),
      );
      final launch = navigator.launches.single;
      expect(launch.videoUrl, _request.videoUrl);
      expect(launch.item.url, _film.item.url);
      expect(launch.episode, _request.playedEpisode);
      final link = launch.preloadedStreams!.single;
      expect(link.url, copy.path);
      expect(link.source, 'Downloaded');
      expect(link.subtitles, copy.subtitles);
      expect(starter.calls, isEmpty);
    });

    test("goes to the person's player as a file, at its place", () async {
      final (:page, :navigator, :starter) = await _open();
      final prompts = FakePrompts();
      await page.launch.playCopy(
        _request,
        copy,
        sourceName: 'Downloaded',
        prompts: prompts,
        at: const Duration(minutes: 31),
      );
      expect(
        (starter.calls.single as CommandCall).arguments,
        containsAll([
          '--start=1860',
          '--force-media-title=${_film.item.title}',
          'file://${copy.path}',
        ]),
      );
      expect(navigator.launches, isEmpty);
      expect(prompts.asked, isEmpty);
      expect(prompts.told, isEmpty);
    });

    test('that player can not be started for plays in ours, and says '
        'why', () async {
      final (:page, :navigator, starter: _) = await _open(
        outcome: ExternalOutcome.failed,
      );
      final prompts = FakePrompts();
      await page.launch.playCopy(
        _request,
        copy,
        sourceName: 'Downloaded',
        prompts: prompts,
      );
      expect(_opened(navigator), [
        [copy.path],
      ]);
      expect(prompts.told, [(OtherPlayerNote.failed, 'mpv')]);
    });

    test('opens nothing while a player is up', () async {
      await quietly(() async {
        final (:page, :navigator, starter: _) = await _openOurs();
        final closed = navigator.gate = Completer();
        Future<void> play() => page.launch.playCopy(
          _request,
          copy,
          sourceName: 'Downloaded',
          prompts: const NoPrompts(),
        );
        final first = play();
        await pumpEventQueue();
        await play();
        expect(navigator.launches, hasLength(1));
        expect(refusals(), hasLength(1));
        closed.complete();
        await first;
      });
    });
  });

  group('on the page', () {
    for (final (outcome, said) in [
      (ExternalOutcome.started, null),
      (
        ExternalOutcome.notInstalled,
        "mpv isn't installed, so the built-in player played this.",
      ),
      (
        ExternalOutcome.failed,
        "mpv couldn't open this, so the built-in player played it.",
      ),
    ]) {
      testWidgets('Play asks the provider, and a player that ends '
          '${outcome.name} says ${said ?? 'nothing'}', (tester) async {
        final calls = FakeSourcesCalls(nuvioActive: false);
        final navigator = FakeNavigator();
        final starter = FakeStarter(outcome);
        final service = FakeTitleService();
        final toasts = NfToastController();
        final suppressed = ValueNotifier(false);
        addTearDown(toasts.dispose);
        addTearDown(suppressed.dispose);
        final (:target, :view) = targetOf(_film);
        await pumpAppScreen(
          tester,
          NfToastHost(
            suppressed: suppressed,
            controller: toasts,
            child: TitleScreen(target: target),
          ),
          overrides: [
            ...titleOverrides(
              service: service,
              views: Stream.value(view),
              otherPlayer: _mpv,
            ),
            ...sourcesOverrides(calls),
            playerSettingsProvider.overrideWithBuild(
              (_, _) => const PlayerSettings(),
            ),
            appNavigatorProvider.overrideWithValue(navigator),
            externalStarterProvider.overrideWithValue(starter),
          ],
        );
        await tester.pump();
        // The quality in force depends on the network, and a channel that
        // nobody answers never does.
        const network = MethodChannel('dev.fluttercommunity.plus/connectivity');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          network,
          (_) async => ['wifi'],
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            network,
            null,
          ),
        );
        service.loads.single.answer(_film);
        // Never pumpAndSettle here: the dialog that asks has a spinner.
        Future<void> pass() async {
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 150));
          }
        }

        await pass();
        await tester.tap(findStop('title-play'));
        await pass();
        expect(calls.providerCalls, hasLength(1));
        expect(starter.calls, isEmpty);
        // One link that will do: nobody is asked to pick.
        calls.providerCalls.single.answer([first]);
        await pass();
        expect(
          (starter.calls.single as CommandCall).arguments,
          contains(first.url),
        );
        expect(_opened(navigator), [
          if (said != null) [first.url],
        ]);
        if (said != null) {
          expect(find.text(said), findsOneWidget);
        } else {
          expect(find.textContaining('mpv'), findsNothing);
        }
        await tester.pump(const Duration(seconds: 6));
      });
    }
  });

  group('that a link may not play there is said', () {
    /// Tells the note on a page of its own.
    Future<NfToastController> tell(WidgetTester tester) async {
      final toasts = NfToastController();
      addTearDown(toasts.dispose);
      late BuildContext page;
      await pumpAppScreen(
        tester,
        NfToastHost(
          suppressed: ValueNotifier(false),
          controller: toasts,
          child: Builder(
            builder: (context) {
              page = context;
              return const SizedBox();
            },
          ),
        ),
      );
      PlayElsewhere(page).tell(OtherPlayerNote.mayNotPlay, _vlc);
      await tester.pump();
      return toasts;
    }

    void go(WidgetTester tester, List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    const leaves = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    const returns = [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ];
    const said = 'VLC may not play this one.';

    testWidgets('again to a person who comes right back, once: that player '
        'covered it', (tester) async {
      final toasts = await tell(tester);
      expect(toasts.current!.message, said);
      go(tester, leaves);
      await tester.pump(const Duration(seconds: 50));
      expect(toasts.current, isNull);
      go(tester, returns);
      await tester.pump();
      expect(toasts.current!.message, said);
      await tester.pump(const Duration(seconds: 6));
      expect(toasts.current, isNull);
      go(tester, [...leaves, ...returns]);
      await tester.pump();
      expect(toasts.current, isNull);
    });

    testWidgets('and not again to one who has watched there', (tester) async {
      final toasts = await tell(tester);
      go(tester, leaves);
      await tester.pump(const Duration(minutes: 2));
      go(tester, returns);
      await tester.pump();
      expect(toasts.current, isNull);
    });

    testWidgets('and not again to one who had the time to read it', (
      tester,
    ) async {
      final toasts = await tell(tester);
      await tester.pump(const Duration(seconds: 6));
      expect(toasts.current, isNull);
      go(tester, [...leaves, ...returns]);
      await tester.pump();
      expect(toasts.current, isNull);
    });
  });

  // What each says goes by its kind alone: a wrong one would send a person to
  // the wrong setting.
  for (final (note, said) in [
    (
      OtherPlayerNote.torrentRefused,
      "The system didn't let SkyStream run behind VLC, so this opened in the "
          'built-in player.',
    ),
    (
      OtherPlayerNote.torrentUnclear,
      "This torrent has several videos, and VLC can't ask which one, so it "
          'opened in the built-in player.',
    ),
  ]) {
    testWidgets('a torrent that stayed in ours is said why: ${note.name}', (
      tester,
    ) async {
      final toasts = NfToastController();
      addTearDown(toasts.dispose);
      late BuildContext page;
      await pumpAppScreen(
        tester,
        NfToastHost(
          suppressed: ValueNotifier(false),
          controller: toasts,
          child: Builder(
            builder: (context) {
              page = context;
              return const SizedBox();
            },
          ),
        ),
      );
      PlayElsewhere(page).tell(note, _vlc);
      await tester.pump();
      expect(toasts.current!.message, said);
    });
  }

  group('the chosen player', () {
    test('is the one that is stored, if this system has it, and follows '
        'it', () async {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final prefs = await testPreferences();
      final container = ProviderContainer.test(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      for (final (id, platform, player) in [
        ('vlc', TargetPlatform.android, _vlc),
        ('mpv', TargetPlatform.linux, _mpv),
        (null, TargetPlatform.android, null),
        ('mpc_hc', TargetPlatform.android, null),
        ('gone', TargetPlatform.android, null),
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        await prefs.set(PrefKeys.playerPreferred, id);
        // Who watches the setting hears of it in a turn of its own.
        await pumpEventQueue();
        container.invalidate(otherPlayerProvider);
        expect(container.read(otherPlayerProvider), player, reason: id);
      }
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final heard = <OtherPlayer?>[];
      container.listen(otherPlayerProvider, (_, now) => heard.add(now));
      await prefs.set(PrefKeys.playerPreferred, 'vlc');
      await pumpEventQueue();
      expect(heard, [_vlc]);
    });
  });

  group('what another player is handed', () {
    ExternalVideo? video(
      StreamResult link, {
      OtherPlayer? player,
      SourcesRequest? of,
    }) => videoForOther(
      (player ?? _mpv).start,
      of ?? _request,
      link,
      at: const Duration(minutes: 12),
    );

    test('a link of the web, with its headers, its place and its title', () {
      final it = video(
        _link(' https://cdn.test/1.mp4 ', headers: {'User-Agent': 'Made up'}),
      )!;
      expect(it.address, 'https://cdn.test/1.mp4');
      expect(it.headers, {'User-Agent': 'Made up'});
      expect(it.at, const Duration(minutes: 12));
      expect(it.title, _film.item.title);
    });

    test("an episode's title has its number, and one without has its name", () {
      Episode episode({int season = 0, int number = 0, bool isPlace = false}) =>
          Episode(
            name: 'Arrival',
            url: 'https://site.test/e',
            season: season,
            episode: number,
            numberIsPlace: isPlace,
          );
      final other = Episode(name: 'Other', url: 'https://site.test/o');
      String? titleOf(Episode episode, MultimediaContentType type) => video(
        first,
        of: SourcesRequest(
          // With one entry alone it is a film (4B-R2).
          title: skyLoaded(type: type, episodes: [episode, other]),
          episode: episode,
        ),
      )!.title;
      final name = _film.item.title;
      const series = MultimediaContentType.series;
      expect(titleOf(episode(season: 1, number: 4), series), '$name · S1 E4');
      expect(titleOf(episode(), series), '$name · Arrival');
      expect(
        titleOf(episode(number: 3, isPlace: true), series),
        '$name · Arrival',
        reason: 'the third of a list is no episode 3',
      );
      expect(
        titleOf(episode(number: 4), series),
        '$name · S1 E4',
        reason: 'the page says season 1 where the provider named none',
      );
      final show = stremioLoaded(
        type: 'series',
        videos: const [
          StremioVideo(id: 'x:0:4', title: 'Before', season: 0, episode: 4),
          StremioVideo(id: 'x:1:1', title: 'One', season: 1, episode: 1),
        ],
      );
      expect(
        video(
          first,
          of: SourcesRequest(title: show, episode: show.item.episodes!.first),
        )!.title,
        '${show.item.title} · Before',
        reason: 'a Special is in no season',
      );
      expect(
        titleOf(episode(), MultimediaContentType.livestream),
        name,
        reason: 'a copy of a channel is the channel',
      );
    });

    test('nothing of a protected link, a torrent, a file or an address that '
        'is none', () {
      for (final link in [
        _link('https://cdn.test/p.mpd', key: 'made-up'),
        const StreamResult(
          url: 'https://cdn.test/p.mpd',
          source: 'Auto',
          licenseUrl: 'https://licence.test/',
        ),
        // It names how it is protected and nothing else.
        for (final kind in DrmKind.values)
          StreamResult(
            url: 'https://cdn.test/${kind.name}.mpd',
            source: 'Auto',
            drmKind: kind,
          ),
        const StreamResult(
          url: 'https://cdn.test/v.m3u8',
          source: 'Auto',
          interceptorHandle: 'made-up',
        ),
        _link('magnet:?xt=urn:btih:0000000000000000000000000000000000000000'),
        _link('https://cdn.test/a.torrent'),
        _link('file:///etc/hosts'),
        _link('content://media/1'),
        _link('/sdcard/1.mp4'),
        _link('  '),
      ]) {
        expect(video(link), isNull, reason: link.url);
      }
    });

    group('of an address behind our proxy', () {
      late LocalProxyService proxy;
      setUp(() async {
        proxy = LocalProxyService.instance;
        await proxy.startServer();
        addTearDown(proxy.shutdown);
      });

      test('the real one, with what the proxy adds by itself for a player that '
          'sends it on, and without for another', () {
        final link = _link(proxy.getProxyUrl('https://cdn.test/v.m3u8'));
        expect(video(link)!.headers, {
          'Referer': 'https://cdn.test/',
          'User-Agent': kDefaultBrowserUserAgent,
        });
        expect(video(link, player: _vlc)!.headers, isEmpty);
      });

      test('the real one, with what the proxy would have sent', () {
        final it = video(
          _link(
            proxy.getProxyUrl(
              'https://cdn.test/v.m3u8?a=1&b=2',
              headers: {'User-Agent': 'Made up'},
              options: ProxyOptions(referer: 'https://site.test/'),
            ),
          ),
        )!;
        expect(it.address, 'https://cdn.test/v.m3u8?a=1&b=2');
        expect(it.headers, {
          'User-Agent': 'Made up',
          'Referer': 'https://site.test/',
        });
      });

      group('of its cookies', () {
        ExternalVideo? sent(ProxyOptions? options) => video(
          _link(
            proxy.getProxyUrl(
              'https://cdn.test/v.m3u8',
              headers: {'cookie': 'session=made-up; pass=1; passes=2'},
              options: options,
            ),
          ),
        );

        test('those alone that the extension names', () {
          expect(sent(null)!.headers['cookie'], isNull);
          expect(sent(ProxyOptions())!.headers['cookie'], isNull);
          expect(
            sent(ProxyOptions(keepCookies: ['pass']))!.headers['cookie'],
            'pass=1',
          );
        });

        test('nothing where a mirror of the site gets others too: that player '
            'would send them to every address of a playlist', () {
          expect(
            sent(
              ProxyOptions(mirrorHosts: ['cdn.test'], keepCookies: ['pass']),
            ),
            isNull,
          );
          expect(
            sent(
              ProxyOptions(mirrorHosts: ['parts.test'], keepCookies: ['pass']),
            ),
            isNull,
            reason: 'what the playlist lists can be on the mirror',
          );
          expect(
            sent(
              ProxyOptions(
                mirrorHosts: ['cdn.test'],
                keepCookies: ['session', 'pass', 'passes'],
              ),
            )!.headers['cookie'],
            'session=made-up; pass=1; passes=2',
          );
        });
      });

      test('nothing where the player may not send its headers', () {
        final link = _link(
          proxy.getProxyUrl(
            'https://cdn.test/v.m3u8',
            headers: {'Referer': 'https://site.test/'},
          ),
        );
        expect(video(link), isNotNull);
        expect(video(link, player: _vlc), isNull);
      });

      test('nothing where a site changes its cookies as it plays, or where the '
          'proxy makes the playlist itself', () {
        expect(
          video(
            _link(
              proxy.getProxyUrl(
                'https://cdn.test/v.m3u8',
                options: ProxyOptions(keepCookies: ['pass']),
              ),
            ),
          ),
          isNull,
        );
        expect(video(_link(proxy.serveM3u8('#EXTM3U'))), isNull);
        for (final host in ['127.0.0.2', '[::1]', '0.0.0.0', 'localhost']) {
          final served = 'http://$host:8090/v.m3u8';
          expect(video(_link(served)), isNull, reason: served);
          expect(
            video(_link(proxy.getProxyUrl(served))),
            isNull,
            reason: 'a server on this device behind our proxy, $host',
          );
        }
        expect(
          video(_link('http://127.0.0.1:1/proxy?url=https%3A%2F%2Fcdn.test')),
          isNull,
          reason: 'of an earlier launch, or not ours',
        );
      });
    });
  });
}
