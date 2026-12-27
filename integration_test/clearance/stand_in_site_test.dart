/// Which address the app opens for a site's bot check, and which one it keeps,
/// with real web pages and a site of the suite's own.
///
/// The address where a check was met can hold a person's key, and the store of
/// the clearances is a file in clear. So a check is opened at its whole
/// address, and filed with less of it: a page load without its query, and
/// anything else as the root of its host. Verify opens the whole address as
/// long as the app runs, and what the file has after a restart.
///
/// **The site** is an HTTP server in this test, at the device's own address:
/// the app tries no check at a loopback one. On a Mac it is at a name that
/// leads to loopback, `stand-in.localhost`: macOS closes every connection to an
/// address of the local network, the Mac's own too, until a person has allowed
/// them. Its root and every other page answer 200. The addresses that the rows ask for, each with a made-up key,
/// answer with a check, as Cloudflare's does, until the browser has the site's
/// cookie. The check page asks the site twice a second whether it may pass, and
/// the suite says when. Each page tells the site that it was opened, which only
/// a browser does.
///
/// **It takes two runs of one built app**, as a test can't start its own
/// process again. Part one leaves a small file beside the clearances, and the
/// next run finds it, takes it away and is part two. Part one leaves it only
/// when its last row went well. A run that begins as the wrong part puts that
/// right: run it once more.
///
/// Part one:
/// 1. A file as v2.9.0 wrote it is there before the clearances are read.
/// 2. A Nuvio scraper's fetch, a CloudStream extension's request, a download
///    and the app's own page load each meet a check. The hidden try fails, the
///    entry waits for a person, Verify opens the check in the app's own sheet,
///    the site lets it pass, and the same request gets the content.
/// 3. The same for a scraper's fetch for JSON. The site shows a browser no check
///    at its root, where the app looks first, so it opens the address too. The
///    root stays what is filed.
/// 4. One more page load meets a check, which nobody passes.
///
/// Part two:
/// 1. The file is as part one left it, and Verify opens the page without its
///    query. The site shows no check there. What the app makes of that is
///    said, and not judged.
/// 2. The app's own request for JSON: the app opens the root, which shows no
///    check, so it isn't solved. The app has always been so. It comes last, as
///    the app then leaves the site alone for ten minutes.
///
/// It prints one `STAND-IN {json}` line for each row. No line and no failure
/// has a key: a query reads `?(query)`, and a key in a path `(key)`.
///
/// **It clears every clearance the app has saved**, so it refuses the released
/// app.
///
/// Serve SkyStream's own test extension first, from the Mac:
///
/// ```
/// python3 -m http.server 8765 --bind 127.0.0.1 \
///   --directory packages/cs3_engine/engine/test-fixtures
/// ```
///
/// Android, twice. The app has to stay installed in between, or its file goes:
///
/// ```
/// flutter test integration_test/clearance/stand_in_site_test.dart \
///   -d DEVICE --no-uninstall \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=STAND_IN_E2E=true \
///   --dart-define=CS3_TEST_EXTENSION=http://10.0.2.2:8765/SkyStreamTest.cs3
/// ```
///
/// macOS, twice:
///
/// ```
/// flutter test integration_test/clearance/stand_in_site_test.dart \
///   -d macos --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=STAND_IN_E2E=true \
///   --dart-define=CS3_TEST_EXTENSION=http://127.0.0.1:8765/SkyStreamTest.cs3
/// ```
///
/// `--dart-define=STAND_IN_HOST=` takes another address of the device, and
/// `--dart-define=STAND_IN_PORT=` another port than 18977. Part two uses the
/// address of part one, whatever its own defines say.
// The printed lines are the test's report.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart'
    show ChallengeBrowser, ChallengeBrowserView;
import 'package:dio/dio.dart' show Dio, Options, ResponseType;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show FormFactorScope;
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart'
    show
        AppChannel,
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        SafeStartDecision;
import 'package:sky_data/sky_data.dart' show ExtensionIds, Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CloudStreamPluginSource,
        CloudStreamProvider,
        CloudStreamProviderId,
        CloudStreamTokens,
        NuvioManifest,
        NuvioRepository,
        NuvioStreamRequest;
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:skystream/app/extensions/check_sheet_mount.dart'
    show CheckSheetMount;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        databaseClosesProvider,
        extensionPluginStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider, readDeviceFacts;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/downloads/download_link.dart' show SavedLink;
import 'package:skystream/common/downloads/download_sites.dart'
    show DownloadSites;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRootProvider, cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsStoreProvider, skyDioProvider;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart'
    show ClearanceSolver, SolveResult;
import 'package:skystream/core/network/clearance/clearance_store.dart'
    show ClearanceStore;
import 'package:skystream/core/network/clearance/site_checks.dart'
    show CheckState;
import 'package:skystream/core/network/dio_client_provider.dart'
    show dioClientProvider;

import '../cloudstream/support.dart' show whilePumping;
import '../support/bare_container.dart' show DefaultDohSettings;
import '../support/device_steps.dart' show keepAwake, pumpUntil;

const _e2e = bool.fromEnvironment('STAND_IN_E2E');
const _hostDefine = String.fromEnvironment('STAND_IN_HOST');
const _port = int.fromEnvironment('STAND_IN_PORT', defaultValue: 18977);
const _extensionAddress = String.fromEnvironment('CS3_TEST_EXTENSION');

/// The made-up keys. Part two looks for part one's too, so they stay the same.
const _oldKey = 'oldkey41c7';
const _scraperKey = 'scraperkey52d8';
const _extensionKey = 'extensionkey63e9';
const _downloadKey = 'downloadkey74fa';
const _pathKey = 'pathkey85ab';
const _pageKey = 'pagekey96bc';
const _interfaceKey = 'interfacekey29ef';
const _leftKey = 'leftkey07cd';
const _listKey = 'listkey18de';
const _keys = [
  _oldKey,
  _scraperKey,
  _extensionKey,
  _downloadKey,
  _pathKey,
  _pageKey,
  _interfaceKey,
  _leftKey,
  _listKey,
];

/// The page whose check part one leaves to part two.
const _leftPage = '/left/page';

/// How long a request may take: the hidden try takes about 28 s of it, and the
/// CloudStream engine starts at its first.
const _askLimit = Duration(minutes: 2);

/// How long anything else may take.
const _stepLimit = Duration(seconds: 45);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    "a site's check is opened at its whole address, and filed without the key",
    skip: !_e2e,
    (tester) async {
      expect(
        (await PackageInfo.fromPlatform()).packageName ==
            AppChannel.production.applicationId,
        isFalse,
        reason: 'the suite clears the saved clearances: never the released app',
      );
      keepAwake();
      final folder = Directory(
        p.join((await getApplicationSupportDirectory()).path, 'clearance'),
      );
      await folder.create(recursive: true);
      final left = File(p.join(folder.path, 'stand_in_site.txt'));
      final isPartTwo = await left.exists();
      final base = isPartTwo
          ? Uri.parse(await left.readAsString())
          : Uri(scheme: 'http', host: await _ownHost(), port: _port);
      if (isPartTwo) await left.delete();

      final site = await _StandInSite.open(base);
      final suite = _Suite(
        tester,
        site,
        File(p.join(folder.path, 'clearances.json')),
      );
      print(
        'STAND-IN ${jsonEncode({'part': isPartTwo ? 2 : 1, 'system': Platform.operatingSystem, 'site': site.base})}',
      );
      try {
        if (isPartTwo) {
          await suite.partTwo();
        } else if (await suite.partOne()) {
          await left.writeAsString(site.base, flush: true);
        }
      } finally {
        await suite.close();
        await site.close();
      }
      expect(suite.failures.isEmpty, isTrue, reason: suite.failures.join('\n'));
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

/// The end of the names that lead to loopback, which macOS answers itself.
const _loopbackNames = '.localhost';

/// The host named, or the device's own first IPv4 address that is not loopback.
/// On a Mac a name for loopback, as the app may not connect to the other ones.
Future<String> _ownHost() async {
  if (_hostDefine.isNotEmpty) return _hostDefine;
  if (Platform.isMacOS) return 'stand-in$_loopbackNames';
  for (final one in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  )) {
    for (final address in one.addresses) {
      if (!address.isLoopback) return address.address;
    }
  }
  throw TestFailure('the device has no IPv4 address but loopback');
}

String _yesNo(bool holds) => holds ? 'yes' : 'no';

/// [address] as the report may show it: without its host, its query and the key
/// in its path.
String _shown(String address) {
  final uri = Uri.parse(address);
  final path = [
    for (final part in uri.pathSegments) _keys.contains(part) ? '(key)' : part,
  ].join('/');
  return '/$path${uri.hasQuery ? '?(query)' : ''}';
}

/// One line of the report. [judge] says what has to hold; what is only told goes
/// straight into [said].
final class _Row {
  _Row(this.name) : said = {'row': name};

  final String name;
  final Map<String, Object?> said;
  final failures = <String>[];

  void judge(String what, {required bool holds}) {
    said[what] = _yesNo(holds);
    if (!holds) failures.add('$name: $what: no');
  }
}

/// The app's real clearance, its check sheet and the ways to ask, over [site].
final class _Suite {
  _Suite(this.tester, this.site, this.file);

  final WidgetTester tester;
  final _StandInSite site;

  /// The clearance store's file.
  final File file;

  /// What didn't hold, of every row.
  final failures = <String>[];

  final _navigator = GlobalKey<NavigatorState>();

  /// Whether the person has the app before them. Not while a request is held by
  /// its check, or the sheet would open by itself; Verify needs it.
  final _seen = ValueNotifier(false);

  ProviderContainer? _container;
  Directory? _support;
  CloudStreamProvider? _extension;

  ClearanceStore get store => Clearance.instance.store;
  ClearanceSolver get solver => Clearance.instance.solver;
  CheckState? get _state => Clearance.instance.checks[site.host]?.state;

  /// Whether its last row went well, so that part two can go on from it.
  Future<bool> partOne() async {
    const oldPage = '/old/page?key=$_oldKey';
    site.checked.add(oldPage);
    await _writeOldFile(oldPage);
    await _start();
    await _row('a v2.9.0 file', (row) async {
      row.judge(
        'the clearance is still there',
        holds: store.isFresh(site.host),
      );
      await _judgeFile(row, 'once it was read', '/', flush: false);
      final mark = site.mark;
      row
        ..judge(
          'a request gets the content',
          holds: await _ask(() => _askApp('${site.base}$oldPage')),
        )
        ..judge('and no page is opened', holds: site.openedSince(mark).isEmpty);
    });
    await _asker(
      'a scraper',
      asked: '/scraper/find?api_key=$_scraperKey',
      filed: '/scraper/find',
      ask: _askScraper,
    );
    await _asker(
      'an extension',
      asked: '/extension/watch?token=$_extensionKey',
      filed: '/extension/watch',
      ask: _askExtension,
    );
    await _asker(
      'a download',
      asked: '/files/$_pathKey/film.mkv?sig=$_downloadKey',
      filed: '/',
      ask: _askDownload,
    );
    await _asker(
      "the app's page load",
      asked: '/page/title?key=$_pageKey',
      filed: '/page/title',
      ask: _askApp,
    );
    await _asker(
      "a scraper's request for JSON",
      asked: '/interface/find?api_key=$_interfaceKey',
      filed: '/',
      isRootFirst: true,
      ask: (address) => _askScraper(address, accept: 'application/json'),
    );
    return _row('left for the restart', (row) async {
      await _cleanStart();
      await _hiddenTry(
        row,
        asked: '$_leftPage?key=$_leftKey',
        filed: _leftPage,
        ask: _askApp,
      );
    });
  }

  Future<void> partTwo() async {
    await _row('after the restart', (row) async {
      await _judgeFile(row, 'as it was left', _leftPage, flush: false);
      await _start();
      row.said['the entry waits for a person'] = _yesNo(
        store[site.host]?.needsPerson ?? false,
      );
      final mark = site.mark;
      _seen.value = true;
      final verifying = solver.verify(site.host);
      await pumpUntil(
        tester,
        () => site.openedSince(mark).isNotEmpty,
        reason: "Verify's page after the restart",
        timeout: _stepLimit,
      );
      _judgeOpened(row, 'Verify', mark, '${site.base}$_leftPage');
      try {
        final outcome = await _limited('the sheet to end', verifying);
        row.said['Verify said'] = outcome.result.name;
      } on TestFailure {
        row.said['Verify said'] = 'nothing: the sheet stayed open';
      }
      row.said['a clearance is held'] = _yesNo(store.isFresh(site.host));
    });
    await _row("the app's request for JSON", (row) async {
      await _cleanStart();
      const list = '/api/list?key=$_listKey';
      site.checked.add(list);
      final mark = site.mark;
      row.said['it got the content'] = _yesNo(
        await _ask(
          () => _askApp('${site.base}$list', accept: 'application/json'),
        ),
      );
      _judgeOpened(row, 'the hidden try', mark, '${site.base}/');
      row.said['the check ended as'] = _state?.name;
      row.said['the site is browser-only now'] = _yesNo(
        store[site.host]?.browserOnly ?? false,
      );
      await _judgeFile(row, 'after it', '/');
      // The app's own store is left empty.
      await _cleanStart();
      await _limited('the file to be written', store.flush());
    });
  }

  /// Takes everything down, whatever [_start] got to.
  Future<void> close() async {
    _closeSheet();
    if (Clearance.instance.isReady) {
      await _limited("the solver's pages to close", solver.dispose());
    }
    Clearance.instance.showChecksWith(null);
    final container = _container;
    if (container != null) {
      await _limited('the runtimes to close', _closeContainer(container));
    }
    try {
      await _support?.delete(recursive: true);
    } on FileSystemException {
      // Left for the system's own sweep of its temporary folder.
    }
  }

  // -- The rows ---------------------------------------------------------------

  /// Runs [body], prints its line and keeps what didn't hold: whether all of it
  /// did. An error is told by its type alone, as its text can hold an address.
  Future<bool> _row(String name, Future<void> Function(_Row row) body) async {
    final row = _Row(name);
    try {
      await body(row);
    } on TestFailure catch (failure) {
      row.failures.add('$name: ${failure.message}');
    } on Object catch (error) {
      row.failures.add('$name: it ended with ${error.runtimeType}');
    }
    row.said['ok'] = _yesNo(row.failures.isEmpty);
    print('STAND-IN ${jsonEncode(row.said)}');
    failures.addAll(row.failures);
    return row.failures.isEmpty;
  }

  /// One asker, from a clean start to the content: [asked] is what it asks for,
  /// and [filed] what the store may keep of that. [isRootFirst] is for what is no
  /// page load: the app looks at the root before it.
  Future<void> _asker(
    String name, {
    required String asked,
    required String filed,
    bool isRootFirst = false,
    required Future<bool> Function(String address) ask,
  }) => _row(name, (row) async {
    await _cleanStart();
    await _hiddenTry(
      row,
      asked: asked,
      filed: filed,
      isRootFirst: isRootFirst,
      ask: ask,
    );
    await _giveUpWarmPage();

    final address = '${site.base}$asked';
    var mark = site.mark;
    _seen.value = true;
    final verifying = solver.verify(site.host);
    // Not before the sheet shows the page: the solver has looked at the
    // browser's cookies by then, and tells the new one from those.
    await pumpUntil(
      tester,
      () =>
          site.openedSince(mark).isNotEmpty &&
          find.byType(ChallengeBrowserView).evaluate().isNotEmpty,
      reason: "Verify's page in the check sheet",
      timeout: _stepLimit,
    );
    _judgeOpened(row, 'Verify', mark, address);
    site.mayPass = true;
    final outcome = await _limited('the sheet to end', verifying);
    row.judge(
      'it cleared once the site let it pass',
      holds: outcome.result == SolveResult.cleared && store.isFresh(site.host),
    );

    mark = site.mark;
    row
      ..judge(
        'the same request got the content',
        holds: await _ask(() => ask(address)),
      )
      ..judge(
        'and no page was opened for it',
        holds: site.openedSince(mark).isEmpty,
      );
    await _judgeFile(row, 'after Verify', filed);
  });

  /// [ask] meets the check at [asked], and the hidden try can't pass it.
  Future<void> _hiddenTry(
    _Row row, {
    required String asked,
    required String filed,
    bool isRootFirst = false,
    required Future<bool> Function(String address) ask,
  }) async {
    final address = '${site.base}$asked';
    site.checked.add(asked);
    final mark = site.mark;
    row.judge(
      'the check held the request',
      holds: !await _ask(() => ask(address), row: row),
    );
    // A request may have a time limit of its own, shorter than the try's.
    await pumpUntil(
      tester,
      () => _state != CheckState.checking,
      reason: 'the hidden try to end',
      timeout: _stepLimit,
    );
    _judgeOpened(
      row,
      'the hidden try',
      mark,
      address,
      first: isRootFirst ? '${site.base}/' : null,
    );
    row.judge(
      'the entry waits for a person',
      holds:
          (store[site.host]?.needsPerson ?? false) &&
          _state == CheckState.needsYou,
    );
    if (_state != CheckState.needsYou) {
      row.said['the check ended as'] = _state?.name ?? 'never met';
    }
    await _judgeFile(row, 'after the hidden try', filed);
  }

  /// Every page that a browser opened since [mark] was at [address], and there
  /// was one. [first] is what had to be opened before it, if anything.
  void _judgeOpened(
    _Row row,
    String who,
    int mark,
    String address, {
    String? first,
  }) {
    final opened = site.openedSince(mark);
    final there = opened.skipWhile((one) => one == first);
    row.said['$who opened'] = [for (final one in opened) _shown(one)];
    row.judge(
      '$who opened the expected address',
      holds:
          there.isNotEmpty &&
          there.every((one) => one == address) &&
          (first == null || opened.first == first),
    );
  }

  /// What the store's file has: the site's check at [filed], and no key
  /// anywhere. [flush] has the store write first what it has now.
  Future<void> _judgeFile(
    _Row row,
    String when,
    String filed, {
    bool flush = true,
  }) async {
    if (flush) await _limited('the file to be written', store.flush());
    final text = await file.readAsString();
    final kept = _filedIn(text);
    row
      ..said['$when, the file has'] = kept == null ? 'none' : _shown(kept)
      ..judge(
        '$when, that is the expected address',
        holds: kept == '${site.base}$filed',
      )
      ..judge('$when, the file has no key', holds: !_keys.any(text.contains));
  }

  /// The check address of the site in [text], the store's file.
  String? _filedIn(String text) {
    final json = jsonDecode(text) as Map<String, Object?>;
    for (final entry in json['sites']! as List<Object?>) {
      if (entry
          case {'site': final String name, 'checkUrl': final String address}
          when name == site.host) {
        return address;
      }
    }
    return null;
  }

  // -- The steps --------------------------------------------------------------

  /// [work]'s value, with frames pumped meanwhile.
  Future<T> _limited<T>(
    String what,
    Future<T> work, [
    Duration limit = _stepLimit,
  ]) => whilePumping(
    tester,
    work.timeout(
      limit,
      onTimeout: () => throw TestFailure(
        'Timed out after ${limit.inSeconds} s waiting for $what',
      ),
    ),
  );

  /// Whether [ask] got the content. One that fails got none: an extension's
  /// call may end so when its site's check holds. [row] tells how.
  Future<bool> _ask(Future<bool> Function() ask, {_Row? row}) async {
    try {
      return await _limited('the answer to a request', ask(), _askLimit);
    } on TestFailure {
      rethrow;
    } on Object catch (error) {
      row?.said['the request ended with'] = '${error.runtimeType}';
      return false;
    }
  }

  /// Nothing known of the site: no clearance, no cookie, and its check shut.
  Future<void> _cleanStart() async {
    _closeSheet();
    await pumpUntil(
      tester,
      () => find.byType(ChallengeBrowserView).evaluate().isEmpty,
      reason: 'the last check sheet to go',
    );
    _seen.value = false;
    site.shut();
    store.clear();
    await _limited("the browser's cookies to go", () async {
      final browser = await ChallengeBrowser.create();
      try {
        await browser.deleteCookies('${site.base}/');
      } finally {
        await browser.dispose();
      }
    }());
  }

  void _closeSheet() =>
      _navigator.currentState?.popUntil((route) => route.isFirst);

  /// Makes the solver close the page that the hidden try left open for Verify,
  /// as it does when it runs out of pages: Verify has to open the address again.
  Future<void> _giveUpWarmPage() async {
    final parallel = solver.parallel;
    solver.parallel = 1;
    try {
      await _limited('the hidden page to be given up', () async {
        await (await solver.borrowPage()).dispose();
      }());
    } finally {
      solver.parallel = parallel;
    }
  }

  /// The file as v2.9.0 wrote it: version 1, the check's whole [address], and a
  /// clearance that holds.
  Future<void> _writeOldFile(String address) => file.writeAsString(
    jsonEncode({
      'version': 1,
      'sites': [
        {
          'site': site.host,
          'cookies': [
            {'n': 'cf_clearance', 'v': site.pass, 'd': site.host, 'h': true},
          ],
          'agent': 'StandIn/1.0',
          'solvedAt': DateTime.now().millisecondsSinceEpoch,
          'checkUrl': '${site.base}$address',
        },
      ],
      'checkedMoves': <String, Object?>{},
      'quietSites': <Object?>[],
    }),
    flush: true,
  );

  /// Puts a window on screen, reads the clearances and gives them the app's
  /// check sheet, then builds the app's providers. In this order: the first
  /// request of the app's client would read the clearances too.
  Future<void> _start() async {
    final facts = await readDeviceFacts();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: _navigator,
        builder: (context, child) => FormFactorScope(
          isTv: facts.isTv,
          isDesktopOs: facts.isDesktopOs,
          child: child!,
        ),
        home: const Center(child: Text('Stand-in site')),
      ),
    );
    final mount = CheckSheetMount(
      context: () => _navigator.currentContext,
      foreground: _seen,
      film: () => null,
      smallWindow: ValueNotifier(false),
    );
    Clearance.instance.showChecksWith(mount.show, appSeen: mount.appSeen);
    await _limited('the clearances to be read', Clearance.instance.init());
    if (!Clearance.instance.isReady) {
      throw TestFailure('the clearances could not be set up');
    }
    if (solver.engineOutdated) {
      throw TestFailure('System WebView is too old: the app tries no check');
    }
    await _openContainer(facts);
  }

  // -- The askers -------------------------------------------------------------

  /// The app's own request, through its shared client: a page load, unless it
  /// asks for JSON.
  Future<bool> _askApp(String address, {String? accept}) =>
      _gets(_container!.read(dioClientProvider), address, {'Accept': ?accept});

  static Future<bool> _gets(
    Dio client,
    String address,
    Map<String, String> headers,
  ) async {
    final answer = await client.get<String>(
      address,
      options: Options(
        responseType: ResponseType.plain,
        headers: headers,
        validateStatus: (_) => true,
      ),
    );
    return answer.statusCode == HttpStatus.ok &&
        answer.data!.contains(_StandInSite.content);
  }

  /// A download: asked with what the sites' checks have given the app, then
  /// [DownloadSites.solve] at a check, and asked once more. Its client knows no
  /// clearance, as the downloader's own.
  Future<bool> _askDownload(String address) async {
    const sites = DownloadSites();
    final uri = Uri.parse(address);
    final link = SavedLink(address: uri, site: sites.siteOf(uri));
    final client = createSkyDio(SkyHttpConfig.v2Compatible);
    try {
      if (await _gets(client, address, sites.headersFor(link))) return true;
      await sites.solve(uri);
      return await _gets(client, address, sites.headersFor(link));
    } finally {
      client.close(force: true);
    }
  }

  /// A Nuvio scraper that fetches [address], and gives a link when it answers
  /// 200. It names what it [accept]s, if anything.
  Future<bool> _askScraper(String address, {String? accept}) async {
    const id = 'stand-in';
    // The app keeps a scraper's code for as long as its version stays.
    final version = accept == null ? '1.0.0' : '1.0.1';
    final manifestUrl = '${site.base}/scrapers/manifest.json';
    site.scraper =
        '''
module.exports = {
  getStreams: async function () {
    var answer = await fetch('$address', {headers: ${jsonEncode({'Accept': ?accept})}});
    if (answer.status !== 200) return [];
    return [{ url: '${site.base}/film.mp4', name: 'Fetched' }];
  }
};
''';
    final runtime = _container!.read(nuvioRuntimeProvider)
      ..setRepositories([
        NuvioRepository(
          manifestUrl: manifestUrl,
          manifest: NuvioManifest.parse({
            'name': 'Stand-in',
            'version': '1.0.0',
            'scrapers': [
              {
                'id': id,
                'name': 'Stand-in',
                'version': version,
                'filename': p.url.basename(_StandInSite.scraperPath),
              },
            ],
          }, repositoryUrl: manifestUrl),
        ),
      ]);
    final progress = await runtime
        .streams(
          const NuvioStreamRequest(tmdbId: '1', mediaType: 'movie'),
          scope: CallScope(),
          only: {ExtensionIds.nuvio(manifestUrl, id)},
          fresh: true,
        )
        .toList();
    final last = progress.last;
    if (last.statuses.single.failure case final failure?) throw failure;
    return last.streams.isNotEmpty;
  }

  /// SkyStream's own test extension, whose links are asked for with
  /// `ADDRESS#fetch`: it asks [address] through CloudStream's client, and gives
  /// a link when that answers 200.
  Future<bool> _askExtension(String address) async {
    final provider = _extension ??= await _installExtension();
    final links = await provider.loadStreams(
      CloudStreamTokens.episode('$address#fetch'),
      scope: CallScope(),
    );
    return links.streams.isNotEmpty;
  }

  /// Puts the test extension where an install does, with its row, and registers
  /// it as start-up does.
  Future<CloudStreamProvider> _installExtension() async {
    if (_extensionAddress.isEmpty) {
      throw TestFailure('no --dart-define=CS3_TEST_EXTENSION=<its address>');
    }
    const plugin = ExtensionId(
      ExtensionSystem.cloudstream,
      'stand-in/SkyStreamTest',
    );
    const provider = 'SkyStream Test A';
    final container = _container!;
    final answer = await container
        .read(skyDioProvider)
        .get<List<int>>(
          _extensionAddress,
          options: Options(responseType: ResponseType.bytes),
        );
    final root = container.read(cloudStreamRootProvider).path;
    final relative = p.join('plugins', 'stand-in', 'SkyStreamTest.cs3');
    final written = File(p.join(root, relative));
    await written.parent.create(recursive: true);
    await written.writeAsBytes(answer.data!);
    final rows = container.read(extensionPluginStoreProvider);
    await rows.setInstalled(
      plugin,
      version: '1',
      name: 'SkyStream Test',
      detailsJson: jsonEncode({
        'info': {
          'name': 'SkyStream Test',
          'internalName': 'SkyStreamTest',
          'version': 1,
          'url': _extensionAddress,
        },
        'file': relative,
        'providers': [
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
    final runtime = container.read(cloudStreamRuntimeProvider);
    final sources = await CloudStreamPluginSource.readAll(
      await rows.installedWithDetails(ExtensionSystem.cloudstream),
      cloudStreamRoot: root,
    );
    runtime.register(sources.single);
    return runtime.provider(CloudStreamProviderId.format(plugin, provider))!;
  }

  // -- The app's providers ----------------------------------------------------

  /// The app's real providers over a temporary support folder, as the
  /// CloudStream runtime suite builds them
  /// (`integration_test/cloudstream/cloudstream_runtime_test.dart`), but with
  /// the app's own clearance hook.
  Future<void> _openContainer(DeviceFacts facts) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final preferences = await Preferences.open();
    final support = _support = await Directory.systemTemp.createTemp(
      'stand_in_site_test_',
    );
    final container = _container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(facts),
        appSupportDirectoryProvider.overrideWithValue(support),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        workerErrorReporterProvider.overrideWithValue(
          (worker, error, stack) =>
              failures.add('the worker $worker: ${error.runtimeType}'),
        ),
        dohSettingsStoreProvider.overrideWithValue(const DefaultDohSettings()),
        preferencesProvider.overrideWithValue(preferences),
      ],
    );
    // As start-up does: a runtime built before the version is known is built
    // again.
    await container.read(keptAppVersionProvider.future);
  }

  /// The runtimes and the pool close first, so that they let go of their files.
  static Future<void> _closeContainer(ProviderContainer container) async {
    final closes = container.read(databaseClosesProvider);
    if (container.read(cloudStreamRuntimeProvider.exists)) {
      await container.read(cloudStreamRuntimeProvider).close();
    }
    if (container.read(nuvioRuntimeProvider.exists)) {
      await container.read(nuvioRuntimeProvider).close();
    }
    if (container.read(jsPoolProvider.exists)) {
      await container.read(jsPoolProvider).close();
    }
    container.dispose();
    await closes.settle(const Duration(seconds: 10));
  }
}

/// The site: plain pages, and a check at the addresses in [checked].
final class _StandInSite {
  _StandInSite._(this._server, this.host, this.base) {
    _server.listen((request) => _answer(request).ignore());
  }

  /// The site at [base], whose host is an address of this device, or a name for
  /// its loopback one.
  static Future<_StandInSite> open(Uri base) async {
    try {
      final server = await HttpServer.bind(
        base.host.endsWith(_loopbackNames)
            ? InternetAddress.loopbackIPv4
            : base.host,
        base.port,
      );
      return _StandInSite._(server, base.host, base.origin);
    } on SocketException {
      throw TestFailure(
        'the site cannot be served at ${base.origin}: the port is taken, or '
        'the address is not this device\'s (any more)',
      );
    }
  }

  /// What a page past its check says.
  static const content = 'The content of the stand-in site';

  /// Where the scraper's code is.
  static const scraperPath = '/scrapers/stand_in.js';

  final HttpServer _server;
  final String host;

  /// Its scheme, host and port.
  final String base;

  /// The paths, each with its query, that show the check.
  final checked = <String>{};

  /// The scraper's code.
  String scraper = '';

  /// Whether a check page may pass now.
  bool mayPass = false;

  /// The value of the one cookie that gets past the check.
  String get pass => 'pass-$_round';
  int _round = 0;

  /// The address of every page answered, whoever asked.
  final _pages = <String>[];

  /// Which of [_pages] a browser opened: the page's script said so. A client
  /// that only reads the answer runs none.
  final _opened = <int>{};

  /// A place in time, for [openedSince].
  int get mark => _pages.length;

  /// The addresses that a browser opened after [mark], in order.
  List<String> openedSince(int mark) => [
    for (var i = mark; i < _pages.length; i++)
      if (_opened.contains(i)) _pages[i],
  ];

  /// Every check shut again, for the cookies given so far too.
  void shut() {
    mayPass = false;
    _round++;
  }

  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    switch (request.uri.path) {
      case '/_opened':
        _opened.add(int.parse(request.uri.queryParameters['page']!));
      case '/_may':
        if (mayPass) {
          response.cookies.add(Cookie('cf_clearance', pass)..path = '/');
        }
        response.write(_yesNo(mayPass));
      case '/favicon.ico':
        response.statusCode = HttpStatus.notFound;
      case scraperPath:
        response.headers.contentType = ContentType('text', 'javascript');
        response.write(scraper);
      default:
        _answerPage(request);
    }
    await response.close();
  }

  void _answerPage(HttpRequest request) {
    final response = request.response;
    final number = _pages.length;
    _pages.add('$base${request.uri}');
    final passed = request.cookies.any(
      (cookie) => cookie.name == 'cf_clearance' && cookie.value == pass,
    );
    final holds = checked.contains('${request.uri}') && !passed;
    if (holds) {
      response
        ..statusCode = HttpStatus.forbidden
        ..headers.set('cf-mitigated', 'challenge')
        ..headers.set(HttpHeaders.serverHeader, 'cloudflare');
    }
    response
      ..headers.contentType = ContentType.html
      ..write(
        '<!doctype html><html><head>'
        '<title>${holds ? 'Just a moment...' : 'Stand-in site'}</title>'
        '<script>fetch("/_opened?page=$number");${holds ? _check : ''}</script>'
        '</head><body><p>${holds ? 'One moment' : content}</p></body></html>',
      );
  }

  /// The check: it asks twice a second whether it may pass, and loads its
  /// address again once it has the cookie.
  static const _check = '''
window._cf_chl_opt = {};
var asking = setInterval(async function () {
  var answer = await (await fetch("/_may")).text();
  if (answer !== "yes") return;
  clearInterval(asking);
  location.reload();
}, 500);
''';
}
