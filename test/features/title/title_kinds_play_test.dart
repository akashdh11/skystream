// Plan 3K (Task 3K-6; Rulings 3K-12 and 3K-21, as Ruling 3K-25's M6 amends
// it; Review Focus 5): D2 end to end on the host. Each title is loaded
// through the app's own title service over the stand-ins, on 3K-2's rig
// (`metadataContainer`), so the app's own mappings make its item and its
// episodes. Each play is launched as the title page launches a pick
// (`launchOf`), and the launch goes to the player's own recorder and episode
// navigator, imported and unchanged, over a stub WatchHistory as the player's
// own tests stub one (test/features/player/playback_progress_test.dart). So
// the keys the player writes are checked against the keys the service makes:
// a change on either side, the mappings included, fails here, not a row on a
// device.
//
// - A TMDB film's row is keyed tmdb:movie:<id>, with no episode row; an
//   episode's title row tmdb:tv:<id>, and its episode's row
//   tmdb:tv:<id>:<season>:<episode>, which parseTmdbKey reads back.
// - A TMDB episode reaches the player with no episode list: no Next, no
//   Previous, and at its end its row is neither rolled forward nor deleted.
// - A Stremio pick names its add-on, and the item stays TMDB's, so the
//   player's Retry keeps the sources it was handed.
// - An AniList title opened as its TMDB title plays under that title's keys,
//   with its AniList id for the player's skip lookup only where the id fits
//   that title (plan 3F, Ruling 3F-5): a film's, and no series' of two
//   regular seasons.
// - titleKeyOf names the key the player writes, for every kind whose target
//   holds one.
//
// Each case runs under test(), with a binding for the memory-pressure bus,
// its sockets held to the loopback, and the person's key set to the TMDB
// stand-in's, cleared after. Every key is made up: none is a real key, and
// none is printed.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        MultimediaContentType,
        PlayerLaunch,
        TmdbConfig,
        TmdbKind,
        TmdbTitle,
        parseTmdbKey,
        titleKeyOf;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show
        LoadedTitle,
        ResolutionReady,
        TitleService,
        TmdbOrigin,
        titleServiceProvider;
import 'package:skystream/features/player/domain/episode_navigator.dart'
    show nextEpisodeFor, previousEpisodeFor;
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_play.dart'
    show launchOf;

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';
import 'support/play_fakes.dart' show recordPlay;
import 'support/sources_fakes.dart'
    show
        addonA,
        nuvioStream,
        onlyPick,
        scraperOne,
        stremioLoaded,
        stremioTorrent,
        targetOf;
import 'support/title_fakes.dart' show loadedTitle;

/// The one key the TMDB stand-in takes, set as the person's: made up, never
/// a real key.
const _key = 'stand-in-key-3k6';

/// What a page passes `load` for a TMDB or an AniList title: ready, with no
/// provider and no add-on.
const _ready = ResolutionReady();

/// The pick of the one source the panel showed, of no add-on.
final _pick = onlyPick(nuvioStream(scraperOne, 'https://media.test/a.m3u8'));

/// [launchOf] with the player's own names for the subtitles, as the page has
/// them.
PlayerLaunch _launchOf(SourcesRequest request, SourcesPick pick) =>
    launchOf(request, pick, languageName: languageNameOf);

/// TmdbConfig with neither the person's key nor Nuvio's.
void _forgetKeys() {
  TmdbConfig.setUserApiKey(null);
  TmdbConfig.setNuvioApiKey(null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TmdbStandIn tmdb;
  late AniListStandIn aniList;
  late RecordingClearanceHook hook;
  late Preferences prefs;

  setUp(() async {
    // flutter_test answers every HttpClient's request with a 400 once its
    // binding is up: the clients get real sockets, the loopback's alone.
    holdSocketsToLoopback();
    prefs = await testPreferences();
    _forgetKeys();
    addTearDown(_forgetKeys);
    tmdb = await TmdbStandIn.start(key: _key);
    addTearDown(tmdb.close);
    // AniList's title 1 is mapped to TMDB's series 1001, with series 1001's
    // own IMDb id, so TMDB's check agrees and asks no /find. No other title
    // is mapped.
    aniList = await AniListStandIn.start(
      tmdbIdOf: (id) => id == 1 ? 1001 : null,
      imdbIdOf: (id) => id == 1 ? 'tt910001001' : null,
    );
    addTearDown(aniList.close);
    hook = RecordingClearanceHook();
    TmdbConfig.setUserApiKey(_key);
  });

  /// The app's title service over both stand-ins, as the app's providers
  /// build it, in a container of its own.
  TitleService service() => metadataContainer(
    preferences: prefs,
    tmdb: tmdb,
    aniList: aniList,
    hook: hook,
  ).read(titleServiceProvider);

  /// TMDB's stand-in's film 1, as its page loads it.
  Future<LoadedTitle> film() async => (await service().load(
    const TmdbTitle(TmdbKind.movie, 1),
    _ready,
    scope: CallScope(),
  ))!;

  /// Series 1001's episode 1·2 launched as its page launches a pick: the
  /// series, then its season 1, loaded by one title service.
  Future<PlayerLaunch> episodeLaunch() async {
    final titles = service();
    final series = (await titles.load(
      const TmdbTitle(TmdbKind.tv, 1001),
      _ready,
      scope: CallScope(),
    ))!;
    final season = await titles.episodes(series, 1, scope: CallScope());
    final episode = season.singleWhere(
      (episode) => episode.season == 1 && episode.episode == 2,
    );
    return _launchOf(SourcesRequest(title: series, episode: episode), _pick);
  }

  test("a TMDB film's play writes its row under tmdb:movie:<id>, with no "
      'episode row', () async {
    final written = recordPlay(
      _launchOf(SourcesRequest(title: await film()), _pick),
    );
    final item = written.item!;
    expect(item.url, 'tmdb:movie:1');
    // The store writes an episode's row only under a lastEpisodeUrl.
    expect(written.lastEpisodeUrl, isNull);
    expect(written.season, isNull);
    expect(written.episode, isNull);
    expect(item.source, 'tmdb');
    expect(item.tmdbId, 1);
    expect(item.imdbId, 'tt900000001');
    // A TMDB item has no provider stamp, so the player names it 'Unknown'.
    expect(item.provider, 'Unknown');
  });

  test("a TMDB episode's play writes tmdb:tv:<id>, and its episode's row "
      'under tmdb:tv:<id>:<season>:<episode>', () async {
    final written = recordPlay(await episodeLaunch());
    expect(written.item!.url, 'tmdb:tv:1001');
    expect(written.lastEpisodeUrl, 'tmdb:tv:1001:1:2');
    expect(written.season, 1);
    expect(written.episode, 2);
    // The key reads back as exactly the episode it was written for.
    expect(parseTmdbKey(written.lastEpisodeUrl!), (
      kind: TmdbKind.tv,
      id: 1001,
      season: 1,
      episode: 2,
    ));
  });

  test('a TMDB episode reaches the player with no episode list: no next, no '
      'previous, and its end keeps its row', () async {
    final launch = await episodeLaunch();
    // A series, playing its episode: the navigator is asked a real question,
    // which only the missing list answers.
    expect(launch.item.contentType, MultimediaContentType.series);
    expect(launch.episode?.url, 'tmdb:tv:1001:1:2');
    expect(launch.item.episodes, isNull);
    final next = nextEpisodeFor(
      item: launch.item,
      current: launch.episode,
      videoUrl: launch.videoUrl,
    );
    expect(next.next, isNull);
    // Not found, so not the series' end: at 85 % the row is neither rolled
    // forward nor deleted.
    expect(next.currentFound, isFalse);
    expect(next.isFinalEpisode, isFalse);
    expect(
      previousEpisodeFor(
        item: launch.item,
        current: launch.episode,
        videoUrl: launch.videoUrl,
      ),
      isNull,
    );
  });

  test('a Stremio pick on a TMDB title names its add-on, and the item stays '
      "TMDB's", () async {
    final launch = _launchOf(
      SourcesRequest(title: await film()),
      onlyPick(stremioTorrent(addonA)),
    );
    // The add-on that served the pick, as a Stremio title's pick names it.
    expect(launch.item.streamAddonUrl, addonA.id.id);
    // Still TMDB's item, no add-on's ('addon'): the player's Retry replays
    // the sources it was handed, rather than asking an add-on for the item.
    expect(launch.item.source, 'tmdb');
    expect(launch.item.url, 'tmdb:movie:1');
    final written = recordPlay(launch);
    expect(written.item!.url, 'tmdb:movie:1');
    expect(written.item!.source, 'tmdb');
  });

  test("an AniList title opened as its TMDB title plays under that title's "
      'keys, with its AniList id for the skip lookup only where the id fits '
      'that title', () async {
    // A series of two regular seasons: AniList's title 1, opened as series
    // 1001, whose episode plays with no AniList id, since 3K's gate gives a
    // season entry none for the whole series (plan 3F, Ruling 3F-5).
    final titles = service();
    final anime = (await titles.load(
      const AniListTitle(1),
      _ready,
      scope: CallScope(),
    ))!;
    expect(
      anime.origin,
      const TmdbOrigin(kind: TmdbKind.tv, id: 1001, seasons: [1, 2]),
    );
    final season = await titles.episodes(anime, 1, scope: CallScope());
    final written = recordPlay(
      _launchOf(SourcesRequest(title: anime, episode: season.first), _pick),
    );
    expect(written.item!.url, 'tmdb:tv:1001');
    expect(written.lastEpisodeUrl, 'tmdb:tv:1001:1:1');
    expect(written.item!.syncData, isNull);

    // A film the gate fits: AniList's title 4, a MOVIE, mapped to film 4 by
    // an AniList stand-in of its own, plays with its AniList id.
    final films = await AniListStandIn.start(
      tmdbIdOf: (id) => id == 4 ? 4 : null,
      imdbIdOf: (id) => id == 4 ? 'tt900000004' : null,
    );
    addTearDown(films.close);
    final film =
        (await metadataContainer(
              preferences: prefs,
              tmdb: tmdb,
              aniList: films,
              hook: hook,
            )
            .read(titleServiceProvider)
            .load(const AniListTitle(4), _ready, scope: CallScope()))!;
    expect(film.origin, const TmdbOrigin(kind: TmdbKind.movie, id: 4));
    final played = recordPlay(_launchOf(SourcesRequest(title: film), _pick));
    expect(played.item!.url, 'tmdb:movie:4');
    expect(played.lastEpisodeUrl, isNull);
    expect(played.item!.syncData, {'anilist': '4'});
  });

  test('titleKeyOf names the key the player writes, for every kind that '
      'holds one', () async {
    // A TMDB film: the loaded item's address, which the player writes.
    const filmTarget = TmdbTitle(TmdbKind.movie, 1);
    final loaded = await film();
    expect(titleKeyOf(filmTarget), loaded.item.url);
    expect(
      recordPlay(_launchOf(SourcesRequest(title: loaded), _pick)).item!.url,
      titleKeyOf(filmTarget),
    );
    // A TMDB series: the loaded series' address, which the player writes as
    // the title's row for an episode's play.
    const seriesTarget = TmdbTitle(TmdbKind.tv, 1001);
    final titles = service();
    final series = (await titles.load(
      seriesTarget,
      _ready,
      scope: CallScope(),
    ))!;
    final season = await titles.episodes(series, 1, scope: CallScope());
    expect(titleKeyOf(seriesTarget), series.item.url);
    expect(
      recordPlay(
        _launchOf(SourcesRequest(title: series, episode: season.first), _pick),
      ).item!.url,
      titleKeyOf(seriesTarget),
    );
    // A Stremio title: its meta id, the item's address as its add-on
    // answered it.
    final stremio = stremioLoaded();
    final stremioTarget = targetOf(stremio).target;
    expect(titleKeyOf(stremioTarget), stremio.item.url);
    expect(
      recordPlay(_launchOf(SourcesRequest(title: stremio), _pick)).item!.url,
      titleKeyOf(stremioTarget),
    );
    // None for a provider title, whose key comes with its load, nor for an
    // AniList title, whose key comes with TMDB's check of its mapping.
    expect(titleKeyOf(targetOf(loadedTitle()).target), isNull);
    expect(titleKeyOf(const AniListTitle(1)), isNull);
  });
}
