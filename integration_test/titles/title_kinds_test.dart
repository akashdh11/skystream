/// The title kinds on a device (plan 3K, Task 3K-6; Rulings 3K-12, 3K-22 and
/// 3K-23, with Ruling 3K-25's I1 and I2): TMDB's and AniList's titles from a
/// fresh install of the preview app to playing, through the real title page,
/// its sources panel and the player, then the rows the plays wrote, read back
/// from the device's own store under D2's keys. Every source is synthetic,
/// and every title comes from the stand-ins of TMDB and AniList, all served
/// by the suite's own process on the device's loopback.
///
/// The real app starts through `bootstrap()`, as the core loop starts it
/// (`integration_test/core_loop/core_loop_test.dart`), so it runs on the
/// app's own data: its support folder, its database and its preferences. Its
/// root is mounted again by `withRootOverrides` with three overrides:
/// CloudStream's catalog reaching the suite's server over http
/// (`plainCatalogFetcher`), and TMDB's and AniList's endpoints, the
/// stand-ins'. Every other address goes as the app sends it.
///
/// **Before anything** it fails at once, writing nothing, unless the build's
/// TMDB key is the commands' made-up one: `--dart-define=TMDB_API_KEY=` with
/// `made-up-build-key-3k6`, the one key the TMDB stand-in takes. A fresh
/// install has neither the person's key nor Nuvio's, so the build's is the
/// key the app asks TMDB with. The check names the define to pass, and prints
/// nothing of what the build holds; a build's real key is never used. Then it
/// fails, still writing nothing, unless it runs as the preview app
/// (`expectPreviewApp`, by the app's own id): the production app's data,
/// `dev.akash.skystream`, is never touched. Once the app is up, it fails
/// unless the extension state is fresh (`expectFreshExtensionState`), as the
/// core loop does: so it runs on a fresh install alone, which "Running it"
/// below makes for each target.
///
/// **What it serves,** on a sky_test `TestHttpServer` of its own:
/// - six minutes of silence (`silentWav`) at `/media/silence.wav`, which every
///   stream plays: long enough for a history row. A title page knows how long
///   its film or episode runs, and the player takes anything under five minutes
///   in the place of a longer title for a host's clip, which keeps no place;
/// - the synthetic Stremio add-on and Nuvio manifest (`SyntheticExtensions`);
///   its CloudStream repository is never added;
/// - one more of the add-on's routes, the stream of TMDB's film 1 by its IMDb
///   id (`/stremio/stream/movie/tt900000001.json`), answering the WAV;
///
/// and TMDB's and AniList's stand-ins, AniList's title 1 mapped to TMDB's
/// series 1001 with that series' own IMDb id, so the mapped title opens with
/// no `/find`. No extension or title is anyone's, and nothing is fetched off
/// the loopback.
///
/// **The steps, in order,** each title opened from the tab the app starts
/// on, and closed back to it with Back:
/// 1. **The installs:** the add-on and the manifest are added through their
///    catalogs, until Stremio's runtime serves the add-on and Nuvio's has an
///    active scraper.
/// 2. **`film_nuvio`:** TMDB's film 1. Play opens the panel, with Stremio's
///    source and Nuvio's, Nuvio's scraper run with the film's TMDB id, 1.
///    Nuvio's source plays: it plays 4 s from its first position, Back closes
///    the player, and the film's row is read back, keyed `tmdb:movie:1`.
/// 3. **`film_stremio`:** the same film, from Stremio's source, which the
///    add-on's route answered.
/// 4. **`season_2`, then `episode`:** TMDB's series 1001 opens with season
///    1's three episodes. Season 2's chip shows season 2's three, season 1's
///    chip season 1's again, and episode 1·2 opens the panel, Nuvio's scraper
///    run with the series' TMDB id, 1001. Nuvio's source plays it: the
///    player's Pause shows, with Next and Previous: the page hands the season
///    over, and the player finds its links (4D-R15). It plays 4 s, Back closes the
///    player, and the rows are read back: the title row `tmdb:tv:1001`, at
///    the episode `tmdb:tv:1001:1:2`, and that episode's own row.
/// 5. **`anilist`:** AniList's title 1 opens as TMDB's series 1001, with
///    season 1's first episode. AniList's title 5, which nothing maps, shows
///    AniList's own details: its own name, no Play, and the words that it
///    isn't linked to TMDB where Play would be (`titleNotLinked`).
/// 6. **`saved`:** the film once more, saved. Its own Download opens the panel,
///    Stremio's source the question, and Download now saves it with the app's
///    real downloader. Then the server gives the WAV to nobody any more, and
///    Play plays the saved file. Download, pressed again, offers to delete it: the
///    file and its row go. It comes last, since iOS asks here whether
///    the app may notify, and nobody answers.
///
/// **Each play is judged as the core loop judges its WAV plays:** the player
/// comes up, asks for the WAV, opens it after the pick, and comes past its first
/// position (`opensAfter`, `integration_test/support/play_opens.dart`). The
/// run's first may wait on its engine (Ruling 2I-52).
///
/// Whether the player shows Pause, and has Next and Previous, is asked of its
/// controls (`integration_test/support/player_controls.dart`): once they hide,
/// no button of theirs is on the screen.
///
/// **The rows** are read from `historyStoreProvider`'s store once the player
/// has closed, each listened to for 15 s at most.
///
/// It prints one line, pass or fail, every figure null that its step did not
/// reach, each recorded the moment it is measured:
///
/// ```
/// TITLE-KINDS {"film_nuvio":{"ms":…},"film_stremio":{"ms":…},"saved":{"ms":…,"bytes":…,"play_ms":…},"episode":{"ms":…,"next":true,"previous":true},"season_2":3,"rows":{"film":{"key":"tmdb:movie:1","positionMs":…,"durationMs":…},"episode":{"key":"tmdb:tv:1001","lastEpisodeUrl":"tmdb:tv:1001:1:2","season":1,"episode":2,"episodeRows":["tmdb:tv:1001:1:2"]}},"anilist":{"mapped":…,"unlinked":…},"asked":{"nuvio":["1",…,"1001"],"stremio":…}}
/// ```
///
/// - A play's `ms` runs from the pick to the player up. The episode's `next` and
///   `previous` say whether its player showed each.
/// - `saved`'s `ms` runs from Download now to the film's row being done, `bytes`
///   is how long its file is, and `play_ms` runs from Play to the player up.
/// - `season_2` is how many episode rows season 2's chip showed.
/// - `rows` are the rows as read back: the film's title row, and the
///   episode's title row with the keys of the title's episode rows.
/// - `anilist`'s figures run from the open to the page showing the title as
///   it should: mapped, and unlinked.
/// - `asked` is the run's: each id Nuvio's scraper was run with, and how many
///   times the add-on's route for film 1 was asked. The add-on's runtime
///   keeps a stream's answer for minutes, so it may be asked only once.
///
/// **It stays out of CI's smoke step,** as the core loop does: it needs a
/// fresh install, real playback and its made-up define, and the smoke legs
/// share one install and define none of it (Ruling 3K-22;
/// `.github/workflows/ci.yml`).
///
/// **Running it,** as the exit's round runs it on each of its four targets
/// (Ruling 3K-24), on a fresh install of the preview app. Unlike the core
/// loop's, its servers are all in its own process, so nothing is served from
/// the Mac:
///
/// ```
/// flutter test integration_test/titles/title_kinds_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true \
///   --dart-define=TMDB_API_KEY=made-up-build-key-3k6
/// ```
///
/// - **macOS** (`-d macos`), under the preview-data guard: the preview's
///   support folder, `~/Library/Application Support/dev.akash.skystream.preview`,
///   is moved aside first, and its preferences, which live in its user
///   defaults, are exported and deleted; after the run, the run's are deleted
///   and the owner's put back, then `build/macos` is removed. The suite keeps
///   the display awake while it runs ([keepAwake]). On a desktop `saved` saves
///   into the preview's support folder, never into the owner's Downloads.
/// - **The iOS simulator** (`-d "SkyStream Test iPhone"`): the preview app is
///   deleted first, and the run goes under `caffeinate -di`.
/// - **The phone and TV emulators** (`-d SERIAL`): the run takes
///   `--no-uninstall`, the preview app is uninstalled before and after by
///   hand, and the emulator is stopped once the run is done, before
///   `tool/qoe/run.sh android` boots its own. Not on Android 10 or older, where
///   the system asks before a film is saved.
///
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass away from
/// the rows the steps write.
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusStop;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        AppNavigator,
        DownloadPhase,
        TitleTarget,
        TmdbConfig,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AniListEndpoints,
        DownloadRecord,
        DownloadRecordStore,
        ExtensionIds,
        PrefKeys,
        TmdbEndpoints;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, TestHttpServer, TmdbStandIn, findStop, press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        downloadRecordStoreProvider,
        historyStoreProvider,
        preferencesProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/downloads/saved_files.dart'
    show savedFilesProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show nuvioCatalogProvider, stremioAddonCatalogProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListEndpointsProvider, tmdbEndpointsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart'
    show PlayerStop;
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import '../support/device_steps.dart' show keepAwake, pumpUntil;
import '../support/film_binding.dart' show bindForFilms;
import '../support/local_http.dart' show answerJson;
import '../support/plain_app.dart'
    show
        expectFreshExtensionState,
        expectPreviewApp,
        plainCatalogFetcher,
        withRootOverrides;
import '../support/play_opens.dart' show latestOpen, opensAfter;
import '../support/player_controls.dart' show playerHas, playerHasBegun;
import '../support/silent_wav.dart';
import '../support/source_cards.dart';
import '../support/synthetic_extensions.dart';

/// The build's TMDB key the commands give as `TMDB_API_KEY`: made up, and the
/// one key the TMDB stand-in takes. The suite compares the define with it,
/// and never prints what the define holds.
const _madeUpBuildKey = 'made-up-build-key-3k6';

/// The WAV every stream plays, and where the suite's server serves it.
const _wavLength = Duration(minutes: 6);
const _wavPath = 'media/silence.wav';

/// The add-on's stream route for TMDB's stand-in's film 1, by its IMDb id.
const _filmStreamPath = '/stremio/stream/movie/tt900000001.json';

/// TMDB's stand-in's film 1 and series 1001, and AniList's stand-in's titles
/// 1, which is mapped to series 1001, and 5, which nothing maps.
const _film = TmdbTitle(TmdbKind.movie, 1);
const _series = TmdbTitle(TmdbKind.tv, 1001);
const _mappedAnime = AniListTitle(1, name: 'Stand-in Anime 1');
const _unlinkedAnime = AniListTitle(5);

/// How long a wait looks before it pumps again.
const _step = Duration(milliseconds: 100);

/// How long the run's first media may take to play (Ruling 2I-52): the first
/// open after a build can take many times as long as the next. Two minutes is
/// the core loop's allowance, and QoE's own open timeout.
const _firstOpen = Duration(minutes: 2);

/// How long a play plays on from its first position before Back: past the
/// player's first write, 5 % of the WAV in.
const _play = Duration(seconds: 4);

/// How long a row is listened for, once the player has closed.
const _rowWait = Duration(seconds: 15);

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  bindForFilms();

  testWidgets(
    "from a fresh install: TMDB's film from Nuvio, from Stremio and from the "
    "disk, a TMDB series' season and its episode with Next and Previous, and AniList's "
    "titles mapped and unlinked, each play's rows under D2's keys",
    (tester) async {
      // The TITLE-KINDS line's figures, in its order: null for a step not
      // reached.
      final rows = <String, Object?>{'film': null, 'episode': null};
      final anilist = <String, Object?>{'mapped': null, 'unlinked': null};
      final asked = <String, Object?>{'nuvio': null, 'stremio': null};
      final line = <String, Object?>{
        'film_nuvio': null,
        'film_stremio': null,
        'saved': null,
        'episode': null,
        'season_2': null,
        'rows': rows,
        'anilist': anilist,
        'asked': asked,
      };
      _Server? served;
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends, before any tear-down: they are put back
      // first.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      keepAwake();
      try {
        // Compared, never printed: a build given another key, a real one
        // among them, fails here, naming the define to pass.
        if (TmdbConfig.buildTimeApiKey != _madeUpBuildKey) {
          fail(
            "the build's TMDB key is not the suite's made-up one: pass "
            '--dart-define=TMDB_API_KEY=$_madeUpBuildKey',
          );
        }
        // Before the app's own data is opened: the preview app's alone, never
        // the production app's (Ruling 3K-37).
        await expectPreviewApp();
        final server = served = await _Server.start();
        addTearDown(server.close);
        final tmdb = await TmdbStandIn.start(key: TmdbConfig.buildTimeApiKey);
        addTearDown(tmdb.close);
        // AniList's title 1 is mapped to TMDB's series 1001, with that
        // series' own IMDb id, so TMDB's check agrees and asks no /find. No
        // other title is mapped.
        final aniList = await AniListStandIn.start(
          tmdbIdOf: (id) => id == 1 ? 1001 : null,
          imdbIdOf: (id) => id == 1 ? 'tt910001001' : null,
        );
        addTearDown(aniList.close);

        final container = await _startApp(tester, [
          plainCatalogFetcher({server.http.base.authority}),
          tmdbEndpointsProvider.overrideWithValue(
            TmdbEndpoints(api: '${tmdb.api}', images: '${tmdb.images}'),
          ),
          aniListEndpointsProvider.overrideWithValue(
            AniListEndpoints(
              graphQl: '${aniList.graphQl}',
              aniZip: '${aniList.aniZip}',
            ),
          ),
        ]);
        await expectFreshExtensionState(container);

        final kinds = _Kinds(
          tester,
          container,
          server,
          line: line,
          rows: rows,
          anilist: anilist,
        );
        await kinds.install();
        await kinds.filmFromNuvio();
        await kinds.filmFromStremio();
        await kinds.seasonsAndEpisode();
        await kinds.aniListTitles();
        await kinds.savedFilm();
      } finally {
        final server = served;
        if (server != null) {
          asked['nuvio'] = server.synthetic.nuvioAsked;
          asked['stremio'] = server.filmStreamAsked;
        }
        print('TITLE-KINDS ${jsonEncode(line)}');
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// The suite's own server: the WAV, the synthetic extensions, and the
/// add-on's stream route for TMDB's film 1, which it counts the asks of.
final class _Server {
  _Server._(this.http, this.synthetic);

  /// Starts the server on the loopback, with every route.
  static Future<_Server> start() async {
    final http = await TestHttpServer.start();
    final media = http.base.resolve(_wavPath);
    final server = _Server._(
      http,
      SyntheticExtensions.start(
        http,
        media: media,
        cloudStreamPlugin: '${http.base.resolve('cs/none.cs3')}',
      ),
    );
    http
      ..route('/$_wavPath', server._answerWav)
      ..route(_filmStreamPath, (request) {
        server.filmStreamAsked++;
        return answerJson(request, {
          'streams': [
            {
              'url': '$media',
              'name': SyntheticExtensions.addonName,
              'title': 'Stand-in Film 1 (WAV)',
            },
          ],
        });
      });
    return server;
  }

  final TestHttpServer http;
  final SyntheticExtensions synthetic;

  /// The WAV's bytes, made once.
  final _wav = silentWav(_wavLength);

  /// How many GETs of the WAV the server answered: a player that asked for
  /// its media, which a launch that never reaches the engine does not.
  int get wavAsked => _wavAsked;
  int _wavAsked = 0;

  /// Whether the WAV's address answers nobody any more, as a site does that has
  /// taken a film down.
  bool isWavGone = false;

  /// How often the WAV was asked for since it is gone.
  int goneAsked = 0;

  /// How many times the add-on's stream route for film 1 was asked.
  int filmStreamAsked = 0;

  /// Stops the server, and drops the connections still open.
  Future<void> close() => http.close();

  /// Answers a GET of the WAV with its bytes, and anything else with a 404,
  /// as `PosterServer` answers its silence.
  Future<void> _answerWav(HttpRequest request) async {
    final response = request.response;
    if (isWavGone) {
      goneAsked++;
      response.statusCode = HttpStatus.gone;
    } else if (request.method == 'GET') {
      _wavAsked++;
      response
        ..headers.contentType = ContentType('audio', 'wav')
        ..contentLength = _wav.length
        ..add(_wav);
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    // A player that hangs up before it has read the whole WAV fails its own
    // download, no fault of the server's, so the error closing reports then
    // is not raised here.
    response.close().ignore();
  }
}

/// Starts the real app through bootstrap(), as the core loop does, its root
/// mounted again with [more] ([withRootOverrides]), waits for the shell and
/// the first idle, and gives the app's provider container, the shell's.
Future<ProviderContainer> _startApp(
  WidgetTester tester,
  List<Override> more,
) async {
  unawaited(
    bootstrap(
      BootstrapDeps(
        run: (root) =>
            // The root is bootstrap()'s ProviderScope, mounted again with the
            // suite's overrides: a ProviderScope at the root still.
            // ignore: riverpod_lint/missing_provider_scope
            runApp(withRootOverrides(root, more)),
      ),
    ),
  );
  await pumpUntil(
    tester,
    () => find.byType(AppShell).evaluate().isNotEmpty,
    reason: 'the shell',
    timeout: const Duration(seconds: 60),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  final timeline = container.read(startupTimelineProvider);
  await pumpUntil(
    tester,
    () => timeline[StartupMarks.firstIdle] != null,
    reason: 'first idle',
    timeout: const Duration(seconds: 30),
  );
  return container;
}

/// The steps, over the app's container and the suite's server. Each step
/// records its figures in the line the moment it measures them.
final class _Kinds {
  _Kinds(
    this.tester,
    this.container,
    this.server, {
    required this.line,
    required this.rows,
    required this.anilist,
  }) : l10n = AppLocalizations.of(tester.element(find.byType(AppShell)))!;

  final WidgetTester tester;
  final ProviderContainer container;
  final _Server server;

  /// The TITLE-KINDS line's figures, by step, and its `rows` and `anilist`,
  /// which it holds.
  final Map<String, Object?> line;
  final Map<String, Object?> rows;
  final Map<String, Object?> anilist;

  /// The app's strings, in the language it runs in.
  final AppLocalizations l10n;

  AppNavigator get _navigator => container.read(appNavigatorProvider);

  /// Whether the player is up: from its push until its page has gone from the
  /// tree, its exit included.
  bool get _playerUp => container.read(playerUpProvider).value;

  /// Whether the player is the page on top, which a Back goes to. It is not
  /// once the player begins to leave.
  bool get _playerOnTop => container.read(playerOnTopProvider).value;

  // -- The steps --------------------------------------------------------------

  /// The add-on and the manifest, added through their catalogs, until
  /// Stremio's runtime serves the add-on and Nuvio's has an active scraper.
  Future<void> install() async {
    final scope = CallScope();
    final addon = await container
        .read(stremioAddonCatalogProvider)
        .addRepository(server.synthetic.stremioAddon, scope: scope);
    final addonId = ExtensionIds.stremio(addon.url);
    await container
        .read(nuvioCatalogProvider)
        .addRepository(server.synthetic.nuvioManifest, scope: scope);
    await _until(
      () => container
          .read(stremioRuntimeProvider)
          .enabledAddons
          .any((registered) => registered.id == addonId),
      "Stremio's join to serve the add-on",
      within: const Duration(seconds: 60),
    );
    await _until(
      () => container.read(nuvioRuntimeProvider).activeScrapers.isNotEmpty,
      "Nuvio's join to register the scraper",
      within: const Duration(seconds: 60),
    );
  }

  /// `film_nuvio`: TMDB's film 1 from Nuvio's source, played 4 s, and its
  /// row read back, keyed `tmdb:movie:1`, with no episode.
  Future<void> filmFromNuvio() async {
    await _openTitle(_film);
    // Nobody has watched it: its links open from their own card, and Find sources
    // stands where Play would.
    await _untilStop('title-find-streams');
    expect(findStop('title-play'), findsNothing, reason: 'never watched');
    await _tapStop('title-direct-links');
    await _settledLink(SyntheticExtensions.addonName);
    final link = await _settledLink(SyntheticExtensions.scraperName);
    expect(
      server.synthetic.nuvioAsked,
      contains('1'),
      reason: "Nuvio's scraper was run with the film's TMDB id",
    );
    await _pickAndPlay(link, 'film_nuvio');
    await _playOn();
    await _closePlayer();

    final row = await _heard(
      container.read(historyStoreProvider).watchTitle('tmdb:movie:1'),
      (row) => row != null && row.positionMs > 0,
    );
    rows['film'] = row == null
        ? null
        : {
            'key': row.titleUrl,
            'positionMs': row.positionMs,
            'durationMs': row.durationMs,
          };
    expect(row, isNotNull, reason: "film 1's row, keyed tmdb:movie:1");
    expect(row!.tmdbId, 1);
    expect(row.imdbId, 'tt900000001');
    expect(row.source, 'tmdb');
    expect(row.positionMs, greaterThan(0));
    expect(row.durationMs, greaterThanOrEqualTo(30000));
    expect(row.lastEpisodeUrl, isNull, reason: 'a film has no episode');
    await _leaveTitle();
  }

  /// `film_stremio`: the same film from Stremio's source, which the add-on's
  /// route for it answered.
  Future<void> filmFromStremio() async {
    await _openTitle(_film);
    // [filmFromNuvio] has left its row in the history, so it has Play.
    await _tapStop('title-play');
    final link = await _settledLink(SyntheticExtensions.addonName);
    expect(
      server.filmStreamAsked,
      greaterThanOrEqualTo(1),
      reason: "the add-on was asked for film 1's streams by its IMDb id",
    );
    await _pickAndPlay(link, 'film_stremio');
    await _closePlayer();
    await _leaveTitle();
  }

  /// `saved`: the same film saved by its page's own Download, from Stremio's
  /// source and with the app's own downloader; played from the disk while the
  /// server gives it to nobody; and deleted again, its file and its row.
  Future<void> savedFilm() async {
    final store = container.read(downloadRecordStoreProvider);
    expect(await store.isEmpty(), isTrue, reason: 'nothing is saved yet');
    if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
      // The owner's own Downloads folder isn't for a test's film.
      final films = Directory.fromUri(
        container.read(appSupportDirectoryProvider).uri.resolve('test-films/'),
      )..createSync(recursive: true);
      await container
          .read(preferencesProvider)
          .set(PrefKeys.downloadDirectory, films.path);
    }
    await _openTitle(_film);
    await _tapStop('title-download');
    // The panel is there to save, so a link pressed in it is asked about no more.
    await _tapStop(await _settledLink(SyntheticExtensions.addonName));
    var watch = Stopwatch()..start();
    final record = await _saved(store);
    final folders = await container.read(savedFilesProvider).folders();
    final file = File(folders.pathOf(record.file!)!);
    final measured = <String, Object?>{
      'ms': watch.elapsedMilliseconds,
      'bytes': file.lengthSync(),
      'play_ms': null,
    };
    line['saved'] = measured;
    expect(file.lengthSync(), silentWavBytes(_wavLength));

    server.isWavGone = true;
    try {
      final before = latestOpen();
      watch = Stopwatch()..start();
      await _tapStop('title-play');
      await _until(() => _playerUp, 'the player with the saved film');
      measured['play_ms'] = watch.elapsedMilliseconds;
      if (!await opensAfter(before, look: () => tester.pump(_step))) {
        fail('the player opened nothing after Play');
      }
      await _until(
        () => playerHasBegun(tester),
        'the saved film to play, past its first position',
        within: _firstOpen,
      );
      await _closePlayer();
      expect(server.goneAsked, 0, reason: 'the site is not asked for it');
    } finally {
      server.isWavGone = false;
    }

    await _tapStop('title-download');
    await _tapSettled('alert.delete');
    await _tapSettled('confirm.ok');
    var isEmpty = false;
    await _until(() {
      unawaited(store.isEmpty().then((it) => isEmpty = it));
      return isEmpty;
    }, "the film's row to go");
    expect(file.existsSync(), isFalse, reason: 'its file goes with it');
    await _leaveTitle();
  }

  /// The one download there is, once it is done.
  Future<DownloadRecord> _saved(DownloadRecordStore store) async {
    DownloadRecord? last;
    bool isOver() => switch (last?.phase) {
      DownloadPhase.done || DownloadPhase.failed => true,
      _ => false,
    };
    await _until(
      () {
        unawaited(store.all().then((all) => last = all.lastOrNull));
        return isOver();
      },
      'the film to be saved',
      within: const Duration(minutes: 1),
    );
    expect(last!.phase, DownloadPhase.done, reason: '${last!.problem?.name}');
    return last!;
  }

  /// `season_2`, then `episode`: TMDB's series 1001, its season 2 shown, then
  /// season 1's episode 1·2 played from Nuvio's source with Next and Previous,
  /// whose links the player finds itself (4D-R15), and its rows read back: the title row `tmdb:tv:1001` at the
  /// episode `tmdb:tv:1001:1:2`, and that episode's own row.
  Future<void> seasonsAndEpisode() async {
    await _openTitle(_series);
    await _bring('title-episode-1-1', 'series 1001, with its season 1');
    await _bring('title-episode-1-3', "season 1's last episode");
    for (var n = 1; n <= 3; n++) {
      expect(findStop('title-episode-1-$n'), findsOneWidget);
    }

    await _tapStop('title-season-2');
    await _bring('title-episode-2-1', "season 2's episodes");
    await _bring('title-episode-2-3', "season 2's last episode");
    // Every row the list shows: season 2's alone.
    final shown = _stops('title-episode-').evaluate().length;
    line['season_2'] = shown;
    for (var n = 1; n <= 3; n++) {
      expect(findStop('title-episode-2-$n'), findsOneWidget);
    }
    expect(shown, 3, reason: "season 2's three episodes, and no other");

    await _tapStop('title-season-1');
    await _bring('title-episode-1-2', "season 1's episodes again");
    await _tapStop('title-episode-1-2');
    final link = await _settledLink(SyntheticExtensions.scraperName);
    expect(
      server.synthetic.nuvioAsked,
      contains('1001'),
      reason: "Nuvio's scraper was run with the series' TMDB id",
    );
    final measured = await _pickAndPlay(
      link,
      'episode',
      also: const {'next': null, 'previous': null},
    );
    // The bars are up, its Pause among them, and Next and Previous beside it.
    final next = playerHas(tester, PlayerStop.next);
    final previous = playerHas(tester, PlayerStop.previous);
    measured['next'] = next;
    measured['previous'] = previous;
    expect(next, isTrue, reason: 'the page hands over the episodes around it');
    expect(previous, isTrue, reason: 'the page hands over the one before it');
    await _playOn();
    await _closePlayer();

    final store = container.read(historyStoreProvider);
    final title = await _heard(
      store.watchTitle('tmdb:tv:1001'),
      (row) => row != null && row.positionMs > 0,
    );
    final episodes = await _heard(
      store.watchEpisodesOf('tmdb:tv:1001'),
      (episodes) => episodes.isNotEmpty,
    );
    final episodeRows = [
      for (final episode in episodes ?? const []) episode.episodeUrl,
    ];
    rows['episode'] = title == null
        ? null
        : {
            'key': title.titleUrl,
            'lastEpisodeUrl': title.lastEpisodeUrl,
            'season': title.season,
            'episode': title.episode,
            'episodeRows': episodeRows,
          };
    expect(title, isNotNull, reason: "series 1001's row, keyed tmdb:tv:1001");
    expect(title!.lastEpisodeUrl, 'tmdb:tv:1001:1:2');
    expect(title.season, 1);
    expect(title.episode, 2);
    expect(title.source, 'tmdb');
    expect(episodeRows, ['tmdb:tv:1001:1:2'], reason: "the episode's own row");
    await _leaveTitle();
  }

  /// `anilist`: AniList's title 1 opened as TMDB's series 1001, and its title
  /// 5, which nothing maps, shown from AniList's own details with nothing to
  /// play.
  Future<void> aniListTitles() async {
    var watch = Stopwatch()..start();
    await _openTitle(_mappedAnime);
    await _until(
      () => _headerSays('Stand-in Series 1001'),
      'AniList title 1, opened as series 1001',
      within: const Duration(seconds: 60),
    );
    anilist['mapped'] = watch.elapsedMilliseconds;
    await _bring('title-episode-1-1', 'its season 1');
    await _leaveTitle();

    watch = Stopwatch()..start();
    await _openTitle(_unlinkedAnime);
    final note = find.byKey(const ValueKey<String>('title-no-direct-links'));
    await _until(
      () => note.evaluate().isNotEmpty,
      "AniList title 5's own details, with no direct links",
      within: const Duration(seconds: 60),
    );
    anilist['unlinked'] = watch.elapsedMilliseconds;
    // The two are asked for apart, and either may be there first.
    await _until(
      () => _headerSays('Stand-in Anime 5'),
      "AniList's name for title 5",
    );
    expect(tester.widget<Text>(note).data, l10n.titleNoDirectNotLinked);
    expect(findStop('title-play'), findsNothing, reason: 'nothing to play');
    expect(findStop('title-find-streams'), findsOneWidget);
    await _leaveTitle();
  }

  // -- The title page, its panel and the player ------------------------------

  /// Opens the title page of [target] over the tab, as a link does, and
  /// waits for it.
  Future<void> _openTitle(TitleTarget target) async {
    unawaited(_navigator.openTitle(target));
    await _until(
      () => find.byType(TitleScreen).evaluate().isNotEmpty,
      'the title page of $target',
    );
  }

  /// Whether the title page's heading says [name], the title's. The episodes'
  /// says "Episodes".
  bool _headerSays(String name) => find
      .descendant(
        of: find.byType(TitleScreen),
        matching: find.byWidgetPredicate(
          (widget) => switch (widget) {
            Semantics(:final properties) =>
              (properties.header ?? false) && properties.label == name,
            _ => false,
          },
        ),
      )
      .evaluate()
      .isNotEmpty;

  /// Waits until the link that [finder] gave is in the panel and no test of it
  /// is under way, and gives its stop.
  Future<String> _settledLink(String finder) async {
    await _until(
      () => settledLinkOf(finder) != null,
      "$finder's link in the panel, and no test of it under way",
      within: const Duration(seconds: 60),
    );
    return settledLinkOf(finder)!;
  }

  /// Picks the source [stop] in the panel, and waits for the player: up,
  /// whose time from the pick goes into the line as [figure] at once, with
  /// [also]'s figures still null; then asking for the WAV, and playing past its
  /// first position: a slow device shows Pause seconds before that, and a play
  /// left by then has no place to keep. Gives the figure, for the step to fill in [also].
  Future<Map<String, Object?>> _pickAndPlay(
    String stop,
    String figure, {
    Map<String, Object?> also = const {},
  }) async {
    final asked = server.wavAsked;
    final before = latestOpen();
    final watch = Stopwatch()..start();
    await _tapStop(stop);
    await _until(
      () => _playerUp,
      'the player to come up',
      within: const Duration(seconds: 30),
    );
    final measured = <String, Object?>{
      'ms': watch.elapsedMilliseconds,
      ...also,
    };
    line[figure] = measured;
    await _until(
      () => server.wavAsked > asked,
      'the player to ask for the WAV',
      within: const Duration(seconds: 30),
    );
    if (!await opensAfter(before, look: () => tester.pump(_step))) {
      fail('the player opened nothing after the pick');
    }
    await _until(
      () => playerHasBegun(tester),
      'the film to play, past its first position',
      within: _firstOpen,
    );
    return measured;
  }

  /// Lets the play run [_play], and expects the player on top throughout.
  Future<void> _playOn() async {
    final closed = await _settle(() => !_playerOnTop, _play);
    expect(closed, isFalse, reason: 'the player plays on');
  }

  /// Back until the player closes: on a TV the first may put its bars away,
  /// so up to four, 2 s apart, while it is on top. One more as it leaves would
  /// go to the page under it. Then waits until it has gone.
  Future<void> _closePlayer() async {
    for (var presses = 0; presses < 4 && _playerOnTop; presses++) {
      await press(tester, 'B');
      await _settle(() => !_playerOnTop, const Duration(seconds: 2));
    }
    await _until(
      () => !_playerUp,
      'the player to close on Back',
      within: const Duration(seconds: 10),
    );
  }

  /// Back from the title page, once it is on top again, to the tab under it.
  Future<void> _leaveTitle() async {
    final title = find.byType(TitleScreen, skipOffstage: false);
    await _until(() {
      final found = title.evaluate();
      return found.isNotEmpty &&
          (ModalRoute.of(found.first)?.isCurrent ?? false);
    }, 'the title page on top');
    await press(tester, 'B');
    await _until(
      () => title.evaluate().isEmpty,
      'the title page to close on Back',
    );
  }

  /// The last value [stream] gave once [ready] held of it, or after
  /// [_rowWait], whichever came first; null when it gave none. The app is
  /// pumped meanwhile, as every wait pumps it.
  Future<T?> _heard<T>(Stream<T> stream, bool Function(T value) ready) async {
    T? last;
    var heard = false;
    final subscription = stream.listen((value) {
      last = value;
      heard = true;
    });
    try {
      await _settle(() => heard && ready(last as T), _rowWait);
    } finally {
      await subscription.cancel();
    }
    return last;
  }

  // -- Driving ----------------------------------------------------------------

  /// Waits until the page has the stop [id].
  Future<void> _untilStop(String id) => _until(
    () => findStop(id).evaluate().isNotEmpty,
    '$id on the page',
    within: const Duration(seconds: 60),
  );

  /// Waits until the page has built the stop [id], [what], and after two seconds
  /// goes down the page for it, as a person does: what is far below the screen
  /// isn't built yet. At the page's end it begins at the top again, since what
  /// lands late moves it.
  Future<void> _bring(String id, String what) {
    final waited = Stopwatch()..start();
    return pumpUntil(
      tester,
      () => findStop(id).evaluate().isNotEmpty,
      reason: what,
      timeout: const Duration(seconds: 60),
      between: () async {
        final page = _pagePosition;
        if (page == null || waited.elapsed < const Duration(seconds: 2)) return;
        final next = page.pixels + page.viewportDimension / 2;
        page.jumpTo(
          page.pixels >= page.maxScrollExtent
              ? 0
              : math.min(next, page.maxScrollExtent),
        );
      },
    );
  }

  /// Where the title page's list stands that goes down the furthest, or null
  /// where nothing goes down: the details stand still beside it on a wide one.
  ScrollPosition? get _pagePosition => find
      .descendant(
        of: find.byType(TitleScreen),
        matching: find.byType(Scrollable),
      )
      .evaluate()
      .map((element) => (element as StatefulElement).state)
      .whereType<ScrollableState>()
      .where((list) => axisDirectionToAxis(list.axisDirection) == Axis.vertical)
      .map((list) => list.position)
      .where((at) => at.hasContentDimensions && at.maxScrollExtent > 0)
      .fold<ScrollPosition?>(
        null,
        (most, at) => most != null && most.maxScrollExtent >= at.maxScrollExtent
            ? most
            : at,
      );

  /// Taps the stop [id], once it shows, scrolled into view.
  Future<void> _tapStop(String id) async {
    final stop = findStop(id);
    if (id.startsWith('title-')) {
      await _bring(id, 'the stop $id');
    } else {
      await _until(() => stop.evaluate().isNotEmpty, 'the stop $id');
    }
    await tester.ensureVisible(stop);
    await tester.pump();
    await _tap(stop, 'the stop $id');
  }

  /// Taps the dialog's button [id], once the dialog takes an answer: a press
  /// within its first half second is none.
  Future<void> _tapSettled(String id) async {
    await _untilStop(id);
    await _settle(() => false, const Duration(milliseconds: 700));
    await _tap(findStop(id), 'the button $id');
  }

  /// Taps [target], [what], once a tap at its centre reaches it: a panel that
  /// slides or fades in takes no tap until it has come.
  Future<void> _tap(Finder target, String what) async {
    await _until(
      () =>
          target.evaluate().isNotEmpty &&
          target.hitTestable().evaluate().isNotEmpty,
      '$what to take a tap',
    );
    await tester.tap(target);
    await tester.pump();
  }

  Future<void> _until(
    bool Function() done,
    String what, {
    Duration within = const Duration(seconds: 30),
  }) => pumpUntil(tester, done, reason: what, timeout: within);

  /// Pumps until [done], or for [within]: whether [done] came.
  Future<bool> _settle(bool Function() done, Duration within) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed >= within) return false;
      await tester.pump(_step);
    }
    return true;
  }
}

/// The stops whose id starts with [prefix].
Finder _stops(String prefix) => find.byWidgetPredicate(
  (widget) => widget is FocusStop && widget.id.startsWith(prefix),
);
