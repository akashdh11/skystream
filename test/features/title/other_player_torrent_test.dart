// Plan 4E, Task 4E-12 (4E-R13): a torrent goes to the person's other player as
// debrid's link, else at the address of our own server, which is held for as long
// as that player may ask; where nothing can serve it, ours plays. Every hash, key
// and address is synthetic, no torrent is fetched and no player is started.
import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridConfig;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_players.dart';
import 'package:skystream/common/playback/external_start.dart';
import 'package:skystream/common/playback/external_torrent.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/other_player.dart';
import 'package:skystream/features/title/application/provider_links.dart';

import '../developer/support/fakes.dart';
import 'support/page_support.dart' show HeldPage;
import 'support/play_fakes.dart';
import 'support/sources_fakes.dart';

final _mpv = OtherPlayer(
  externalPlayerById('mpv')!,
  externalPlayerById('mpv')!.starts[TargetPlatform.linux]!,
);

const _hash = '0123456789abcdef0123456789abcdef01234567';
const _magnet = StreamResult(url: 'magnet:?xt=urn:btih:$_hash', source: 'Auto');
const _web = StreamResult(url: 'https://cdn.test/1.m3u8', source: 'Auto');
const _served = 'http://127.0.0.1:1/stream?link=$_hash&index=1&play';

final _film = skyLoaded(type: MultimediaContentType.movie);
final _request = SourcesRequest(title: _film);

/// The person picks [link].
FakePrompts _picks(StreamResult link) => FakePrompts((
  link: link,
  label: 'A label',
  all: ProviderLinks([link]),
  isChosen: false,
));

typedef _Page = ({
  HeldPage page,
  FakeNavigator navigator,
  FakeStarter starter,
  FakeExternalTorrent torrents,
  FakeDebridService debrid,
});

/// The film's page in an app whose plays go to mpv.
Future<_Page> _open({
  ExternalOutcome outcome = ExternalOutcome.started,
  LoadedTitle? title,
  DebridConfig config = debridOff,
  bool canServe = true,
}) async {
  final navigator = FakeNavigator();
  final starter = FakeStarter(outcome);
  final torrents = FakeExternalTorrent(canServe: canServe);
  final debrid = FakeDebridService();
  final page = await loadedPage(
    title ?? _film,
    config: config,
    service: debrid,
    navigator: navigator,
    otherPlayer: _mpv,
    more: [
      externalStarterProvider.overrideWithValue(starter),
      externalTorrentProvider.overrideWithValue(torrents),
    ],
  );
  return (
    page: page,
    navigator: navigator,
    starter: starter,
    torrents: torrents,
    debrid: debrid,
  );
}

/// What the other player was started with.
List<String> _arguments(FakeStarter starter) =>
    (starter.calls.single as CommandCall).arguments;

void main() {
  group("a provider's magnet", () {
    test(
      'is served by our own server, held, and played at its place',
      () async {
        final (:page, :navigator, :starter, :torrents, :debrid) = await _open();
        final prompts = _picks(_magnet);
        final play = page.launch.playProvider(
          _request,
          prompts: prompts,
          at: const Duration(minutes: 31),
        );
        await pumpEventQueue();
        expect(prompts.prepared, hasLength(1));
        expect(starter.calls, isEmpty);
        torrents.answer(_served);
        await play;
        expect(
          _arguments(starter),
          containsAll([
            '--start=1860',
            '--force-media-title=${_film.item.title}',
            _served,
          ]),
        );
        expect(torrents.links, [_magnet.url]);
        expect(torrents.heard, ['serve'], reason: 'mpv reads from it now');
        expect(debrid.asked, isEmpty);
        expect(navigator.launches, isEmpty);
        expect(prompts.told, isEmpty);
      },
    );

    test(
      "that is a season's is served for the episode that was pressed",
      () async {
        final episodes = [
          for (final number in [1, 2])
            Episode(
              name: 'E$number',
              url: 'e$number',
              season: 1,
              episode: number,
            ),
        ];
        final series = skyLoaded(
          type: MultimediaContentType.series,
          episodes: episodes,
        );
        final (:page, navigator: _, starter: _, :torrents, debrid: _) =
            await _open(title: series);
        final play = page.launch.playProvider(
          SourcesRequest(title: series, episode: episodes.last),
          prompts: _picks(_magnet),
        );
        await pumpEventQueue();
        expect(torrents.episodes, [episodes.last]);
        torrents.answer(_served);
        await play;
      },
    );

    test("goes as debrid's link where the person has debrid", () async {
      final (:page, :navigator, :starter, :torrents, :debrid) = await _open(
        config: debridOn,
      );
      final play = page.launch.playProvider(_request, prompts: _picks(_magnet));
      await pumpEventQueue();
      expect(debrid.asked, [_magnet.url]);
      expect(debrid.asks.single.isEpisode, isFalse);
      debrid.answer(debridLink);
      await play;
      expect(_arguments(starter), contains(debridLink.url));
      expect(torrents.links, isEmpty);
      expect(navigator.launches, isEmpty);
    });

    test('is served by ours where debrid has none', () async {
      final (:page, navigator: _, :starter, :torrents, :debrid) = await _open(
        config: debridOn,
      );
      final prompts = _picks(_magnet);
      final play = page.launch.playProvider(_request, prompts: prompts);
      await pumpEventQueue();
      debrid.answer(null);
      await pumpEventQueue();
      torrents.answer(_served);
      await play;
      expect(_arguments(starter), contains(_served));
      expect(prompts.prepared, hasLength(1), reason: 'one dialog for both');
    });

    for (final (why, note) in [
      // Ours says itself what is wrong with it.
      (TorrentNotServed.failed, null),
      (TorrentNotServed.refused, OtherPlayerNote.torrentRefused),
      (TorrentNotServed.unclear, OtherPlayerNote.torrentUnclear),
    ]) {
      test('that our server does not serve (${why.name}) plays in ours, and '
          '${note == null ? 'nothing' : 'why'} is said once that has closed, '
          'each time', () async {
        final (:page, :navigator, :starter, :torrents, debrid: _) =
            await _open();
        final prompts = _picks(_magnet);
        for (var times = 1; times <= 2; times++) {
          final closed = navigator.gate = Completer();
          final play = page.launch.playProvider(_request, prompts: prompts);
          await pumpEventQueue();
          torrents.refuse(why);
          await pumpEventQueue();
          expect(navigator.launches, hasLength(times));
          expect(navigator.launches.last.preloadedStreams!.single, _magnet);
          expect(prompts.told, hasLength(note == null ? 0 : times - 1));
          closed.complete();
          await play;
          expect(prompts.told, [
            for (var i = 0; i < times && note != null; i++) (note, 'mpv'),
          ]);
        }
        expect(starter.calls, isEmpty);
      });
    }

    test(
      'that is refused after the person has given up says nothing',
      () async {
        final (:page, :navigator, starter: _, :torrents, debrid: _) =
            await _open();
        final prompts = _picks(_magnet);
        final play = page.launch.playProvider(_request, prompts: prompts);
        await pumpEventQueue();
        prompts.prepared.single.cancel();
        await play;
        torrents.refuse(TorrentNotServed.refused);
        await pumpEventQueue();
        expect(navigator.launches, isEmpty);
        expect(prompts.told, isEmpty);
      },
    );

    test('leaves nothing of itself in the log', () async {
      await quietly(() async {
        final (:page, navigator: _, starter: _, :torrents, debrid: _) =
            await _open(outcome: ExternalOutcome.failed);
        final play = page.launch.playProvider(
          _request,
          prompts: _picks(_magnet),
        );
        await pumpEventQueue();
        torrents.answer(_served);
        await play;
        final log = [for (final line in talker.history) '${line.message}'];
        expect(log.join('\n'), isNot(contains(_hash)));
      });
    });
  });

  test(
    "an add-on's torrent that had no debrid link in the panel is served, and "
    'debrid is not asked again',
    () async {
      final film = stremioLoaded();
      final torrent = stremioTorrent(addonA);
      final shown = linksOf([torrent]);
      final (:page, :navigator, :starter, :torrents, :debrid) = await _open(
        title: film,
        config: debridOn,
      );
      final play = page.launch.play(
        SourcesRequest(title: film),
        pickOf(shown.single, shown),
        prompts: FakePrompts(),
      );
      await pumpEventQueue();
      torrents.answer(_served);
      await play;
      expect(debrid.asked, isEmpty);
      expect(torrents.links, [torrent.magnetUri]);
      expect(_arguments(starter), contains(_served));
      expect(navigator.launches, isEmpty);
    },
  );

  group('the server is let go', () {
    for (final (outcome, note) in [
      (ExternalOutcome.notInstalled, OtherPlayerNote.notInstalled),
      (ExternalOutcome.failed, OtherPlayerNote.failed),
    ]) {
      test(
        'when the other player ends ${outcome.name}, and ours has it',
        () async {
          final (:page, :navigator, starter: _, :torrents, debrid: _) =
              await _open(outcome: outcome);
          final prompts = _picks(_magnet);
          final play = page.launch.playProvider(_request, prompts: prompts);
          await pumpEventQueue();
          torrents.answer(_served);
          await play;
          expect(torrents.heard, ['serve', 'release']);
          expect(navigator.launches.single.preloadedStreams!.single, _magnet);
          expect(prompts.told, [(note, 'mpv')]);
        },
      );
    }

    test('on Cancel, and nothing opens with what comes after it', () async {
      final (:page, :navigator, :starter, :torrents, debrid: _) = await _open();
      final prompts = _picks(_magnet);
      final play = page.launch.playProvider(_request, prompts: prompts);
      await pumpEventQueue();
      prompts.prepared.single.cancel();
      await play;
      expect(torrents.heard, ['serve', 'release']);
      torrents.answer(_served);
      await pumpEventQueue();
      expect(starter.calls, isEmpty);
      expect(navigator.launches, isEmpty);
      expect(prompts.told, isEmpty);
    });

    test('when the page goes meanwhile', () async {
      await quietly(() async {
        final (:page, :navigator, :starter, :torrents, debrid: _) =
            await _open();
        final play = page.launch.playProvider(
          _request,
          prompts: _picks(_magnet),
        );
        await pumpEventQueue();
        page.close();
        await pumpEventQueue();
        torrents.answer(_served);
        await play;
        expect(torrents.heard, ['serve', 'release']);
        expect(starter.calls, isEmpty);
        expect(navigator.launches, isEmpty);
      });
    });

    test('when another link plays there after it', () async {
      final (:page, navigator: _, :starter, :torrents, debrid: _) =
          await _open();
      final play = page.launch.playProvider(_request, prompts: _picks(_magnet));
      await pumpEventQueue();
      torrents.answer(_served);
      await play;
      await page.launch.playProvider(_request, prompts: _picks(_web));
      expect(starter.calls, hasLength(2));
      expect(torrents.heard, ['serve', 'release']);
    });
  });

  test('a Cancel while debrid is asked ends that, and leaves alone what an '
      'earlier play is watching', () async {
    final (:page, :navigator, :starter, :torrents, :debrid) = await _open(
      config: debridOn,
    );
    final prompts = _picks(_magnet);
    final play = page.launch.playProvider(_request, prompts: prompts);
    await pumpEventQueue();
    prompts.prepared.single.cancel();
    await play;
    await pumpEventQueue();
    expect(debrid.asks.single.scope.isCancelled, isTrue);
    expect(torrents.heard, isEmpty);
    expect(starter.calls, isEmpty);
    expect(navigator.launches, isEmpty);
  });

  test('a second torrent takes the place of the first', () async {
    final (:page, navigator: _, :starter, :torrents, debrid: _) = await _open();
    for (final address in [_served, '$_served&second']) {
      final play = page.launch.playProvider(_request, prompts: _picks(_magnet));
      await pumpEventQueue();
      torrents.answer(address);
      await play;
    }
    expect(starter.calls, hasLength(2));
    expect(torrents.heard, ['serve', 'serve']);
  });

  test('a press while one is prepared opens nothing more', () async {
    await quietly(() async {
      final (:page, navigator: _, :starter, :torrents, debrid: _) =
          await _open();
      final prompts = _picks(_magnet);
      final play = page.launch.playProvider(_request, prompts: prompts);
      await pumpEventQueue();
      await page.launch.playProvider(_request, prompts: prompts);
      expect(prompts.asked, hasLength(1));
      expect(refusals(), hasLength(1));
      torrents.answer(_served);
      await play;
      expect(starter.calls, hasLength(1));
    });
  });

  group('where the system lets our server serve nobody else', () {
    test('ours plays it, and says so once', () async {
      final (:page, :navigator, :starter, :torrents, debrid: _) = await _open(
        canServe: false,
      );
      final prompts = _picks(_magnet);
      final closed = navigator.gate = Completer();
      final play = page.launch.playProvider(_request, prompts: prompts);
      await pumpEventQueue();
      expect(navigator.launches.single.preloadedStreams!.single, _magnet);
      expect(prompts.told, isEmpty, reason: 'ours lies over it');
      closed.complete();
      await play;
      expect(prompts.told, [(OtherPlayerNote.torrentStays, 'mpv')]);
      await page.launch.playProvider(_request, prompts: prompts);
      expect(navigator.launches, hasLength(2));
      expect(prompts.told, hasLength(1));
      expect(prompts.prepared, isEmpty, reason: 'there is nothing to wait for');
      expect(starter.calls, isEmpty);
      expect(torrents.links, isEmpty);
    });

    test("debrid's link still goes to the other player", () async {
      final (:page, :navigator, :starter, torrents: _, :debrid) = await _open(
        canServe: false,
        config: debridOn,
      );
      final prompts = _picks(_magnet);
      final play = page.launch.playProvider(_request, prompts: prompts);
      await pumpEventQueue();
      debrid.answer(debridLink);
      await play;
      expect(_arguments(starter), contains(debridLink.url));
      expect(navigator.launches, isEmpty);
      expect(prompts.told, isEmpty);
    });
  });
}
