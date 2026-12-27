/// The CloudStream runtime on a device (plan 2F, Task 2F-12; Rulings 2F-16,
/// 2F-80, 2F-82, 2F-83 and 2F-85): SkyStream's own test plugin, through the
/// app's `cloudStreamRuntimeProvider`, on the target's real engine (Android's
/// in-process engine, iOS's embedded VM, the desktops' Java sidecar).
///
/// The app's real providers are built in a container of the test's own, as
/// 2D's device test builds its (`integration_test/extensions/
/// js_pool_test.dart`): `cloudStreamRuntimeProvider` and everything under it,
/// the database, the stores, the scheduler and the pages among them. Five
/// overrides stand where start-up gives a value, or where the app would read
/// its own data, as 2D's do:
/// - the device facts, read from the device as start-up reads them;
/// - the support folder, a fresh temporary folder, where the database and
///   CloudStream's folder (`extensions/cloudstream/`: the plugins and the
///   engine's data) live;
/// - a safe-start decision that leaves extensions in;
/// - a worker-error reporter that records each report by its worker;
/// - DoH off, or with `--dart-define=SKY_TEST_DOH=true` Cloudflare's, through a
///   resolver that counts what the engine asks it (plan NP-05, Task 15C).
///
/// Two more stand where only the CloudStream runtime reaches: the preferences
/// (CloudStream's switch), which start-up opens and which are empty and in
/// memory here, and a clearance hook that loads nothing, so the engine's web
/// port never reads the app's saved clearances. So nothing reads or writes
/// the app's own data folder.
///
/// **The plugin** is SkyStream's own test fixture
/// (`packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3`, built from
/// `packages/cs3_engine/test_extension/`), fetched from `CS3_TEST_EXTENSION`,
/// which the Mac serves. It is written into the temporary CloudStream folder
/// with a row of its own, which keeps the address it came from as an
/// install's does (its pages find their site by it), and registered as
/// start-up's join registers the installed plugins: the rows and their
/// details in one query, read off the UI isolate, each registered, nothing
/// loaded. Its provider "SkyStream Test A" answers the calls.
///
/// **The witness** is the same fixture under another name, file and row, with
/// no address. The suite asks the runtime's own engine `hello` through it,
/// loaded for each ask and unloaded after: its plugin count, the witness
/// aside, is how many plugins the engine holds. It is never loaded while the
/// plugin's code runs: the two have the same classes, and the engine tells a
/// thread's plugin by its classes.
///
/// What runs, in order. Each case leaves the runtime as it found it: the
/// plugins unloaded, the screens ended, the failure rows it wrote removed.
/// 1. **Nothing loads before the first call.** No engine runs once the
///    plugins are registered (`memory()` is null), nothing loads, and the
///    engine's first `hello` counts no plugin but the witness. The first call
///    to the plugin, a search, loads it once.
/// 2. **A search** for "game" gives one item.
/// 3. **The details** of `/anime/rich` give its 3 episodes.
/// 4. **The links** of an episode: the plugin's "Pick a server" screen opens
///    on `waitingScreens`, the suite clicks "Server 1" through the session
///    (`act`), and the answer is one M3U8 link.
/// 5. **A page** (Ruling 2F-82): the details of a `#verify` address open a
///    screen whose window holds a page node. On the JVM engines (macOS, iOS,
///    Windows, Linux) its `page` op reaches the app's `CloudStreamPages`, which
///    holds a page for the node in the app's own browser, and the page loads
///    for real: the plugin's site is the fixture server, which answers
///    `verify.html`, a file it does not serve, with python's 404 page, and the
///    case waits for that load to end and checks it finished on the server's
///    page. On Android, which lends the plugin's own page to the screen, the
///    app's pages hold none. The screen is force-closed; the call answers,
///    and nothing is left held.
/// 6. **A notice** (Ruling 2F-83): the plugin's game (the links of a
///    `/game/*` episode) opens full screen, and one Back (`session.close()`)
///    makes it toast "Press back again to save & exit". On the JVM engines
///    that is exactly one `toast` notice on `notices`, in the screen, named
///    after the plugin; on Android, which shows the plugin's own toast, none.
///    On both, the game's window is cancelable and still open after the Back:
///    the plugin's own listener took it, the path its toast comes from. Then
///    it is force-closed, and the call answers.
/// 7. **A huge answer**: `big` gives 3,000 items, and the UI isolate goes no
///    longer than 50 ms without a turn (`lowestMaxGap` over up to three
///    searches, as 2D's runaway test measures).
/// 8. **A cancel**: left alone, a search the plugin holds on its own check
///    page holds its slot for seconds. On a one-slot lane, a second search
///    waits behind it; the first is cancelled, and the engine's `Cancelled`
///    answer frees the slot within 2 s, well inside the scheduler's 10 s
///    grace (Review Focus 4).
/// 9. **`memory()`** carries the engine's heap figures.
/// 10. **The video endpoint** (plan NP-05): a link under a folder `signed`, on
///     a server of the case's own, has the plugin's interceptor. While the
///     stream is held, the engine's endpoint fetches it through that
///     interceptor, which signs the request. On iOS the endpoint's listener is
///     then taken away, as iOS does with a suspended app's, and the next hold
///     finds one that answers. Once the hold is closed and the plugin
///     unloaded, the same request is a 410.
/// 11. **Finding a host:** with DoH on the engine asks the app for each of 100
///     hosts, and the case prints how long that took them (`CS3_DNS_TRIP`);
///     with DoH off it asks the app for none.
/// 12. **Critical memory pressure** unloads the plugin in the engine, and the
///     runtime loads it again on the next call.
/// 13. **`oom`**: the search fails `ExtensionOutOfMemory` with the engine's
///     heap limit, a `load` failure row is written with the app's version,
///     the engine unloads the plugin, and the plugin is refused until it is
///     reloaded. The engine lives on (Review Focus 3).
/// 14. **`oom-thread`**: the search answers at once, and the plugin's own
///     thread runs out of memory after: the engine's `outOfMemory` event
///     writes the row, refuses and unloads the plugin, and the app and its
///     engine keep running; reloaded, the plugin answers again.
///
/// It prints one line after the last case, ASCII JSON that holds numbers
/// only, null for a figure a case did not reach. Each case that adds figures
/// (1 to 4, and 7 to 10) prints the same JSON after it, pass or fail, as a
/// `CS3_RUNTIME_PART` line: every figure so far, so that a later case that
/// ends the process loses none of them. Beside it stand the figures of the
/// hosts the engine asked the app for: case 11's, and all of them at the end.
///
/// ```
/// CS3_RUNTIME_PART {"firstLoadMs":…,"searchMs":null,…}
/// CS3_DNS_TRIP {"medianUs":…,"worstUs":…}
/// CS3_RUNTIME {"firstLoadMs":…,"searchMs":…,"loadMs":…,"loadStreamsMs":…,"cancelMs":…,"bigItems":…,"bigMaxGapMs":…,"memoryBefore":{"maxMb":…,"usedMb":…},"memoryAfter":{"maxMb":…,"usedMb":…},"holdMs":…,"holdAgainMs":…,"holdAfterLossMs":…}
/// CS3_DNS {"on":…,"asked":…,"answered":…}
/// ```
///
/// - `firstLoadMs`: case 1's first ask of the engine: the runtime's first
///   call, a `hello` through the witness, from its start to its answer (the
///   engine's start, and its first load of the fixture's code, converted on
///   the JVM engines), and the witness's unload after.
/// - `searchMs`: the search of case 2, the plugin loaded.
/// - `loadMs`: the details of case 3, the plugin loaded.
/// - `loadStreamsMs`: the links of case 4, from the call to its answer: the
///   screen's opening, the suite's click and the link.
/// - `cancelMs`: case 8, from the first search's cancel to the release of its
///   slot to the second search.
/// - `bigItems`: the items of case 7's last search; `bigMaxGapMs` the UI
///   isolate's largest gap over its searches, the best of its runs.
/// - `memoryBefore`: `memory()` once the engine has started, with no plugin
///   loaded (case 1, after its first `hello`); `memoryAfter`: `memory()` in
///   case 9, after the details, links, page, game, 3,000 items and searches
///   of cases 1 to 8. Each is the engine's heap limit and use, in whole MB.
/// - `holdMs`: case 10's first hold of a stream, which starts the endpoint;
///   `holdAgainMs` the next one, which finds it running; `holdAfterLossMs`, on
///   iOS alone, the one after its listener was taken. The runtime gives a hold
///   5 s, and answers none after that.
///
/// It runs with `CS3_E2E` and the fixture's address; otherwise every case
/// skips. The Mac serves the fixture on any free port, `PORT` below, since
/// several runs share one computer:
///
/// ```
/// python3 -m http.server PORT --bind 127.0.0.1 \
///   --directory packages/cs3_engine/engine/test-fixtures
/// flutter test integration_test/cloudstream/cloudstream_runtime_test.dart \
///   -d DEVICE --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=CS3_E2E=true \
///   --dart-define=CS3_TEST_EXTENSION=http://127.0.0.1:PORT/SkyStreamTest.cs3
/// ```
///
/// That address serves macOS and the iOS simulator; an Android emulator
/// reaches the Mac at `http://10.0.2.2:PORT/SkyStreamTest.cs3`. Windows and
/// Linux take the channel define without `--flavor`. The VM rounds run this
/// file as their `cloudstream` step (`tool/qoe/README.md`), with the fixture
/// on the round's file server at the Mac's Parallels address,
/// `http://10.211.55.2:PORT/SkyStreamTest.cs3`.
///
/// **D2, the engine's idle memory** (Ruling 2F-85, for 2F-13): with
/// `--dart-define=CS3_D2=true` and the fixture's address, one more test runs
/// facts-engine §5.4's six steps alone, and every case above skips. It starts
/// an engine client of its own (no runtime), and at each step reads the app's
/// footprint through the runners' `dev.akash.skystream/device_memory` channel
/// (`physFootprintMb`: iOS's `phys_footprint`, null where a runner gives
/// none), prints it, and waits 20 s, for a `footprint <pid>` from the Mac at
/// the same moment:
///
/// ```
/// CS3_D2_STEP {"step":…,"name":"…","physFootprintMb":…,"pid":…}
/// CS3_D2 {"steps":[…]}
/// ```
///
/// The steps: 1 `idle` (the app idle, CloudStream unused); 2 `hello` (the
/// engine up, no plugin); 3 `load-search` (the plugin loaded, and a search for
/// "game"); 4 `unload` (the plugin unloaded); 5 `gc` (after the engine's
/// `gc`); 6 `idle-2min` (2 minutes after step 5's reading). The last line
/// holds the six readings.
///
/// `pid` is the app's own process. On the desktops the engine is a Java
/// sidecar, whose pid the client keeps to itself. It is the app's child on
/// macOS and Windows, but runs detached on Linux, so its command line is what
/// finds it on every desktop: its main class, `dev.akash.cs3engine.jvm.MainKt`,
/// and its data folder, under this test's own temporary folder, `cs3_d2_…`.
/// That is `pgrep -f '[c]s3_d2_'` on macOS and Linux (the brackets keep
/// pgrep from matching a watcher whose own command line holds the pattern),
/// and on Windows
/// `Get-CimInstance Win32_Process -Filter "Name = 'java.exe' AND CommandLine
/// LIKE '%cs3_d2_%'"`.
// The printed lines are the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart'
    show BrowserEvent, PageError, PageFinished;
import 'package:cs3_engine/cs3_engine.dart' show Cs3Client, Cs3Memory;
import 'package:dio/dio.dart' show Dio, Options, ResponseType;
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, MemoryPressureLevel, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionFailureKinds,
        ExtensionFailureRecord,
        ExtensionFailureStore,
        ExtensionPluginStore,
        Preferences;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show lowestMaxGap;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        databaseClosesProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider, readDeviceFacts;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show
        cloudStreamPagesProvider,
        cloudStreamRootProvider,
        cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider, dohResolverProvider, skyDioProvider;

import '../support/bare_container.dart'
    show NoClearanceHook, SuiteDohResolver, kSuiteDoh;
import '../support/cloudstream_ui_nodes.dart' show uiNodesOf;
import '../support/lost_listener.dart' show loseListener;

/// Whether the cases run: `--dart-define=CS3_E2E=true`.
const _e2e = bool.fromEnvironment('CS3_E2E');

/// Whether the idle-memory steps run alone: `--dart-define=CS3_D2=true`.
const _d2 = bool.fromEnvironment('CS3_D2');

/// Where the fixture is served: `--dart-define=CS3_TEST_EXTENSION=<address>`.
const _address = String.fromEnvironment('CS3_TEST_EXTENSION');

const String? _casesSkip = !_e2e
    ? 'the CloudStream runtime suite runs with --dart-define=CS3_E2E=true '
          'and --dart-define=CS3_TEST_EXTENSION=<the fixture address>'
    : _d2
    ? 'CS3_D2 runs the idle-memory steps alone'
    : null;

const String? _d2Skip = _d2
    ? null
    : 'the idle-memory steps run with --dart-define=CS3_D2=true and '
          '--dart-define=CS3_TEST_EXTENSION=<the fixture address>';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('the CloudStream runtime', () {
    _Rig? opened;
    // Each resource the set-up made, undone in reverse after the last case,
    // however far the set-up got.
    final undo = <Future<void> Function()>[];
    // The CS3_RUNTIME line's figures, in its order: each case fills its own.
    final figures = <String, Object?>{
      'firstLoadMs': null,
      'searchMs': null,
      'loadMs': null,
      'loadStreamsMs': null,
      'cancelMs': null,
      'bigItems': null,
      'bigMaxGapMs': null,
      'memoryBefore': null,
      'memoryAfter': null,
      'holdMs': null,
      'holdAgainMs': null,
      'holdAfterLossMs': null,
    };
    _Rig rigOf() => opened ?? fail('the set-up did not finish');
    // After each case that adds figures, pass or fail: every figure so far,
    // so that a later case that ends the process loses none of them.
    void printPart() => print('CS3_RUNTIME_PART ${jsonEncode(figures)}');

    setUpAll(() async => opened = await _Rig.open(undo));
    tearDownAll(() async {
      if (opened case final rig?) {
        print('CS3_RUNTIME ${jsonEncode(figures)}');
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
      'nothing loads before the first call: no engine runs once the plugins '
      "are registered, the engine's first hello counts no plugin, and the "
      'first call loads the plugin once',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        addTearDown(printPart);
        final errors = rig.workerErrors.length;
        final runtime = rig.runtime;
        expect(
          await runtime.memory(),
          isNull,
          reason: 'no engine runs: registering the plugins started none',
        );
        expect(rig.loads, isEmpty, reason: 'registering loaded nothing');

        // The runtime's first call: the engine starts, and loads the witness
        // for its hello.
        final first = Stopwatch()..start();
        final held = await rig.heldByEngine();
        figures['firstLoadMs'] = first.elapsedMilliseconds;
        expect(
          held,
          0,
          reason:
              "hello's plugin count, the witness aside: the registered "
              'plugin did not load before the first call to it',
        );
        figures['memoryBefore'] = _heap(await runtime.memory());

        final found = await rig.provider.search('game', scope: CallScope());
        expect(found.items.map((item) => item.title), ['Test Game']);
        expect(
          rig.loadsOf(rig.plugin),
          hasLength(1),
          reason: 'the first call to the plugin loaded it, once',
        );
        expect(
          await rig.heldByEngine(),
          1,
          reason: 'the engine holds the one plugin the call needed',
        );
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets('a search for "game" gives one item', (tester) async {
      final rig = rigOf();
      addTearDown(rig.reset);
      addTearDown(printPart);
      final errors = rig.workerErrors.length;
      await rig.runtime.load(rig.plugin);

      final watch = Stopwatch()..start();
      final found = await rig.provider.search('game', scope: CallScope());
      figures['searchMs'] = watch.elapsedMilliseconds;
      expect(found.items, hasLength(1));
      final item = found.items.single;
      expect(item.title, 'Test Game');
      expect(item.url, 'https://skystream.invalid/game/1');
      expect(item.provider, rig.provider.id);
      rig.expectQuiet(errors);
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets('the details of /anime/rich give its 3 episodes', (
      tester,
    ) async {
      final rig = rigOf();
      addTearDown(rig.reset);
      addTearDown(printPart);
      final errors = rig.workerErrors.length;
      await rig.runtime.load(rig.plugin);

      final watch = Stopwatch()..start();
      final details = await rig.provider.load(
        'https://skystream.invalid/anime/rich',
        scope: CallScope(),
      );
      figures['loadMs'] = watch.elapsedMilliseconds;
      rig.personCalled();
      expect(details.title, 'Rich Title');
      expect(
        details.episodes!.map((episode) => (episode.season, episode.episode)),
        [(1, 1), (1, 2), (2, 1)],
      );
      rig.expectQuiet(errors);
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets(
      'the links: the plugin\'s "Pick a server" screen, answered through its '
      'session, gives one M3U8 link',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        addTearDown(printPart);
        final errors = rig.workerErrors.length;
        await rig.runtime.load(rig.plugin);
        final seen = rig.screens.length;

        final watch = Stopwatch()..start();
        final links = rig.provider.loadStreams(
          CloudStreamTokens.episode('https://skystream.invalid/play/1'),
          scope: CallScope(),
        )..ignore();
        final session = await rig.nextScreen(seen);
        await _nodeIn(
          session,
          (node) => node.text == 'Pick a server',
          'the screen\'s "Pick a server"',
        );
        final server = await _nodeIn(
          session,
          (node) =>
              node.kind == CloudStreamUiKind.button && node.text == 'Server 1',
          'its "Server 1" button',
        );
        await session.act(server.id, 'click');
        final answer = await links.timeout(_callWait);
        figures['loadStreamsMs'] = watch.elapsedMilliseconds;
        rig.personCalled();
        expect(session.error, isNull, reason: 'the click reached the engine');
        expect(answer.streams, hasLength(1));
        final stream = answer.streams.single;
        expect(stream.url, 'https://skystream.invalid/video/server-1.m3u8');
        expect(stream.source, 'Server 1');
        expect(
          stream.quality,
          0,
          reason: 'an HLS link with no quality of its own: its M3U8 type came',
        );
        await session.done.timeout(_screenWait);
        expect(session.closedReason, 'closed');
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets(
      'a page: a #verify title opens a screen whose window holds a page, held '
      'by the app\'s pages on the JVM engines; force-closed, the call answers '
      'and nothing is left held',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        final errors = rig.workerErrors.length;
        await rig.runtime.load(rig.plugin);
        final seen = rig.screens.length;
        final jvm = !Platform.isAndroid;

        final details = rig.provider.load(
          'https://skystream.invalid/movie/1#verify',
          scope: CallScope(),
        )..ignore();
        final session = await rig.nextScreen(seen);
        final page = await _nodeIn(
          session,
          (node) => node.kind == CloudStreamUiKind.page,
          "the window's page",
        );
        final pages = rig.pages;
        if (jvm) {
          // The JVM engines' page op reaches the app's pages, which make the
          // page in the app's own browser.
          await _until(
            () async =>
                pages.at(session.id, page.id) != null ||
                pages.failedAt(session.id, page.id),
            within: _screenWait,
            every: const Duration(milliseconds: 10),
            what: 'the page op',
          );
          final held = pages.at(session.id, page.id);
          expect(held, isNotNull, reason: 'a page held for the node');
          // The page loads for real before the screen closes (Ruling 2F-82).
          // Its site is the fixture server, which answers verify.html, a file
          // it does not serve, with python's 404 page: a page the browser
          // loads all the same. The load's end is heard as it comes, or read
          // from the title should it have ended before it was heard.
          final ends = <BrowserEvent>[];
          final hearing = held!.browser.events.listen((event) {
            if (event is PageFinished ||
                (event is PageError && event.mainFrame)) {
              ends.add(event);
            }
          });
          try {
            await _until(
              () async =>
                  ends.isNotEmpty ||
                  _servedTitles.contains(await held.browser.title()),
              within: _screenWait,
              what: "the page's load",
            );
          } finally {
            await hearing.cancel();
          }
          expect(
            ends.whereType<PageError>(),
            isEmpty,
            reason: "the app's browser loaded the plugin's page",
          );
          expect(
            await held.browser.title(),
            isIn(_servedTitles),
            reason: "the fixture server's page",
          );
          expect(
            pages.failedAt(session.id, page.id),
            isFalse,
            reason: 'the page was not lost',
          );
          expect(pages.at(session.id, page.id), same(held));
        } else {
          // Android lends the plugin's own page to the screen: the app's
          // pages open none of their own.
          await Future<void>.delayed(const Duration(seconds: 1));
          expect(
            pages.at(session.id, page.id),
            isNull,
            reason: 'no page twice',
          );
        }

        await session.close(force: true);
        final answer = await details.timeout(_callWait);
        rig.personCalled();
        expect(answer.title, 'Test Movie', reason: 'the call answered');
        await session.done.timeout(_screenWait);
        expect(session.closed, isTrue);
        if (jvm) {
          await _until(
            () async => pages.at(session.id, page.id) == null,
            within: _screenWait,
            what: "the page's close",
          );
        }
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets(
      "a notice: one Back on the plugin's game toasts once, as a notice on the "
      'JVM engines and as its own on Android; force-closed, the call answers',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        final errors = rig.workerErrors.length;
        await rig.runtime.load(rig.plugin);
        final seen = rig.screens.length;
        final heard = rig.notices.length;

        final links = rig.provider.loadStreams(
          CloudStreamTokens.episode('https://skystream.invalid/game/1'),
          scope: CallScope(),
        )..ignore();
        final session = await rig.nextScreen(seen);
        await session.firstWindows(timeout: _screenWait);
        expect(session.windows, isNotEmpty, reason: 'the game shows');
        // A cancelable window: a Back its plugin's listener did not take would
        // close it, on both engines.
        expect(session.windows.last.cancelable, isTrue);

        await session.close();
        if (Platform.isAndroid) {
          // The plugin's own toast shows: none comes to the app.
          await Future<void>.delayed(const Duration(seconds: 3));
          expect(rig.notices.skip(heard), isEmpty);
        } else {
          await _until(
            () async => rig.notices.length > heard,
            within: _screenWait,
            what: "the game's toast",
          );
          // Room for a second one, which must not come.
          await Future<void>.delayed(const Duration(seconds: 2));
          final notices = rig.notices.skip(heard).toList();
          expect(notices, hasLength(1));
          expect(notices.single.kind, CloudStreamNoticeKind.toast);
          expect(notices.single.inScreen, isTrue);
          expect(notices.single.text, 'Press back again to save & exit');
          expect(
            notices.single.plugin,
            _pluginName,
            reason: "named after the registered plugin whose code asked",
          );
        }
        // The Back reached the plugin, and its listener took it, the path its
        // toast comes from: the action failed in nothing, and the cancelable
        // game is still open.
        expect(session.error, isNull, reason: 'the Back reached the engine');
        expect(session.closed, isFalse, reason: "the game's listener took it");
        expect(session.windows, isNotEmpty);

        await session.close(force: true);
        final answer = await links.timeout(_callWait);
        rig.personCalled();
        expect(answer.streams, isEmpty, reason: 'the game gives no link');
        await session.done.timeout(_screenWait);
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets(
      'a huge answer: "big" gives 3,000 items, and the UI isolate goes no '
      'longer than 50 ms without a turn',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        addTearDown(printPart);
        final errors = rig.workerErrors.length;
        await rig.runtime.load(rig.plugin);

        final counts = <int>[];
        final names = <int>[];
        final gap = await lowestMaxGap(() async {
          final found = await rig.provider.search('big', scope: CallScope());
          counts.add(found.items.length);
          names.add(found.items.isEmpty ? 0 : found.items.first.title.length);
        }, attempts: 3);
        figures['bigItems'] = counts.last;
        figures['bigMaxGapMs'] = gap.inMicroseconds / 1000;
        expect(counts, everyElement(3000));
        expect(names, everyElement(200), reason: 'each name 200 characters');
        expect(
          gap,
          lessThan(const Duration(milliseconds: 50)),
          reason: 'the UI isolate went less than 50 ms without a turn',
        );
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets(
      'a cancel: a search cancelled on a one-slot lane answers Cancelled from '
      'the engine within 2 s, and the search behind it runs',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        addTearDown(printPart);
        final errors = rig.workerErrors.length;
        await rig.runtime.load(rig.plugin);
        // A window the plugin shows within 5 s of a call a person waits on
        // opens a screen; its check page must stay the background's.
        await rig.awayFromPersonCalls();

        // Left alone, its check page holds a search for seconds.
        final alone = Stopwatch()..start();
        final checked = await rig.provider.search('check', scope: CallScope());
        expect(checked.items, isEmpty);
        expect(
          alone.elapsed,
          greaterThanOrEqualTo(const Duration(seconds: 4)),
          reason: 'the check page holds the search: a cancel has work to stop',
        );

        final scheduler = rig.scheduler;
        final limits = scheduler.stats.limits;
        scheduler.resize(
          LaneLimits(
            js: limits[ExtensionLane.js],
            cloudstream: 1,
            http: limits[ExtensionLane.http],
          ),
        );
        try {
          final old = CallScope();
          final first = _failureOf(rig.provider.search('check', scope: old));
          await _until(
            () async => scheduler.stats.running(ExtensionLane.cloudstream) == 1,
            within: _callWait,
            what: 'the first search',
          );
          final second = rig.provider.search('game', scope: CallScope())
            ..ignore();
          await _until(
            () async => scheduler.stats.queued(ExtensionLane.cloudstream) == 1,
            within: _callWait,
            what: 'the second search in the queue',
          );
          // The first runs in the engine meanwhile.
          await Future<void>.delayed(const Duration(milliseconds: 500));
          expect(
            scheduler.stats.queued(ExtensionLane.cloudstream),
            1,
            reason: 'the first search still holds the only slot',
          );

          final watch = Stopwatch()..start();
          old.cancel();
          await _until(
            () async => scheduler.stats.queued(ExtensionLane.cloudstream) == 0,
            within: const Duration(seconds: 15),
            every: const Duration(milliseconds: 5),
            what: "the first search's slot's release",
          );
          final cancelMs = watch.elapsedMilliseconds;
          figures['cancelMs'] = cancelMs;
          expect(await first, isA<ExtensionCancelled>());
          final next = await second.timeout(_callWait);
          expect(next.items, hasLength(1), reason: 'the second search ran');
          expect(
            cancelMs,
            lessThan(2000),
            reason:
                "the engine's Cancelled answer freed the slot, well inside "
                "the scheduler's 10 s grace",
          );
        } finally {
          scheduler.resize(limits);
        }
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets("memory() carries the engine's heap figures", (tester) async {
      final rig = rigOf();
      addTearDown(rig.reset);
      addTearDown(printPart);
      final errors = rig.workerErrors.length;
      await rig.runtime.load(rig.plugin);

      final memory = await rig.runtime.memory();
      figures['memoryAfter'] = _heap(memory);
      expect(memory, isNotNull);
      expect(memory!.maxMb, greaterThan(0));
      expect(memory.usedMb, inInclusiveRange(1, memory.maxMb));
      rig.expectQuiet(errors);
    }, timeout: const Timeout(Duration(minutes: 2)));

    testWidgets(
      "the video endpoint: while a stream is held, it is fetched through its "
      "plugin's interceptor, and once the plugin is gone no more",
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        addTearDown(printPart);
        final errors = rig.workerErrors.length;
        final site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => site.close(force: true));
        final signatures = <String?>[];
        site.listen((request) {
          signatures.add(request.headers.value('X-Sky-Signature'));
          request.response.write('a film');
          unawaited(request.response.close());
        });
        final film = 'http://127.0.0.1:${site.port}/signed/film.mp4';
        final links = await rig.provider
            .loadStreams(
              CloudStreamTokens.episode('$film#fetch'),
              scope: CallScope(),
            )
            .timeout(_callWait);
        rig.personCalled();
        final stream = links.streams.single;
        expect(stream.url, film);
        final handle = stream.interceptorHandle!;
        expect(signatures, [null], reason: "the plugin's own look at the film");
        signatures.clear();

        Future<CloudStreamVideoHold> hold(String figure) async {
          final watch = Stopwatch()..start();
          final held = await rig.runtime.holdVideo(handle, endpoint: true);
          figures[figure] = watch.elapsedMilliseconds;
          return held ?? fail('$figure: no hold within the 5 s of the runtime');
        }

        final holds = [await hold('holdMs'), await hold('holdAgainMs')];
        final [first, second] = [for (final held in holds) held.endpoint!];
        expect(second.port, first.port, reason: 'one endpoint for both');
        expect(second.token == first.token, isTrue);
        expect(
          await _fetched(holds.last.endpoint!, handle: handle, url: film),
          (200, 'a film'),
        );
        expect(signatures, ['signed'], reason: "the plugin's interceptor");

        if (Platform.isIOS) {
          expect(loseListener(holds.last.endpoint!.port), isTrue);
          holds.add(await hold('holdAfterLossMs'));
          expect(
            await _fetched(holds.last.endpoint!, handle: handle, url: film),
            (200, 'a film'),
            reason: 'the endpoint came back',
          );
        }

        for (final held in holds) {
          held.close();
        }
        await rig.runtime.unload(rig.plugin);
        expect(
          await _fetched(holds.last.endpoint!, handle: handle, url: film),
          (HttpStatus.gone, ''),
          reason: "the handle went with the plugin's code",
        );
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets(
      'finding a host: the engine asks the app with DoH on, and never with it '
      'off',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        final errors = rig.workerErrors.length;
        final before = rig.dns.asked;

        if (kSuiteDoh) {
          final links = await rig.provider
              .loadStreams(
                CloudStreamTokens.episode('http://skystream.invalid/#lookup'),
                scope: CallScope(),
              )
              .timeout(_callWait);
          final took = RegExp(r'median (\d+) us, worst (\d+) us')
              .firstMatch(links.streams.single.source)!;
          print('CS3_DNS_TRIP {"medianUs":${took[1]},"worstUs":${took[2]}}');
          expect(rig.dns.asked - before, 100);
        } else {
          await _failureOf(
            rig.provider.loadStreams(
              CloudStreamTokens.episode('http://no.skystream.invalid/#fetch'),
              scope: CallScope(),
            ),
          );
          expect(rig.dns.asked, 0);
        }
        rig
          ..personCalled()
          ..expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets(
      'critical memory pressure unloads the plugin in the engine, and the '
      'next call loads it again',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        final errors = rig.workerErrors.length;
        await rig.runtime.load(rig.plugin);
        expect(await rig.heldByEngine(), 1);

        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await _until(
          () async => await rig.heldByEngine() == 0,
          within: _callWait,
          what: 'the unload',
        );
        final loads = rig.loadsOf(rig.plugin).length;
        final found = await rig.provider.search('game', scope: CallScope());
        expect(found.items, hasLength(1));
        expect(
          rig.loadsOf(rig.plugin),
          hasLength(loads + 1),
          reason: 'the runtime had let it go, and loaded it again',
        );
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    testWidgets(
      '"oom" fails ExtensionOutOfMemory, writes a load row, and the engine '
      'unloads the plugin, which is refused until it is reloaded',
      (tester) async {
        final rig = rigOf();
        addTearDown(rig.reset);
        addTearDown(rig.forgetFailure);
        final errors = rig.workerErrors.length;
        await rig.runtime.load(rig.plugin);

        final failure = await _failureOf(
          rig.provider.search('oom', scope: CallScope()),
        );
        expect(
          failure,
          isA<ExtensionOutOfMemory>().having(
            (failure) => failure.limitMb,
            "the engine's heap limit",
            greaterThan(0),
          ),
        );
        final row = await rig.rowOf(rig.plugin);
        expect(row.kind, ExtensionFailureKinds.load);
        expect(row.appVersion, rig.appVersion);
        await _until(
          () async => await rig.heldByEngine() == 0,
          within: _callWait,
          what: 'the unload',
        );
        expect(
          await _failureOf(rig.provider.search('game', scope: CallScope())),
          isA<ExtensionOutOfMemory>(),
          reason: 'refused until it is reloaded',
        );
        expect(
          rig.workerErrors.skip(errors),
          isEmpty,
          reason: 'the engine lived on',
        );
        rig.expectQuiet(errors);
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    testWidgets('"oom-thread" answers, then its thread runs out of memory: the '
        "engine's event writes a row, refuses and unloads the plugin, and the "
        'app keeps running', (tester) async {
      final rig = rigOf();
      addTearDown(rig.reset);
      addTearDown(rig.forgetFailure);
      final errors = rig.workerErrors.length;
      await rig.runtime.load(rig.plugin);

      final found = await rig.provider.search('oom-thread', scope: CallScope());
      expect(found.items, isEmpty, reason: 'the call answers at once');
      // The call answered without an error: the row can only be the
      // engine's outOfMemory event's.
      final row = await rig.rowOf(
        rig.plugin,
        within: const Duration(minutes: 3),
      );
      expect(row.kind, ExtensionFailureKinds.load);
      expect(row.appVersion, rig.appVersion);
      expect(
        await _failureOf(rig.provider.search('game', scope: CallScope())),
        isA<ExtensionOutOfMemory>(),
        reason: 'refused until it is reloaded',
      );
      await _until(
        () async => await rig.heldByEngine() == 0,
        within: _callWait,
        what: 'the unload',
      );

      // The app keeps running, on the same engine.
      expect(
        rig.workerErrors.skip(errors),
        isEmpty,
        reason: 'the engine did not stop',
      );
      expect(await rig.runtime.memory(), isNotNull);
      await rig.runtime.reloadAfresh(rig.plugin);
      final again = await rig.provider.search('game', scope: CallScope());
      expect(again.items, hasLength(1), reason: 'reloaded, it answers');
      rig.expectQuiet(errors);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }, skip: _casesSkip);

  group("D2: the engine's idle memory", () {
    testWidgets(
      "the app's footprint from idle through the engine's hello, a load and "
      'a search, the unload and the gc, to 2 minutes after',
      (tester) async {
        final address = _requireAddress();
        final folder = await Directory.systemTemp.createTemp('cs3_d2_');
        addTearDown(() => _deleteFolder(folder));
        final file = File(p.join(folder.path, 'plugins', _pluginFile));
        await file.parent.create(recursive: true);
        final dio = createSkyDio(const SkyHttpConfig());
        try {
          await file.writeAsBytes(await _fetch(dio, address));
        } finally {
          dio.close(force: true);
        }

        final readings = <Map<String, Object?>>[];
        Future<void> step(int number, String name) async {
          final reading = <String, Object?>{
            'step': number,
            'name': name,
            'physFootprintMb': await _footprintMb(),
            'pid': pid,
          };
          readings.add(reading);
          print('CS3_D2_STEP ${jsonEncode(reading)}');
          // For a `footprint <pid>` from the Mac at the same moment.
          await Future<void>.delayed(_d2Pause);
        }

        await step(1, 'idle');

        final workerErrors = <Object>[];
        final client = await Cs3Client.start(
          dataDir: p.join(folder.path, 'engine'),
          onWorkerError: (error, stack) => workerErrors.add(error),
        );
        addTearDown(client.close);
        final hello = await client.request('hello', const {}).result;
        expect(hello, containsPair('plugins', 0), reason: 'no plugin loaded');
        await step(2, 'hello');

        await client.request('loadPlugin', {
          'path': file.path,
          'url': address,
        }).result;
        final found = await client.request('search', {
          'provider': _providerName,
          'query': 'game',
          'page': 1,
          'plugin': file.path,
        }).result;
        expect(found, isA<Map<String, dynamic>>());
        expect((found! as Map<String, dynamic>)['items'], hasLength(1));
        await step(3, 'load-search');

        await client.request('unloadPlugin', {'path': file.path}).result;
        await step(4, 'unload');

        final collected = await client.gc();
        expect(collected.maxMb, greaterThan(0));
        await step(5, 'gc');

        // Step 6 is read 2 minutes after step 5's reading.
        await Future<void>.delayed(_d2Idle - _d2Pause);
        await step(6, 'idle-2min');

        print('CS3_D2 ${jsonEncode({'steps': readings})}');
        expect(workerErrors, isEmpty, reason: "the engine's worker lived");
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }, skip: _d2Skip);
}

/// The fixture's file name, as the Mac serves it.
const _pluginFile = 'SkyStreamTest.cs3';

/// The plugin's provider the cases call.
const _providerName = 'SkyStream Test A';

/// The plugin's name, as its row gives it and the runtime registers it.
const _pluginName = 'SkyStream Test';

/// The titles of the page the `#verify` title opens, as the fixture server
/// answers its `verify.html`: python's 404 page, or the test site's own page
/// where the site is served.
const _servedTitles = {'Error response', 'Verify'};

/// How long a call the suite waits on may take.
const _callWait = Duration(seconds: 60);

/// How long a plugin's screen may take to open, show what the suite looks
/// for, or end.
const _screenWait = Duration(seconds: 30);

/// How long each idle-memory step waits after its line, and how long after
/// step 5's reading step 6 is read.
const _d2Pause = Duration(seconds: 20);
const _d2Idle = Duration(minutes: 2);

/// What the cases share: the app's providers over a temporary support folder,
/// the plugin and the witness registered with the runtime, and what the
/// runtime told.
final class _Rig {
  _Rig._(this.container, this.dns, this.appVersion, this.workerErrors);

  /// Makes the rig, and adds to [undo] what undoes each part, as it is made.
  static Future<_Rig> open(List<Future<void> Function()> undo) async {
    final address = _requireAddress();
    final facts = await readDeviceFacts();
    final support = await Directory.systemTemp.createTemp(
      'cloudstream_runtime_test_',
    );
    undo.add(() => _deleteFolder(support));

    // CloudStream's switch is read from the preferences, which start-up
    // opens: here an empty store in memory, never the app's own.
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final prefs = await Preferences.open();

    final workerErrors = <String>[];
    final dns = SuiteDohResolver();
    undo.add(dns.close);
    final container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(facts),
        appSupportDirectoryProvider.overrideWithValue(support),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        workerErrorReporterProvider.overrideWithValue(
          (worker, error, stack) => workerErrors.add(worker),
        ),
        dohResolverProvider.overrideWithValue(dns),
        preferencesProvider.overrideWithValue(prefs),
        clearanceHookProvider.overrideWithValue(const NoClearanceHook()),
      ],
    );
    undo.add(() async {
      final closes = container.read(databaseClosesProvider);
      // The runtime closes first, so its engine stops and lets go of its
      // files before the folder goes.
      if (container.read(cloudStreamRuntimeProvider.exists)) {
        await container.read(cloudStreamRuntimeProvider).close();
      }
      container.dispose();
      await closes.settle(const Duration(seconds: 10));
    });

    // The version first, as start-up reads it: a runtime built before it is
    // built again once it is known.
    final appVersion = await container.read(keptAppVersionProvider.future);
    final rig = _Rig._(container, dns, appVersion, workerErrors);

    // The plugin and the witness, in CloudStream's folder, each with a row.
    final bytes = await _fetch(container.read(skyDioProvider), address);
    final root = container.read(cloudStreamRootProvider).path;
    final store = rig.store;
    for (final (id, name, file, url) in [
      (rig.plugin, _pluginName, _pluginFile, address),
      (rig.witness, 'SkyStream Test witness', _witnessFile, null),
    ]) {
      final relative = p.join('plugins', _slug, file);
      final written = File(p.join(root, relative));
      await written.parent.create(recursive: true);
      await written.writeAsBytes(bytes);
      await store.setInstalled(
        id,
        version: '1',
        name: name,
        detailsJson: jsonEncode({
          'info': {
            'name': name,
            'internalName': 'SkyStreamTest',
            'version': 1,
            'url': ?url,
          },
          'file': relative,
          'providers': [
            for (final provider in ['SkyStream Test A', 'SkyStream Test B'])
              {
                'name': provider,
                'mainUrl': 'https://skystream.invalid',
                'types': ['Movie'],
                'hasMainPage': true,
                'sections': ['Featured'],
              },
          ],
          'extractors': 0,
        }),
      );
      undo.add(() => store.remove(id));
    }

    // What the runtime tells, heard before anything is registered, as the
    // join hears it.
    final runtime = rig.runtime;
    final heard = [
      runtime.loads.listen(rig.loads.add),
      runtime.waitingScreens.listen(rig.screens.add),
      runtime.notices.listen(rig.notices.add),
    ];
    undo.add(() async {
      for (final subscription in heard) {
        await subscription.cancel();
      }
    });

    // Registered as start-up's join registers the installed plugins: the
    // rows and their details in one query, read off the UI isolate.
    final rows = await store.installedWithDetails(ExtensionSystem.cloudstream);
    final sources = await CloudStreamPluginSource.readAll(
      rows,
      cloudStreamRoot: root,
    );
    expect(
      sources.map((source) => source.id),
      unorderedEquals([rig.plugin, rig.witness]),
      reason: 'both rows read',
    );
    for (final source in sources) {
      runtime.register(source);
    }
    return rig;
  }

  final ProviderContainer container;

  /// The app's resolver: it counts the hosts the engine asks for.
  final SuiteDohResolver dns;

  /// The app's version, as the failure rows keep it.
  final String appVersion;

  /// The worker of each report the app's reporter heard.
  final List<String> workerErrors;

  /// The plugin, and the witness.
  final plugin = const ExtensionId(
    ExtensionSystem.cloudstream,
    '$_slug/SkyStreamTest',
  );
  final witness = const ExtensionId(
    ExtensionSystem.cloudstream,
    '$_slug/SkyStreamTestWitness',
  );

  /// Every successful load, with its plugin.
  final loads = <(ExtensionId, CloudStreamLoad)>[];

  /// Every screen the engine opened by itself, in order.
  final screens = <CloudStreamUiSession>[];

  /// Every notice, in order.
  final notices = <CloudStreamNotice>[];

  /// When the last call a person waits on (details, links) ended.
  DateTime? _personCall;

  CloudStreamRuntime get runtime => container.read(cloudStreamRuntimeProvider);
  CloudStreamPages get pages => container.read(cloudStreamPagesProvider);
  ExtensionScheduler get scheduler =>
      container.read(extensionSchedulerProvider);
  ExtensionPluginStore get store =>
      container.read(extensionPluginStoreProvider);
  ExtensionFailureStore get failures =>
      container.read(extensionFailureStoreProvider);

  /// The plugin's provider the cases call.
  CloudStreamProvider get provider =>
      runtime.provider(CloudStreamProviderId.format(plugin, _providerName))!;

  /// The loads of [id] so far.
  List<CloudStreamLoad> loadsOf(ExtensionId id) => [
    for (final (loaded, load) in loads)
      if (loaded == id) load,
  ];

  /// How many plugins the runtime's engine holds, the witness aside: the
  /// plugin count of a `hello` asked through the witness, which is loaded for
  /// it and unloaded after.
  Future<int> heldByEngine() async {
    try {
      final hello = await runtime.call(
        witness,
        'hello',
        const {},
        scope: CallScope(),
        priority: CallPriority.onScreen,
        engineBound: const Duration(seconds: 30),
      );
      if (hello case {'plugins': final num plugins}) return plugins.toInt() - 1;
      fail("the engine's hello carried no plugin count: $hello");
    } finally {
      await runtime.unload(witness);
    }
  }

  /// The [n]th screen the engine opened by itself, once it has.
  Future<CloudStreamUiSession> nextScreen(int n) async {
    await _until(
      () async => screens.length > n,
      within: _screenWait,
      what: "the plugin's screen",
    );
    return screens[n];
  }

  /// [id]'s failure row, once it is written.
  Future<ExtensionFailureRecord> rowOf(
    ExtensionId id, {
    Duration within = _callWait,
  }) async {
    ExtensionFailureRecord? row;
    await _until(
      () async {
        final rows = await failures.list(system: ExtensionSystem.cloudstream);
        row = rows.where((record) => record.id == id).firstOrNull;
        return row != null;
      },
      within: within,
      what: "the plugin's failure row",
    );
    return row!;
  }

  /// A call a person waits on has ended.
  void personCalled() => _personCall = DateTime.now();

  /// Once the engine's 5 s after the last call a person waits on have passed,
  /// with a margin: until then a window the plugin shows opens a screen.
  Future<void> awayFromPersonCalls() async {
    final last = _personCall;
    if (last == null) return;
    final left = const Duration(seconds: 6) - DateTime.now().difference(last);
    if (left > Duration.zero) await Future<void>.delayed(left);
  }

  /// No worker died since [errors] reports, and no screen is open.
  void expectQuiet(int errors) {
    expect(workerErrors.skip(errors), isEmpty, reason: 'no worker died');
    expect(
      screens.where((session) => !session.closed),
      isEmpty,
      reason: 'every screen ended',
    );
  }

  /// The plugin reloaded, so a failure it is remembered by goes, and unloaded
  /// again; the rows of both plugins removed.
  Future<void> forgetFailure() async {
    try {
      await runtime.reloadAfresh(plugin);
    } on ExtensionFailure {
      // It fails to load again: the next case says so.
    }
    await runtime.unload(plugin);
    await failures.clear(plugin);
    await failures.clear(witness);
  }

  /// What a case leaves goes: its open screens are force-closed, both plugins
  /// unloaded, and their failure rows removed.
  Future<void> reset() async {
    for (final session in [...screens]) {
      if (!session.closed) {
        await session.close(force: true);
        await session.done.timeout(_screenWait, onTimeout: () {});
      }
    }
    await runtime.unload(plugin);
    await runtime.unload(witness);
    await failures.clear(plugin);
    await failures.clear(witness);
  }
}

/// The repository slug of both rows.
const _slug = 'skystream-test';

/// The witness's file name.
const _witnessFile = 'SkyStreamTestWitness.cs3';

/// The fixture's address, or a failure that says how to give it.
String _requireAddress() {
  if (_address.isEmpty) {
    fail(
      'CS3_TEST_EXTENSION is not set: serve '
      'packages/cs3_engine/engine/test-fixtures on a free port and pass its address',
    );
  }
  return _address;
}

/// The fixture's bytes, fetched from [address] with [dio].
Future<List<int>> _fetch(Dio dio, String address) async {
  final response = await dio.get<List<int>>(
    address,
    options: Options(responseType: ResponseType.bytes),
  );
  final bytes = response.data;
  if (bytes == null || bytes.isEmpty) fail('$address served no plugin');
  return bytes;
}

/// What the engine's [endpoint] answers for [url], fetched with [handle]'s
/// interceptor: its status and its body.
Future<(int, String)> _fetched(
  CloudStreamVideoEndpoint endpoint, {
  required String handle,
  required String url,
}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      Uri.http('127.0.0.1:${endpoint.port}', '/v1/fetch', {
        'handle': handle,
        'url': url,
      }),
    );
    request.headers.set('X-Sky-Token', endpoint.token);
    final response = await request.close();
    return (response.statusCode, await utf8.decodeStream(response));
  } finally {
    client.close(force: true);
  }
}

/// Deletes [folder], or leaves it for the system's own sweep of its temporary
/// folder.
Future<void> _deleteFolder(Directory folder) async {
  try {
    await folder.delete(recursive: true);
  } on FileSystemException {
    // Left for the system's sweep.
  }
}

/// The app's footprint in MB as the runners' memory channel reads it
/// (`physFootprintMb`, iOS's alone), or null.
Future<int?> _footprintMb() async {
  try {
    final reading = await const MethodChannel(
      'dev.akash.skystream/device_memory',
    ).invokeMethod<Object?>('read');
    if (reading case {'physFootprintMb': final num mb}) return mb.round();
    return null;
  } on MissingPluginException {
    // Linux's runner has no memory channel.
    return null;
  } on PlatformException {
    return null;
  }
}

/// [memory] as the line gives it: `{maxMb, usedMb}`, or null.
Map<String, int>? _heap(Cs3Memory? memory) =>
    memory == null ? null : {'maxMb': memory.maxMb, 'usedMb': memory.usedMb};

/// What [work] failed with.
Future<Object> _failureOf(Future<Object?> work) async {
  try {
    await work;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// Waits until [done] says so, looking every [every], for [within] at most.
Future<void> _until(
  Future<bool> Function() done, {
  required Duration within,
  required String what,
  Duration every = const Duration(milliseconds: 100),
}) async {
  final watch = Stopwatch()..start();
  while (!await done()) {
    if (watch.elapsed > within) {
      fail('$what did not come within ${within.inSeconds} s');
    }
    await Future<void>.delayed(every);
  }
}

/// The first node of [session]'s windows that [test] picks, once one shows.
Future<CloudStreamUiNode> _nodeIn(
  CloudStreamUiSession session,
  bool Function(CloudStreamUiNode node) test,
  String what,
) async {
  CloudStreamUiNode? found;
  await _until(
    () async {
      found = uiNodesOf(session).where(test).firstOrNull;
      return found != null || session.closed;
    },
    within: _screenWait,
    what: what,
  );
  return found ??
      fail('$what: the screen ended (${session.closedReason}) first');
}
