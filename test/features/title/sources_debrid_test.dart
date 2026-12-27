// Plan 4A (Task 4A-9b; 4A-R8) and plan 4E (Task 4E-14; 4E-R15, the last group):
// a torrent picked in the sources panel goes
// through debrid while the panel is open. Its link plays first, the same one,
// with the same subtitle names, as the player's Retry gets; without one the
// torrent plays as it is. Going back, another pick and the panel's end each end
// what is asked, and nothing of it plays, not even later.
//
// Debrid is a stand-in that the test answers, its key made up and every address
// synthetic. sources_panel_debrid_test.dart has the panel.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/stremio_play.dart' show viaDebrid;
import 'package:skystream/features/player/data/registry/addon_playback_launcher.dart'
    show AddonStreamConverter;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/title/application/sources_debrid.dart';
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_play.dart'
    show launchOf;

import '../../support/same_stream_results.dart' show expectSameStreamResults;
import 'support/sources_fakes.dart';

/// One open panel's debrid, in a container of its own.
final class _Panel {
  _Panel(
    this.request, {
    DebridConfig config = debridOn,
    Future<void>? settingsRead,
  }) {
    container = ProviderContainer.test(
      overrides: [
        ...sourcesOverrides(FakeSourcesCalls()),
        ...debridOverrides(config, service, read: settingsRead),
      ],
    );
    _held = container.listen(
      sourcesDebridProvider(request),
      (_, next) => states.add(next),
    );
  }

  final SourcesRequest request;
  final service = FakeDebridService();
  final states = <DebridWait?>[];
  late final ProviderContainer container;
  late final ProviderSubscription<DebridWait?> _held;

  SourcesDebrid get debrid =>
      container.read(sourcesDebridProvider(request).notifier);

  DebridWait? get wait => container.read(sourcesDebridProvider(request));

  /// Reads the settings, as the panel does when it opens.
  Future<void> readSettings() => container.read(debridSettingsProvider.future);

  /// The panel has gone.
  void close() => _held.close();
}

final _film = SourcesRequest(title: stremioLoaded());
final _shown = linksOf([
  stremioTorrent(addonA),
  stremioStream(addonB, 'https://b.test/v/1.mp4'),
  scraperStream,
]);
final scraperStream = nuvioStream(scraperOne, 'https://n.test/1.m3u8');
const _otherMagnet =
    'magnet:?xt=urn:btih:89abcdef0123456789abcdef0123456789abcdef';

void main() {
  test("a torrent's debrid link plays first, its subtitles named, as the "
      "registry's retry gives it, then the torrent and the rest", () async {
    final panel = _Panel(_film);
    await panel.readSettings();
    final torrent = stremioTorrent(addonA);
    final going = panel.debrid.through(pickOf(_shown.first, _shown));
    expect(going, isA<Future<SourcesPick?>>());
    expect(panel.wait?.link, _shown.first);
    expect(panel.wait?.progress, isNull);
    await pumpEventQueue();
    expect(panel.service.asked, [torrent.magnetUri]);
    expect(panel.service.asks.single.isEpisode, isFalse);

    panel.service.step(DebridStep.sending);
    expect(panel.wait?.progress?.step, DebridStep.sending);
    panel.service.step(DebridStep.fetching, 40);
    expect(panel.wait?.progress?.percent, 40);
    panel.service.answer(debridLink);
    final pick = (await going)!;

    // What the registry's retry makes of the same torrent.
    final again = viaDebrid(panel.container.read, torrent);
    await pumpEventQueue();
    panel.service.answer(debridLink);
    final copy = await again;
    final retry = const AddonStreamConverter().toStreamResults([
      copy,
    ], selected: copy);
    StreamResult byRegistry(StremioStream stream) =>
        const AddonStreamConverter().toStreamResults([stream]).single;

    final launch = launchOf(_film, pick, languageName: languageNameOf);
    final links = launch.preloadedStreams!;
    expectSameStreamResults([links.first], [retry.first]);
    expect(links.first.url, debridLink.url);
    expect(
      [for (final subtitle in links.first.subtitles!) subtitle.label],
      ['English', 'Hindi'],
    );
    // What asks debrid anew once the link has run out.
    expect(links.first.madeFrom?.magnet, torrent.magnetUri);
    expectSameStreamResults(links.sublist(1, 3), [
      byRegistry(torrent),
      byRegistry(_shown[1].stremio!),
    ]);
    expect(links.last.url, scraperStream.url);
    expect(launch.item.streamAddonUrl, addonA.id.id);
    expect(panel.wait, isNotNull, reason: 'it says so until the panel goes');
  });

  test("a scraper's torrent goes the same way, and an episode's says that it "
      'is one', () async {
    final series = stremioLoaded(
      type: 'series',
      id: 'tt0944947',
      videos: const [
        StremioVideo(id: 'tt0944947:1:1', title: 'One', season: 1, episode: 1),
        StremioVideo(id: 'tt0944947:1:2', title: 'Two', season: 1, episode: 2),
      ],
    );
    final panel = _Panel(
      SourcesRequest(title: series, episode: series.item.episodes!.last),
    );
    await panel.readSettings();
    final links = linksOf([nuvioStream(scraperOne, _otherMagnet)]);
    final going = panel.debrid.through(pickOf(links.single, links));
    await pumpEventQueue();
    expect(panel.service.asked, [_otherMagnet]);
    expect(panel.service.asks.single.isEpisode, isTrue);
    panel.service.answer(debridLink);
    final direct = (await going)!.direct!;
    expect(direct.url, debridLink.url);
    expect(direct.madeFrom?.magnet, _otherMagnet);
    expect(direct.quality, links.single.facts.height);
  });

  test('with debrid off, and for a link that is no torrent, the pick is given '
      'back at once, as it is', () async {
    for (final (what, config, picked) in [
      ('debrid off, a torrent', debridOff, _shown[0]),
      ("debrid on, an add-on's link", debridOn, _shown[1]),
      ("debrid on, a scraper's link", debridOn, _shown[2]),
    ]) {
      final panel = _Panel(_film, config: config);
      await panel.readSettings();
      final pick = pickOf(picked, _shown);
      expect(panel.debrid.through(pick), same(pick), reason: what);
      expect(panel.service.asked, isEmpty, reason: what);
      expect(panel.states, isEmpty, reason: '$what: nothing to say');
    }
  });

  test('without a link the torrent plays as it is', () async {
    for (final link in [
      null,
      const DebridLink(url: ''),
      const DebridLink(url: ' '),
    ]) {
      final panel = _Panel(_film);
      await panel.readSettings();
      final going = panel.debrid.through(pickOf(_shown.first, _shown));
      await pumpEventQueue();
      panel.service.answer(link);
      final pick = (await going)!;
      expect(pick.direct, isNull);
      expect(pick.picked, _shown.first);
      expect(pick.links, hasLength(3));
    }
  });

  test('going back ends it: nothing is said, and nothing plays, not even once '
      'debrid answers', () async {
    final panel = _Panel(_film);
    await panel.readSettings();
    final going = panel.debrid.through(pickOf(_shown.first, _shown));
    await pumpEventQueue();
    panel.debrid.cancel();
    expect(panel.wait, isNull);
    expect(panel.service.asks.single.scope.isCancelled, isTrue);
    expect(await going, isNull);
    final said = panel.states.length;
    panel.service
      ..step(DebridStep.unlocking)
      ..answer(debridLink);
    await pumpEventQueue();
    expect(panel.states, hasLength(said));

    // The same torrent can be picked again.
    final again = panel.debrid.through(pickOf(_shown.first, _shown));
    await pumpEventQueue();
    expect(panel.service.asked, hasLength(2));
    panel.service.answer(debridLink);
    expect((await again)!.direct?.url, debridLink.url);
  });

  test('another torrent takes its place, and another link too', () async {
    final panel = _Panel(_film);
    await panel.readSettings();
    final links = linksOf([
      stremioTorrent(addonA),
      nuvioStream(scraperOne, _otherMagnet),
      stremioStream(addonB, 'https://b.test/v/1.mp4'),
    ]);
    final first = panel.debrid.through(pickOf(links[0], links));
    await pumpEventQueue();
    final second = panel.debrid.through(pickOf(links[1], links));
    await pumpEventQueue();
    expect(await first, isNull);
    expect(panel.service.asks.first.scope.isCancelled, isTrue);
    expect(panel.service.asked, hasLength(2));
    expect(panel.wait?.link, links[1]);

    final direct = pickOf(links[2], links);
    expect(panel.debrid.through(direct), same(direct));
    expect(await second, isNull);
    expect(panel.wait, isNull);
  });

  test('the torrent that waits, picked again, is asked for once and plays '
      'once', () async {
    final panel = _Panel(_film);
    await panel.readSettings();
    final pick = pickOf(_shown.first, _shown);
    final going = panel.debrid.through(pick);
    await pumpEventQueue();
    expect(await panel.debrid.through(pick), isNull);
    expect(panel.service.asked, hasLength(1));
    panel.service.answer(debridLink);
    expect((await going)!.direct?.url, debridLink.url);
  });

  group('while the settings are first read', () {
    test('nothing is said, and debrid is asked once they are here', () async {
      final read = Completer<void>();
      final panel = _Panel(_film, settingsRead: read.future);
      final going = panel.debrid.through(pickOf(_shown.first, _shown));
      await pumpEventQueue();
      expect(panel.states, isEmpty);
      expect(panel.service.asked, isEmpty);
      read.complete();
      await pumpEventQueue();
      expect(panel.wait?.link, _shown.first);
      expect(panel.service.asked, hasLength(1));
      panel.service.answer(debridLink);
      expect((await going)!.direct?.url, debridLink.url);
    });

    test(
      'debrid that turns out to be off plays the torrent as it is',
      () async {
        final read = Completer<void>();
        final panel = _Panel(
          _film,
          config: debridOff,
          settingsRead: read.future,
        );
        final pick = pickOf(_shown.first, _shown);
        final going = panel.debrid.through(pick);
        read.complete();
        expect(await going, same(pick));
        expect(panel.states, isEmpty);
        expect(panel.service.asked, isEmpty);
      },
    );

    test(
      'a panel that goes asks debrid nothing, and touches no state',
      () async {
        final read = Completer<void>();
        final panel = _Panel(_film, settingsRead: read.future);
        final going = panel.debrid.through(pickOf(_shown.first, _shown));
        panel.close();
        await pumpEventQueue();
        expect(
          panel.container.read(sourcesDebridProvider(_film).exists),
          isFalse,
        );
        read.complete();
        expect(await going, isNull);
        expect(panel.service.asked, isEmpty);
        expect(panel.states, isEmpty);
      },
    );
  });

  group('a torrent that is to be saved', () {
    test(
      "is saved from debrid's link, which says what it was made from, and is "
      'asked for as a download asks',
      () async {
        for (final (torrent, fileName) in [
          (
            stremioStream(
              addonA,
              null,
              name: '1080p',
              infoHash: '0123456789abcdef0123456789abcdef01234567',
              filename: 'Glass.Harbor.1080p.mkv',
            ),
            'Glass.Harbor.1080p.mkv',
          ),
          (nuvioStream(scraperOne, _otherMagnet, quality: '1080p'), null),
        ]) {
          for (final wantsSeason in [true, false]) {
            final panel = _Panel(_film);
            await panel.readSettings();
            final link = linksOf([torrent]).single;
            final going = panel.debrid.toSave(link, wantsSeason: wantsSeason);
            expect(panel.wait?.link, link);
            expect(panel.wait?.isToSave, isTrue);
            await pumpEventQueue();
            final magnet = link.toStreamResult()!.url;
            expect(panel.service.asked, [magnet]);
            final ask = panel.service.asks.single;
            expect(ask.fileName, fileName);
            expect(ask.isEpisode, isFalse);
            expect(ask.toSave, (
              wantsSeason: wantsSeason,
              isSent: false,
              isAsked: true,
            ));
            panel.service.step(DebridStep.fetching, 40);
            expect(panel.wait?.progress?.percent, 40);
            expect(panel.wait?.isToSave, isTrue);

            panel.service.answer(debridLink);
            final file = (await going)!;
            expect(file.why, isNull);
            expect(file.link?.url, debridLink.url);
            expect(file.link?.quality, 1080);
            expect(file.link?.headers ?? const {}, isEmpty);
            expect(file.link?.madeFrom, (magnet: magnet, filename: fileName));
            // The panel stays, so nothing is said any more.
            expect(panel.wait, isNull);
          }
        }
      },
    );

    test('says why there is no link', () async {
      for (final why in [null, ...DebridWhy.values]) {
        final panel = _Panel(_film);
        await panel.readSettings();
        final going = panel.debrid.toSave(_shown.first, wantsSeason: false);
        await pumpEventQueue();
        panel.service.refuse(why);
        expect(await going, (link: null, why: why));
        expect(panel.wait, isNull);
      }
      // An address of nothing is none.
      final panel = _Panel(_film);
      await panel.readSettings();
      final going = panel.debrid.toSave(_shown.first, wantsSeason: false);
      await pumpEventQueue();
      panel.service.answer(const DebridLink(url: ' '));
      expect(await going, (link: null, why: null));
    });

    test('is asked for once however often it is pressed, and can be asked for '
        'anew after a Cancel', () async {
      final panel = _Panel(_film);
      await panel.readSettings();
      final first = panel.debrid.toSave(_shown.first, wantsSeason: false);
      await pumpEventQueue();
      expect(
        await panel.debrid.toSave(_shown.first, wantsSeason: false),
        isNull,
      );
      expect(panel.service.asked, hasLength(1));
      expect(panel.wait, isNotNull);

      panel.debrid.cancel();
      expect(panel.wait, isNull);
      expect(await first, isNull);
      expect(panel.service.asks.single.scope.isCancelled, isTrue);
      panel.service.answer(debridLink);
      await pumpEventQueue();
      expect(panel.wait, isNull);

      final again = panel.debrid.toSave(_shown.first, wantsSeason: false);
      await pumpEventQueue();
      expect(panel.service.asked, hasLength(2));
      panel.service.answer(debridLink);
      expect((await again)!.link, isNotNull);
    });

    test(
      'gives its place to a play of the same one, and takes it from that',
      () async {
        final panel = _Panel(_film);
        await panel.readSettings();
        final saved = panel.debrid.toSave(_shown.first, wantsSeason: false);
        await pumpEventQueue();
        final played = panel.debrid.through(pickOf(_shown.first, _shown));
        await pumpEventQueue();
        expect(await saved, isNull);
        expect(panel.wait?.isToSave, isFalse);
        final savedNow = panel.debrid.toSave(_shown.first, wantsSeason: false);
        await pumpEventQueue();
        expect(await played, isNull);
        expect(panel.wait?.isToSave, isTrue);
        expect(panel.service.asks.map((ask) => ask.toSave != null), [
          true,
          false,
          true,
        ]);
        expect(panel.service.asks.map((ask) => ask.scope.isCancelled), [
          true,
          true,
          false,
        ]);
        panel.service.answer(debridLink);
        expect((await savedNow)!.link, isNotNull);
      },
    );

    test('ends with its panel', () async {
      final panel = _Panel(_film);
      await panel.readSettings();
      final going = panel.debrid.toSave(_shown.first, wantsSeason: false);
      await pumpEventQueue();
      panel.close();
      await pumpEventQueue();
      expect(panel.service.asks.single.scope.isCancelled, isTrue);
      expect(await going, isNull);
    });
  });

  test('a panel that goes while debrid works ends it', () async {
    final panel = _Panel(_film);
    await panel.readSettings();
    final going = panel.debrid.through(pickOf(_shown.first, _shown));
    await pumpEventQueue();
    panel.close();
    await pumpEventQueue();
    expect(panel.service.asks.single.scope.isCancelled, isTrue);
    expect(await going, isNull);
    panel.service
      ..step(DebridStep.unlocking)
      ..answer(debridLink);
    await pumpEventQueue();
  });
}
