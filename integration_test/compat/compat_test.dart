/// The compatibility suite on a device (plan 2K, Task 2K-8 and its fix round;
/// spec §11; Rulings 2K-2, 2K-4, 2K-5, 2K-27, 2K-30 (M8), 2K-40 and 2K-41):
/// spec §11's rows over the app's real providers in a container of the
/// suite's own, run by the row drivers both layers share (`compat_rows.dart`),
/// one case a row, each printing its `COMPAT` line. Its rules are in
/// `compat_set.dart`, where host tests pin them, and none is here but the
/// fixture's skip with `CS3_TEST_EXTENSION` empty.
///
/// **The container** (`compat_rig.dart`) is the app's providers over a
/// temporary support folder, as the CloudStream runtime suite builds its own:
/// the device's facts as read, a normal safe start, a worker-error recorder,
/// DoH off, a clearance hook that loads nothing, preferences in memory, and
/// CloudStream's catalog reaching the test's servers over http. With
/// `--dart-define=SKY_TEST_DOH=true` DoH is on, and the `CS3_DNS` line at the
/// end says how many times CloudStream's engine asked the app for a host, and
/// got an address: more than 0 with it on, and 0 with DoH off, which the last
/// case checks. SkyStream's, Nuvio's and Stremio's joins are attached as
/// start-up attaches them, and a CloudStream row registers its install itself
/// (Ruling 2K-27). So it needs no fresh install and no VM identity clear, and
/// reads and writes none of the app's own data. It plays nothing: the real
/// title plays in the core loop's seventh case (Ruling 2K-29 (1)).
///
/// **The rows, in order** (Ruling 2K-30, M8):
/// 1. **Offline,** run whatever the network:
///    - `cloudstream:SkyStreamTest`, CloudStream's fixture: SkyStream's own
///      `SkyStreamTest.cs3`, from `CS3_TEST_EXTENSION`, through a synthetic
///      repository on the suite's server (`SyntheticExtensions`), searched
///      for "big". Its first title gives its links through the fixture's
///      "Pick a server", which the row answers "Server 1" through the
///      screen's session. With `CS3_TEST_EXTENSION` empty it is skipped "no
///      fixture address";
///    - `skystream:template`, SkyStream's template as the app bundles it,
///      unsubstituted, from a repository on the suite's server
///      (`TemplateRepository`), searched for "example": it builds every
///      answer with no request.
/// 2. **The network probe:** Cinemeta's manifest, through the container's
///    client, within 15 s. It prints whether the network is up, and is no
///    row.
/// 3. **The network rows:**
///    - the five pinned CloudStream plugins (`compatPinnedPlugins`), each
///      searched for its query: `InternetArchiveProvider` ("His Girl Friday
///      1940", picking "His Girl Friday"), `DailymotionProvider` ("nasa"),
///      `InvidiousProvider` ("nasa"), `TwitchProvider` ("music") and
///      `YoutubeProvider` ("nasa"). One listing on the suite's server names
///      each kept plugin at its file in the set (`CloudStreamCopies`), and
///      each row adds that listing under an address of its own, the
///      listing's with `?row=<its internal name>`: CloudStream's catalog
///      refuses a repository already added, and the server answers a path
///      whatever its query. A row opens the first title holding its pick,
///      else its first title, never an item with no name or no address
///      (Ruling 2K-40). Twitch's sources pass on a call that ends without a
///      failure, a live channel being maybe offline; its other checks must
///      pass. A real plugin's screen is closed, and its check fails "the
///      plugin opened a screen";
///    - `nuvio:template`, the pinned Nuvio template, under the suite's own
///      manifest, a Dart string naming the set's copy (Ruling 2K-6), run for
///      TMDB id 603, a movie. It answers no link, so its sources pass on any
///      end but a failure (`linksExpected: false`);
///    - `stremio:Cinemeta`, searched for "the matrix" with a stream-only
///      add-on of the suite's own installed, so that its catalogs are the
///      search's fallback, and its first title opened. No row before it
///      installs an add-on with a search catalog of its own;
///    - `stremio:OpenSubtitles v3`, its subtitles for tt0111161.
///
///    A query that finds nothing may change at a run, which the run records
///    (Ruling 2K-4).
///
/// **The skips** (`compat_set.dart`'s `ruledRow`). A pinned row reads the set
/// first. With `COMPAT_SET` empty, or its `fetched.json` unreadable, it is
/// skipped "no fetched set". Else, by its fetched state: `pinned` runs;
/// `rebuilt` runs, noted "rebuilt at the same version"; `movedOn` fails
/// "moved on: re-pin"; `missing` fails "gone from the listing: re-pin"; and
/// `failed` is skipped "not fetched". Only a row the set lets run is then
/// skipped "no network" when the probe failed. The built-ins skip on the
/// probe alone. A row skipped or failed so never runs its driver, and reads
/// its reason in every check it has.
///
/// **The lines.** Each row prints its line once. A failed row fails its case
/// naming the row and its first failed check alone (`rowFailure`), and a
/// skipped row's case passes. After the last case comes the summary:
///
/// ```
/// COMPAT {"row":"<system>:<name>","outcome":"passed|failed|skipped","install":…,"load":…,"search":…,"open":…,"sources":…,"note":…}
/// COMPAT_SUMMARY {"passed":…,"failed":…,"skipped":…}
/// ```
///
/// A passed check is `{"ms":…}`, with `"count"` when it counted something;
/// the others are `{"failed":"<reason>"}`, `{"skipped":"<reason>"}` and
/// `"n/a"`. A reason is a fixed phrase or an error's type, never an error's
/// message. `note` is there only when a row has one.
///
/// **Running it.** It runs with `--dart-define=COMPAT_E2E=true`. Without it,
/// every case skips (`compatSkip`) and nothing is set up
/// (`CompatRig.openUnderGate`), so CI's smoke builds, starts and skips it. The
/// Mac serves the fixture's folder on `PORT` and the fetched set
/// (`build/compat/`, which `dart run tool/compat/fetch.dart fetch` writes) on
/// `PORT2`, each bound to 127.0.0.1. Any two free ports do, since several runs
/// share one computer:
///
/// ```
/// python3 -m http.server PORT --bind 127.0.0.1 \
///   --directory packages/cs3_engine/engine/test-fixtures
/// python3 -m http.server PORT2 --bind 127.0.0.1 --directory build/compat
/// flutter test integration_test/compat/compat_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=COMPAT_E2E=true \
///   --dart-define=CS3_TEST_EXTENSION=http://127.0.0.1:PORT/SkyStreamTest.cs3 \
///   --dart-define=COMPAT_SET=http://127.0.0.1:PORT2
/// ```
///
/// - **macOS and the iOS simulator** reach the servers at 127.0.0.1, as
///   above.
/// - **An Android emulator** reaches the Mac at 10.0.2.2:
///   `CS3_TEST_EXTENSION=http://10.0.2.2:PORT/SkyStreamTest.cs3` and
///   `COMPAT_SET=http://10.0.2.2:PORT2`. The run takes `--no-uninstall`:
///   without it, flutter_tools tries to uninstall `dev.akash.skystream`, the
///   production app. The preview app is removed by hand after (`adb uninstall
///   dev.akash.skystream.preview`).
/// - **Windows and Linux** take the defines without `--flavor`. The VM rounds
///   run this file as their `compat` step (`tool/qoe/README.md`): the round's
///   server at the Mac's Parallels address serves the fixture, and
///   `build/compat` whole as `compat/`, so
///   `CS3_TEST_EXTENSION=http://10.211.55.2:PORT/SkyStreamTest.cs3` and
///   `COMPAT_SET=http://10.211.55.2:PORT/compat`.
// The printed lines are the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamUiKind,
        CloudStreamUiNode,
        CloudStreamUiSession,
        NuvioStreamRequest,
        StremioBuiltIns;

import '../support/bare_container.dart' show kSuiteDoh;
import '../support/cloudstream_ui_nodes.dart' show uiNodesOf;
import '../support/local_http.dart' show answerJson;
import '../support/synthetic_extensions.dart' show SyntheticExtensions;
import '../support/synthetic_set.dart' show CloudStreamCopies;
import '../support/template_repository.dart' show TemplateRepository;
import 'compat_rig.dart';
import 'compat_row.dart';
import 'compat_rows.dart';
import 'compat_set.dart';

/// Where the host serves CloudStream's fixture, `SkyStreamTest.cs3`:
/// `--dart-define=CS3_TEST_EXTENSION=<address>`, as the other suites take
/// it.
const _fixtureAddress = String.fromEnvironment('CS3_TEST_EXTENSION');

/// Where the host serves the fetched set's folder, which holds
/// `fetched.json` and the files it names:
/// `--dart-define=COMPAT_SET=<address>`.
const _setAddress = String.fromEnvironment('COMPAT_SET');

/// How long a row's case may take: past the slowest driver's own bounds (a
/// Nuvio run's start and end, a CloudStream engine's first start and its
/// calls), with room to spare.
const _rowTimeout = Timeout(Duration(minutes: 10));

/// The fixture's internal name, as `SyntheticExtensions`' listing names it.
const _fixture = 'SkyStreamTest';

/// The fixture's query: its first title gives its links through "Pick a
/// server" (Ruling 2K-4). The first title of `game` would take Play into the
/// fixture's full-screen game.
const _fixtureQuery = 'big';

/// The template's query, as `TemplateSteps.query` searches it.
const _templateQuery = 'example';

/// The Nuvio template's scraper, as the suite's manifest names it: its row's
/// name too.
const _scraper = 'template';

/// The film the Nuvio template is run for: The Matrix, by its TMDB id.
const _matrix = NuvioStreamRequest(tmdbId: '603', mediaType: 'movie');

/// Cinemeta's query.
const _cinemetaQuery = 'the matrix';

/// The film whose subtitles OpenSubtitles v3 is asked for, by its IMDb id.
const _subtitled = 'tt0111161';

/// Where the suite serves its own Nuvio manifest, and its stream-only
/// Stremio add-on, on its server.
const _nuvioManifestPath = '/compat/nuvio/manifest.json';
const _streamOnlyPath = '/compat/stremio/manifest.json';

/// How long the fixture's "Pick a server" may take to show "Server 1".
const _screenBound = Duration(seconds: 30);

/// The checks of a row that has all five: SkyStream's, CloudStream's.
final _all = CompatCheck.values.toSet();

/// The checks of a Nuvio row, as its driver's row has them.
const _nuvioChecks = {
  CompatCheck.install,
  CompatCheck.load,
  CompatCheck.sources,
};

/// The checks of Cinemeta's row and of OpenSubtitles v3's, as their drivers'
/// rows have them.
const _cinemetaChecks = {CompatCheck.search, CompatCheck.open};
const _openSubtitlesChecks = {CompatCheck.sources};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('the compatibility suite', () {
    CompatRig? opened;
    CompatSet? fetched;
    SyntheticExtensions? fixture;
    TemplateRepository? template;
    CloudStreamCopies? copies;
    String? nuvioManifest;
    bool? up;
    // Every row, in order, for the summary.
    final rows = <CompatRow>[];
    // Each resource the set-up made, undone in reverse after the last case,
    // however far the set-up got.
    final undo = <Future<void> Function()>[];

    CompatRig rig() =>
        opened ?? fail(compatSkip ?? 'the set-up did not finish');

    String site() {
      final base = rig().server.base;
      return 'http://${base.host}:${base.port}';
    }

    // The probe's answer, asked once: by its own case, or by the first
    // network row when that case did not run.
    Future<bool> networkUp() async => up ??= await rig().networkUp();

    // Makes a row on the real clock, as the drivers ask of a testWidgets
    // case: a store first read in a case's own zone would build the stores'
    // shared write queue there. Then keeps the row for the summary, prints
    // its line once, and fails the case when the row failed, naming the row
    // and its first failed check alone (rowFailure).
    Future<void> report(
      WidgetTester tester,
      Future<CompatRow> Function() make,
    ) async {
      rig(); // The set-up finished.
      // A throw is reported by runAsync, which then gives null.
      final row = await tester.runAsync(make);
      if (row == null) fail('the row was not made');
      rows.add(row);
      print(row.line);
      if (rowFailure(row) case final failure?) fail(failure);
    }

    setUpAll(() async {
      final plain = <String>{
        if (_fixtureAddress.isNotEmpty) Uri.parse(_fixtureAddress).authority,
        if (_setAddress.isNotEmpty) Uri.parse(_setAddress).authority,
      };
      // Without the define, nothing is set up: under --run-skipped too.
      final rig = opened = await CompatRig.openUnderGate(undo, plain: plain);
      if (rig == null) return;
      final server = rig.server;

      // The offline rows' repositories. Of the synthetic extensions the
      // fixture's row adds the CloudStream repository alone, so their
      // streams' media is never asked.
      if (_fixtureAddress.isNotEmpty) {
        fixture = SyntheticExtensions.start(
          server,
          media: server.base.resolve('media/none.wav'),
          cloudStreamPlugin: _fixtureAddress,
        );
      }
      template = await TemplateRepository.start(server);

      // The fetched set, and what the suite serves of it: the CloudStream
      // listing of its kept plugins, and the template's manifest when it
      // holds the template's copy.
      final set = fetched = await CompatSet.read(_setAddress);
      if (set == null) {
        print(
          'No fetched set: COMPAT_SET is empty, so the pinned rows are '
          'skipped.',
        );
      } else if (set.problem case final problem?) {
        print('No fetched set: $problem, so the pinned rows are skipped.');
      }
      copies = CloudStreamCopies.serve(
        server,
        count: 0,
        also: set?.cloudStream ?? const [],
      );
      if (set?.nuvioTemplate case final copy?) {
        server.route(
          _nuvioManifestPath,
          (request) => answerJson(request, _nuvioManifestOf(copy)),
        );
        nuvioManifest = '${site()}$_nuvioManifestPath';
      }
      server.route(
        _streamOnlyPath,
        (request) => answerJson(request, _streamOnly),
      );
    });

    tearDownAll(() async {
      if (opened case final rig?) {
        print(compatSummary(rows));
        print(rig.dns.report);
      }
      // Every step runs, whatever an earlier one threw; the first error is
      // thrown after them.
      (Object, StackTrace)? failed;
      for (final step in undo.reversed) {
        try {
          await step();
        } on Object catch (error, stack) {
          failed ??= (error, stack);
        }
      }
      if (failed != null) Error.throwWithStackTrace(failed.$1, failed.$2);
    });

    testWidgets(
      "CloudStream's fixture, offline: SkyStream's own SkyStreamTest.cs3, "
      'searched for "big", its "Pick a server" answered "Server 1"',
      (tester) => report(tester, () async {
        final container = rig().container;
        final repository = fixture?.cloudStreamRepository;
        if (repository == null) {
          return CompatRow(ExtensionSystem.cloudstream, _fixture, checks: _all)
            ..skipAll('no fixture address');
        }
        return cloudStreamRow(
          container,
          name: _fixture,
          repositoryUrl: repository,
          internalName: _fixture,
          query: _fixtureQuery,
          onScreen: _pickServerOne,
        );
      }),
      timeout: _rowTimeout,
    );

    testWidgets(
      "SkyStream's template, offline: as the app bundles it, searched for "
      '"example"',
      (tester) => report(tester, () {
        final container = rig().container;
        final served = template!;
        return skyStreamRow(
          container,
          name: served.name,
          repositoryUrl: served.repositoryUrl,
          plugin: served.plugin,
          query: _templateQuery,
        );
      }),
      timeout: _rowTimeout,
    );

    testWidgets("the network: Cinemeta's manifest within 15 s", (tester) async {
      rig(); // The set-up finished.
      final answered = await tester.runAsync(networkUp) ?? false;
      print(
        answered
            ? "The network is up: Cinemeta's manifest answered within 15 s."
            : "No network: Cinemeta's manifest gave no answer within 15 s, "
                  'so each network row the set lets run is skipped.',
      );
    }, timeout: const Timeout(Duration(minutes: 1)));

    for (final (:internalName, :query, :pick, :linksExpected)
        in compatPinnedPlugins) {
      testWidgets(
        'the pinned CloudStream plugin $internalName, searched for "$query"',
        (tester) => report(tester, () async {
          final container = rig().container;
          return ruledRow(
            fetched,
            system: ExtensionSystem.cloudstream,
            name: internalName,
            checks: _all,
            pinned: internalName,
            networkUp: await networkUp(),
            run: () => cloudStreamRow(
              container,
              name: internalName,
              // An address of the row's own: the catalog refuses a
              // repository already added, and the server answers the
              // listing whatever the query.
              repositoryUrl: '${copies!.repositoryUrl}?row=$internalName',
              internalName: internalName,
              query: query,
              pick: pick,
              linksExpected: linksExpected,
            ),
          );
        }),
        timeout: _rowTimeout,
      );
    }

    testWidgets(
      "the pinned Nuvio template, under the suite's own manifest, run for "
      'TMDB id 603',
      (tester) => report(tester, () async {
        final container = rig().container;
        return ruledRow(
          fetched,
          system: ExtensionSystem.nuvio,
          name: _scraper,
          checks: _nuvioChecks,
          pinned: compatTemplatePin,
          networkUp: await networkUp(),
          run: () => nuvioRow(
            container,
            name: _scraper,
            // Served whenever the set lets its template run.
            manifestUrl: nuvioManifest!,
            scraper: _scraper,
            request: _matrix,
            // The template answers no link (Ruling 2K-6).
            linksExpected: false,
          ),
        );
      }),
      timeout: _rowTimeout,
    );

    testWidgets(
      'Cinemeta, searched for "the matrix" with a stream-only add-on of the '
      "suite's own installed, and its first title opened",
      (tester) => report(tester, () async {
        final container = rig().container;
        return ruledRow(
          fetched,
          system: ExtensionSystem.stremio,
          name: StremioBuiltIns.cinemeta.manifest!.name,
          checks: _cinemetaChecks,
          networkUp: await networkUp(),
          run: () => cinemetaRow(
            container,
            streamOnlyAddon: '${site()}$_streamOnlyPath',
            query: _cinemetaQuery,
          ),
        );
      }),
      timeout: _rowTimeout,
    );

    testWidgets(
      'OpenSubtitles v3, its subtitles for tt0111161',
      (tester) => report(tester, () async {
        final container = rig().container;
        return ruledRow(
          fetched,
          system: ExtensionSystem.stremio,
          name: StremioBuiltIns.openSubtitles.manifest!.name,
          checks: _openSubtitlesChecks,
          networkUp: await networkUp(),
          run: () => openSubtitlesRow(container, imdbId: _subtitled),
        );
      }),
      timeout: _rowTimeout,
    );

    // The last: every row has asked by now.
    testWidgets(
      "with DNS over HTTPS off, CloudStream's engine asked the app for no host",
      (tester) async => expect(rig().dns.asked, 0),
      // Null when it has nothing to say: a `false` here would run this one case
      // in a group that skips.
      skip: kSuiteDoh ? true : null,
    );
  }, skip: compatSkip);
}

/// The suite's own manifest for the Nuvio template (Ruling 2K-6): one
/// scraper, whose file is the set's copy at [copy]. The published manifest
/// can't be installed.
Map<String, Object?> _nuvioManifestOf(String copy) => {
  'name': 'Nuvio template',
  'version': '1.0.0',
  'scrapers': [
    {
      'id': _scraper,
      'name': 'Template',
      'version': '1.0.0',
      'filename': copy,
      'supportedTypes': ['movie', 'tv'],
    },
  ],
};

/// The suite's own Stremio add-on for Cinemeta's row: streams alone, and no
/// catalog, so a search falls back to Cinemeta's catalogs (`searchCatalogs`).
/// Nothing asks it for a stream.
const _streamOnly = {
  'id': 'test.skystream.compat.streams',
  'name': 'Compat streams',
  'version': '1.0.0',
  'resources': ['stream'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
  'catalogs': <Object>[],
};

/// The fixture's "Pick a server", answered "Server 1" through its session, as
/// the CloudStream runtime suite answers it. A screen that shows no "Server
/// 1" within 30 s, or takes no click, fails the check in a fixed phrase.
Future<void> _pickServerOne(CloudStreamUiSession session) async {
  final server = await _nodeOn(
    session,
    (node) => node.kind == CloudStreamUiKind.button && node.text == 'Server 1',
  );
  if (server == null) {
    throw const CompatCheckFailed('the screen showed no Server 1');
  }
  await session.act(server.id, 'click');
  if (session.error != null) {
    throw const CompatCheckFailed('the screen took no click');
  }
}

/// The first node of [session]'s windows that [test] picks, once one shows:
/// looked for at once and at each change the session tells, on no clock. Null
/// when the screen ends first, or when none shows within 30 s.
Future<CloudStreamUiNode?> _nodeOn(
  CloudStreamUiSession session,
  bool Function(CloudStreamUiNode node) test,
) async {
  final found = Completer<CloudStreamUiNode?>();
  void look() {
    if (found.isCompleted) return;
    if (session.closed) {
      found.complete(null);
      return;
    }
    final node = uiNodesOf(session).where(test).firstOrNull;
    if (node != null) found.complete(node);
  }

  session.addListener(look);
  final bound = Timer(_screenBound, () {
    if (!found.isCompleted) found.complete(null);
  });
  try {
    look();
    return await found.future;
  } finally {
    bound.cancel();
    session.removeListener(look);
  }
}
