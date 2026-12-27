// What runs after an install over one that is there (plan 6C-7): the catalog
// that writes it, the join that follows the rows and the runtime that runs the
// code, all three real, over an in-memory database and archives a test serves.
// The clock stands still, so that no time tells two installs apart.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory;
import 'dart:isolate' show TransferableTypedData;
import 'dart:typed_data' show Uint8List;

import 'package:archive/archive.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/app/extensions/skystream_join.dart';

import '../../support/no_stream_addresses.dart';

const _package = 'com.test.both';
const _id = ExtensionId(ExtensionSystem.skystream, _package);
final _at = DateTime.utc(2026, 12, 23, 12);

String _repository(String host) => 'https://$host/repo.json';

/// Serves archives, and nothing else.
final class _Files implements ExtensionHttp {
  final _bodies = <String, Uint8List>{};
  final asked = <String>[];

  void serve(String url, Uint8List body) => _bodies[url] = body;

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    asked.add('${request.url}');
    final body = _bodies['${request.url}'];
    final bytes = body ?? Uint8List(0);
    return ExtensionHttpResponse(
      statusCode: body == null ? 404 : 200,
      headers: const {
        'content-type': ['application/zip'],
      },
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes,
    );
  }
}

final class _NoClearance implements ClearanceAccess {
  const _NoClearance();

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => false;

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;
}

final class _Rig {
  _Rig() {
    addTearDown(() async {
      await _join.dispose();
      await runtime.close();
      await _pool.close();
      await _scheduler.close();
      await _db.close();
      root.deleteSync(recursive: true);
    });
  }

  final _db = AppDatabase.memory();
  final root = Directory.systemTemp.createTempSync('skystream_installs_');
  final http = _Files();
  final _scheduler = LaneScheduler(
    limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
  );
  late final data = ExtensionDataStore(_db);
  late final plugins = ExtensionPluginStore(_db);
  late final failures = ExtensionFailureStore(_db);
  late final repositories = ExtensionRepositoryStore(_db);

  late final _pool = JsPool(
    scheduler: _scheduler,
    limits: const RuntimeLimits(
      jsConcurrency: 1,
      cs3Concurrency: 1,
      jsHeapStartMb: 64,
      jsHeapSafeMaxMb: 256,
      botCheckPages: 1,
      imageMemoryCacheMb: 32,
    ),
    bridge: MainBridge(http: http, clearance: const _NoClearance(), data: data),
    failures: failures,
    reportError: (worker, error, stack) {},
  );
  late final runtime = SkyStreamRuntime(
    pool: _pool,
    data: data,
    addresses: NoStreamAddresses(),
    clearance: const _NoClearance(),
    failures: failures,
  );
  late final catalog = SkyStreamCatalog(
    fetcher: CatalogFetcher(
      http: http,
      scheduler: _scheduler,
      clearance: const _NoClearance(),
    ),
    shortcodes: CatalogShortcodes(http: http, scheduler: _scheduler),
    pluginRoot: () => root,
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => failures,
    data: () => data,
    writes: () => ExtensionCatalogStore(_db),
    githubProxy: () => false,
    log: (line, {bool warning = false}) {},
    clock: Clock.fixed(_at),
  );
  late final _join = SkyStreamJoin.attach(
    runtime,
    plugins: () => plugins,
    pluginRoot: () => root.path,
    failures: () => failures,
    settled: () => const Stream.empty(),
    log: (line, {bool warning = false}) {},
  );

  void attach() => _join;

  /// A repository at [host] that lists the extension at version 1, whose code
  /// is [script]. Every host's has the very same manifest.
  Future<void> offer(String host, String script, {int position = 0}) async {
    final file = 'https://$host/both.sky';
    http.serve(
      file,
      ZipEncoder().encodeBytes(
        Archive()
          ..add(
            ArchiveFile.string(
              'plugin.json',
              jsonEncode({
                'packageName': _package,
                'name': 'Both',
                'version': 1,
                'baseUrl': 'https://site.test',
              }),
            ),
          )
          ..add(ArchiveFile.string('plugin.js', script)),
      ),
    );
    await repositories.upsert(
      ExtensionRepository(
        system: _id.system,
        url: _repository(host),
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: _at,
        position: position,
      ),
    );
    await repositories.recordCheck(
      _id.system,
      _repository(host),
      at: _at,
      listingJson: jsonEncode({
        'manifest': {
          'name': host,
          'packageName': 'repo.$host',
          'pluginLists': ['https://$host/list.json'],
        },
        'lists': [
          {
            'url': 'https://$host/list.json',
            'etag': null,
            'plugins': [
              {
                'packageName': _package,
                'name': 'Both',
                'version': 1,
                'url': file,
              },
            ],
          },
        ],
      }),
      updatedAt: _at,
      name: host,
    );
  }

  Future<void> install(String host) => catalog.install(
    _id,
    repositoryUrl: _repository(host),
    scope: CallScope(),
  );

  SkyStreamProvider? get provider =>
      runtime.provider(SkyStreamRuntime.baseNamespaceOf(_package));

  /// The title that a search for anything finds, once a call answers.
  Future<String> answer() async =>
      (await provider!.search('q', scope: CallScope())).single.title;

  Future<void> until(Future<bool> Function() test) async {
    for (var i = 0; i < 1500 && !await test(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(await test(), isTrue, reason: 'it did not come to hold');
  }

  /// Its `load` row's code; null without one.
  Future<CatalogFaultCode?> loadFault() async => [
    for (final row in await failures.list(system: _id.system))
      if (row.kind == ExtensionFailureKinds.load)
        catalogFaultOf(row.message).code,
  ].firstOrNull;
}

/// A script whose search finds one title: [title] and the person's setting.
String _script(String title) =>
    '''
function search(q, cb) {
  cb({ success: true, data: [{
    title: '$title ' + getPreference('quality'),
    url: 'https://site.test/1', posterUrl: '' }] });
}
''';

void main() {
  // They belong to the address their code came from (plan 6C, 6C-13).
  test('a swap to the same version from another repository, with the same '
      'manifest, runs the new code at the next call, without the settings of the '
      'old one, which come back with it', () async {
    final rig = _Rig();
    await rig.offer('a.test', _script('old'));
    await rig.offer('b.test', _script('new'), position: 1);
    rig.attach();
    await rig.install('a.test');
    await rig.until(() async => rig.provider != null);
    await rig.data.set('$_package:quality', '720');
    expect(await rig.answer(), 'old 720', reason: 'its code is loaded');

    Future<void> swap(String host) async {
      final before = rig.provider;
      await rig.install(host);
      await rig.until(() async => !identical(rig.provider, before));
    }

    await swap('b.test');
    final answer = await rig.answer();
    expect(answer, startsWith('new'));
    expect(answer, isNot(contains('720')));
    final row = (await rig.plugins.get(_id))!;
    expect(
      (row.repositoryUrl, row.installedVersion, row.enabled),
      (_repository('b.test'), '1', true),
    );
    await rig.data.set('$_package:quality', '1080');

    await swap('a.test');
    expect(await rig.answer(), 'old 720', reason: 'back with its own');
    await swap('b.test');
    expect(await rig.answer(), 'new 1080');
  });

  test('a swap of one that is off keeps it off, and runs the new code once it '
      'is on', () async {
    final rig = _Rig();
    await rig.offer('a.test', _script('old'));
    await rig.offer('b.test', _script('new'), position: 1);
    rig.attach();
    await rig.install('a.test');
    await rig.until(() async => rig.provider != null);
    await rig.answer();
    await rig.catalog.setEnabled(_id, false);
    await rig.until(() async => rig.provider == null);

    await rig.install('b.test');
    expect((await rig.plugins.get(_id))!.enabled, isFalse);
    expect(rig.provider, isNull);

    await rig.catalog.setEnabled(_id, true);
    await rig.until(() async => rig.provider != null);
    expect(await rig.answer(), startsWith('new'));
  });

  test(
    'a swap mends one whose script fails to load, at the same version too',
    () async {
      final rig = _Rig();
      await rig.offer('a.test', 'throw new Error("no such thing");');
      await rig.offer('b.test', _script('new'), position: 1);
      rig.attach();
      await rig.install('a.test');
      await rig.until(() async => rig.provider != null);
      await expectLater(rig.answer(), throwsA(isA<ExtensionFailure>()));
      await rig.until(
        () async => await rig.loadFault() == CatalogFaultCode.loadFailed,
      );

      final before = rig.provider;
      await rig.install('b.test');
      await rig.until(() async => !identical(rig.provider, before));

      expect(await rig.answer(), startsWith('new'));
      await rig.until(() async => await rig.loadFault() == null);
    },
  );

  test('one whose stored details are damaged is not registered, says that a '
      'download mends it, and is mended by one of the same version from its '
      'own repository', () async {
    final rig = _Rig();
    await rig.offer('a.test', _script('mended'));
    await rig.install('a.test');
    await rig.plugins.setInstalled(
      _id,
      version: '1',
      repositoryUrl: _repository('a.test'),
      detailsJson: '{"packageName":',
    );
    rig.http.asked.clear();
    rig.attach();
    await rig.until(
      () async => await rig.loadFault() == CatalogFaultCode.badDownload,
    );
    expect(rig.provider, isNull);

    unawaited(rig.install('a.test'));

    await rig.until(() async => rig.provider != null);
    expect(rig.http.asked, ['https://a.test/both.sky']);
    expect(await rig.answer(), startsWith('mended'));
    expect(await rig.loadFault(), isNull);
  });
}
