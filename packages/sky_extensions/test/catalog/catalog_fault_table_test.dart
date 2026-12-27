// Why it failed, as data, had from the four systems themselves (plan 6C-2):
// the code each network failure, each answer and each repository's file ends
// with, thrown to the person who adds it and stored by a pass. No text of it
// holds a key.
//
// One error of the family has no code, `CatalogAlreadyAdded`: nothing failed,
// and the page opens what is there (§4). What an archive, an install and an
// update end with is told in `sky_archive_test`, `skystream_catalog_test` and
// `cloudstream_catalog_test`, and a lookup's answers in
// `catalog_shortcodes_test`.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/which_system.dart'
    show debugWhichSystemReadOn;

import '../cloudstream/cloudstream_rig.dart' show cloudStreamRig;
import '../nuvio/fake_secrets.dart';
import '../stremio/stremio_rig.dart' show FakeStremioAnswer;
import '../stremio/stremio_runtime_rig.dart' show runtimeRig;
import 'catalog_rig.dart';
import 'stremio_address_places.dart';
import 'which_system_files.dart';

/// The headers of a file served as plain text.
const _textHeaders = {
  'content-type': ['text/plain; charset=utf-8'],
};

/// A made-up key.
const _key = 'a1s2d3f4g5h6j7k8';

/// What an address gives away of it: nothing but this may be told.
const _host = '….addon.test';

/// Whether any of [texts] holds the key, for an expectation that prints none.
bool _leaks(Iterable<Object?> texts) =>
    texts.any((text) => '$text'.toLowerCase().contains(_key));

final _now = DateTime.utc(2026, 11, 18, 12);

/// [file] as a JSON answer.
_Answer _jsonOf(Object? file) =>
    (status: 200, headers: jsonHeaders, body: utf8.encode(jsonEncode(file)));

/// [text] as a plain text's.
_Answer _textOf(String text) =>
    (status: 200, headers: _textHeaders, body: utf8.encode(text));

/// How many of the pastes are told on each page: the files of the others, in
/// each form, at each address that both ask for.
const _toldOn = {
  ExtensionSystem.skystream: 12,
  ExtensionSystem.cloudstream: 15,
  ExtensionSystem.nuvio: 14,
  ExtensionSystem.stremio: 16,
};

/// How the fakes answer a request: a status with headers and a body, or a
/// throw, as the port's.
typedef _Answer = ({
  int status,
  Map<String, List<String>> headers,
  List<int> body,
});

/// One system's catalog over the fakes, and the address a repository has in
/// it, with the key in its host, its user, its path and its query.
final class _Under {
  _Under(
    this.catalog, {
    required this.url,
    required this.stores,
    required this.route,
    required this.requests,
    required this.logs,
    this.kind = ExtensionRepository.repositoryKind,
  });

  final ExtensionCatalog catalog;
  final String url;
  final CatalogRig stores;
  final void Function(Uri url, _Answer Function() answer) route;
  final List<ExtensionHttpRequest> Function() requests;
  final List<String> Function() logs;
  final String kind;

  ExtensionSystem get system => catalog.system;

  static String addressOf(String file) =>
      'https://us3r:$_key@$_key.addon.test:8443/$_key/$file?k=$_key';

  factory _Under.of(ExtensionSystem system) {
    // The stores first, so that they close last.
    final stores = catalogRig();
    final logs = <String>[];
    void log(String line, {bool warning = false}) => logs.add(line);
    CatalogShortcodes shortcodes() =>
        CatalogShortcodes(http: stores.http, scheduler: stores.scheduler);
    _Under over(ExtensionCatalog catalog, String file) => _Under(
      catalog,
      url: addressOf(file),
      stores: stores,
      route: (url, answer) => stores.http.route(url, (_) {
        final (:status, :headers, :body) = answer();
        return FakeAnswer(status: status, headers: headers, body: body);
      }),
      requests: () => stores.http.requests,
      logs: () => logs,
    );
    switch (system) {
      case ExtensionSystem.skystream:
        return over(
          SkyStreamCatalog(
            fetcher: stores.fetcher,
            shortcodes: shortcodes(),
            pluginRoot: () => Directory(p.join(stores.root.path, 'sky')),
            repositories: () => stores.repositories,
            plugins: () => stores.plugins,
            failures: () => stores.failures,
            data: () => ExtensionDataStore(stores.db),
            writes: () => stores.writes,
            githubProxy: () => false,
            log: log,
            clock: Clock.fixed(_now),
          ),
          'repo.json',
        );
      case ExtensionSystem.cloudstream:
        final engine = runZoned(
          cloudStreamRig,
          zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
        );
        return over(
          CloudStreamCatalog(
            fetcher: stores.fetcher,
            shortcodes: shortcodes(),
            runtime: () => engine.runtime,
            root: () => Directory(p.join(stores.root.path, 'cs')),
            repositories: () => stores.repositories,
            plugins: () => stores.plugins,
            failures: () => stores.failures,
            writes: () => stores.writes,
            enabled: () => true,
            log: log,
            clock: Clock.fixed(_now),
            waitQuiet: const Duration(milliseconds: 10),
            waitMost: const Duration(seconds: 30),
          ),
          'repo.json',
        );
      case ExtensionSystem.nuvio:
        final code = NuvioCodeStore(
          Directory(p.join(stores.root.path, 'nuvio')),
          http: stores.http,
          scheduler: stores.scheduler,
          log: log,
        );
        return over(
          NuvioCatalog(
            fetcher: stores.fetcher,
            code: () => code,
            repositories: () => stores.repositories,
            plugins: () => stores.plugins,
            vault: () => NuvioSettingsVault(
              secrets: FakeSecrets(),
              rows: NuvioSettingsStore(stores.db),
            ),
            writes: () => stores.writes,
            enabled: () => true,
            platform: 'android',
            log: log,
            clock: Clock.fixed(_now),
          ),
          'manifest.json',
        );
      case ExtensionSystem.stremio:
        final runtime = runtimeRig();
        return _Under(
          StremioAddonCatalog(
            runtime: () => runtime.runtime,
            repositories: () => stores.repositories,
            writes: () => stores.writes,
            places: addressPlaces(stores.db),
            log: runtime.rig.log.call,
            clock: Clock.fixed(_now),
          ),
          url: addressOf('manifest.json'),
          stores: stores,
          route: (url, answer) => runtime.http.route(url, (_) {
            final (:status, :headers, :body) = answer();
            return FakeStremioAnswer(
              status: status,
              headers: headers,
              body: body,
            );
          }),
          requests: () => runtime.http.requests,
          logs: () => [for (final line in runtime.rig.log.lines) '$line'],
          kind: ExtensionRepository.addonKind,
        );
    }
  }

  /// The error adding [typed] ends with, [url] unless it is given.
  Future<CatalogError> refused([String? typed]) async {
    try {
      await catalog.addRepository(typed ?? url, scope: CallScope());
    } on CatalogError catch (error) {
      return error;
    }
    fail('${system.name}: it was added');
  }

  /// [url] is active already, never checked, as the import from v2 leaves it.
  Future<void> seed() => stores.repositories.upsert(
    ExtensionRepository(
      system: system,
      url: url,
      kind: kind,
      state: ExtensionRepository.activeState,
      addedAt: _now,
      position: 0,
    ),
  );

  /// What a pass of the background reports.
  Future<CatalogSystemReport> checked() => catalog.update(
    CatalogPass(
      scope: CallScope(),
      priority: CallPriority.background,
      beforeStep: () async => true,
      retryFailed: false,
    ),
  );

  /// What a pass of the background says and stores of [url].
  Future<({CatalogError error, String stored})> passed() async {
    final report = await checked();
    final row = (await stores.repositories.list(system)).single;
    return (error: report.failures.single, stored: row.lastError!);
  }

  /// Every text the catalog gave away.
  List<Object?> get told => [
    ...logs(),
    for (final call in stores.scheduler.calls) call.extension.label,
    for (final request in requests()) request.checkSource,
  ];
}

/// What a hurried or a wrong paste into an address field looks like, with a key
/// for each K.
const _shapes = [
  ...['K', 'K.', 'K..', '.K', 'K:K', 'us3r:K', 'K/x', '/K', '//K/x', '@K'],
  ...['?K', '#K', 'https:K', 'https:/K', 'https:///K', 'htp:/K', 'https//K'],
  ...['https://K', 'https://K./x', 'https://us3r:K/x', 'https://K:us3r/x'],
  ...['https://[K', 'https://[K]/x', 'https://a.test:K/x', 'https://K%/x'],
  ...['K@a.test', 'us3r:K@a.test/x', 'https://us3r:K@a.test/x', '<K>'],
  ...['a.test/K', 'a.test?K', 'a.test#K', 'a..test/K', 'https://-/K'],
  ...['K K', 'word K', 'word. K.x', 'a.test K', 'https://a b/K', 'K,a.test'],
  ...['stremio:K', 'stremio://K', 'cloudstreamrepo://K', '{"k":"K"}'],
  ...[r'https://a.test\K', "'https://a.test/K'", 'https://a.test%/K'],
];

/// Answers of the network and of a site, by name, with the kind, the code, the
/// number and the host they make.
typedef _Case = ({
  String name,
  _Answer Function() answer,
  CatalogErrorKind kind,
  CatalogFaultCode? code,
  int? number,
  String? host,
});

/// The port's failure for [reason], at the host [at] when it names one.
_Case _fails(ExtensionHttpReason reason, CatalogFaultCode code, {String? at}) =>
    (
      name: 'the port: ${reason.name}${at == null ? '' : ', at another host'}',
      answer: () => throw ExtensionHttpException(
        'DioException [connection error]: SocketException',
        connectionFailed: true,
        reason: reason,
        host: at,
      ),
      kind: CatalogErrorKind.unreachable,
      code: code,
      number: null,
      host: at ?? _host,
    );

_Case _answers(
  int status,
  CatalogFaultCode? code, {
  Map<String, List<String>> headers = const {},
  String body = '',
  CatalogErrorKind kind = CatalogErrorKind.unreachable,
  String? host = _host,
}) => (
  name: '$status${body.isEmpty ? '' : ', ${body.split('<').last}'}',
  answer: () => (status: status, headers: headers, body: utf8.encode(body)),
  kind: kind,
  code: code,
  number: code == null || code == CatalogFaultCode.needsPerson ? null : status,
  host: host,
);

final _cases = <_Case>[
  _fails(ExtensionHttpReason.noHost, CatalogFaultCode.noHost),
  _fails(ExtensionHttpReason.refused, CatalogFaultCode.noConnection),
  _fails(ExtensionHttpReason.timeout, CatalogFaultCode.timeout),
  _fails(ExtensionHttpReason.insecure, CatalogFaultCode.insecure),
  _fails(ExtensionHttpReason.other, CatalogFaultCode.unexpected),
  // A redirect led to another host, and that one failed.
  _fails(ExtensionHttpReason.noHost, CatalogFaultCode.noHost, at: 'files.test'),
  for (final status in [404, 410]) _answers(status, CatalogFaultCode.notFound),
  for (final status in [401, 403, 451])
    _answers(status, CatalogFaultCode.refused),
  _answers(408, CatalogFaultCode.timeout),
  _answers(429, CatalogFaultCode.rateLimited),
  // A network that wants a person to sign in to it first.
  _answers(511, CatalogFaultCode.noConnection),
  for (final status in [500, 503])
    _answers(status, CatalogFaultCode.serverError),
  // A status §6 doesn't name: its number says what there is to say.
  _answers(400, CatalogFaultCode.unexpected),
  _answers(
    403,
    CatalogFaultCode.needsPerson,
    kind: CatalogErrorKind.needsPerson,
    headers: {
      ...htmlHeaders,
      'server': ['cloudflare'],
      'cf-mitigated': ['challenge'],
    },
    body: '<title>Just a moment...',
  ),
  // What a page is, or a file that is no repository's, goes by the file: the
  // server's own word for it is wrong in half of these.
  for (final (headers, body, code) in [
    (htmlHeaders, '<p>hello $_key', CatalogFaultCode.webPage),
    // A login, say, where a redirect ended.
    (jsonHeaders, '\n<!DOCTYPE html><title>Sign in', CatalogFaultCode.webPage),
    (jsonHeaders, '\ufeff <html><p>$_key', CatalogFaultCode.webPage),
    (_textHeaders, 'Notice: x\n<html><p>', CatalogFaultCode.webPage),
    (jsonHeaders, '<?xml version="1.0"?><html><p>', CatalogFaultCode.webPage),
    (htmlHeaders, '<html><bo', CatalogFaultCode.webPage),
    // Cut in the middle, or damaged.
    (jsonHeaders, '{"a": ', CatalogFaultCode.broken),
    (htmlHeaders, '{"name": "$_key", "pl', CatalogFaultCode.broken),
    (_textHeaders, '\ufeff[{"name": "R"}', CatalogFaultCode.broken),
    (jsonHeaders, '', CatalogFaultCode.broken),
    (htmlHeaders, ' \n ', CatalogFaultCode.broken),
    // Another kind of file, or JSON of something else.
    (jsonHeaders, '7', CatalogFaultCode.notARepository),
    (_textHeaders, 'hello $_key', CatalogFaultCode.notARepository),
    (
      _textHeaders,
      '<?xml version="1.0"?><rss>',
      CatalogFaultCode.notARepository,
    ),
    (_textHeaders, '\ufeff{"a": "$_key"}', CatalogFaultCode.notARepository),
    (_textHeaders, '<rss version="2.0">', CatalogFaultCode.notARepository),
    // A README with a badge.
    (
      _textHeaders,
      '[![Build](https://a.test/b.svg)](x) $_key',
      CatalogFaultCode.notARepository,
    ),
  ])
    (
      name: 'the file: ${body.replaceAll(_key, 'key')}',
      answer: () => (status: 200, headers: headers, body: utf8.encode(body)),
      kind: CatalogErrorKind.notARepository,
      code: code,
      number: null,
      host: null,
    ),
];

void main() {
  for (final system in ExtensionSystem.values) {
    group(system.name, () {
      test('an add says why in data, a pass stores it, and neither tells a '
          'key', () async {
        for (final one in _cases) {
          final adding = _Under.of(system);
          // The first is answered 404: it tells the address that is fetched.
          await adding.refused();
          final asked = adding.requests().last.url;
          adding.route(asked, one.answer);
          final thrown = await adding.refused();

          final passing = _Under.of(system);
          await passing.seed();
          passing.route(asked, one.answer);
          final (:error, :stored) = await passing.passed();

          // An add-on's address that answers 404 has no add-on.
          final kind = system == ExtensionSystem.stremio && one.number == 404
              ? CatalogErrorKind.notARepository
              : one.kind;
          for (final each in [thrown, error]) {
            // What Verify opens is the host as it is, and nothing tells it.
            expect(
              each is! CatalogNeedsPerson ||
                  each.hostToOpen == '$_key.addon.test',
              isTrue,
            );
            expect(
              each.fault ==
                  CatalogFault(
                    kind: kind,
                    code: one.code,
                    number: one.number,
                    host: one.host,
                  ),
              isTrue,
              reason:
                  '${one.name}: ${each.kind}, ${each.fault.code?.name}, '
                  '${each.fault.number}',
            );
          }
          expect(catalogFaultOf(stored) == error.fault, isTrue);
          expect(catalogMessageOf(stored) == error.message, isTrue);
          expect(stored.startsWith('${error.kind}: '), isTrue);
          expect(
            _leaks([
              for (final each in [thrown, error]) ...[
                each,
                each.message,
                each.stored,
                each.subject,
                each.fault,
              ],
              stored,
              ...adding.told,
              ...passing.told,
            ]),
            isFalse,
            reason: '${one.name}: a text holds the key',
          );
        }
      });

      test('a page that blocks the connection refuses it, and an answer past '
          'the cap is too large, with the cap', () async {
        final cap = system == ExtensionSystem.stremio
            ? 1024 * 1024
            : kCatalogListingMaxBytes;
        for (final (answer, code, number, host) in [
          (
            (
              status: 403,
              headers: {
                ...htmlHeaders,
                'server': ['cloudflare'],
              },
              body: utf8.encode(
                '<title>Attention Required! | Cloudflare</title> '
                'Sorry, you have been blocked',
              ),
            ),
            CatalogFaultCode.refused,
            // Stremio's fetcher keeps no status of a block.
            system == ExtensionSystem.stremio ? null : 403,
            _host,
          ),
          (
            (
              status: 200,
              headers: jsonHeaders,
              body: utf8.encode('"${'x' * cap}"'),
            ),
            CatalogFaultCode.tooLarge,
            cap,
            null,
          ),
        ]) {
          final r = _Under.of(system);
          await r.refused();
          r.route(r.requests().last.url, () => answer);
          final fault = (await r.refused()).fault;
          expect(
            (fault.code, fault.number, fault.host),
            (code, number, host),
            reason: code.name,
          );
        }
      });

      test('a disk with no room for the row says so', () async {
        final r = _Under.of(system);
        await r.refused();
        final asked = r.requests().last.url;
        const list = 'https://lists.test/plugins.json';
        final entry = {
          'packageName': 'com.example.alpha',
          'internalName': 'Alpha',
          'id': 'alpha',
          'name': 'Alpha',
          'filename': 'alpha.js',
          'version': system == ExtensionSystem.nuvio ? '1.0.0' : 1,
          'url': 'https://cdn.test/alpha',
          'description': 'x' * 100000,
        };
        _Answer json(Object? body) => (
          status: 200,
          headers: jsonHeaders,
          body: utf8.encode(jsonEncode(body)),
        );
        r
          ..route(Uri.parse(list), () => json([entry]))
          ..route(
            asked,
            () => json({
              'id': 'test.repo',
              'name': 'Repo',
              'version': '1.0.0',
              'description': 'x' * 100000,
              'packageName': 'repo.test',
              if (system == ExtensionSystem.nuvio)
                'scrapers': [entry]
              else if (system == ExtensionSystem.stremio) ...{
                'resources': ['stream'],
                'types': ['movie'],
                'catalogs': const <Object?>[],
              } else
                'pluginLists': [list],
            }),
          );
        // SQLite's own limit stands in for the disk's: the file may not grow
        // past the pages it has.
        final db = r.stores.db;
        final pages = await db.customSelect('PRAGMA page_count').getSingle();
        await db
            .customSelect(
              'PRAGMA max_page_count = ${pages.read<int>('page_count')}',
            )
            .get();
        final error = await r.refused();
        expect(error, isA<CatalogUnexpected>());
        expect(error.fault.code, CatalogFaultCode.noSpace);
        // SQLite has ended the transaction itself, so drift's rollback failed.
        expect(error.message, 'CouldNotRollBackException');
      });
    });
  }

  /// What adding [url] of [system] ends with, once each of [files], JSON or a
  /// text, is served at its address: null when it was added.
  Future<CatalogError?> added(
    ExtensionSystem system,
    Object? document, {
    Map<String, Object?> files = const {},
  }) async {
    final r = _Under.of(system);
    await r.refused();
    final asked = r.requests().last.url;
    _Answer served(Object? file) => (
      status: 200,
      headers: jsonHeaders,
      body: utf8.encode(file is String ? file : jsonEncode(file)),
    );
    r.route(asked, () => served(document));
    for (final MapEntry(key: at, value: file) in files.entries) {
      r.route(Uri.parse(at), () => served(file));
    }
    try {
      await r.catalog.addRepository(r.url, scope: CallScope());
    } on CatalogError catch (error) {
      expect(_leaks([error, error.stored, ...r.told]), isFalse);
      return error;
    }
    return null;
  }

  /// Expects each of [cases], by name, to end with its code and number, or to
  /// be added where it has none.
  Future<void> expectCodes(
    ExtensionSystem system,
    Map<
      String,
      ({
        Object? document,
        Map<String, Object?> files,
        CatalogFaultCode? code,
        int? number,
      })
    >
    cases,
  ) async {
    for (final MapEntry(key: name, value: one) in cases.entries) {
      final error = await added(system, one.document, files: one.files);
      expect(
        (error?.fault.kind, error?.fault.code, error?.fault.number),
        (
          one.code == null ? null : CatalogErrorKind.notARepository,
          one.code,
          one.number,
        ),
        reason: name,
      );
      expect(error?.fault.host, isNull, reason: name);
    }
  }

  ({
    Object? document,
    Map<String, Object?> files,
    CatalogFaultCode? code,
    int? number,
  })
  one(
    Object? document,
    CatalogFaultCode? code, {
    Map<String, Object?> files = const {},
    int? number,
  }) => (document: document, files: files, code: code, number: number);

  const list = 'https://lists.test/$_key/plugins.json';
  const other = 'https://lists.test/$_key/more.json';
  const good = {
    'packageName': 'com.example.alpha',
    'internalName': 'Alpha',
    'name': 'Alpha',
    'version': 1,
    'url': 'https://cdn.test/alpha',
  };

  /// A repository's lists, each case the same in SkyStream and CloudStream.
  Map<
    String,
    ({
      Object? document,
      Map<String, Object?> files,
      CatalogFaultCode? code,
      int? number,
    })
  >
  listed(Map<String, Object?> Function(Object? lists) naming) => {
    'no list named': one(naming(const []), CatalogFaultCode.emptyList),
    'its lists are no list': one(naming('x'), CatalogFaultCode.broken),
    'a name that is no text': one({
      ...naming(const [list]),
      'name': 7,
    }, CatalogFaultCode.broken),
    'one list more than the app follows': one(
      naming([
        for (var i = 0; i <= kCatalogMaxListsPerRepository; i++)
          'https://lists.test/$i.json',
      ]),
      CatalogFaultCode.tooMany,
      number: kCatalogMaxListsPerRepository,
    ),
    'a list that is a page': one(
      naming(const [list]),
      CatalogFaultCode.webPage,
      files: const {list: '<html><p>$_key'},
    ),
    'a list cut in the middle': one(
      naming(const [list]),
      CatalogFaultCode.broken,
      files: const {list: '[{"name": "$_key"'},
    ),
    'a list that is an object': one(
      naming(const [list]),
      CatalogFaultCode.notARepository,
      files: const {
        list: {'a': 1},
      },
    ),
    'a list nested too deep': one(
      naming(const [list]),
      CatalogFaultCode.broken,
      files: {list: '${'[' * 100}7${']' * 100}'},
    ),
    'a list of entries that all are strange': one(
      naming(const [list]),
      CatalogFaultCode.broken,
      files: const {
        list: [7, 'x', <String, Object?>{}],
      },
    ),
    'an address in it that is none': one(
      naming(const ['plugins.json?k=$_key']),
      CatalogFaultCode.broken,
    ),
    "one list that can't be reached, and one of strange entries": one(
      naming(const [other, list]),
      CatalogFaultCode.broken,
      files: const {
        list: [7],
      },
    ),
    // As before plan 6C: these are added.
    'one strange entry among good ones': one(
      naming(const [list]),
      null,
      files: const {
        list: [7, good],
      },
    ),
    'one strange list among good ones': one(
      naming(const [list, other]),
      null,
      files: const {
        list: [7],
        other: [good],
      },
    ),
    'a list with nothing in it': one(
      naming(const [list]),
      null,
      files: const {list: <Object?>[]},
    ),
  };

  test("what is wrong with a SkyStream repository's own file", () async {
    Map<String, Object?> naming(Object? lists) => {
      'name': 'R',
      'id': 'r.test',
      'pluginLists': lists,
    };
    await expectCodes(ExtensionSystem.skystream, {
      ...listed(naming),
      'no repository listed': one(const {
        'name': 'R',
        'id': 'r.test',
        'repos': <Object?>[],
      }, CatalogFaultCode.emptyList),
      'neither lists nor repositories': one(const {
        'name': 'R',
        'id': 'r.test',
      }, CatalogFaultCode.notARepository),
      "another system's document": one(const {
        'name': 'R',
        'pluginLists': [list],
      }, CatalogFaultCode.notARepository),
      'both lists and repositories': one({
        ...naming(const [list]),
        'repos': const ['https://more.test/repo.json'],
      }, CatalogFaultCode.broken),
      'one repository more than the app follows': one(
        {
          'name': 'R',
          'id': 'r.test',
          'repos': [
            for (var i = 0; i <= kCatalogMaxRepositoriesPerCollection; i++)
              'https://more.test/$i.json',
          ],
        },
        CatalogFaultCode.tooMany,
        number: kCatalogMaxRepositoriesPerCollection,
      ),
    });
  });

  test("what is wrong with a CloudStream repository's own file", () async {
    await expectCodes(ExtensionSystem.cloudstream, {
      ...listed((lists) => {'name': 'R', 'pluginLists': lists}),
      'no lists at all': one(const {
        'name': 'R',
      }, CatalogFaultCode.notARepository),
      'lists that are no addresses': one(const {
        'name': 'R',
        'pluginLists': [7],
      }, CatalogFaultCode.broken),
      'a bare list of strange entries': one(const [
        7,
        <String, Object?>{},
      ], CatalogFaultCode.broken),
      'a bare list with one strange entry': one(const [7, good], null),
      'a bare list with nothing in it': one(const <Object?>[], null),
    });
  });

  test("what is wrong with a Nuvio repository's own file", () async {
    const scraper = {'id': 'a', 'name': 'A', 'filename': 'a.js'};
    Map<String, Object?> naming(Object? scrapers) => {
      'name': 'R',
      'version': '1.0.0',
      'scrapers': scrapers,
    };
    await expectCodes(ExtensionSystem.nuvio, {
      'nothing listed': one(naming(const []), CatalogFaultCode.emptyList),
      'its scrapers are no list': one(naming('x'), CatalogFaultCode.broken),
      'scrapers that all are strange': one(
        naming(const [7, <String, Object?>{}]),
        CatalogFaultCode.broken,
      ),
      'one strange scraper among good ones': one(
        naming(const [7, scraper]),
        null,
      ),
      'no version': one(const {
        'name': 'R',
        'scrapers': [scraper],
      }, CatalogFaultCode.broken),
      'no scrapers at all': one(const {
        'name': 'R',
        'version': '1.0.0',
      }, CatalogFaultCode.notARepository),
    });
  });

  /// The fault of an add whose file is [owner]'s.
  CatalogFault isOf(ExtensionSystem owner) => CatalogFault(
    kind: CatalogErrorKind.notARepository,
    code: CatalogFaultCode.otherSystem,
    otherSystem: owner,
  );

  /// The catalog of [system], with [file] at its own address and [lists] at
  /// theirs.
  Future<_Under> serving(
    ExtensionSystem system,
    Object? file, [
    Map<String, Object?> lists = const {},
  ]) async {
    final r = _Under.of(system);
    await r.refused();
    for (final (at, body) in [
      (r.requests().last.url, file),
      for (final MapEntry(key: at, value: list) in lists.entries)
        (Uri.parse(at), list),
    ]) {
      r.route(at, () => _jsonOf(body));
    }
    return r;
  }

  final noRepository = CatalogFault(
    kind: CatalogErrorKind.notARepository,
    code: CatalogFaultCode.notARepository,
  );

  /// What a person pastes, and where the file is: at that address, or at the
  /// manifest's below it.
  const pastes = [
    (typed: 'manifest.json', file: 'manifest.json'),
    (typed: 'repo.json', file: 'repo.json'),
    (typed: 'all', file: 'all'),
    (typed: 'all', file: 'all/manifest.json'),
  ];

  /// What adding [at] to [system] ends with, null when it is added, and whether
  /// the file there was asked for.
  Future<({CatalogError? error, bool seen, _Under under})> pasted(
    ExtensionSystem system,
    SystemFile its,
    ({String typed, String file}) at,
  ) async {
    final r = _Under.of(system);
    final found = Uri.parse(_Under.addressOf(at.file));
    for (final (at, body) in [
      (found, its.file),
      for (final MapEntry(key: at, value: list) in its.lists.entries)
        (Uri.parse(at), list),
    ]) {
      r.route(at, () => _jsonOf(body));
    }
    CatalogError? error;
    try {
      await r.catalog.addRepository(
        _Under.addressOf(at.typed),
        scope: CallScope(),
      );
    } on CatalogError catch (refused) {
      error = refused;
    }
    final seen = r.requests().any((request) => request.url == found);
    return (error: error, seen: seen, under: r);
  }

  /// Whether a system's real catalog adds its own file, by the paste.
  final ownAdds = <String, bool>{};

  group("another system's file", () {
    for (final system in ExtensionSystem.values) {
      test('pasted into ${system.name} is told by its system just where that '
          "system's own add reads the very address", () async {
        var told = 0;
        for (final MapEntry(key: owner, value: forms) in systemFiles.entries) {
          if (owner == system) continue;
          for (final MapEntry(key: form, value: file) in forms.entries) {
            for (final at in pastes) {
              final (:error, :seen, :under) = await pasted(system, file, at);
              final reason =
                  '$form of ${owner.name}, typed ${at.typed}, at ${at.file}';
              final adds = ownAdds['${owner.name}: $form, $at'] ??=
                  (await pasted(owner, file, at)).error == null;
              final named = seen && adds;
              expect(
                error?.fault.otherSystem,
                named ? owner : null,
                reason: '$reason: $error',
              );
              expect(_leaks([error, ...under.told]), isFalse, reason: reason);
              if (!named) continue;
              told++;
              expect(error!.fault, isOf(owner), reason: reason);
              expect(error.system, system);
              expect(await under.stores.repositories.list(system), isEmpty);
              expect(_leaks([error.stored]), isFalse, reason: reason);
              // Should anything ever store it, a row holds what it is here.
              expect(catalogFaultOf(error.stored), noRepository);
            }
          }
        }
        // By each of the others, at the addresses both read.
        expect(told, _toldOn[system]);
      });

      test('at an address of ${system.name} that is there already is told as '
          'before', () async {
        final r = await serving(
          system,
          systemFiles[system == ExtensionSystem.nuvio
                  ? ExtensionSystem.stremio
                  : ExtensionSystem.nuvio]!
              .values
              .first
              .file,
        );
        await r.seed();
        debugWhichSystemReadOn = null;
        final (:error, :stored) = await r.passed();
        final asBefore = CatalogFault(
          kind: CatalogErrorKind.notARepository,
          code: CatalogFaultCode.notARepository,
        );
        expect(error.fault, asBefore);
        expect(catalogFaultOf(stored), asBefore);
        expect(debugWhichSystemReadOn, isNull);
      });

      test('by its link is told on the page of ${system.name}', () async {
        for (final MapEntry(key: owner, value: links) in systemLinks.entries) {
          if (owner == system) continue;
          for (final link in links) {
            final r = _Under.of(system);
            final typed = link.replaceFirst(
              'links.test/',
              '$_key.links.test/$_key/',
            );
            final error = await r.refused(typed);
            if (system == ExtensionSystem.skystream && link == linkBothAskFor) {
              // Nothing is there for either: the reason is the address's own.
              expect(error.fault.code, CatalogFaultCode.notFound);
              expect(r.requests(), hasLength(1));
            } else {
              expect(error.fault == isOf(owner), isTrue, reason: link);
              expect(r.requests(), isEmpty, reason: link);
            }
            expect(
              _leaks([error, error.stored, error.subject, ...r.told]),
              isFalse,
              reason: link,
            );
          }
        }
      });
    }

    test("behind CloudStream's link is added where it belongs, and told on the "
        'other page', () async {
      const sky = ExtensionSystem.skystream;
      const cs = ExtensionSystem.cloudstream;
      Future<CatalogError?> adding(
        ExtensionSystem page,
        ExtensionSystem owner, {
        bool hasLists = true,
      }) async {
        final (:file, :lists) = systemFiles[owner]!.values.firstWhere(
          (one) => one.lists.isNotEmpty || owner == ExtensionSystem.nuvio,
        );
        final r = await serving(page, file, hasLists ? lists : const {});
        final link = r.url.replaceFirst('https://', 'cloudstreamrepo://');
        CatalogError? ended;
        try {
          await r.catalog.addRepository(link, scope: CallScope());
        } on CatalogError catch (error) {
          ended = error;
        }
        expect(_leaks([ended, ended?.stored, ...r.told]), isFalse);
        expect(
          await r.stores.repositories.list(page),
          hasLength(ended == null ? 1 : 0),
        );
        return ended;
      }

      expect(await adding(sky, sky), isNull);
      expect(await adding(cs, cs), isNull);
      expect((await adding(sky, cs))!.fault, isOf(cs));
      expect((await adding(cs, sky))!.fault, isOf(sky));
      // A repository of its own whose lists can't be had is no CloudStream one.
      expect(
        (await adding(sky, sky, hasLists: false))!.fault.code,
        CatalogFaultCode.notFound,
      );
      // There is a file, and neither page adds it.
      expect((await adding(sky, ExtensionSystem.nuvio))!.fault, noRepository);
    });

    test(
      'that has some of this one\'s marks too is told by its lists',
      () async {
        final sky = await serving(
          ExtensionSystem.skystream,
          const {
            'name': 'R',
            'id': 'r.test',
            'manifestVersion': 1,
            'pluginLists': [pluginListAt],
          },
          {pluginListAt: csList},
        );
        expect((await sky.refused()).fault, isOf(ExtensionSystem.cloudstream));

        // Not one of its entries reads as CloudStream's: none has a name.
        final nameless = [
          for (final entry in skyList) {...entry}..remove('name'),
        ];
        const document = {
          'name': 'R',
          'pluginLists': [pluginListAt],
        };
        for (final (file, its) in [
          // SkyStream's own page would refuse these two.
          (nameless, null),
          (document, null),
          ({...document, 'id': 'r.test'}, ExtensionSystem.skystream),
        ]) {
          final cs = await serving(ExtensionSystem.cloudstream, file, {
            pluginListAt: nameless,
          });
          expect((await cs.refused()).fault.otherSystem, its, reason: '$file');
        }
      },
    );

    test('that a code leads to is told only where its own system would look '
        'the same code up', () async {
      const code = 'somecode';
      const found = 'https://made.test/manifest.json';
      for (final (page, owner, link, named) in [
        (ExtensionSystem.skystream, ExtensionSystem.cloudstream, code, true),
        // SkyStream's own spelling of it, which nobody else tries.
        (
          ExtensionSystem.skystream,
          ExtensionSystem.cloudstream,
          'sky-$code',
          false,
        ),
        (ExtensionSystem.cloudstream, ExtensionSystem.skystream, code, true),
        // The other two know no codes.
        (ExtensionSystem.skystream, ExtensionSystem.nuvio, code, false),
        (ExtensionSystem.cloudstream, ExtensionSystem.stremio, code, false),
      ]) {
        final (:file, :lists) = systemFiles[owner]!.values.first;
        Future<CatalogError?> adding(ExtensionSystem system) async {
          final r = _Under.of(system)
            ..route(
              Uri.parse('https://cutt.ly/$link'),
              () => (
                status: 302,
                headers: const {
                  'location': [found],
                },
                body: const [],
              ),
            )
            ..route(Uri.parse(found), () => _jsonOf(file));
          for (final MapEntry(key: at, value: list) in lists.entries) {
            r.route(Uri.parse(at), () => _jsonOf(list));
          }
          try {
            await r.catalog.addRepository(code, scope: CallScope());
          } on CatalogError catch (error) {
            return error;
          }
          return null;
        }

        final reason = '$link, ${owner.name} on the page of ${page.name}';
        expect(
          (await adding(page))?.fault,
          named ? isOf(owner) : noRepository,
          reason: reason,
        );
        expect(await adding(owner) == null, named, reason: reason);
      }
    });

    test('that a collection lists is left out, as before, and nobody looks '
        'whose it is', () async {
      const listed = 'https://nuvio.test/manifest.json';
      final r = await serving(
        ExtensionSystem.skystream,
        const {
          'name': 'C',
          'id': 'c.test',
          'repos': [listed],
        },
        {listed: systemFiles[ExtensionSystem.nuvio]!.values.first.file},
      );
      debugWhichSystemReadOn = null;
      await r.catalog.addRepository(r.url, scope: CallScope());
      final rows = await r.stores.repositories.list(ExtensionSystem.skystream);
      expect([for (final row in rows) row.url == r.url], [true]);
      expect(debugWhichSystemReadOn, isNull);
    });

    test(
      'ends as a cancel when the add is cancelled while it is looked at, and '
      'tells no key of an address typed without its scheme',
      () async {
        for (final (system, owner) in [
          (ExtensionSystem.skystream, ExtensionSystem.nuvio),
          (ExtensionSystem.cloudstream, ExtensionSystem.nuvio),
          (ExtensionSystem.nuvio, ExtensionSystem.cloudstream),
        ]) {
          final r = await serving(
            system,
            systemFiles[owner]!.values.first.file,
          );
          final scope = CallScope();
          Object? ended;
          final adding = r.catalog
              .addRepository(r.url.replaceFirst('https://', ''), scope: scope)
              .then<void>(
                (_) => ended = 'added',
                onError: (Object error) => ended = error,
              );
          // The file is refused only once it has been read, so whichever worker is
          // out, the look comes after the cancel or is under way.
          while (debugExtensionWorkersOut == 0 && ended == null) {
            await Future<void>.delayed(Duration.zero);
          }
          scope.cancel();
          await adding;
          expect(ended is ExtensionCancelled, isTrue, reason: system.name);
          final cancel = ended! as ExtensionCancelled;
          expect(
            _leaks([cancel, cancel.extension.label, ...r.told]),
            isFalse,
            reason: system.name,
          );
        }
      },
    );
  });

  group("a file whose address Stremio's rule makes another of", () {
    const stremio = ExtensionSystem.stremio;
    final file = Uri.parse(_Under.addressOf('repo.json'));
    final manifest = Uri.parse(_Under.addressOf('repo.json/manifest.json'));

    /// What adding the file ends with, answered as [first] below it and as
    /// [second] itself, a 404 where null.
    Future<({CatalogError error, _Under under})> adding(
      _Answer Function()? second, {
      _Answer Function()? first,
      String typed = 'repo.json',
    }) async {
      final r = _Under.of(stremio);
      if (first != null) r.route(manifest, first);
      if (second != null) r.route(Uri.parse(_Under.addressOf(typed)), second);
      final error = await r.refused(_Under.addressOf(typed));
      expect(_leaks([error, error.stored, ...r.told]), isFalse);
      expect(await r.stores.repositories.list(stremio), isEmpty);
      return (error: error, under: r);
    }

    test(
      'is asked for once, for the look alone, and tells its system',
      () async {
        for (final owner in ExtensionSystem.values) {
          if (owner == stremio) continue;
          final its = systemFiles[owner]!.values.first.file;
          for (final first in <_Answer Function()?>[
            null,
            () => _jsonOf(const {'a': 1}),
            () => _textOf('a README'),
            () => _textOf('<!doctype html><title>No such page</title>'),
          ]) {
            final (:error, :under) = await adding(
              () => _jsonOf(its),
              first: first,
            );
            expect(error.fault, isOf(owner));
            final [one, two] = under.requests();
            expect(one.url == manifest && two.url == file, isTrue);
            expect(two.maxBytes, one.maxBytes);
            expect(
              (one.timeout, two.timeout),
              (const Duration(seconds: 40), const Duration(seconds: 10)),
            );
            // A bot check in the way of a mere look is put to nobody.
            expect((one.personWaiting, two.personWaiting), (true, false));
          }
          for (final typed in ['Repo.JSON', 'Manifest.JSON']) {
            final (:error, :under) = await adding(
              () => _jsonOf(its),
              typed: typed,
            );
            expect(error.fault, isOf(owner), reason: typed);
            expect(under.requests(), hasLength(2));
          }
        }
      },
    );

    test('changes nothing when it tells of no other system', () async {
      final before = await adding(null);
      expect(before.error.fault.number, 404);
      final its = systemFiles[ExtensionSystem.nuvio]!.values.first.file;
      for (final (name, second) in <(String, _Answer Function())>[
        ('an error', () => (status: 500, headers: const {}, body: const [])),
        ('no answer', () => throw StateError('no answer')),
        ('a page', () => _textOf('<!doctype html><title>Sign in</title>')),
        ('nothing', () => _textOf('')),
        ('a cut file', () => _textOf('{"name": "R", "scrapers": [')),
        ("nobody's", () => _jsonOf(const {'name': 'x', 'version': '1'})),
        (
          "Stremio's own",
          () => _jsonOf(systemFiles[stremio]!.values.first.file),
        ),
        (
          'too much',
          () => _jsonOf({
            ...its! as Map<String, Object?>,
            'description': 'x' * (1024 * 1024),
          }),
        ),
      ]) {
        final (:error, :under) = await adding(second);
        expect(
          (error.fault, error.subject, '$error'),
          (before.error.fault, before.error.subject, '${before.error}'),
          reason: name,
        );
        expect(under.requests(), hasLength(2), reason: name);
      }
    });

    test('is not asked for when the rule left the address alone, when it names '
        'no file, or by a check', () async {
      for (final typed in ['manifest.json', 'all', 'repo.json/manifest.json']) {
        final r = _Under.of(stremio);
        expect((await r.refused(_Under.addressOf(typed))).fault.number, 404);
        expect(r.requests(), hasLength(1), reason: typed);
      }

      final r = _Under.of(stremio);
      r.route(
        file,
        () => _jsonOf(systemFiles[ExtensionSystem.nuvio]!.values.first.file),
      );
      await r.stores.repositories.upsert(
        ExtensionRepository(
          system: stremio,
          url: '$manifest',
          kind: ExtensionRepository.addonKind,
          state: ExtensionRepository.activeState,
          addedAt: _now,
          position: 0,
        ),
      );
      final (:error, stored: _) = await r.passed();
      expect((error.fault.number, error.fault.otherSystem), (404, null));
      expect(r.requests().single.url == manifest, isTrue);
    });

    test('ends as a cancel when the add is cancelled meanwhile', () async {
      final r = _Under.of(stremio);
      final scope = CallScope();
      r.route(file, () {
        scope.cancel();
        return _jsonOf(systemFiles[ExtensionSystem.nuvio]!.values.first.file);
      });
      await expectLater(
        r.catalog.addRepository(_Under.addressOf('repo.json'), scope: scope),
        throwsA(isA<ExtensionCancelled>()),
      );
      expect(r.requests(), hasLength(2));
    });
  });

  test("CloudStream takes no list of SkyStream's archives alone; one strange "
      'entry among good ones is no matter, nor is a list that is there '
      'already', () async {
    const cs = ExtensionSystem.cloudstream;
    const named = {
      'name': 'R',
      'pluginLists': [pluginListAt],
    };
    Future<CatalogError?> adding(
      Object? file, [
      Map<String, Object?> lists = const {},
    ]) => added(cs, file, files: lists);

    // SkyStream's own page takes no bare list, and no document without an id or
    // a package name, so nobody is sent there with one.
    expect((await adding(skyList))?.fault, noRepository);
    expect((await adding([7, ...skyList]))?.fault, noRepository);
    expect((await adding(named, {pluginListAt: skyList}))?.fault, noRepository);
    for (final mark in ['id', 'packageName']) {
      expect(
        (await adding(
          {...named, mark: 'r.test'},
          {pluginListAt: skyList},
        ))?.fault,
        isOf(ExtensionSystem.skystream),
      );
    }

    final mixed = [...skyList, ...csList];
    expect(await adding(mixed), isNull);
    expect(await adding(named, {pluginListAt: mixed}), isNull);
    // One whose file says nothing may be CloudStream's.
    expect(
      await adding([
        ...skyList,
        csEntry('C', 'https://cdn.test/download?id=3'),
      ]),
      isNull,
    );
    expect(await adding(const <Object?>[]), isNull);

    for (final (file, lists) in [
      (skyList, const <String, Object?>{}),
      (named, {pluginListAt: skyList}),
    ]) {
      final there = await serving(cs, file, lists);
      await there.seed();
      expect((await there.checked()).failures, isEmpty);
      final row = (await there.stores.repositories.list(cs)).single;
      expect(row.lastError, isNull);
      expect(row.lastCheckedAt, isNotNull);
    }
  });

  test('nothing typed, and something that is no address', () async {
    for (final system in ExtensionSystem.values) {
      for (final typed in ['', '  ']) {
        final r = _Under.of(system);
        final error = await r.refused(typed);
        expect(
          error.fault,
          CatalogFault(
            kind: CatalogErrorKind.notARepository,
            code: CatalogFaultCode.empty,
          ),
          reason: system.name,
        );
        expect(r.requests(), isEmpty);
      }
      final r = _Under.of(system);
      final error = await r.refused(switch (system) {
        ExtensionSystem.skystream => 'two words $_key',
        ExtensionSystem.cloudstream => 'ftp://$_key.addon.test/$_key',
        ExtensionSystem.nuvio => 'http://[$_key',
        ExtensionSystem.stremio => 'localhost:11470/$_key',
      });
      expect(
        error.fault,
        CatalogFault(
          kind: CatalogErrorKind.notARepository,
          code: CatalogFaultCode.badAddress,
        ),
        reason: system.name,
      );
      expect(r.requests(), isEmpty);
      expect(_leaks([error, error.stored, ...r.told]), isFalse);
    }
  });

  // What the app's own client throws for such a host is `other`
  // (`app_extension_http_test`).
  test('words typed as an address are no address, whatever they fail '
      'with', () async {
    for (final system in ExtensionSystem.values) {
      for (final reason in ExtensionHttpReason.values) {
        final r = _Under.of(system);
        const typed = 'https://two words.test/repo.json';
        await r.refused(typed);
        r.route(
          // The page's own: Stremio's then asks for the file as typed.
          r.requests().first.url,
          () => throw ExtensionHttpException(
            'DioException [unknown]: FormatException',
            reason: reason,
          ),
        );
        final error = await r.refused(typed);
        expect(
          error.fault,
          CatalogFault(
            kind: CatalogErrorKind.unreachable,
            code: CatalogFaultCode.badAddress,
          ),
          reason: '${system.name}, ${reason.name}',
        );
        expect(
          [error, error.stored, ...r.told].join().contains('words'),
          isFalse,
          reason: '${system.name}, ${reason.name}: a text tells them',
        );
      }
    }
  });

  // These two look nothing up: what is typed without a scheme is a host. Nuvio
  // asks it; Stremio wants a dot in one first.
  test('a key typed where an address belongs is in no text', () async {
    for (final (system, code, asked) in [
      (ExtensionSystem.nuvio, CatalogFaultCode.notFound, true),
      (ExtensionSystem.stremio, CatalogFaultCode.badAddress, false),
    ]) {
      final r = _Under.of(system);
      final error = await r.refused(_key);
      expect(r.requests().isNotEmpty, asked, reason: system.name);
      expect(error.fault.code, code, reason: system.name);
      expect(error.fault.host, isNull, reason: system.name);
      expect(
        _leaks([error, error.fault, error.stored, ...r.told]),
        isFalse,
        reason: system.name,
      );
    }
  });

  test('whatever shape a key is typed in, no text tells it', () async {
    const token = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0a.S5flKxwRJSMeKKF2QT4';
    final shapes = [
      for (final shape in _shapes) (shape, shape.replaceAll('K', _key)),
      for (final shape in ['K', 'https://K/x', 'https://us3r:K/x'])
        ('$shape, a token', shape.replaceAll('K', token)),
    ];
    bool tells(Iterable<Object?> texts) =>
        _leaks(texts) ||
        texts.any((text) {
          final lower = '$text'.toLowerCase();
          return token.toLowerCase().split('.').any(lower.contains);
        });
    final told = <String>[];
    for (final system in ExtensionSystem.values) {
      for (final (shape, typed) in shapes) {
        final r = _Under.of(system);
        final error = await r.refused(typed);
        if (tells([error, error.fault, error.stored, ...r.told])) {
          told.add('${system.name}: $shape');
        }
      }
    }
    expect(told, isEmpty);
  });

  test(
    'a code nobody knows, and a service that turns the lookup away',
    () async {
      for (final system in [
        ExtensionSystem.skystream,
        ExtensionSystem.cloudstream,
      ]) {
        for (final (status, kind, code) in [
          (404, CatalogErrorKind.notARepository, CatalogFaultCode.unknownCode),
          (410, CatalogErrorKind.notARepository, CatalogFaultCode.unknownCode),
          // A page that leads nowhere.
          (200, CatalogErrorKind.notARepository, CatalogFaultCode.unknownCode),
          for (final status in [403, 429, 500, 503])
            (
              status,
              CatalogErrorKind.unreachable,
              CatalogFaultCode.codeServiceBusy,
            ),
          (408, CatalogErrorKind.unreachable, CatalogFaultCode.timeout),
          (451, CatalogErrorKind.unreachable, CatalogFaultCode.refused),
          (511, CatalogErrorKind.unreachable, CatalogFaultCode.noConnection),
        ]) {
          final r = _Under.of(system);
          for (final link in ['cutt.ly/sky-$_key', 'cutt.ly/$_key']) {
            r.route(
              Uri.parse('https://$link'),
              () => (status: status, headers: htmlHeaders, body: const []),
            );
          }
          final error = await r.refused(_key);
          expect(
            error.fault,
            CatalogFault(
              kind: kind,
              code: code,
              number: code == CatalogFaultCode.unknownCode ? null : status,
              host: code == CatalogFaultCode.unknownCode ? null : 'cutt.ly',
            ),
            reason: '${system.name}, $status',
          );
          expect(
            _leaks([
              error,
              error.message,
              error.stored,
              error.subject,
              ...r.told,
            ]),
            isFalse,
            reason: '${system.name}, $status: a text holds the code',
          );
        }
      }
    },
  );
}
