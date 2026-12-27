// What a play hands the player.
//
// - A provider's title (plan 4A, Task 4A-4; R1): its Play, or an episode's
//   row, opens the player at once, with the title as its page loaded it, the
//   episode and its address, and no links, which is how the player knows to
//   ask the title's provider itself (contract 3). title_provider_play_test.dart
//   takes such a launch on to the player's own resolver.
// - A pick in the sources panel, a Stremio or a TMDB title's (plan 2J, Task
//   2J-9; Ruling 2J-9): the picked source first, then the others the panel
//   showed, in their order (4A-R10).
// - Several episodes under a film's type go as a series, and a live channel as
//   the first of its entries (plan 4B, Task 4B-1).
//
// The page is hosted as the shell hosts it, its runtimes faked at the seams
// and the player at the navigator. Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' hide LogLevel;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, ProviderOrigin, StremioOrigin;
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_play.dart';

import '../../support/app_golden.dart';
import '../../support/same_stream_results.dart' show expectSameStreamResults;
import '../developer/support/fakes.dart';
import 'support/play_fakes.dart';
import 'support/sources_fakes.dart';

/// A live channel as its page loads it: one address, and no episode.
final _channel = LoadedTitle(
  MultimediaItem(
    title: 'Channel One',
    url: 'https://site.test/live/one',
    posterUrl: '',
    contentType: MultimediaContentType.livestream,
    provider: skyPlugin.id,
  ),
  const ProviderOrigin(plugin: skyPlugin),
);

/// Expects [item] to be [loaded]'s item in everything a title holds, its type
/// [as]. What wasn't sent as a series has no TMDB number once it is one.
void _expectAsLoaded(
  MultimediaItem item,
  LoadedTitle loaded, {
  required MultimediaContentType as,
}) => expect(item.toJson(), {
  ...loaded.item.toJson(),
  'type': as.name,
  if (as != loaded.item.contentType) 'tmdbId': null,
});

/// [launchOf] with the player's own names for the subtitles, as the page has
/// them.
PlayerLaunch _launchOf(SourcesRequest request, SourcesPick pick) =>
    launchOf(request, pick, languageName: languageNameOf);

/// [link] as the player gets it.
StreamResult _resultOf(SourceLink link) =>
    link.toStreamResult(languageName: languageNameOf)!;

void main() {
  setUpAll(loadAppTestFonts);

  // -- A provider's title -----------------------------------------------------

  for (final (what, loaded, stop, episode, videoUrl)
      in <(String, LoadedTitle, String, int?, String)>[
        (
          'a SkyStream film',
          skyLoaded(tmdbId: 438631),
          'title-play',
          null,
          'https://site.test/title/dune',
        ),
        (
          'a SkyStream film listed as one episode',
          skyLoaded(episodes: episodesAt('https://site.test', 1)),
          'title-play',
          null,
          'https://site.test/s1e1',
        ),
        (
          "a SkyStream sub-provider's episode",
          skyLoaded(sub: 'anime', episodes: episodesAt('https://site.test', 3)),
          'title-episode-1-2',
          1,
          'https://site.test/s1e2',
        ),
        (
          'a CloudStream film',
          csLoaded(tmdbId: 329865),
          'title-play',
          null,
          'cs3data:eyJ1cmwiOiIxIn0',
        ),
        (
          'a CloudStream episode',
          csLoaded(
            episodes: [
              Episode(name: 'One', url: 'cs3data:b25l', season: 1, episode: 1),
              Episode(name: 'Two', url: 'cs3data:dHdv', season: 1, episode: 2),
            ],
          ),
          'title-episode-1-2',
          1,
          'cs3data:dHdv',
        ),
        (
          'a live channel',
          _channel,
          'title-play',
          null,
          'https://site.test/live/one',
        ),
        // It has no episodes: its Play opens the first of its entries.
        (
          'a live channel with entries',
          skyLoaded(
            type: MultimediaContentType.livestream,
            episodes: episodesAt('https://site.test', 3),
          ),
          'title-play',
          null,
          'https://site.test/s1e1',
        ),
      ]) {
    testWidgets('$what plays at once: no panel, and no links, so the player '
        'asks its provider', (tester) async {
      final calls = FakeSourcesCalls();
      final navigator = FakeNavigator();
      await pumpLoadedTitle(
        tester,
        loaded: loaded,
        calls: calls,
        navigator: navigator,
      );
      await tester.tap(findStop(stop));
      await tester.pumpAndSettle();
      expect(sourcesPanels, findsNothing);
      expect(calls.scopes, isEmpty, reason: 'the page asks for no source');
      final launch = navigator.launches.single;
      expect(launch.preloadedStreams, isNull);
      // The title as its page loaded it, with the stamp the player finds its
      // provider by, and its history by its address. These plugins name no
      // type, which reads as a film's: their episodes go as a series' (below).
      if (episode == null) {
        expect(launch.item, same(loaded.item));
      } else {
        _expectAsLoaded(launch.item, loaded, as: MultimediaContentType.series);
      }
      expect(
        launch.episode,
        episode == null ? isNull : same(loaded.item.episodes![episode]),
      );
      expect(launch.videoUrl, videoUrl);
    });
  }

  // -- What the player takes a title for ---------------------------------------

  // Plan 4B, 4B-R2. The player keeps a place for each episode of a series and
  // of an anime alone: under any other type the second episode would open where
  // the first was left.
  for (final (what, type, episodes, sent)
      in <(String, MultimediaContentType, int, MultimediaContentType)>[
        ("three episodes under a film's type go", .movie, 3, .series),
        ('three episodes of some other type go', .other, 3, .series),
        ('a series goes', .series, 3, .series),
        ('an anime goes', .anime, 3, .anime),
        ('a film goes', .movie, 0, .movie),
        ('a film listed as one episode goes', .movie, 1, .movie),
        ('one episode of some other type goes', .other, 1, .other),
        ('a series of one episode goes', .series, 1, .series),
        ('an anime of one episode goes', .anime, 1, .anime),
        ('a live channel with entries goes', .livestream, 3, .livestream),
      ]) {
    test('$what to the player as "${sent.name}", all else of the title as it '
        'loaded', () {
      final loaded = skyLoaded(
        type: type,
        episodes: episodesAt('https://site.test', episodes),
        tmdbId: 438631,
      );
      final request = SourcesRequest(title: loaded);
      for (final launch in [
        providerLaunchOf(request),
        _launchOf(request, onlyPick(scraperStream)),
      ]) {
        expect(launch.item.contentType, sent);
        _expectAsLoaded(launch.item, loaded, as: sent);
        if (sent == type) expect(launch.item, same(loaded.item));
      }
    });
  }

  // The player marks an episode, and with none it takes the title for watched to
  // its end: the second episode, a week later, found no trace of the first.
  test('the one episode a series or an anime has so far goes to the player as '
      'that episode, and a film goes as none', () {
    final entries = episodesAt('https://site.test', 1);
    for (final (type, episode) in [
      (MultimediaContentType.series, entries.single),
      (MultimediaContentType.anime, entries.single),
      (MultimediaContentType.movie, null),
      (MultimediaContentType.other, null),
      (MultimediaContentType.livestream, null),
    ]) {
      final request = SourcesRequest(
        title: skyLoaded(type: type, episodes: entries),
      );
      for (final launch in [
        providerLaunchOf(request),
        _launchOf(request, onlyPick(scraperStream)),
      ]) {
        expect(launch.episode, episode, reason: type.name);
        expect(launch.videoUrl, entries.single.url);
      }
    }
  });

  // The review of 4B-1, 2.
  test('a film sent in two versions goes as it came: a film, with one place '
      'and its TMDB number', () {
    for (final entries in [
      // CloudStream's anime film, its sub and its dub.
      [
        for (final dub in [DubStatus.subbed, DubStatus.dubbed])
          Episode(
            name: 'The Film',
            url: 'cs3data:${dub.name}',
            season: 1,
            episode: 1,
            dubStatus: dub,
          ),
      ],
      [
        for (final quality in ['1080p', '720p'])
          Episode(name: quality, url: 'https://site.test/$quality'),
      ],
    ]) {
      final loaded = skyLoaded(episodes: entries, tmdbId: 438631);
      final launch = providerLaunchOf(
        SourcesRequest(title: loaded, episode: entries.last),
      );
      expect(launch.item, same(loaded.item));
      expect(launch.videoUrl, entries.last.url);
    }
  });

  test("a series' type and the add-on a source came from go to the player "
      'together', () {
    final loaded = skyLoaded(episodes: episodesAt('https://site.test', 2));
    final item = _launchOf(
      SourcesRequest(title: loaded),
      onlyPick(firstStream),
    ).item;
    expect(item.contentType, MultimediaContentType.series);
    expect(item.streamAddonUrl, addonA.id.id);
  });

  test('40 episodes sent without numbers reach the player in the order they '
      'were sent', () {
    final sent = [for (var i = 1; i <= 40; i++) 'https://site.test/part/$i'];
    final loaded = skyLoaded(
      episodes: [for (final url in sent) Episode(name: 'Part', url: url)],
    );
    final item = providerLaunchOf(SourcesRequest(title: loaded)).item;
    expect(item, isNot(same(loaded.item)), reason: 'a copy, as a series');
    expect([for (final episode in item.episodes!) episode.url], sent);
  });

  // -- A pick -----------------------------------------------------------------

  final stremioSeries = stremioLoaded(
    type: 'series',
    id: 'tt0944947',
    videos: const [
      StremioVideo(id: 'tt0944947:1:1', title: 'One', season: 1, episode: 1),
      StremioVideo(id: 'tt0944947:1:2', title: 'Two', season: 1, episode: 2),
    ],
  );
  final tmdbSeries = tmdbLoaded(
    kind: TmdbKind.tv,
    id: 1001,
    title: 'Stand-in Series 1001',
    seasons: const [1],
  );
  for (final (what, request, picked, videoUrl, addon)
      in <(String, SourcesRequest, int, String, String?)>[
        (
          "a Stremio episode, an add-on's link",
          SourcesRequest(
            title: stremioSeries,
            episode: stremioSeries.item.episodes![1],
          ),
          0,
          'tt0944947:1:2',
          addonA.id.id,
        ),
        (
          "a TMDB film, an add-on's link",
          SourcesRequest(title: tmdbLoaded()),
          1,
          tmdbTitleKey(TmdbKind.movie, 1),
          addonA.id.id,
        ),
        // Nuvio's source, the last shown.
        (
          "a TMDB episode, a scraper's link",
          SourcesRequest(
            title: tmdbSeries,
            episode: tmdbEpisodesAt(1001, 1, 3)[1],
          ),
          3,
          tmdbEpisodeKey(1001, 1, 2),
          null,
        ),
      ]) {
    test('launchOf: the picked source first, then the shown ones, with the '
        'title, the episode and its address ($what)', () {
      final shown = linksOf([
        firstStream,
        secondStream,
        thirdStream,
        scraperStream,
      ]);
      final launch = _launchOf(request, pickOf(shown[picked], shown));
      expectSameStreamResults(launch.preloadedStreams!, [
        _resultOf(shown[picked]),
        for (final (index, link) in shown.indexed)
          if (index != picked) _resultOf(link),
      ]);
      expect(launch.episode, same(request.episode));
      expect(launch.videoUrl, videoUrl);
      // The title as its page loaded it, and the add-on whose link plays.
      final item = request.title.item;
      expect(launch.item.title, item.title);
      expect(launch.item.url, item.url);
      expect(launch.item.source, item.source);
      expect(launch.item.addonUrl, item.addonUrl);
      expect(launch.item.addonType, item.addonType);
      expect(launch.item.episodes, item.episodes);
      expect(launch.item.streamAddonUrl, addon);
    });
  }

  test('a Stremio pick sets streamAddonUrl; a Nuvio pick on a Stremio title '
      'leaves it null', () {
    final film = stremioLoaded(moviedbId: 157336);
    final request = SourcesRequest(title: film);
    final shown = linksOf([
      stremioStream(addonB, 'https://b.test/v/1.mp4'),
      scraperStream,
    ]);
    final byAddon = _launchOf(request, pickOf(shown.first, shown));
    expect(
      byAddon.item.streamAddonUrl,
      'https://b.test/k3y/manifest.json',
      reason: "the add-on whose link plays, by its id: its address",
    );
    expect(byAddon.item.addonUrl, cinema.manifestUrl, reason: 'kept');
    final byScraper = _launchOf(request, pickOf(shown.last, shown));
    expect(byScraper.item.streamAddonUrl, isNull);
    expect(byScraper.item.addonUrl, cinema.manifestUrl);
    expect(handedOver(byScraper), [
      scraperStream.url,
      'https://b.test/v/1.mp4',
    ]);
  });

  test('the launch says whether a person pressed that very link', () {
    final request = SourcesRequest(title: stremioLoaded(moviedbId: 157336));
    final shown = linksOf([firstStream, secondStream]);
    final pressed = pickOf(shown.first, shown);
    final taken = SourcesPick(shown.first, shown, isPressed: false);
    expect(_launchOf(request, pressed).isPicked, isTrue);
    expect(_launchOf(request, taken).isPicked, isFalse);
    // Also where debrid has it.
    final debrid = providerStream('https://cdn.test/2.mkv', source: '720p');
    expect(_launchOf(request, pressed.through(debrid)).isPicked, isTrue);
    expect(_launchOf(request, taken.through(debrid)).isPicked, isFalse);
  });

  // The player opens a file on another machine for such a launch alone.
  test("a copy's launch says that it is the app's own, and no other does", () {
    final request = SourcesRequest(title: stremioLoaded());
    expect(
      copyLaunchOf(
        request,
        const DownloadedCopy(path: '/films/one.mkv'),
        sourceName: 'Downloaded',
      ).isSavedCopy,
      isTrue,
    );
    final shown = linksOf([firstStream, secondStream]);
    final link = _launchOf(request, pickOf(shown.first, shown));
    expect(link.isSavedCopy, isFalse);
  });

  test('a copy names the add-on its link was of, and no other', () {
    final request = SourcesRequest(title: stremioLoaded(moviedbId: 157336));
    MultimediaItem of(DownloadedCopy copy) =>
        copyLaunchOf(request, copy, sourceName: 'Downloaded').item;
    final own = of(
      const DownloadedCopy(
        path: '/films/one.mkv',
        streamAddonUrl: 'https://a.test/manifest.json',
      ),
    );
    expect(own.streamAddonUrl, 'https://a.test/manifest.json');
    expect(own.addonUrl, request.title.item.addonUrl);
    expect(of(const DownloadedCopy(path: '/one.mkv')).streamAddonUrl, isNull);
  });

  // The final review's M1: a debrid link that fails to open falls back to the
  // torrent picked, as the player's Retry, whose list keeps it second, does.
  test("launchOf puts what debrid made of the picked source ahead of it, and "
      'keeps that second, the shown ones after them', () {
    final request = SourcesRequest(title: stremioLoaded());
    final shown = linksOf([
      firstStream,
      secondStream,
      thirdStream,
      scraperStream,
    ]);
    final pick = pickOf(shown[1], shown);
    // What debrid made of the picked source, as the player gets it.
    final debrid = providerStream(
      'https://cdn.debrid.test/dl/2.mkv',
      source: '720p',
    );
    final others = [secondStream.url, firstStream.url, thirdStream.url];
    final launch = _launchOf(request, pick.through(debrid));
    expect(launch.preloadedStreams!.first, same(debrid));
    expect(handedOver(launch), [
      debrid.url,
      ...others,
      scraperStream.url,
    ], reason: 'the picked source second, to fall back on, and once');

    // The rest is the pick's launch, as without debrid.
    final plain = _launchOf(request, pick);
    expect(handedOver(plain), [...others, scraperStream.url]);
    expect(launch.item.streamAddonUrl, addonA.id.id);
    expect(launch.item.streamAddonUrl, plain.item.streamAddonUrl);
    expect(launch.videoUrl, plain.videoUrl);
    expect(launch.episode, plain.episode);
  });

  // 4A-R10: the player gets what it can play.
  test('launchOf hands over no link that opens another app', () {
    final shown = linksOf([
      StremioStream(
        addon: addonB.id,
        addonName: addonB.name,
        externalUrl: 'https://app.test/film',
      ),
      firstStream,
    ]);
    final launch = _launchOf(
      SourcesRequest(title: stremioLoaded()),
      pickOf(shown.last, shown),
    );
    expect(handedOver(launch), [firstStream.url]);
  });

  // The player finds the next episode's links by the height of this one's.
  test("a link goes to the player with the height its row shows, a test's "
      "before its name's", () {
    final link = linksOf([firstStream]).single;
    expect(link.facts.height, 1080);
    final launch = _launchOf(
      SourcesRequest(title: stremioLoaded()),
      pickOf(link.tested(height: 720), const []),
    );
    expect(launch.preloadedStreams!.single.quality, 720);
  });

  test("a film's videoUrl is its one episode's, else item.url", () {
    final one = skyLoaded(episodes: episodesAt('https://site.test', 1));
    expect(SourcesRequest(title: one).videoUrl, 'https://site.test/s1e1');
    expect(
      SourcesRequest(title: skyLoaded()).videoUrl,
      'https://site.test/title/dune',
    );
    // A Stremio film lists no videos: its meta's id.
    expect(SourcesRequest(title: stremioLoaded()).videoUrl, 'tt0816692');
    // One with several entries is a series, whose Play is an episode's.
    expect(
      SourcesRequest(
        title: skyLoaded(episodes: episodesAt('https://site.test', 3)),
      ).videoUrl,
      'https://site.test/title/dune',
    );
    // An episode's is its own.
    final series = skyLoaded(episodes: episodesAt('https://site.test', 3));
    expect(
      SourcesRequest(
        title: series,
        episode: series.item.episodes!.last,
      ).videoUrl,
      'https://site.test/s1e3',
    );
  });

  // Plan 4B, 4B-R2: a live channel has no episodes, whatever came with it.
  test("a live channel's videoUrl is its first entry's, else item.url", () {
    LoadedTitle channel(int entries) => skyLoaded(
      type: MultimediaContentType.livestream,
      episodes: episodesAt('https://site.test', entries),
    );
    expect(
      SourcesRequest(title: channel(3)).videoUrl,
      'https://site.test/s1e1',
    );
    expect(
      SourcesRequest(title: channel(1)).videoUrl,
      'https://site.test/s1e1',
    );
    expect(
      SourcesRequest(title: channel(0)).videoUrl,
      'https://site.test/title/dune',
    );
    expect(SourcesRequest(title: _channel).videoUrl, _channel.item.url);
  });

  // Risk 7: a Stremio add-on's address holds the person's key.
  test("a request, a link and a pick print no address's key", () {
    const keyed = 'https://h.test/k3y/x';
    // A title from the add-on whose address holds a key, its name an address
    // that holds one too, and an episode at one.
    const meta = StremioMeta(
      id: 'tt0816692',
      type: 'movie',
      name: keyed,
      imdbIdField: 'tt0816692',
    );
    final request = SourcesRequest(
      title: LoadedTitle(
        meta.toMultimediaItem(
          addonUrl: addonB.manifestUrl,
          addonName: addonB.name,
        ),
        StremioOrigin(meta: meta, addon: addonB),
      ),
      episode: Episode(name: keyed, url: keyed, season: 1, episode: 2),
    );
    // A link whose name and line are such addresses, at another.
    final pick = onlyPick(
      StremioStream(
        addon: addonB.id,
        addonName: keyed,
        url: 'https://b.test/k3y/v/1.mp4',
        name: keyed,
        title: keyed,
      ),
    );
    for (final value in <Object>[request, pick.picked, pick]) {
      expect('$value', isNot(contains('k3y')), reason: '$value');
    }
    // Each address is cut to its host, and the rest still reads.
    expect('${pick.picked}', startsWith('SourceLink(1, https://h.test/…'));
    expect('$pick', allOf(contains('https://h.test/…'), contains('1 links')));
    expect('$request', allOf(contains('stremio:b.test'), contains('S1 E2')));
  });
}
