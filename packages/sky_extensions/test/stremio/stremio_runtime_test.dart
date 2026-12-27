// The runtime (plan 2G-5): the add-ons registered and the two built-ins, and
// every call v2's client and screens made but streams (2G-6's): the manifest
// fetch, catalogs, search, the meta chain, subtitles, the IMDb lookup and the
// community directory, with v2's fallback rules (Ruling 2G-8), each request a
// call on the `http` lane (Ruling 2G-7).
//
// Ported from v2: test/core/addons/addon_subtitle_service_test.dart (4),
// community_addons_test.dart (5) and addon_repository_update_test.dart's
// "load fetches nothing" (1), with the rig's fake port as their transport.
// Timing cases run under fake_async with answers under 16 KiB, which parse in
// place; the cases off the isolate run in real time.
import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';

import '../support/registry_reader.dart';
import '../catalog/catalog_rig.dart' show expectBuiltInsideGate;
import 'stremio_rig.dart';
import 'stremio_runtime_rig.dart';

/// What [future] ended with, once it has, for fake_async cases.
final class _Outcome<T> {
  _Outcome(Future<T> future) {
    future.then<void>(
      (value) {
        this.value = value;
        done = true;
      },
      onError: (Object error) {
        this.error = error;
        done = true;
      },
    );
  }

  T? value;
  Object? error;
  bool done = false;
}

/// A catalog answer of films (or [type]) named `Name <id>`.
Map<String, Object?> _items(List<String> ids, {String type = 'movie'}) => {
  'metas': [
    for (final id in ids) {'id': id, 'type': type, 'name': 'Name $id'},
  ],
};

/// A search result as a line: the add-on, then its catalog and items, or its
/// failure.
String _line(CallResult<StremioSearchBatch> result) => switch (result) {
  CallValue<StremioSearchBatch>(:final value) =>
    '${result.extension.label} ${value.catalog.key}: '
        '${value.items.map((i) => '${i.type}:${i.id}').join(' ')}',
  CallError<StremioSearchBatch>(:final failure) =>
    '${result.extension.label} failed: ${failure.message}',
};

/// A search's events as lines, as they came, and whether it closed.
final class _Search {
  _Search(Stream<CallResult<StremioSearchBatch>> stream) {
    subscription = stream.listen(
      (result) => lines.add(_line(result)),
      onDone: () => closed = true,
    );
  }

  late final StreamSubscription<CallResult<StremioSearchBatch>> subscription;
  final lines = <String>[];
  bool closed = false;
}

const _topMovies = StremioCatalog(type: 'movie', id: 'top', name: 'Top');

/// An add-on with a searchable film catalog, meta and streams.
final _films = rigAddonAt(
  'films.invalid',
  catalogs: [
    catalogEntry('movie', 'top', extra: [searchExtra()]),
  ],
);

/// What the directory lists to [r]. Any other end fails the test.
Future<List<StremioCommunityAddon>> _listed(
  RuntimeRig r, {
  bool refresh = false,
}) async => switch (await r.runtime.communityAddons(
  scope: CallScope(),
  refresh: refresh,
)) {
  StremioDirectoryList(:final addons) => addons,
  final other => fail('the directory ended as ${other.runtimeType}'),
};

/// Why the directory didn't load to [r]. Any other end fails the test.
Future<CatalogFault> _directoryFault(
  RuntimeRig r, {
  bool refresh = false,
  Future<bool> Function()? isOffline,
}) async => switch (await r.runtime.communityAddons(
  scope: CallScope(),
  refresh: refresh,
  isOffline: isOffline,
)) {
  StremioDirectoryFailed(:final fault) => fault,
  final other => fail('the directory ended as ${other.runtimeType}'),
};

/// A community directory entry, at a synthetic host (v2's own used
/// `example.com`).
Map<String, Object?> _entry({
  required String id,
  required String name,
  Map<String, Object?>? behaviorHints,
}) => {
  'transportName': 'http',
  'transportUrl': 'https://directory.invalid/$id/manifest.json',
  'manifest': {
    'id': id,
    'name': name,
    'version': '1.0.0',
    'description': 'Test add-on $name',
    'types': const ['movie'],
    'resources': const ['catalog'],
    'catalogs': const [
      {'type': 'movie', 'id': 'top', 'name': 'Top'},
    ],
    'behaviorHints': ?behaviorHints,
  },
};

/// A subtitles answer of one track at [url].
Map<String, Object?> _subtitles(String url) => {
  'subtitles': [
    {'id': '1', 'url': url, 'lang': 'eng'},
  ],
};

/// Cinemeta installed by the person, at its own address.
const _installedCinemeta = RigAddon(StremioBuiltIns.cinemetaUrl, {
  'id': 'com.linvo.cinemeta',
  'name': 'Cinemeta',
  'version': '3.0.14',
  'resources': ['catalog', 'meta'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
});

/// Cinemeta installed by the person, at its own address, serving catalogs
/// but no meta.
const _cinemetaWithoutMeta = RigAddon(StremioBuiltIns.cinemetaUrl, {
  'id': 'com.linvo.cinemeta',
  'name': 'Cinemeta',
  'version': '3.0.14',
  'resources': ['catalog'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
});

/// OpenSubtitles v3 installed by the person, at [url].
RigAddon _installedOpenSubtitles(String url) => RigAddon(url, const {
  'id': 'org.stremio.opensubtitlesv3',
  'name': 'OpenSubtitles v3',
  'version': '1.0.0',
  'resources': ['subtitles'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
});

/// An add-on whose stored address will not parse (a port that is no number),
/// serving everything for every id.
final _broken = StremioAddon(
  id: ExtensionIds.stremio('https://broken.invalid:port/manifest.json'),
  manifestUrl: 'https://broken.invalid:port/manifest.json',
  manifest: StremioManifest.parse(
    rigAddonAt(
      'broken.invalid',
      resources: ['catalog', 'meta', 'subtitles'],
      idPrefixes: [],
      catalogs: [
        catalogEntry('movie', 'top', extra: [searchExtra()]),
      ],
    ).manifest,
  ),
);

void main() {
  group('the registry', () {
    test('registering add-ons fetches nothing', () async {
      // v2's addon_repository_update_test.dart: "loading the add-ons does not
      // start a refresh of its own".
      final r = runtimeRig();
      r.runtime.setAddons([
        addonOf(rigAddon),
        addonOf(rigKeyedAddon),
        addonOf(rigSubtitlesAddon),
      ]);
      await pumpEventQueue();
      expect(r.runtime.addons, hasLength(3));
      expect(r.http.sent, isEmpty);
      expect(r.rig.scheduler.calls, isEmpty);
    });

    test('keeps the add-ons in the order given, the active ones in that '
        'order, and finds one by its id', () {
      final r = runtimeRig();
      final first = addonOf(rigAddon);
      final off = addonOf(rigKeyedAddon, enabled: false);
      final bare = bareAddonOf(rigSubtitlesAddon);
      final last = addonOf(rigAddonAt('last.invalid'));
      r.runtime.setAddons([first, off, bare, last]);

      expect(r.runtime.addons, [first, off, bare, last]);
      expect(r.runtime.enabledAddons, [first, last]);
      expect(r.runtime.addon(off.id), same(off));
      expect(r.runtime.addon(bare.id), same(bare));
      // The built-ins are never registered.
      expect(r.runtime.addon(StremioBuiltIns.cinemeta.id), isNull);
      expect(r.runtime.addons, isNot(contains(StremioBuiltIns.cinemeta)));
    });

    test('an add-on that went away, or whose version changed, loses its kept '
        'answers; one unchanged keeps them', () async {
      final r = runtimeRig();
      final a1 = rigAddonAt('a.invalid');
      final b1 = rigAddonAt('b.invalid');
      final b2 = rigAddonAt('b.invalid', version: '2.0.0');
      for (final rig in [a1, b1]) {
        r.http.json(rig.resource('catalog', 'movie', 'top'), _items(['tt1']));
      }
      Future<void> askBoth() async {
        for (final rig in [a1, b1]) {
          await r.runtime.catalog(addonOf(rig), _topMovies, scope: CallScope());
        }
      }

      int asked(RigAddon rig) =>
          r.http.sentTo(rig.resource('catalog', 'movie', 'top')).length;

      r.runtime.setAddons([addonOf(a1), addonOf(b1)]);
      await askBoth();
      await askBoth();
      expect((asked(a1), asked(b1)), (1, 1));

      r.runtime.setAddons([addonOf(a1), addonOf(b2)]);
      await askBoth();
      expect((asked(a1), asked(b1)), (1, 2));

      r.runtime.setAddons([addonOf(b2)]);
      await askBoth();
      expect((asked(a1), asked(b1)), (2, 2));
    });

    test('invalidate drops one add-on\'s kept answers; clearCache drops '
        'every answer', () async {
      final r = runtimeRig();
      final a = rigAddonAt('a.invalid');
      final b = rigAddonAt('b.invalid');
      for (final rig in [a, b]) {
        r.http.json(rig.resource('catalog', 'movie', 'top'), _items(['tt1']));
      }
      Future<void> ask(RigAddon rig) =>
          r.runtime.catalog(addonOf(rig), _topMovies, scope: CallScope());
      await ask(a);
      await ask(b);

      r.runtime.invalidate(addonOf(a));
      await ask(a);
      await ask(b);
      expect(r.http.requests, hasLength(3));

      r.runtime.clearCache();
      await ask(a);
      await ask(b);
      expect(r.http.requests, hasLength(5));
    });
  });

  group('readiness', () {
    test(
      'a row with no listing is registered, inactive, and asked nothing',
      () async {
        final r = runtimeRig();
        final addons = await StremioAddon.readAll([
          (url: _films.manifestUrl, enabled: true, listing: null),
        ]);
        r.runtime.setAddons(addons);
        final bare = r.runtime.addons.single;
        expect(bare.isActive, isFalse);
        expect(r.runtime.enabledAddons, isEmpty);

        expect(
          await r.runtime.catalog(bare, _topMovies, scope: CallScope()),
          isEmpty,
        );
        expect(
          await r.runtime.meta(
            'movie',
            'qrs:1',
            addonUrl: bare.manifestUrl,
            scope: CallScope(),
          ),
          isNull,
        );
        expect(
          await r.runtime.subtitles(bare, 'movie', 'tt1', scope: CallScope()),
          isEmpty,
        );
        expect(r.runtime.searchCatalogs, isEmpty);
        expect(r.runtime.subtitleSources, [StremioBuiltIns.openSubtitles]);
        expect(r.http.sent, isEmpty);
      },
    );

    test('an add-on switched off is never asked', () async {
      final r = runtimeRig();
      final off = addonOf(
        rigAddonAt(
          'off.invalid',
          resources: ['catalog', 'meta', 'stream', 'subtitles'],
          idPrefixes: [],
          catalogs: [
            catalogEntry('movie', 'top', extra: [searchExtra()]),
          ],
        ),
        enabled: false,
      );
      r.runtime.setAddons([off]);

      expect(
        await r.runtime.catalog(off, _topMovies, scope: CallScope()),
        isEmpty,
      );
      expect(
        await r.runtime.meta(
          'movie',
          'qrs:1',
          addonUrl: off.manifestUrl,
          scope: CallScope(),
        ),
        isNull,
      );
      expect(
        await r.runtime.subtitles(off, 'movie', 'tt1', scope: CallScope()),
        isEmpty,
      );
      expect(r.runtime.searchCatalogs, isEmpty);
      expect(await r.runtime.search('x', scope: CallScope()).toList(), isEmpty);
      expect(r.runtime.subtitleSources, [StremioBuiltIns.openSubtitles]);
      expect(r.http.sent, isEmpty);
    });
  });

  group('fetchManifest', () {
    test('fetches a bare host at its normalised address, always fresh, a '
        'person waiting, its body capped at 1 MiB, in 40 s and as long as a '
        'check takes', () async {
      final r = runtimeRig();
      r.http.text(
        Uri.parse(rigAddon.manifestUrl),
        rigAddon.manifestText,
        headers: jsonHeaders,
      );

      final answer = await r.runtime.fetchManifest(
        'addon.invalid',
        scope: CallScope(),
      );
      await r.runtime.fetchManifest('addon.invalid/', scope: CallScope());

      expect(answer.manifestUrl, 'https://addon.invalid/manifest.json');
      expect(answer.manifest.id, 'invalid.rig.addon');
      expect(answer.manifest.name, 'Rig Add-on');
      // Fresh each time: nothing kept is served.
      expect(r.http.requests.map((q) => '${q.url}'), [
        'https://addon.invalid/manifest.json',
        'https://addon.invalid/manifest.json',
      ]);
      final request = r.http.requests.first;
      expect(request.maxBytes, kStremioManifestMaxBytes);
      expect(request.timeout, const Duration(seconds: 40));
      expect(request.personWaiting, isTrue);
      expect(request.onCheckWait, isNotNull);
      expect(request.checkSource, 'stremio:addon.invalid');
      final call = r.rig.scheduler.calls.first;
      expect(call.extension, rigAddon.id);
      expect(call.priority, CallPriority.onScreen);
      expect(call.timeout, const Duration(seconds: 40));
    });

    // The construction rule (the final review's Stage 3): the parse encodes
    // the listing, so it never runs on the calling isolate.
    test('its answer is read, and its listing built, in the parse worker, '
        'whatever the size: a manifest of a few hundred bytes', () async {
      final r = runtimeRig();
      expect(
        utf8.encode(rigAddon.manifestText).length,
        lessThan(kExtensionHttpHeadBytes),
      );
      r.http.text(
        Uri.parse(rigAddon.manifestUrl),
        rigAddon.manifestText,
        headers: jsonHeaders,
      );
      debugStremioManifestReadOn = null;

      final answer = await r.runtime.fetchManifest(
        rigAddon.manifestUrl,
        scope: CallScope(),
      );

      expect(answer.manifest.id, 'invalid.rig.addon');
      expect(debugStremioManifestReadOn, 'stremio parse');
    });

    test("its listing is built inside the app's one gate", () async {
      final r = runtimeRig();
      r.http.text(
        Uri.parse(rigAddon.manifestUrl),
        rigAddon.manifestText,
        headers: jsonHeaders,
      );
      final answer = await expectBuiltInsideGate(
        () => r.runtime.fetchManifest(rigAddon.manifestUrl, scope: CallScope()),
      );
      expect(answer.listingJson, jsonEncode(rigAddon.manifest));
    });

    test('its listing is the manifest as the add-on served it, every field '
        'kept, re-encoded', () async {
      final r = runtimeRig();
      final served = {
        ...rigAddon.manifest,
        'background': 'https://img.invalid/b.jpg',
        'contactEmail': 'someone@addon.invalid',
        'behaviorHints': {'configurable': true, 'newHint': 7},
        'addonCatalogs': [
          {'type': 'all', 'id': 'more'},
        ],
      };
      r.http.json(Uri.parse(rigAddon.manifestUrl), served);

      final answer = await r.runtime.fetchManifest(
        rigAddon.manifestUrl,
        scope: CallScope(),
      );

      expect(answer.listingJson, jsonEncode(served));
      expect(answer.manifest.behaviorHints.configurable, isTrue);
    });

    test(
      "refuses an address that isn't an add-on's, sending nothing",
      () async {
        final r = runtimeRig();
        for (final address in ['localhost:11470', '', 'http://nodot/x']) {
          final failure = await failureOf(
            r.runtime.fetchManifest(address, scope: CallScope()),
          );
          expect(failure, failedWith('that is not an add-on address'));
          expect(failure.extension, ExtensionIds.stremio(address));
        }
        expect(r.http.sent, isEmpty);
        expect(r.rig.scheduler.calls, isEmpty);
      },
    );

    test('a 404, or an answer that is no manifest, is "no add-on manifest at '
        'that address"', () async {
      final r = runtimeRig();
      r.http.json(Uri.parse('https://list.invalid/manifest.json'), <Object?>[]);
      r.http.json(Uri.parse('https://named.invalid/manifest.json'), {
        'name': 'Neither an id nor a resource',
      });
      for (final address in [
        'https://missing.invalid/manifest.json',
        'https://list.invalid/manifest.json',
        'https://named.invalid/manifest.json',
      ]) {
        final failure = await failureOf(
          r.runtime.fetchManifest(address, scope: CallScope()),
        );
        expect(failure, failedWith('no add-on manifest at that address'));
        expect(failure.extension, ExtensionIds.stremio(address));
      }
      expect(r.http.requests, hasLength(3));
    });

    test("2H's update pass, in the background, has nobody waiting, and "
        '20 s', () async {
      final r = runtimeRig();
      r.http.json(Uri.parse(rigAddon.manifestUrl), rigAddon.manifest);
      await r.runtime.fetchManifest(
        rigAddon.manifestUrl,
        scope: CallScope(),
        priority: CallPriority.background,
      );
      expect(r.http.requests.single.personWaiting, isFalse);
      expect(r.http.requests.single.onCheckWait, isNull);
      expect(r.http.requests.single.timeout, const Duration(seconds: 20));
      final call = r.rig.scheduler.calls.single;
      expect(call.priority, CallPriority.background);
      expect(call.timeout, const Duration(seconds: 20));
    });
  });

  group('a catalog', () {
    test(
      'is asked with its extras, in 20 s, nobody waiting, and read',
      () async {
        final r = runtimeRig();
        final addon = addonOf(_films);
        final url = _films.resource(
          'catalog',
          'movie',
          'top',
          extra: {'genre': 'Action', 'skip': '100'},
        );
        r.http.json(url, _items(['tt1', 'tt2']));

        final items = await r.runtime.catalog(
          addon,
          _topMovies,
          extra: {'genre': 'Action', 'skip': '100'},
          scope: CallScope(),
        );

        expect(items.map((i) => i.id), ['tt1', 'tt2']);
        expect(
          Uri.decodeComponent(r.http.requests.single.url.path),
          '/catalog/movie/top/genre=Action&skip=100.json',
        );
        expect(r.http.requests.single.timeout, const Duration(seconds: 20));
        expect(r.http.requests.single.personWaiting, isFalse);
      },
    );

    test('is empty when the add-on has nothing there', () async {
      final r = runtimeRig();
      expect(
        await r.runtime.catalog(
          addonOf(_films),
          _topMovies,
          scope: CallScope(),
        ),
        isEmpty,
      );
      expect(r.http.requests, hasLength(1));
    });

    test('of an add-on that is not active is empty, asking nothing', () async {
      final r = runtimeRig();
      for (final addon in [
        addonOf(_films, enabled: false),
        bareAddonOf(_films),
      ]) {
        expect(
          await r.runtime.catalog(addon, _topMovies, scope: CallScope()),
          isEmpty,
        );
      }
      expect(r.http.sent, isEmpty);
    });

    test("of the built-in Cinemeta is asked at Cinemeta's address", () async {
      final r = runtimeRig();
      final cinemeta = StremioBuiltIns.cinemeta;
      r.http.json(cinemetaResource('catalog', 'movie', 'top'), _items(['tt9']));
      final items = await r.runtime.catalog(
        cinemeta,
        cinemeta.manifest!.catalogs.first,
        scope: CallScope(),
      );
      expect(items.single.id, 'tt9');
    });
  });

  group("a catalog's page", () {
    test('has its items and how many entries the add-on sent, those it could '
        'not read too', () async {
      final r = runtimeRig();
      final url = _films.resource(
        'catalog',
        'movie',
        'top',
        extra: {'skip': '100'},
      );
      r.http.json(url, {
        'metas': [
          {'id': 'tt1', 'type': 'movie', 'name': 'One'},
          {'id': 'tt2', 'type': 'movie'},
          'junk',
        ],
      });

      final page = await r.runtime.catalogPage(
        addonOf(_films),
        _topMovies,
        extra: {'skip': '100'},
        scope: CallScope(),
        priority: CallPriority.background,
      );

      expect(page.items.map((i) => i.id), ['tt1']);
      expect(page.sent, 3);
      final asked = r.http.requests.single;
      expect(asked.url, url);
      expect(asked.timeout, const Duration(seconds: 20));
      expect(asked.personWaiting, isFalse);
      expect(r.rig.scheduler.calls.single.priority, CallPriority.background);
    });

    test("shares its answer with the catalog's items and with a search at the "
        'same address', () async {
      final r = runtimeRig();
      final addon = addonOf(_films);
      r.runtime.setAddons([addon]);
      r.http.json(
        _films.resource('catalog', 'movie', 'top'),
        _items(['tt1', 'tt2']),
      );
      r.http.json(
        _films.resource('catalog', 'movie', 'top', extra: {'search': 'one'}),
        _items(['tt1']),
      );

      final page = await r.runtime.catalogPage(
        addon,
        _topMovies,
        scope: CallScope(),
      );
      final items = await r.runtime.catalog(
        addon,
        _topMovies,
        scope: CallScope(),
      );
      expect(items, page.items);
      expect(r.http.requests, hasLength(1));

      await r.runtime.search('one', scope: CallScope()).toList();
      final found = await r.runtime.catalogPage(
        addon,
        _topMovies,
        extra: {'search': 'one'},
        scope: CallScope(),
      );
      expect(found.items.map((i) => i.id), ['tt1']);
      expect(r.http.requests, hasLength(2));
    });

    test('asked while a search asks the same address joins it', () async {
      final r = runtimeRig(laneLimit: 4);
      final addon = addonOf(_films);
      r.runtime.setAddons([addon]);
      final held = r.http.hold(
        _films.resource('catalog', 'movie', 'top', extra: {'search': 'one'}),
      );

      final search = r.runtime.search('one', scope: CallScope()).toList();
      final page = r.runtime.catalogPage(
        addon,
        _topMovies,
        extra: {'search': 'one'},
        scope: CallScope(),
      );
      await pumpEventQueue();
      held.complete(FakeStremioAnswer.json(_items(['tt1'])));

      expect((await page).items.single.id, 'tt1');
      expect((await search).map(_line), [
        'stremio:films.invalid movie/top: movie:tt1',
      ]);
      expect(r.http.requests, hasLength(1));
    });

    test('is empty, nothing sent, where the add-on has nothing, or is not '
        'active', () async {
      final r = runtimeRig();
      final missing = await r.runtime.catalogPage(
        addonOf(_films),
        _topMovies,
        scope: CallScope(),
      );
      expect(missing.items, isEmpty);
      expect(missing.sent, 0);
      expect(r.http.requests, hasLength(1));

      final off = await r.runtime.catalogPage(
        addonOf(_films, enabled: false),
        _topMovies,
        scope: CallScope(),
      );
      expect(off.items, isEmpty);
      expect(off.sent, 0);
      expect(r.http.requests, hasLength(1));
    });

    test('is refused once the runtime is closed', () async {
      final r = runtimeRig();
      await r.runtime.close();
      expect(
        await failureOf(
          r.runtime.catalogPage(
            addonOf(_films),
            _topMovies,
            scope: CallScope(),
          ),
        ),
        isA<ExtensionCancelled>(),
      );
      expect(r.http.sent, isEmpty);
    });
  });

  group('the catalogs a search asks', () {
    test("are the enabled add-ons' catalogs that take a search and nothing "
        "else they need, round-robin; Cinemeta's are not among them", () {
      final r = runtimeRig();
      final a = rigAddonAt(
        'a.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
          catalogEntry(
            'movie',
            'by-genre',
            extra: [
              searchExtra(),
              {'name': 'genre', 'isRequired': true},
            ],
          ),
          catalogEntry(
            'series',
            'search-only',
            extra: [searchExtra(required: true)],
          ),
          catalogEntry('movie', 'plain'),
        ],
      );
      final b = rigAddonAt(
        'b.invalid',
        catalogs: [
          catalogEntry(
            'series',
            'top',
            extra: [
              searchExtra(),
              {'name': 'skip', 'isRequired': true},
            ],
          ),
        ],
      );
      final off = rigAddonAt(
        'off.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
        ],
      );
      final noResource = rigAddonAt(
        'rows.invalid',
        resources: ['meta'],
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([
        addonOf(a),
        addonOf(off, enabled: false),
        addonOf(noResource),
        addonOf(b),
      ]);

      expect(
        r.runtime.searchCatalogs.map(
          (entry) => '${entry.$1.id.label} ${entry.$2.key}',
        ),
        // Round-robin across the add-ons (the final review's M5).
        [
          'stremio:a.invalid movie/top',
          'stremio:b.invalid series/top',
          'stremio:a.invalid series/search-only',
        ],
      );
    });

    // The final review's M5: an add-on's searchable catalogs went to the lane
    // together, ahead of the next add-on's, so one with many dead ones held a
    // search for minutes before any other add-on was asked.
    test('are taken round-robin across the add-ons: the first of each, then '
        'the second of each, and so on', () {
      final r = runtimeRig();
      RigAddon searchable(String host, int count) => rigAddonAt(
        host,
        catalogs: [
          for (var i = 1; i <= count; i++)
            catalogEntry('movie', 'c$i', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([
        addonOf(searchable('a.invalid', 3)),
        addonOf(searchable('b.invalid', 1)),
        addonOf(searchable('c.invalid', 2)),
      ]);
      expect(
        r.runtime.searchCatalogs.map(
          (entry) => '${entry.$1.id.label} ${entry.$2.id}',
        ),
        [
          'stremio:a.invalid c1',
          'stremio:b.invalid c1',
          'stremio:c.invalid c1',
          'stremio:a.invalid c2',
          'stremio:c.invalid c2',
          'stremio:a.invalid c3',
        ],
      );
    });

    test('take at most 32 searchable catalogs from one manifest', () {
      final r = runtimeRig();
      final many = rigAddonAt(
        'many.invalid',
        catalogs: [
          for (var i = 0; i < 40; i++)
            catalogEntry('movie', 'c$i', extra: [searchExtra()]),
        ],
      );
      final one = rigAddonAt(
        'one.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([addonOf(many), addonOf(one)]);
      final taken = r.runtime.searchCatalogs;
      expect(taken, hasLength(33));
      expect(
        [
          for (final (addon, catalog) in taken)
            if (addon.id == many.id) catalog.id,
        ],
        [for (var i = 0; i < 32; i++) 'c$i'],
      );
      expect(taken[1].$1.id, one.id, reason: 'second, not 41st');
    });

    test("are Cinemeta's when no enabled catalog takes a search alone, and "
        'some enabled add-on serves streams', () {
      final r = runtimeRig();
      final streams = rigAddonAt('streams.invalid', resources: ['stream']);
      final needsGenre = rigAddonAt(
        'genre.invalid',
        resources: ['catalog'],
        catalogs: [
          catalogEntry(
            'movie',
            'top',
            extra: [
              searchExtra(),
              {'name': 'genre', 'isRequired': true},
            ],
          ),
        ],
      );
      final offSearch = rigAddonAt(
        'off.invalid',
        resources: ['catalog'],
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([
        addonOf(needsGenre),
        addonOf(offSearch, enabled: false),
        addonOf(streams),
      ]);

      final cinemeta = StremioBuiltIns.cinemeta;
      expect(
        r.runtime.searchCatalogs.map((entry) => (entry.$1, entry.$2.key)),
        [(cinemeta, 'movie/top'), (cinemeta, 'series/top')],
      );
    });

    test('are none when no enabled catalog takes a search alone and no '
        'enabled add-on serves streams', () {
      final r = runtimeRig();
      final rows = rigAddonAt(
        'rows.invalid',
        resources: ['catalog', 'meta'],
        catalogs: [catalogEntry('movie', 'top')],
      );
      final offStreams = rigAddonAt('off.invalid', resources: ['stream']);
      final bareStreams = rigAddonAt('bare.invalid', resources: ['stream']);
      r.runtime.setAddons([
        addonOf(rows),
        addonOf(offStreams, enabled: false),
        bareAddonOf(bareStreams),
      ]);
      expect(r.runtime.searchCatalogs, isEmpty);

      r.runtime.setAddons(const []);
      expect(r.runtime.searchCatalogs, isEmpty);
    });
  });

  group('a search', () {
    test('asks each catalog with the search, in 12 s, on screen, and gives '
        'each answer as it comes, each title once in it', () async {
      final r = runtimeRig(laneLimit: 4);
      final a = rigAddonAt(
        'a.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
          catalogEntry('series', 'top', extra: [searchExtra()]),
        ],
      );
      final b = rigAddonAt(
        'b.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([addonOf(a), addonOf(b)]);
      Uri searched(RigAddon rig, String type) =>
          rig.resource('catalog', type, 'top', extra: {'search': 'the wire'});
      final aMovies = r.http.hold(searched(a, 'movie'));
      final aShows = r.http.hold(searched(a, 'series'));
      final bMovies = r.http.hold(searched(b, 'movie'));

      final scope = CallScope();
      final search = _Search(r.runtime.search('  the wire ', scope: scope));
      await pumpEventQueue();
      expect(r.http.requests, hasLength(3));
      expect(search.lines, isEmpty);

      bMovies.complete(FakeStremioAnswer.json(_items(['tt1', 'tt4'])));
      await pumpEventQueue();
      aMovies.complete(FakeStremioAnswer.json(_items(['tt1', 'tt2', 'tt2'])));
      await pumpEventQueue();
      expect(search.closed, isFalse);
      aShows.complete(
        FakeStremioAnswer.json(_items(['tt2', 'tt3'], type: 'series')),
      );
      await pumpEventQueue();

      expect(search.lines, [
        'stremio:b.invalid movie/top: movie:tt1 movie:tt4',
        // tt2 twice in one answer is once.
        'stremio:a.invalid movie/top: movie:tt1 movie:tt2',
        // A show is not the film of the same id.
        'stremio:a.invalid series/top: series:tt2 series:tt3',
      ]);
      expect(search.closed, isTrue);
      for (final request in r.http.requests) {
        expect(request.url.path, endsWith('/search=the%20wire.json'));
        expect(request.timeout, const Duration(seconds: 12));
        expect(request.personWaiting, isFalse);
      }
      expect(r.rig.scheduler.calls.map((c) => c.priority).toSet(), {
        CallPriority.onScreen,
      });
      // The caller's scope keeps nothing of a search that is over.
      expect(scope.debugChildCount, 0);
    });

    test("its requests go to the lane round-robin: on one slot, each add-on's "
        "first catalog is asked before any add-on's second", () async {
      final r = runtimeRig();
      final a = rigAddonAt(
        'a.invalid',
        catalogs: [
          catalogEntry('movie', 'one', extra: [searchExtra()]),
          catalogEntry('movie', 'two', extra: [searchExtra()]),
        ],
      );
      final b = rigAddonAt(
        'b.invalid',
        catalogs: [
          catalogEntry('movie', 'one', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([addonOf(a), addonOf(b)]);
      await r.runtime.search('x', scope: CallScope()).toList();
      expect(
        r.http.requests.map((q) => '${q.url.host} ${q.url.pathSegments[2]}'),
        ['a.invalid one', 'b.invalid one', 'a.invalid two'],
      );
    });

    test("each answer says which list it is, whichever comes first, and has "
        'all of its titles: two lists may both give one', () async {
      // Whoever shows the lists together takes such a title once. Cut here, it
      // would stand where the faster list has it.
      final r = runtimeRig();
      final a = rigAddonAt(
        'a.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
          catalogEntry('movie', 'new', extra: [searchExtra()]),
        ],
      );
      final b = rigAddonAt(
        'b.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([addonOf(a), addonOf(b)]);
      Uri searched(RigAddon rig, String id) =>
          rig.resource('catalog', 'movie', id, extra: {'search': 'x'});
      r.http.json(searched(a, 'top'), _items(['tt1', 'tt2']));
      r.http.json(searched(a, 'new'), _items(['tt1', 'tt3']));
      r.http.json(searched(b, 'top'), _items(['tt1']));

      final results = await r.runtime.search('x', scope: CallScope()).toList();

      // Asked round-robin across the add-ons (the final review's M5), so b's
      // first catalog answers before a's second.
      expect(results.map(_line), [
        'stremio:a.invalid movie/top: movie:tt1 movie:tt2',
        'stremio:b.invalid movie/top: movie:tt1',
        'stremio:a.invalid movie/new: movie:tt1 movie:tt3',
      ]);

      // Where all three are asked at once, with a's first the last to answer.
      final wide = runtimeRig(laneLimit: 3);
      wide.runtime.setAddons([addonOf(a), addonOf(b)]);
      final slow = wide.http.hold(searched(a, 'top'));
      wide.http.json(searched(a, 'new'), _items(['tt1']));
      wide.http.json(searched(b, 'top'), _items(['tt1']));
      final places = <(String, int)>[];
      final search = wide.runtime.search('x', scope: CallScope());
      await search.forEach((result) {
        final batch = (result as CallValue<StremioSearchBatch>).value;
        places.add((
          '${batch.addon.id.label} ${batch.catalog.key}',
          batch.place,
        ));
        // The other two are in.
        if (places.length == 2) {
          slow.complete(FakeStremioAnswer.json(_items(['tt1'])));
        }
      });
      expect(places, [
        ('stremio:b.invalid movie/top', 1),
        ('stremio:a.invalid movie/new', 2),
        ('stremio:a.invalid movie/top', 0),
      ]);
    });

    test("a catalog's failure is its add-on's error; the others still "
        'answer, and an absent answer gives an empty batch', () async {
      final r = runtimeRig();
      final a = rigAddonAt(
        'a.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
        ],
      );
      final b = rigAddonAt(
        'b.invalid',
        catalogs: [
          catalogEntry('movie', 'top', extra: [searchExtra()]),
          catalogEntry('series', 'top', extra: [searchExtra()]),
        ],
      );
      r.runtime.setAddons([addonOf(a), addonOf(b)]);
      r.http.answer(
        a.resource('catalog', 'movie', 'top', extra: {'search': 'x'}),
        FakeStremioAnswer(status: 500),
      );
      r.http.json(
        b.resource('catalog', 'movie', 'top', extra: {'search': 'x'}),
        _items(['tt1']),
      );

      final results = await r.runtime.search('x', scope: CallScope()).toList();

      expect(results.map(_line), [
        'stremio:a.invalid failed: HTTP 500 from a.invalid',
        'stremio:b.invalid movie/top: movie:tt1',
        'stremio:b.invalid series/top: ',
      ]);
      final error = results.first as CallError<StremioSearchBatch>;
      expect(error.extension, a.id);
      expect(error.failure, isA<ExtensionFailed>());
      final batch = (results[1] as CallValue<StremioSearchBatch>).value;
      expect(batch.addon.id, b.id);
      expect(batch.catalog.key, 'movie/top');
    });

    test("cancelling the subscription cancels what is left, and gives "
        'nothing more', () async {
      final r = runtimeRig(laneLimit: 4);
      r.runtime.setAddons([addonOf(_films)]);
      r.http.hold(
        _films.resource('catalog', 'movie', 'top', extra: {'search': 'x'}),
      );
      final scope = CallScope();
      final search = _Search(r.runtime.search('x', scope: scope));
      await pumpEventQueue();
      expect(r.http.sent.single.cancelledWhileHeld, isFalse);

      await search.subscription.cancel();
      await pumpEventQueue();

      expect(r.http.sent.single.cancelledWhileHeld, isTrue);
      expect(search.lines, isEmpty);
      // The caller's own scope is left alone, and keeps nothing.
      expect(scope.isCancelled, isFalse);
      expect(scope.debugChildCount, 0);
      expect(r.rig.log.warnings, isEmpty);
    });

    test("cancelling the caller's scope ends it with nothing given", () async {
      final r = runtimeRig(laneLimit: 4);
      r.runtime.setAddons([addonOf(_films)]);
      r.http.hold(
        _films.resource('catalog', 'movie', 'top', extra: {'search': 'x'}),
      );
      final scope = CallScope();
      final search = _Search(r.runtime.search('x', scope: scope));
      await pumpEventQueue();

      scope.cancel();
      await pumpEventQueue();

      expect(r.http.sent.single.cancelledWhileHeld, isTrue);
      expect(search.lines, isEmpty);
      expect(search.closed, isTrue);
    });

    test('starts asking only when it is listened to, and a blank search asks '
        'nothing', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_films)]);
      final stream = r.runtime.search('x', scope: CallScope());
      await pumpEventQueue();
      expect(r.http.sent, isEmpty);
      await stream.toList();
      expect(r.http.sent, hasLength(1));

      expect(
        await r.runtime.search('   ', scope: CallScope()).toList(),
        isEmpty,
      );
      expect(r.http.sent, hasLength(1));
    });

    test("asks Cinemeta's catalogs when the rule falls back to them", () async {
      final r = runtimeRig();
      r.runtime.setAddons([
        addonOf(rigAddonAt('streams.invalid', resources: ['stream'])),
      ]);
      r.http.json(
        cinemetaResource('catalog', 'movie', 'top', extra: {'search': 'x'}),
        _items(['tt1']),
      );

      final results = await r.runtime.search('x', scope: CallScope()).toList();

      expect(results.map(_line), [
        'stremio:v3-cinemeta.strem.io movie/top: movie:tt1',
        'stremio:v3-cinemeta.strem.io series/top: ',
      ]);
      expect(
        (results.first as CallValue<StremioSearchBatch>).value.addon,
        same(StremioBuiltIns.cinemeta),
      );
    });
  });

  // Plan 2J-6 (Ruling 2J-5): the search fan-out narrows a retry, or a newly
  // ready add-on, to those add-ons with `only`, and paces the catalogs on the
  // http lane with its pacer.
  group('a search narrowed and paced (plan 2J-6)', () {
    /// An add-on at [host] with [count] catalogs that take a search.
    RigAddon searchable(String host, int count) => rigAddonAt(
      host,
      catalogs: [
        for (var i = 1; i <= count; i++)
          catalogEntry('movie', 'c$i', extra: [searchExtra()]),
      ],
    );

    /// The address [entry]'s catalog is searched at for [query].
    Uri searchedAt((StremioAddon, StremioCatalog) entry, String query) =>
        StremioAddress.resourceUrl(
          entry.$1.manifestUrl,
          resource: 'catalog',
          type: entry.$2.type,
          id: entry.$2.id,
          extra: {'search': query},
        );

    test("search narrowed by only asks only those add-ons' catalogs, "
        "Cinemeta's when named", () async {
      final r = runtimeRig(laneLimit: 4);
      final a = searchable('a.invalid', 2);
      final b = searchable('b.invalid', 1);
      final c = searchable('c.invalid', 1);
      r.runtime.setAddons([addonOf(a), addonOf(b), addonOf(c)]);

      final results = await r.runtime
          .search('x', scope: CallScope(), only: {a.id, c.id})
          .toList();
      expect(
        r.http.requests.map((q) => '${q.url.host} ${q.url.pathSegments[2]}'),
        unorderedEquals(['a.invalid c1', 'a.invalid c2', 'c.invalid c1']),
      );
      expect(results.map((result) => result.extension).toSet(), {a.id, c.id});
      // Narrowed to none, it asks nothing.
      expect(
        await r.runtime
            .search('y', scope: CallScope(), only: const <ExtensionId>{})
            .toList(),
        isEmpty,
      );
      expect(r.http.requests, hasLength(3));

      // Cinemeta's catalogs, the fallback while no enabled add-on has one,
      // when it is named; nothing when another add-on is.
      final streams = rigAddonAt('streams.invalid', resources: ['stream']);
      r.runtime.setAddons([addonOf(streams)]);
      final cinemeta = StremioBuiltIns.cinemeta;
      final fallback = await r.runtime
          .search('z', scope: CallScope(), only: {cinemeta.id})
          .toList();
      expect(
        r.http.requests.skip(3).map((q) => q.url),
        unorderedEquals([
          cinemetaResource('catalog', 'movie', 'top', extra: {'search': 'z'}),
          cinemetaResource('catalog', 'series', 'top', extra: {'search': 'z'}),
        ]),
      );
      expect(fallback.map((result) => result.extension).toSet(), {cinemeta.id});
      expect(
        await r.runtime
            .search('w', scope: CallScope(), only: {streams.id})
            .toList(),
        isEmpty,
      );
      expect(r.http.requests, hasLength(5));
    });

    test('searchCatalogsFor is what search asks', () async {
      // One slot, so the requests go out in the order they are asked.
      final r = runtimeRig();
      final a = searchable('a.invalid', 2);
      final b = searchable('b.invalid', 1);
      final c = searchable('c.invalid', 3);
      r.runtime.setAddons([addonOf(a), addonOf(b), addonOf(c)]);

      expect(
        r.runtime.searchCatalogsFor(null).map((e) => (e.$1.id, e.$2.key)),
        r.runtime.searchCatalogs.map((e) => (e.$1.id, e.$2.key)),
      );
      expect(
        r.runtime
            .searchCatalogsFor({a.id, c.id})
            .map((e) => '${e.$1.id.label} ${e.$2.id}'),
        [
          'stremio:a.invalid c1',
          'stremio:c.invalid c1',
          'stremio:a.invalid c2',
          'stremio:c.invalid c2',
          'stremio:c.invalid c3',
        ],
      );
      for (final (query, only) in [
        ('q1', null),
        ('q2', {a.id, c.id}),
        ('q3', {b.id}),
      ]) {
        final before = r.http.requests.length;
        await r.runtime.search(query, scope: CallScope(), only: only).toList();
        expect(r.http.requests.skip(before).map((q) => q.url), [
          for (final entry in r.runtime.searchCatalogsFor(only))
            searchedAt(entry, query),
        ], reason: 'narrowed to $only');
      }
    });

    test("with a pacer, at most the http lane's slots of a search are asked "
        'at once', () async {
      final r = runtimeRig(laneLimit: 2);
      final a = searchable('a.invalid', 5);
      r.runtime.setAddons([addonOf(a)]);
      final catalogs = r.runtime.searchCatalogs;
      final held = [
        for (final entry in catalogs) r.http.hold(searchedAt(entry, 'x')),
      ];
      final pacer = FanOutPacer(r.rig.scheduler);

      final search = _Search(
        r.runtime.search('x', scope: CallScope(), pacer: pacer),
      );
      await pumpEventQueue();
      // Two asked, as the lane has two slots; the pacer holds the other
      // three, and none waits in the scheduler's queue.
      expect(r.http.requests.map((q) => q.url), [
        searchedAt(catalogs[0], 'x'),
        searchedAt(catalogs[1], 'x'),
      ]);
      expect(r.rig.scheduler.calls, hasLength(2));
      expect(r.rig.scheduler.stats.queued(ExtensionLane.http), 0);
      expect(pacer.debugInside(ExtensionLane.http), 2);
      expect(pacer.debugWaiting(ExtensionLane.http), 3);

      // The next is asked as one ends.
      held[1].complete(FakeStremioAnswer.json(_items(['tt2'])));
      await pumpEventQueue();
      expect(
        r.http.requests.map((q) => q.url).last,
        searchedAt(catalogs[2], 'x'),
      );
      expect(r.rig.scheduler.calls, hasLength(3));
      expect(pacer.debugWaiting(ExtensionLane.http), 2);
      for (final i in [0, 2, 3, 4]) {
        // One catalog fails: its place is given back once, as an answer's is
        // (Ruling 2J-44 (1)).
        held[i].complete(
          i == 3
              ? FakeStremioAnswer(status: 500)
              : FakeStremioAnswer.json(_items(['tt$i'])),
        );
        await pumpEventQueue();
        expect(r.rig.scheduler.stats.queued(ExtensionLane.http), 0);
      }
      expect(search.closed, isTrue);
      expect(search.lines, hasLength(5));
      expect(
        search.lines,
        contains('stremio:a.invalid failed: HTTP 500 from a.invalid'),
      );
      expect(pacer.debugInside(ExtensionLane.http), 0);
      expect(pacer.debugWaiting(ExtensionLane.http), 0);

      // A cancel takes the waiters out, and gives no event.
      for (final entry in catalogs) {
        r.http.hold(searchedAt(entry, 'y'));
      }
      final scope = CallScope();
      final cancelled = _Search(
        r.runtime.search('y', scope: scope, pacer: pacer),
      );
      await pumpEventQueue();
      expect(pacer.debugWaiting(ExtensionLane.http), 3);
      scope.cancel();
      await pumpEventQueue();
      expect(cancelled.lines, isEmpty);
      expect(cancelled.closed, isTrue);
      expect(pacer.debugInside(ExtensionLane.http), 0);
      expect(pacer.debugWaiting(ExtensionLane.http), 0);
    });
  });

  group('a meta', () {
    // Each takes IMDb ids and a scraper's own (`qrs:`), never kitsu's.
    final listing = rigAddonAt(
      'listing.invalid',
      resources: ['meta'],
      idPrefixes: ['tt', 'qrs'],
    );
    final second = rigAddonAt(
      'second.invalid',
      resources: ['meta'],
      idPrefixes: ['tt', 'qrs'],
    );
    final third = rigAddonAt(
      'third.invalid',
      resources: ['meta'],
      idPrefixes: ['tt', 'qrs'],
    );
    final seriesOnly = rigAddonAt(
      'series.invalid',
      resources: ['meta'],
      types: ['series'],
      idPrefixes: ['qrs'],
    );
    final noMeta = rigAddonAt('nometa.invalid', resources: ['catalog']);
    final kitsu = rigAddonAt(
      'kitsu.invalid',
      resources: ['meta'],
      idPrefixes: ['kitsu'],
    );
    final off = rigAddonAt('off.invalid', resources: ['meta']);

    /// An add-on that takes a show by each of its three names.
    RigAddon threeNames(String host) => rigAddonAt(
      host,
      resources: ['meta'],
      types: ['series', 'tv', 'show'],
      idPrefixes: [],
    );

    test('asks the add-on that listed the title first, in 40 s, then every '
        'other enabled one with meta that takes the id, in order, then '
        'Cinemeta for a tt id, each in 12 s', () async {
      final r = runtimeRig();
      r.runtime.setAddons([
        addonOf(second),
        addonOf(noMeta),
        addonOf(listing),
        addonOf(kitsu),
        addonOf(off, enabled: false),
        bareAddonOf(rigAddonAt('bare.invalid', resources: ['meta'])),
        addonOf(third),
      ]);

      final meta = await r.runtime.meta(
        'movie',
        'tt0111161',
        // As a history item may hold it: matched once normalised.
        addonUrl: 'listing.invalid/',
        scope: CallScope(),
      );

      expect(meta, isNull);
      expect(r.http.requests.map((q) => (q.url.host, q.timeout?.inSeconds)), [
        ('listing.invalid', 40),
        ('second.invalid', 12),
        ('third.invalid', 12),
        ('v3-cinemeta.strem.io', 12),
      ]);
      expect(r.rig.scheduler.calls.map((c) => c.timeout.inSeconds), [
        40,
        12,
        12,
        12,
      ]);
      expect(pathsAsked(r.http).toSet(), {'/meta/movie/tt0111161.json'});
    });

    test('says whom it asks, in that order, asking nobody', () async {
      final r = runtimeRig();
      final channels = rigAddonAt(
        'channels.invalid',
        resources: ['meta'],
        types: ['tv'],
      );
      r.runtime.setAddons([
        addonOf(second),
        addonOf(noMeta),
        addonOf(listing),
        addonOf(kitsu),
        addonOf(channels),
        addonOf(off, enabled: false),
      ]);
      List<String> whom(String id, {String? addonUrl}) => [
        for (final addon in r.runtime.metaSourcesOf(
          'movie',
          id,
          addonUrl: addonUrl,
        ))
          Uri.parse(addon.manifestUrl).host,
      ];
      expect(whom('tt1', addonUrl: 'listing.invalid/'), [
        'listing.invalid',
        'second.invalid',
        'v3-cinemeta.strem.io',
      ]);
      await r.runtime.meta(
        'movie',
        'tt1',
        addonUrl: 'listing.invalid/',
        scope: CallScope(),
      );
      expect(
        r.http.requests.map((q) => q.url.host),
        whom('tt1', addonUrl: 'listing.invalid/'),
      );
      expect(whom('kitsu:1'), contains('kitsu.invalid'));
      expect(whom('kitsu:1'), isNot(contains('v3-cinemeta.strem.io')));
    });

    test('with no listing add-on, every enabled one with meta is asked in '
        'order, in 12 s', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(second), addonOf(listing)]);
      await r.runtime.meta('movie', 'tt1', scope: CallScope());
      expect(r.http.requests.map((q) => (q.url.host, q.timeout?.inSeconds)), [
        ('second.invalid', 12),
        ('listing.invalid', 12),
        ('v3-cinemeta.strem.io', 12),
      ]);
    });

    test('the built-in Cinemeta, when it listed the title, is given 40 s, '
        'and still comes last', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(second)]);
      await r.runtime.meta(
        'movie',
        'tt1',
        addonUrl: StremioBuiltIns.cinemetaUrl,
        scope: CallScope(),
      );
      expect(r.http.requests.map((q) => (q.url.host, q.timeout?.inSeconds)), [
        ('second.invalid', 12),
        ('v3-cinemeta.strem.io', 40),
      ]);
    });

    test('the first meta found wins: nothing after it is asked', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(listing), addonOf(second), addonOf(third)]);
      r.http.json(
        second.resource('meta', 'movie', 'tt1'),
        metaBody('tt1', name: 'Found'),
      );

      final meta = await r.runtime.meta(
        'movie',
        'tt1',
        addonUrl: listing.manifestUrl,
        scope: CallScope(),
      );

      expect(meta?.meta.name, 'Found');
      expect(meta?.addon.id, second.id);
      expect(r.http.requests.map((q) => q.url.host), [
        'listing.invalid',
        'second.invalid',
      ]);
    });

    test("each of an add-on's types is asked in turn: an absent answer, or a "
        'failure, goes on to the next', () async {
      final r = runtimeRig();
      final shows = threeNames('shows.invalid');
      r.runtime.setAddons([addonOf(shows)]);
      r.http.answer(
        shows.resource('meta', 'tv', 'qrs:1'),
        FakeStremioAnswer(status: 500),
      );
      r.http.json(
        shows.resource('meta', 'show', 'qrs:1'),
        metaBody('qrs:1', name: 'As a show'),
      );

      final meta = await r.runtime.meta('series', 'qrs:1', scope: CallScope());

      expect(meta?.meta.name, 'As a show');
      expect(pathsAsked(r.http), [
        '/meta/series/qrs:1.json',
        '/meta/tv/qrs:1.json',
        '/meta/show/qrs:1.json',
      ]);
    });

    test("a timeout skips the rest of that add-on's types, and the chain goes "
        'on', () {
      fakeAsync((async) {
        final r = runtimeRig(clock: async.getClock(DateTime(2026)));
        final slow = threeNames('slow.invalid');
        final next = threeNames('next.invalid');
        r.runtime.setAddons([addonOf(slow), addonOf(next)]);
        r.http.hold(slow.resource('meta', 'series', 'qrs:1'));
        r.http.json(
          next.resource('meta', 'series', 'qrs:1'),
          metaBody('qrs:1', name: 'From next'),
        );

        final outcome = _Outcome(
          r.runtime.meta(
            'series',
            'qrs:1',
            addonUrl: slow.manifestUrl,
            scope: CallScope(),
          ),
        );
        async.elapse(const Duration(seconds: 39));
        expect(outcome.done, isFalse);
        async.elapse(const Duration(seconds: 2));

        expect(outcome.value?.meta.name, 'From next');
        expect(outcome.value?.addon.id, next.id);
        expect(r.http.requests.map((q) => '${q.url.host} ${q.url.path}'), [
          'slow.invalid /meta/series/qrs%3A1.json',
          'next.invalid /meta/series/qrs%3A1.json',
        ]);
        expect(r.http.sent.first.cancelledWhileHeld, isTrue);
        r.closeIn(async);
      });
    });

    test('null when every request answered absent; otherwise the first '
        'failure in chain order', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(listing), addonOf(second), addonOf(third)]);
      expect(
        await r.runtime.meta('movie', 'kitsu:1', scope: CallScope()),
        isNull,
      );
      expect(r.http.requests, isEmpty, reason: 'none takes a kitsu id');

      r.http.answer(
        second.resource('meta', 'movie', 'qrs:1'),
        FakeStremioAnswer(status: 500),
      );
      r.http.answer(
        third.resource('meta', 'movie', 'qrs:1'),
        FakeStremioAnswer(status: 502),
      );
      final failure = await failureOf(
        r.runtime.meta('movie', 'qrs:1', scope: CallScope()),
      );
      // The listing add-on answered absent, which is no failure.
      expect(failure, failedWith('HTTP 500 from second.invalid'));
      expect(failure.extension, second.id);
      expect(r.http.requests.map((q) => q.url.host), [
        'listing.invalid',
        'second.invalid',
        'third.invalid',
      ]);
    });

    test('Cinemeta is asked for a tt id only', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(kitsu)]);
      await r.runtime.meta('movie', 'kitsu:1376', scope: CallScope());
      await r.runtime.meta('movie', 'qrs:tt1', scope: CallScope());
      expect(r.http.requests.map((q) => q.url.host), ['kitsu.invalid']);

      await r.runtime.meta('movie', 'tt0944947', scope: CallScope());
      expect(r.http.requests.map((q) => q.url.host), [
        'kitsu.invalid',
        'v3-cinemeta.strem.io',
      ]);
    });

    test('the built-in Cinemeta is skipped when an enabled add-on serving '
        "meta is at Cinemeta's address: that one is asked, once, in its "
        'place', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_installedCinemeta), addonOf(second)]);
      // A failure is never kept, so a second ask at Cinemeta's address, the
      // built-in's, would reach the port.
      r.http.answer(
        cinemetaResource('meta', 'movie', 'tt1'),
        FakeStremioAnswer(status: 500),
      );
      final failure = await failureOf(
        r.runtime.meta('movie', 'tt1', scope: CallScope()),
      );
      expect(failure, failedWith('HTTP 500 from v3-cinemeta.strem.io'));
      expect(failure.extension, _installedCinemeta.id);
      expect(r.http.requests.map((q) => (q.url.host, q.timeout?.inSeconds)), [
        ('v3-cinemeta.strem.io', 12),
        ('second.invalid', 12),
      ]);
    });

    test('the built-in Cinemeta is asked last when the Cinemeta installed is '
        'switched off, has no manifest, or serves no meta', () async {
      // v2 skipped it only for one of the enabled add-ons serving meta
      // (f5523ae0:lib/features/addons/presentation/addon_providers.dart:
      // 255-259, 266-267; Ruling 2G-27).
      final r = runtimeRig();
      for (final (installed, id) in [
        (addonOf(_installedCinemeta, enabled: false), 'tt2'),
        (bareAddonOf(_installedCinemeta), 'tt3'),
        (addonOf(_cinemetaWithoutMeta), 'tt4'),
      ]) {
        r.http.sent.clear();
        r.runtime.setAddons([installed, addonOf(second)]);
        await r.runtime.meta('movie', id, scope: CallScope());
        expect(r.http.requests.map((q) => '${q.url.host} ${q.url.path}'), [
          'second.invalid /meta/movie/$id.json',
          'v3-cinemeta.strem.io /meta/movie/$id.json',
        ], reason: id);
      }
    });

    test('a person waits on a meta asked on screen or for sources, not in the '
        'background', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(listing)]);
      for (final priority in CallPriority.values) {
        await r.runtime.meta(
          'movie',
          'qrs:${priority.name}',
          scope: CallScope(),
          priority: priority,
        );
      }
      expect(r.http.requests.map((q) => q.personWaiting), [true, true, false]);
      expect(r.rig.scheduler.calls.map((c) => c.priority), CallPriority.values);
    });

    test("a check's time doesn't count for the last add-on, which has nobody "
        'after it, and does for one before it', () {
      fakeAsync((async) {
        final r = runtimeRig(clock: async.getClock(DateTime(2026, 12)));
        final passed = Completer<void>();
        for (final addon in [listing, second]) {
          r.http.route(addon.resource('meta', 'movie', 'qrs:1'), (
            request,
          ) async {
            request.onCheckWait?.call(waiting: true);
            await passed.future;
            request.onCheckWait?.call(waiting: false);
            return FakeStremioAnswer.json(metaBody('qrs:1', name: 'Passed'));
          });
        }
        // The last of all has no films, so it isn't asked.
        r.runtime.setAddons([
          addonOf(listing),
          addonOf(second),
          addonOf(seriesOnly),
        ]);
        final outcome = _Outcome(
          r.runtime.meta('movie', 'qrs:1', scope: CallScope()),
        );
        async.elapse(const Duration(seconds: 13));
        expect(r.http.requests.map((q) => q.url.host), [
          'listing.invalid',
          'second.invalid',
        ], reason: 'the first is left after its 12 s');
        async.elapse(const Duration(seconds: 90));
        expect(outcome.done, isFalse);
        passed.complete();
        async.elapse(const Duration(seconds: 1));
        expect(outcome.value?.meta.name, 'Passed');
        expect(outcome.value?.addon.id, second.id);
        r.closeIn(async);
      });
    });

    // The final review's I3: v2's meta carried the add-on that answered, and
    // its title page took its describing add-on, its Play button and what
    // Continue Watching keeps from it.
    group('reports the add-on that answered', () {
      test('the add-on that listed the title', () async {
        final r = runtimeRig();
        final registered = addonOf(listing);
        r.runtime.setAddons([addonOf(second), registered]);
        r.http.json(
          listing.resource('meta', 'movie', 'tt1'),
          metaBody('tt1', name: 'From the listing'),
        );
        final found = await r.runtime.meta(
          'movie',
          'tt1',
          addonUrl: listing.manifestUrl,
          scope: CallScope(),
        );
        expect(found!.meta.name, 'From the listing');
        expect(found.addon, same(registered));
      });

      test('another enabled add-on, later in the chain', () async {
        final r = runtimeRig();
        final registered = addonOf(third);
        r.runtime.setAddons([addonOf(listing), addonOf(second), registered]);
        r.http.json(
          third.resource('meta', 'movie', 'tt1'),
          metaBody('tt1', name: 'From the third'),
        );
        final found = await r.runtime.meta(
          'movie',
          'tt1',
          addonUrl: listing.manifestUrl,
          scope: CallScope(),
        );
        expect(found!.meta.name, 'From the third');
        expect(found.addon, same(registered));
      });

      test('the built-in Cinemeta, last', () async {
        final r = runtimeRig();
        r.runtime.setAddons([addonOf(second)]);
        r.http.json(
          cinemetaResource('meta', 'movie', 'tt1'),
          metaBody('tt1', name: 'From Cinemeta'),
        );
        final found = await r.runtime.meta('movie', 'tt1', scope: CallScope());
        expect(found!.meta.name, 'From Cinemeta');
        expect(found.addon, same(StremioBuiltIns.cinemeta));
        expect(found.addon.builtIn, isTrue);
      });

      test("an installed Cinemeta in the built-in's place is reported as the "
          'install, not the built-in', () async {
        final r = runtimeRig();
        final installed = addonOf(_installedCinemeta);
        r.runtime.setAddons([installed]);
        r.http.json(
          cinemetaResource('meta', 'movie', 'tt1'),
          metaBody('tt1', name: 'From the install'),
        );
        final found = await r.runtime.meta('movie', 'tt1', scope: CallScope());
        expect(found!.meta.name, 'From the install');
        expect(found.addon, same(installed));
        expect(found.addon.builtIn, isFalse);
      });

      test('the add-on of the type that answered, after another type '
          'failed', () async {
        final r = runtimeRig();
        final shows = threeNames('shows.invalid');
        final registered = addonOf(shows);
        r.runtime.setAddons([registered]);
        r.http.answer(
          shows.resource('meta', 'series', 'qrs:1'),
          FakeStremioAnswer(status: 500),
        );
        r.http.json(
          shows.resource('meta', 'tv', 'qrs:1'),
          metaBody('qrs:1', name: 'As tv'),
        );
        final found = await r.runtime.meta(
          'series',
          'qrs:1',
          scope: CallScope(),
        );
        expect(found!.meta.name, 'As tv');
        expect(found.addon, same(registered));
      });
    });
  });

  group('subtitles', () {
    final subs = rigAddonAt(
      'subs.invalid',
      name: 'Subs',
      resources: ['subtitles'],
    );

    test('the sources are the enabled add-ons with subtitles, in order, and '
        'OpenSubtitles v3 after them', () {
      // v2's addon_subtitle_service_test.dart.
      final r = runtimeRig();
      final catalog = rigAddonAt(
        'catalog.invalid',
        name: 'Catalog',
        resources: ['catalog'],
      );
      final offSubs = rigAddonAt(
        'off.invalid',
        name: 'Off',
        resources: ['subtitles'],
      );
      r.runtime.setAddons([
        addonOf(subs),
        addonOf(catalog),
        addonOf(offSubs, enabled: false),
      ]);
      expect(r.runtime.subtitleSources.map((a) => a.name), [
        'Subs',
        'OpenSubtitles v3',
      ]);
      expect(
        r.runtime.subtitleSources.last,
        same(StremioBuiltIns.openSubtitles),
      );
    });

    test('OpenSubtitles v3 is asked once when it is installed, by its address '
        'or by its id', () {
      // v2's addon_subtitle_service_test.dart.
      final r = runtimeRig();
      final installed = addonOf(
        _installedOpenSubtitles(StremioBuiltIns.openSubtitlesUrl),
      );
      r.runtime.setAddons([installed]);
      expect(r.runtime.subtitleSources, [installed]);

      // A copy served from elsewhere is the same add-on.
      final elsewhere = addonOf(
        _installedOpenSubtitles(
          'https://mirror.invalid/opensubtitles/manifest.json',
        ),
      );
      r.runtime.setAddons([elsewhere]);
      expect(r.runtime.subtitleSources, [elsewhere]);
    });

    test("an add-on installed at OpenSubtitles v3's own address is it, under "
        'any id: the built-in is not added', () {
      final r = runtimeRig();
      final atItsAddress = addonOf(
        const RigAddon(StremioBuiltIns.openSubtitlesUrl, {
          'id': 'org.example.not-opensubtitles',
          'name': 'Another Name',
          'version': '1.0.0',
          'resources': ['subtitles'],
          'types': ['movie', 'series'],
          'idPrefixes': ['tt'],
        }),
      );
      r.runtime.setAddons([atItsAddress]);
      expect(r.runtime.subtitleSources, [atItsAddress]);
    });

    test('subtitleSourcesOf takes the active subtitle add-ons it is given, '
        'then OpenSubtitles v3 unless it is among them', () {
      // Plan 2I (Task 2I-5; Ruling 2I-8): the rule over add-ons a caller
      // hands it, the player's subtitle search among them. Nothing is
      // registered: it reads only what it is given.
      final first = addonOf(subs);
      final catalog = addonOf(
        rigAddonAt('catalog.invalid', name: 'Catalog', resources: ['catalog']),
      );
      final off = addonOf(
        rigAddonAt('off.invalid', name: 'Off', resources: ['subtitles']),
        enabled: false,
      );
      final bare = bareAddonOf(
        rigAddonAt('bare.invalid', name: 'Bare', resources: ['subtitles']),
      );
      final second = addonOf(
        rigAddonAt('more.invalid', name: 'More', resources: ['subtitles']),
      );
      expect(
        StremioRuntime.subtitleSourcesOf([catalog, first, off, bare, second]),
        [first, second, StremioBuiltIns.openSubtitles],
      );
      expect(StremioRuntime.subtitleSourcesOf(const []), [
        StremioBuiltIns.openSubtitles,
      ]);

      // OpenSubtitles v3 among them, by its address or by its id, is asked
      // once, where it stands.
      final installed = addonOf(
        _installedOpenSubtitles(StremioBuiltIns.openSubtitlesUrl),
      );
      final elsewhere = addonOf(
        _installedOpenSubtitles(
          'https://mirror.invalid/opensubtitles/manifest.json',
        ),
      );
      expect(StremioRuntime.subtitleSourcesOf([installed, first]), [
        installed,
        first,
      ]);
      expect(StremioRuntime.subtitleSourcesOf([first, elsewhere]), [
        first,
        elsewhere,
      ]);
      // Switched off, it is not among them: the built-in is added.
      final switchedOff = addonOf(
        _installedOpenSubtitles(StremioBuiltIns.openSubtitlesUrl),
        enabled: false,
      );
      expect(StremioRuntime.subtitleSourcesOf([switchedOff, first]), [
        first,
        StremioBuiltIns.openSubtitles,
      ]);

      // The getter is the rule over the enabled add-ons.
      final r = runtimeRig();
      r.runtime.setAddons([catalog, first, off, bare, second, elsewhere]);
      expect(
        r.runtime.subtitleSources,
        StremioRuntime.subtitleSourcesOf(r.runtime.enabledAddons),
      );
      expect(r.runtime.subtitleSources, [first, second, elsewhere]);
    });

    test('an add-on is asked for a film by its id, and an episode by its '
        'season and episode', () async {
      // v2's addon_subtitle_service_test.dart.
      final r = runtimeRig();
      final addon = addonOf(subs);
      r.http.json(
        subs.resource('subtitles', 'movie', 'tt0133093'),
        _subtitles('https://subs.invalid/1.srt'),
      );
      r.http.json(
        subs.resource('subtitles', 'series', 'tt0903747:2:5'),
        _subtitles('https://subs.invalid/2.srt'),
      );

      final film = await r.runtime.subtitles(
        addon,
        'movie',
        'tt0133093',
        scope: CallScope(),
      );
      await r.runtime.subtitles(
        addon,
        'series',
        'tt0903747:2:5',
        scope: CallScope(),
      );

      expect(film.single.url, 'https://subs.invalid/1.srt');
      expect(pathsAsked(r.http), [
        '/subtitles/movie/tt0133093.json',
        '/subtitles/series/tt0903747:2:5.json',
      ]);
    });

    test(
      'an add-on gives nothing for an id it does not take, asking nothing',
      () async {
        // v2's addon_subtitle_service_test.dart.
        final r = runtimeRig();
        final found = await r.runtime.subtitles(
          addonOf(subs),
          'movie',
          'kitsu:1376',
          scope: CallScope(),
        );
        expect(found, isEmpty);
        expect(r.http.sent, isEmpty);
      },
    );

    test('each type is asked until one answers some: a failure is passed '
        'over, and nothing at the end is empty', () async {
      final r = runtimeRig();
      final shows = rigAddonAt(
        'shows.invalid',
        resources: ['subtitles'],
        types: ['series', 'tv', 'show'],
      );
      final addon = addonOf(shows);
      r.http.answer(
        shows.resource('subtitles', 'series', 'tt1:1:1'),
        FakeStremioAnswer(status: 500),
      );
      r.http.json(shows.resource('subtitles', 'tv', 'tt1:1:1'), {
        'subtitles': <Object?>[],
      });
      r.http.json(
        shows.resource('subtitles', 'show', 'tt1:1:1'),
        _subtitles('https://subs.invalid/show.srt'),
      );

      final found = await r.runtime.subtitles(
        addon,
        'series',
        'tt1:1:1',
        scope: CallScope(),
      );
      expect(found.single.url, 'https://subs.invalid/show.srt');
      expect(pathsAsked(r.http), [
        '/subtitles/series/tt1:1:1.json',
        '/subtitles/tv/tt1:1:1.json',
        '/subtitles/show/tt1:1:1.json',
      ]);
      // The failure was the fetcher's to log.
      expect(r.rig.log.warnings, [
        'stremio:shows.invalid: subtitles failed (error)',
      ]);

      // The first type answering some ends it.
      r.http.sent.clear();
      r.http.json(
        shows.resource('subtitles', 'series', 'tt2'),
        _subtitles('https://subs.invalid/first.srt'),
      );
      await r.runtime.subtitles(addon, 'series', 'tt2', scope: CallScope());
      expect(pathsAsked(r.http), ['/subtitles/series/tt2.json']);

      // None answering any is empty.
      expect(
        await r.runtime.subtitles(addon, 'series', 'tt3', scope: CallScope()),
        isEmpty,
      );
    });

    test('each type is given 12 s, nobody waiting, at the priority asked; an '
        'add-on not active is asked nothing', () async {
      final r = runtimeRig();
      await r.runtime.subtitles(
        addonOf(subs),
        'movie',
        'tt1',
        scope: CallScope(),
        priority: CallPriority.sources,
      );
      expect(r.http.requests.single.timeout, const Duration(seconds: 12));
      expect(r.http.requests.single.personWaiting, isFalse);
      expect(r.rig.scheduler.calls.single.priority, CallPriority.sources);

      for (final addon in [addonOf(subs, enabled: false), bareAddonOf(subs)]) {
        expect(
          await r.runtime.subtitles(addon, 'movie', 'tt1', scope: CallScope()),
          isEmpty,
        );
      }
      expect(r.http.sent, hasLength(1));
    });

    test("an add-on whose stored address won't parse logs one warning, by "
        'label, and gives none, sending nothing', () async {
      final r = runtimeRig();
      const address = 'https://broken.invalid:port/manifest.json';
      final broken = StremioAddon(
        id: ExtensionIds.stremio(address),
        manifestUrl: address,
        manifest: StremioManifest.parse(
          rigAddonAt(
            'broken.invalid',
            resources: ['subtitles'],
            types: ['series', 'tv', 'show'],
          ).manifest,
        ),
      );
      // Three types it would be asked by: one warning all the same.
      expect(broken.manifest!.requestTypesFor('subtitles', 'series'), [
        'series',
        'tv',
        'show',
      ]);

      final found = await r.runtime.subtitles(
        broken,
        'series',
        'tt1:1:1',
        scope: CallScope(),
      );

      expect(found, isEmpty);
      expect(r.rig.log.warnings, [
        '${broken.id.label}: subtitles failed (its address could not be read)',
      ]);
      expect(r.rig.log.warnings.single, isNot(contains('manifest.json')));
      expect(r.http.sent, isEmpty);
      expect(r.rig.scheduler.calls, isEmpty);
    });

    test('a cancel ends them as cancelled, not as empty', () async {
      final r = runtimeRig();
      r.http.hold(subs.resource('subtitles', 'movie', 'tt1'));
      final scope = CallScope();
      final asked = r.pending(
        r.runtime.subtitles(addonOf(subs), 'movie', 'tt1', scope: scope),
      );
      await pumpEventQueue();
      scope.cancel();
      expect(await failureOf(asked), isA<ExtensionCancelled>());
    });

    test("OpenSubtitles v3 is asked at its own address, named as it names "
        'itself', () async {
      final r = runtimeRig();
      final open = StremioBuiltIns.openSubtitles;
      r.http.json(
        StremioAddress.resourceUrl(
          open.manifestUrl,
          resource: 'subtitles',
          type: 'movie',
          id: 'tt0111161',
        ),
        {
          'subtitles': [
            {'url': 'https://subs.invalid/o.srt', 'lang': 'eng'},
          ],
        },
      );
      final found = await r.runtime.subtitles(
        open,
        'movie',
        'tt0111161',
        scope: CallScope(),
      );
      expect(found.single.id, 'OpenSubtitles v3-eng-0');
    });
  });

  group('the IMDb lookup', () {
    test("asks Cinemeta's top catalog by the title, films first for a film "
        'and shows first for a show', () async {
      final r = runtimeRig();
      for (final type in ['movie', 'other', 'film', '']) {
        r.http.sent.clear();
        await r.runtime.resolveImdbId(' Heat ', type, scope: CallScope());
        expect(r.http.requests.map((q) => q.url), [
          imdbSearch('movie', 'Heat'),
          imdbSearch('series', 'Heat'),
        ], reason: type);
        r.runtime.clearCache();
      }
      for (final type in ['series', 'tv', 'SHOW']) {
        r.http.sent.clear();
        await r.runtime.resolveImdbId('Heat', type, scope: CallScope());
        expect(r.http.requests.map((q) => q.url), [
          imdbSearch('series', 'Heat'),
          imdbSearch('movie', 'Heat'),
        ], reason: type);
        r.runtime.clearCache();
      }
      expect(
        '${imdbSearch('movie', 'Heat')}',
        'https://v3-cinemeta.strem.io/catalog/movie/top/search=Heat.json',
      );
    });

    test('an exact name ends the search with its id', () async {
      final r = runtimeRig();
      r.http.json(imdbSearch('movie', 'Heat'), {
        'metas': [
          {'id': 'tt0000001', 'name': 'Heat Wave'},
          {'id': 'tt0113277', 'name': 'Heat'},
        ],
      });
      expect(
        await r.runtime.resolveImdbId('Heat', 'movie', scope: CallScope()),
        'tt0113277',
      );
      expect(r.http.requests, hasLength(1));
    });

    test('otherwise the best score over the types asked wins, the earlier '
        'type keeping a tie', () async {
      final r = runtimeRig();
      r.http.json(imdbSearch('movie', 'Wire'), {
        'metas': [
          {'id': 'tt1000001', 'name': 'The Wire Special'},
        ],
      });
      r.http.json(imdbSearch('series', 'Wire'), {
        'metas': [
          {'id': 'tt1000002', 'name': 'Wired Up', 'releaseInfo': '2002–2008'},
        ],
      });

      // 60 against 60: the film, asked first, keeps it.
      expect(
        await r.runtime.resolveImdbId('Wire', 'movie', scope: CallScope()),
        'tt1000001',
      );
      expect(r.http.requests, hasLength(2));
      // The year lifts the show to 80.
      expect(
        await r.runtime.resolveImdbId(
          'Wire',
          'movie',
          year: 2002,
          scope: CallScope(),
        ),
        'tt1000002',
      );
    });

    test('absent answers give null; a failure goes to the caller', () async {
      final r = runtimeRig();
      expect(
        await r.runtime.resolveImdbId('Nothing', 'movie', scope: CallScope()),
        isNull,
      );
      expect(r.http.requests, hasLength(2));

      r.http.answer(
        imdbSearch('movie', 'Broken'),
        FakeStremioAnswer(status: 500),
      );
      final failure = await failureOf(
        r.runtime.resolveImdbId('Broken', 'movie', scope: CallScope()),
      );
      expect(failure, failedWith('HTTP 500 from v3-cinemeta.strem.io'));
      expect(failure.extension, StremioBuiltIns.cinemeta.id);
    });

    test('a blank title gives null, asking nothing', () async {
      final r = runtimeRig();
      expect(
        await r.runtime.resolveImdbId('   ', 'movie', scope: CallScope()),
        isNull,
      );
      expect(r.http.sent, isEmpty);
    });

    test("each type's answer is kept by its address: the same lookup again "
        'asks nothing', () async {
      final r = runtimeRig();
      r.http.json(imdbSearch('movie', 'Kept'), {
        'metas': [
          {'id': 'tt1000001', 'name': 'Kept Apart'},
        ],
      });
      expect(
        await r.runtime.resolveImdbId('Kept', 'movie', scope: CallScope()),
        'tt1000001',
      );
      expect(
        await r.runtime.resolveImdbId('Kept', 'movie', scope: CallScope()),
        'tt1000001',
      );
      expect(r.http.requests, hasLength(2));
    });

    test('nobody waits on it, and it runs at the priority asked: for sources '
        'unless told', () async {
      final r = runtimeRig();
      await r.runtime.resolveImdbId('A', 'movie', scope: CallScope());
      await r.runtime.resolveImdbId(
        'B',
        'movie',
        scope: CallScope(),
        priority: CallPriority.onScreen,
      );
      expect(r.http.requests.map((q) => q.personWaiting).toSet(), {false});
      expect(r.rig.scheduler.calls.map((c) => c.priority), [
        CallPriority.sources,
        CallPriority.sources,
        CallPriority.onScreen,
        CallPriority.onScreen,
      ]);
      for (final call in r.rig.scheduler.calls) {
        expect(call.extension, StremioBuiltIns.cinemeta.id);
        expect(call.timeout, lessThanOrEqualTo(const Duration(seconds: 12)));
      }
    });

    test('its budget is 12 s in all: the second type is given what is left, '
        'and the end of the budget gives null', () {
      fakeAsync((async) {
        final r = runtimeRig(clock: async.getClock(DateTime(2026)));
        r.http.json(imdbSearch('movie', 'Slow'), {
          'metas': [
            {'id': 'tt1000001', 'name': 'Slow Burn'},
          ],
        }, delay: const Duration(seconds: 8));
        r.http.hold(imdbSearch('series', 'Slow'));
        final scope = CallScope();

        final outcome = _Outcome(
          r.runtime.resolveImdbId('Slow', 'movie', scope: scope),
        );
        async.elapse(const Duration(seconds: 8));
        expect(r.http.requests.map((q) => q.timeout), [
          const Duration(seconds: 12),
          const Duration(seconds: 4),
        ]);
        async.elapse(const Duration(seconds: 3, milliseconds: 999));
        expect(outcome.done, isFalse);
        async.elapse(const Duration(milliseconds: 1));

        expect(outcome.done, isTrue);
        expect(outcome.error, isNull);
        expect(outcome.value, isNull);
        expect(r.http.sent.last.cancelledWhileHeld, isTrue);
        expect(scope.isCancelled, isFalse);
        expect(scope.debugChildCount, 0);
        expect(async.pendingTimers, isEmpty);
        r.closeIn(async);
      });
    });

    test('a request queued past the budget ends it as null too', () {
      fakeAsync((async) {
        final r = runtimeRig(clock: async.getClock(DateTime(2026)));
        // The lane's one slot is held by another add-on's catalog.
        r.http.hold(_films.resource('catalog', 'movie', 'top'));
        r.pending(
          r.runtime.catalog(addonOf(_films), _topMovies, scope: CallScope()),
        );
        async.flushMicrotasks();

        final outcome = _Outcome(
          r.runtime.resolveImdbId('Queued', 'movie', scope: CallScope()),
        );
        async.elapse(const Duration(seconds: 12));

        expect(outcome.done, isTrue);
        expect(outcome.error, isNull);
        expect(outcome.value, isNull);
        expect(r.http.requests, hasLength(1), reason: 'never sent');
        r.closeIn(async);
      });
    });

    test('a cancel ends it as cancelled, not as null', () async {
      final r = runtimeRig();
      r.http.hold(imdbSearch('movie', 'Held'));
      final scope = CallScope();
      final lookup = r.pending(
        r.runtime.resolveImdbId('Held', 'movie', scope: scope),
      );
      await pumpEventQueue();
      scope.cancel();
      expect(await failureOf(lookup), isA<ExtensionCancelled>());
    });
  });

  group('the community directory', () {
    test('skips junk entries, and folds the duplicates the server lists, the '
        'first winning', () async {
      // v2's community_addons_test.dart.
      final r = runtimeRig();
      r.http.json(directoryUrl, <Object?>[
        _entry(id: 'com.example.one', name: 'One'),
        _entry(id: 'com.example.one', name: 'One clone'),
        _entry(id: 'com.example.trakt-clone', name: 'Trakt Clone'),
        // Junk shapes the parser must survive.
        'not a map at all',
        {
          'transportUrl': '',
          'manifest': {'id': '', 'name': ''},
        },
        {
          'manifest': {'id': 'com.example.missing-url', 'name': 'No URL'},
        },
        {'transportUrl': 'https://x.invalid/manifest.json', 'manifest': 42},
        // One that must win over the junk around it.
        _entry(id: 'com.example.two', name: 'Two'),
      ]);

      final entries = await _listed(r);

      expect(entries.map((e) => e.manifest.id), [
        'com.example.one',
        'com.example.trakt-clone',
        'com.example.two',
      ], reason: 'exactly one of each id, in server order, junk skipped');
      expect(
        entries.first.manifest.name,
        'One',
        reason: 'the first server occurrence is the one that wins',
      );
    });

    test('keeps configurationRequired from behaviorHints', () async {
      // v2's community_addons_test.dart.
      final r = runtimeRig();
      r.http.json(directoryUrl, <Object?>[
        _entry(
          id: 'org.example.configurable',
          name: 'Configurable',
          behaviorHints: {'configurable': true, 'configurationRequired': true},
        ),
      ]);

      final entries = await _listed(r);

      expect(entries.single.manifest.behaviorHints.configurationRequired, true);
      expect(entries.single.manifest.behaviorHints.configurable, true);
    });

    test('a failure is never kept, and a success is', () async {
      // v2's community_addons_test.dart.
      final r = runtimeRig();
      r.http.fail(directoryUrl);
      expect((await _directoryFault(r)).kind, CatalogErrorKind.unreachable);

      // Recovery is immediate, not after three hours of a kept failure.
      r.http.json(directoryUrl, <Object?>[
        _entry(id: 'org.example.alive', name: 'Alive'),
      ]);
      final entries = await _listed(r);
      expect(entries.single.manifest.id, 'org.example.alive');

      // A real answer is kept, so the TTL still does its job.
      await r.runtime.communityAddons(scope: CallScope());
      expect(r.http.requests, hasLength(2));
    });

    test('a healthy answer with nothing usable lists nothing, and is asked '
        'again at once', () async {
      // v2's rule that no such answer is kept.
      final r = runtimeRig();
      r.http.json(directoryUrl, <Object?>['garbage']);
      expect(
        await r.runtime.communityAddons(scope: CallScope()),
        isA<StremioDirectoryEmpty>(),
      );

      r.http.json(directoryUrl, <Object?>[
        _entry(id: 'org.example.back', name: 'Back'),
      ]);
      final entries = await _listed(r);
      expect(entries.single.manifest.id, 'org.example.back');
      await r.runtime.communityAddons(scope: CallScope());
      expect(r.http.requests, hasLength(2));
    });

    test('hides p2p and pirate catalog add-ons', () async {
      // v2's community_addons_test.dart.
      final r = runtimeRig();
      r.http.json(directoryUrl, <Object?>[
        _entry(id: 'com.stremio.opensubtitlesv3', name: 'OpenSubtitles v3'),
        _entry(
          id: 'org.tornet.catalogs',
          name: 'Torrent Catalogs',
          behaviorHints: {'p2p': true, 'configurable': false},
        ),
        _entry(id: 'io.strem.seeded', name: 'Top Seeded Torrent Catalogs'),
        _entry(id: 'club.magnet.indexer', name: 'Magnet Indexer'),
        _entry(
          id: 'com.example.p2p-flag',
          name: 'Innocent Name',
          behaviorHints: {'p2p': true},
        ),
        _entry(id: 'com.example.trakt-tv', name: 'Trakt Tv'),
      ]);

      final entries = await _listed(r);

      expect(
        entries.map((e) => e.manifest.id),
        ['com.stremio.opensubtitlesv3', 'com.example.trakt-tv'],
        reason:
            'p2p flag and torrent/pirate naming are dropped, safe '
            'entries (Trakt, OpenSubtitles) survive',
      );
    });

    test('an answer that is no list, or none at all, fails as unexpected, and '
        'is asked again', () async {
      final r = runtimeRig();
      expect((await _directoryFault(r)).code, CatalogFaultCode.unexpected);
      r.http.json(directoryUrl, {'not': 'a list'});
      expect((await _directoryFault(r)).code, CatalogFaultCode.unexpected);
      expect(r.http.requests, hasLength(2));
    });

    test('says why it did not load: what it answered, or what the network '
        'says', () async {
      final r = runtimeRig();
      final host = directoryUrl.host;
      r.http.text(directoryUrl, 'busy', status: 503);
      var fault = await _directoryFault(r);
      expect(
        (fault.code, fault.number, fault.host),
        (CatalogFaultCode.serverError, 503, host),
      );
      r.http.text(directoryUrl, '[{"a": ', headers: jsonHeaders);
      expect((await _directoryFault(r)).code, CatalogFaultCode.broken);
      r.http.text(directoryUrl, 'plain words', headers: jsonHeaders);
      expect((await _directoryFault(r)).code, CatalogFaultCode.notARepository);
      r.http.route(
        directoryUrl,
        (_) => throw const ExtensionHttpException(
          'refused',
          connectionFailed: true,
          reason: ExtensionHttpReason.refused,
        ),
      );
      fault = await _directoryFault(r);
      expect((fault.code, fault.host), (CatalogFaultCode.noConnection, host));
    });

    test('is offline only where no host was reached and the device says '
        'so', () async {
      final r = runtimeRig();
      var asked = 0;
      Future<bool> offline() async => ++asked > 0;
      r.http.text(directoryUrl, 'busy', status: 503);
      await _directoryFault(r, isOffline: offline);
      expect(asked, 0, reason: 'it answered');

      r.http.route(
        directoryUrl,
        (_) => throw const ExtensionHttpException(
          'no host',
          connectionFailed: true,
          reason: ExtensionHttpReason.noHost,
        ),
      );
      final fault = await _directoryFault(r, isOffline: () async => false);
      expect(fault.code, CatalogFaultCode.noHost);
      expect(
        await r.runtime.communityAddons(scope: CallScope(), isOffline: offline),
        isA<StremioDirectoryOffline>(),
      );
      expect(asked, 1);
    });

    test('a refresh asks again before the 3 hours are over; one that fails '
        'leaves the list that is kept', () async {
      final r = runtimeRig();
      r.http.json(directoryUrl, <Object?>[_entry(id: 'a.old', name: 'Old')]);
      await _listed(r);
      r.http.json(directoryUrl, <Object?>[_entry(id: 'a.new', name: 'New')]);
      expect((await _listed(r)).single.manifest.id, 'a.old');
      expect((await _listed(r, refresh: true)).single.manifest.id, 'a.new');
      r.http.fail(directoryUrl);
      await _directoryFault(r, refresh: true);
      expect((await _listed(r)).single.manifest.id, 'a.new');
      expect(r.http.requests, hasLength(3));
    });

    test('a refresh during a load asks nobody twice, and both get the '
        'list', () async {
      final r = runtimeRig(laneLimit: 2);
      final held = r.http.hold(directoryUrl);
      final first = _listed(r);
      await pumpEventQueue();
      final second = _listed(r, refresh: true);
      await pumpEventQueue();
      held.complete(FakeStremioAnswer.json([_entry(id: 'a.one', name: 'One')]));
      expect(
        [
          for (final addons in await [first, second].wait) addons.length,
        ],
        [1, 1],
      );
      expect(r.http.requests, hasLength(1));
    });

    test('leaves out what is installed, under another address too', () async {
      final r = runtimeRig();
      r.http.json(directoryUrl, <Object?>[
        _entry(id: 'a.setup', name: 'With a setup'),
        _entry(id: 'a.bare', name: 'Not read yet'),
        _entry(id: 'a.missing', name: 'Missing'),
      ]);
      final directory = await r.runtime.communityAddons(
        scope: CallScope(),
      ) as StremioDirectoryList;
      StremioAddon at(String url, [String? id]) => StremioAddon(
        id: ExtensionIds.stremio(url),
        manifestUrl: url,
        manifest: id == null
            ? null
            : StremioManifest.parse({
                'id': id,
                'name': 'N',
                'version': '1.0.0',
              }),
      );
      final setup = at(
        'https://directory.invalid/made-up-setup/manifest.json',
        'a.setup',
      );
      final bare = at('https://directory.invalid/a.bare/manifest.json');
      final installed = [
        setup,
        bare,
        at('https://elsewhere.invalid/manifest.json', 'a.other'),
      ];
      final left = directory.without(installed);
      expect([for (final addon in left) addon.manifest.id], ['a.missing']);
      // And it says which of them each one is.
      expect(
        {
          for (final one in directory.among(installed).entries)
            one.key.manifest.id: one.value.id == setup.id ? 'setup' : 'bare',
        },
        {'a.setup': 'setup', 'a.bare': 'bare'},
      );
      // One whose manifest says another id by now is at the same address still.
      expect(
        directory
            .among([
              at('https://directory.invalid/a.missing/manifest.json', 'a.new'),
            ])
            .keys
            .single
            .manifest
            .id,
        'a.missing',
      );
      expect(directory.without(const []), hasLength(3));
    });

    test(
      'is asked at its own address, in 20 s, on screen, nobody waiting',
      () async {
        final r = runtimeRig();
        r.http.json(directoryUrl, <Object?>[_entry(id: 'a.b', name: 'AB')]);
        await r.runtime.communityAddons(scope: CallScope());
        final request = r.http.requests.single;
        expect(request.url, directoryUrl);
        expect(request.timeout, const Duration(seconds: 20));
        expect(request.personWaiting, isFalse);
        expect(request.checkSource, 'stremio:api.strem.io');
        expect(r.rig.scheduler.calls.single.priority, CallPriority.onScreen);
      },
    );
  });

  group('lanes', () {
    test('every request is one call on the http lane, at the priority asked, '
        'with its timeout', () async {
      final r = runtimeRig(laneLimit: 4);
      r.runtime.setAddons([addonOf(_films), addonOf(rigSubtitlesAddon)]);
      r.http.json(Uri.parse(rigAddon.manifestUrl), rigAddon.manifest);

      await r.runtime.fetchManifest(
        rigAddon.manifestUrl,
        scope: CallScope(),
        priority: CallPriority.background,
      );
      await r.runtime.catalog(
        addonOf(_films),
        _topMovies,
        scope: CallScope(),
        priority: CallPriority.sources,
      );
      await r.runtime.meta(
        'movie',
        'tt1',
        scope: CallScope(),
        priority: CallPriority.background,
      );
      await r.runtime.subtitles(
        addonOf(rigSubtitlesAddon),
        'movie',
        'tt1',
        scope: CallScope(),
        priority: CallPriority.sources,
      );
      await r.runtime.resolveImdbId(
        'Film',
        'movie',
        scope: CallScope(),
        priority: CallPriority.onScreen,
      );
      await r.runtime.communityAddons(scope: CallScope());
      await r.runtime.search('film', scope: CallScope()).toList();

      final calls = r.rig.scheduler.calls;
      expect(calls.map((c) => c.lane).toSet(), {ExtensionLane.http});
      expect(calls.map((c) => c.exclusiveKey).toSet(), {null});
      // In whole seconds, up: the IMDb lookup's are what is left of its 12.
      int seconds(Duration d) =>
          (d.inMicroseconds / Duration.microsecondsPerSecond).ceil();
      expect(
        calls.map(
          (c) =>
              '${c.extension.label} ${c.priority.name} ${seconds(c.timeout)}',
        ),
        [
          'stremio:addon.invalid background 20',
          'stremio:films.invalid sources 20',
          'stremio:films.invalid background 12',
          'stremio:v3-cinemeta.strem.io background 12',
          'stremio:subs.invalid sources 12',
          'stremio:v3-cinemeta.strem.io onScreen 12',
          'stremio:v3-cinemeta.strem.io onScreen 12',
          'stremio:api.strem.io onScreen 20',
          'stremio:films.invalid onScreen 12',
        ],
      );
      expect(r.http.requests, hasLength(calls.length));
    });

    test('a person waits on a manifest and a meta asked in front of them; '
        'never on a catalog, a search, subtitles, the IMDb lookup or the '
        'directory', () async {
      final r = runtimeRig(laneLimit: 4);
      r.runtime.setAddons([addonOf(_films)]);
      r.http.json(Uri.parse(rigAddon.manifestUrl), rigAddon.manifest);
      final scope = CallScope();

      await r.runtime.fetchManifest(
        rigAddon.manifestUrl,
        scope: scope,
        priority: CallPriority.sources,
      );
      // The add-on's, then Cinemeta's.
      await r.runtime.meta('movie', 'tt1', scope: scope);
      final waiting = r.http.requests.map((q) => q.personWaiting).toList();
      r.http.sent.clear();

      await r.runtime.catalog(addonOf(_films), _topMovies, scope: scope);
      await r.runtime.search('x', scope: scope).toList();
      await r.runtime.subtitles(
        StremioBuiltIns.openSubtitles,
        'movie',
        'tt1',
        scope: scope,
      );
      await r.runtime.resolveImdbId('X', 'movie', scope: scope);
      await r.runtime.communityAddons(scope: scope);

      expect(waiting, [true, true, true]);
      expect(r.http.requests, hasLength(6));
      expect(r.http.requests.map((q) => q.personWaiting).toSet(), {false});
    });
  });

  group('a key in the path', () {
    test('no log line, failure message or label holds it: across the '
        'manifest fetch (success and refusal), a catalog, a meta, a search '
        'and the rows read', () async {
      final r = runtimeRig(laneLimit: 4);
      final keyed = addonOf(rigKeyedAddon);
      r.runtime.setAddons([keyed]);
      final texts = <String>[];
      void keep(Object? failure) {
        expect(failure, isA<ExtensionFailure>());
        failure as ExtensionFailure;
        texts
          ..add(failure.message)
          ..add('$failure')
          ..add(failure.extension.label);
      }

      // The manifest: found, refused, missing, and blocked.
      r.http.json(Uri.parse(rigKeyedAddon.manifestUrl), rigKeyedAddon.manifest);
      final answer = await r.runtime.fetchManifest(
        rigKeyedAddon.manifestUrl,
        scope: CallScope(),
      );
      expect(answer.manifestUrl, contains(rigKey), reason: 'the address');
      keep(
        await failureOf(
          r.runtime.fetchManifest(
            'localhost:11470/$rigKey/manifest.json',
            scope: CallScope(),
          ),
        ),
      );
      keep(
        await failureOf(
          r.runtime.fetchManifest(
            'https://keyed.invalid/$rigKey/gone/manifest.json',
            scope: CallScope(),
          ),
        ),
      );
      r.http.answer(
        Uri.parse('https://keyed.invalid/$rigKey/blocked/manifest.json'),
        FakeStremioAnswer.text(
          '<html><title>Attention Required! | Cloudflare</title>',
          status: 403,
          headers: {
            'server': ['cloudflare'],
          },
        ),
      );
      keep(
        await failureOf(
          r.runtime.fetchManifest(
            'https://keyed.invalid/$rigKey/blocked/manifest.json',
            scope: CallScope(),
          ),
        ),
      );

      // A catalog that fails, a meta that fails, a search that fails.
      r.http.answer(
        rigKeyedAddon.resource('catalog', 'movie', 'top'),
        FakeStremioAnswer(status: 500),
      );
      keep(
        await failureOf(
          r.runtime.catalog(keyed, _topMovies, scope: CallScope()),
        ),
      );
      r.http.answer(
        rigKeyedAddon.resource('meta', 'movie', 'tt1'),
        FakeStremioAnswer.text('not json', headers: jsonHeaders),
      );
      r.http.answer(
        cinemetaResource('meta', 'movie', 'tt1'),
        FakeStremioAnswer(status: 503),
      );
      keep(
        await failureOf(
          r.runtime.meta(
            'movie',
            'tt1',
            addonUrl: keyed.manifestUrl,
            scope: CallScope(),
          ),
        ),
      );
      r.http.answer(
        rigKeyedAddon.resource(
          'catalog',
          'movie',
          'top',
          extra: {'search': 'x'},
        ),
        FakeStremioAnswer(status: 404, headers: htmlHeaders),
      );
      r.http.fail(
        rigKeyedAddon.resource(
          'catalog',
          'movie',
          'top',
          extra: {'search': 'y'},
        ),
        'connection to https://keyed.invalid/$rigKey/ refused',
      );
      for (final query in ['x', 'y']) {
        for (final result
            in await r.runtime.search(query, scope: CallScope()).toList()) {
          texts.add(result.extension.label);
          if (result is CallError<StremioSearchBatch>) keep(result.failure);
        }
      }

      // An address with the key that will not parse.
      final broken = StremioAddon(
        id: ExtensionIds.stremio('https://keyed.invalid:port/$rigKey'),
        manifestUrl: ExtensionIds.normalizeStremioAddress(
          'https://keyed.invalid:port/$rigKey',
        ),
        manifest: keyed.manifest,
      );
      keep(
        await failureOf(
          r.runtime.catalog(broken, _topMovies, scope: CallScope()),
        ),
      );
      // Subtitles log it instead (Ruling 2G-26).
      expect(
        await r.runtime.subtitles(broken, 'movie', 'tt1', scope: CallScope()),
        isEmpty,
      );
      expect(
        r.rig.log.warnings.last,
        endsWith('subtitles failed (its address could not be read)'),
      );

      // The rows read, with a listing that won't.
      await StremioAddon.readAll([
        (url: rigKeyedAddon.manifestUrl, enabled: true, listing: '{'),
      ], log: r.rig.log.call);

      texts
        ..addAll([for (final line in r.rig.log.lines) line.line])
        ..addAll([for (final q in r.http.requests) '$q'])
        ..addAll([for (final q in r.http.requests) ?q.checkSource])
        ..addAll([for (final c in r.rig.clearance.pageChecks) ?c.checkSource]);
      expect(r.rig.log.warnings, isNotEmpty);
      expect(texts, hasLength(greaterThan(20)));
      expect(texts.where((text) => text.contains(rigKey)), isEmpty);
    });
  });

  group('large answers', () {
    // Each body here is 16 KiB or more, so it is read in the parse worker:
    // a parser that could not be sent there would fail it as unreadable.
    void atLeast16KiB(String body) =>
        expect(utf8.encode(body).length, greaterThanOrEqualTo(16 * 1024));

    test('a manifest, its listing encoded in the worker', () async {
      final r = runtimeRig();
      final served = {...rigAddon.manifest, 'description': 'd' * (20 * 1024)};
      final body = jsonEncode(served);
      atLeast16KiB(body);
      r.http.text(Uri.parse(rigAddon.manifestUrl), body, headers: jsonHeaders);

      final answer = await r.runtime.fetchManifest(
        rigAddon.manifestUrl,
        scope: CallScope(),
      );

      expect(answer.manifest.id, 'invalid.rig.addon');
      expect(answer.manifest.description, hasLength(20 * 1024));
      expect(answer.listingJson, body);
    });

    test('a catalog, and a search', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_films)]);
      final body = jsonEncode(catalogBody(600));
      atLeast16KiB(body);
      r.http.text(
        _films.resource('catalog', 'movie', 'top'),
        body,
        headers: jsonHeaders,
      );
      r.http.text(
        _films.resource('catalog', 'movie', 'top', extra: {'search': 'film'}),
        body,
        headers: jsonHeaders,
      );

      final items = await r.runtime.catalog(
        addonOf(_films),
        _topMovies,
        scope: CallScope(),
      );
      final results = await r.runtime
          .search('film', scope: CallScope())
          .toList();

      expect(items, hasLength(600));
      expect(items.last.name, 'Film 599');
      final batch = (results.single as CallValue<StremioSearchBatch>).value;
      expect(batch.items, hasLength(600));
    });

    test('a meta', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_films)]);
      final body = jsonEncode({
        'meta': {
          'id': 'tt1',
          'type': 'series',
          'name': 'Long Show',
          'videos': [
            for (var i = 1; i <= 400; i++)
              {'id': 'tt1:1:$i', 'season': 1, 'episode': i, 'title': 'Ep $i'},
          ],
        },
      });
      atLeast16KiB(body);
      r.http.text(
        _films.resource('meta', 'series', 'tt1'),
        body,
        headers: jsonHeaders,
      );

      final meta = await r.runtime.meta('series', 'tt1', scope: CallScope());

      expect(meta?.meta.name, 'Long Show');
      expect(meta?.meta.videos, hasLength(400));
      expect(meta?.meta.videos.last.id, 'tt1:1:400');
    });

    test('subtitles', () async {
      final r = runtimeRig();
      final body = jsonEncode({
        'subtitles': [
          for (var i = 0; i < 300; i++)
            {
              'id': 'sub-$i',
              'url': 'https://subs.invalid/$i.srt',
              'lang': 'eng',
            },
        ],
      });
      atLeast16KiB(body);
      r.http.text(
        rigSubtitlesAddon.resource('subtitles', 'movie', 'tt1'),
        body,
        headers: jsonHeaders,
      );

      final found = await r.runtime.subtitles(
        addonOf(rigSubtitlesAddon),
        'movie',
        'tt1',
        scope: CallScope(),
      );

      expect(found, hasLength(300));
      expect(found.last.url, 'https://subs.invalid/299.srt');
    });

    test("the IMDb lookup's Cinemeta search", () async {
      final r = runtimeRig();
      final body = jsonEncode({
        'metas': [
          for (var i = 0; i < 400; i++)
            {'id': 'tt${2000000 + i}', 'name': 'Other Title $i'},
          {'id': 'tt0113277', 'name': 'Heat'},
        ],
      });
      atLeast16KiB(body);
      r.http.text(imdbSearch('movie', 'Heat'), body, headers: jsonHeaders);

      expect(
        await r.runtime.resolveImdbId('Heat', 'movie', scope: CallScope()),
        'tt0113277',
      );
    });

    test('the directory', () async {
      final r = runtimeRig();
      final body = jsonEncode([
        for (var i = 0; i < 150; i++)
          _entry(id: 'org.example.n$i', name: 'N$i'),
      ]);
      atLeast16KiB(body);
      r.http.text(directoryUrl, body, headers: jsonHeaders);

      final entries = await _listed(r);

      expect(entries, hasLength(150));
      expect(entries.last.manifest.id, 'org.example.n149');
    });
  });

  group("an address that won't parse", () {
    test("fails a catalog, a meta and a search as the add-on's, typed, and "
        'gives no subtitles, sending nothing', () async {
      final r = runtimeRig();
      r.runtime.setAddons([_broken]);
      const message = "the add-on's address could not be read";

      final catalog = await failureOf(
        r.runtime.catalog(_broken, _topMovies, scope: CallScope()),
      );
      expect(catalog, failedWith(message));
      expect(catalog.extension, _broken.id);

      final meta = await failureOf(
        r.runtime.meta('movie', 'qrs:1', scope: CallScope()),
      );
      expect(meta, failedWith(message));
      expect(meta.extension, _broken.id);

      final results = await r.runtime.search('x', scope: CallScope()).toList();
      final error = results.single as CallError<StremioSearchBatch>;
      expect(error.extension, _broken.id);
      expect(error.failure, failedWith(message));

      expect(
        await r.runtime.subtitles(_broken, 'movie', 'tt1', scope: CallScope()),
        isEmpty,
      );
      expect(r.http.sent, isEmpty);
      expect(r.rig.scheduler.calls, isEmpty);
    });
  });

  group("the runtime's hooks", () {
    test('it is named stremio', () {
      expect(runtimeRig().runtime.name, 'stremio');
    });

    test(
      'critical memory pressure empties the cache; background leaves it',
      () async {
        final r = runtimeRig();
        r.http.json(
          _films.resource('catalog', 'movie', 'top'),
          _items(['tt1']),
        );
        Future<void> ask() =>
            r.runtime.catalog(addonOf(_films), _topMovies, scope: CallScope());

        await ask();
        r.runtime.onMemoryPressure(MemoryPressureLevel.background);
        await ask();
        expect(r.http.requests, hasLength(1));

        r.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await ask();
        expect(r.http.requests, hasLength(2));
      },
    );

    test('pause and resume hold nothing back', () async {
      final r = runtimeRig();
      r.runtime.pause();
      expect(
        await r.runtime.catalog(
          addonOf(_films),
          _topMovies,
          scope: CallScope(),
        ),
        isEmpty,
      );
      r.runtime.resume();
      expect(r.http.requests, hasLength(1));
    });

    test('close: a held meta ends cancelled, its request with it, and a '
        'search after it gives nothing', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_films)]);
      r.http.hold(_films.resource('meta', 'movie', 'tt1'));
      final meta = failureOf(
        r.runtime.meta('movie', 'tt1', scope: CallScope()),
      );
      await pumpEventQueue();

      await r.runtime.close();

      final failure = await meta;
      expect(failure, isA<ExtensionCancelled>());
      expect(failure.extension, _films.id);
      expect(r.http.sent.single.cancelledWhileHeld, isTrue);
      final search = _Search(r.runtime.search('film', scope: CallScope()));
      await pumpEventQueue();
      expect(search.lines, isEmpty);
      expect(search.closed, isTrue);
      expect(r.http.sent, hasLength(1));
    });

    test('close returns at once, closing again does nothing, and every later '
        'call is refused as cancelled, naming its add-on', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_films)]);
      r.http.hold(_films.resource('catalog', 'movie', 'top'));
      final held = failureOf(
        r.runtime.catalog(addonOf(_films), _topMovies, scope: CallScope()),
      );
      await pumpEventQueue();

      // It does not wait for the held request, which it ends.
      await r.runtime.close();
      await r.runtime.close();
      expect(await held, isA<ExtensionCancelled>());

      Future<ExtensionId> refused(Future<Object?> call) async =>
          (await failureOf(call)).extension;
      final scope = CallScope();
      expect(
        await refused(r.runtime.fetchManifest('addon.invalid', scope: scope)),
        rigAddon.id,
      );
      expect(
        await refused(
          r.runtime.catalog(addonOf(_films), _topMovies, scope: scope),
        ),
        _films.id,
      );
      expect(
        await refused(r.runtime.meta('movie', 'tt1', scope: scope)),
        _films.id,
      );
      expect(
        await refused(r.runtime.meta('movie', 'kitsu:1', scope: scope)),
        StremioBuiltIns.cinemeta.id,
      );
      expect(
        await refused(
          r.runtime.subtitles(
            addonOf(rigSubtitlesAddon),
            'movie',
            'tt1',
            scope: scope,
          ),
        ),
        rigSubtitlesAddon.id,
      );
      expect(
        await refused(r.runtime.resolveImdbId('X', 'movie', scope: scope)),
        StremioBuiltIns.cinemeta.id,
      );
      expect(
        await refused(r.runtime.communityAddons(scope: scope)),
        const ExtensionId(
          ExtensionSystem.stremio,
          'https://api.strem.io/addonscollection.json',
        ),
      );
      for (final call in [
        r.runtime.fetchManifest('addon.invalid', scope: scope),
        r.runtime.communityAddons(scope: scope),
      ]) {
        expect(await failureOf(call), isA<ExtensionCancelled>());
      }
      expect(r.http.sent, hasLength(1));
    });
  });

  group('the change signal (Ruling 2J-4)', () {
    /// A reader of [r]'s signal that reads, at each event, how many add-ons
    /// are registered and how many catalogs a search asks.
    RegistryReader<(int, int)> readerOf(RuntimeRig r) => RegistryReader(
      r.runtime.registryChanged,
      () => (r.runtime.addons.length, r.runtime.searchCatalogs.length),
    );

    test('registryChanged fires on setAddons', () async {
      final r = runtimeRig();
      final reader = readerOf(r);
      final films = addonOf(_films);
      r.runtime.setAddons([films]);
      expect(await reader.news(), [(1, 1)]);
      // Each call, the same add-ons again included: the join calls it only
      // when its rows change.
      r.runtime.setAddons([films]);
      expect(await reader.news(), [(1, 1)]);
      r.runtime.setAddons([addonOf(_films, enabled: false)]);
      expect(await reader.news(), [(1, 0)]);
      r.runtime.setAddons(const []);
      expect(await reader.news(), [(0, 0)]);
      expect(r.http.sent, isEmpty);
    });

    // Ruling 2J-35 (4): the review's probe P4, for Stremio.
    test(
      'an event comes after the call that fired it, never inside it',
      () async {
        final r = runtimeRig();
        final reader = readerOf(r);
        r.runtime.setAddons([addonOf(_films)]);
        expect(reader.heard, 0, reason: 'nothing inside setAddons');
        expect(await reader.news(), hasLength(1));
      },
    );

    test('the signal closes with the runtime', () async {
      final r = runtimeRig();
      final reader = readerOf(r);
      r.runtime.setAddons([addonOf(_films)]);
      expect(await reader.news(), hasLength(1));

      await r.runtime.close();
      await pumpEventQueue();
      expect(reader.ended, isTrue);
      r.runtime.setAddons(const []);
      expect(await reader.news(), isEmpty, reason: 'nothing fires after');
    });
  });

  group('knowing what is installed', () {
    test('it does from the first time it is told, that nobody is included, '
        'and once it is closed', () async {
      for (final (name, tell) in <(String, void Function(StremioRuntime))>[
        ('an add-on', (runtime) => runtime.setAddons([addonOf(_films)])),
        ('nobody', (runtime) => runtime.setAddons(const [])),
        ('its close', (runtime) => unawaited(runtime.close())),
      ]) {
        final runtime = runtimeRig().runtime;
        var known = false;
        unawaited(runtime.whenRegistryReady.then((_) => known = true));
        await pumpEventQueue();
        expect((runtime.isRegistryReady, known), (false, false), reason: name);

        tell(runtime);
        expect(runtime.isRegistryReady, isTrue, reason: name);
        await pumpEventQueue();
        expect(known, isTrue, reason: name);
      }
    });

    test('one built in the place of another takes over what that was told, '
        'and knows nothing when it was told nothing', () async {
      for (final told in [
        [addonOf(_films)],
        const <StremioAddon>[],
        null,
      ]) {
        final old = runtimeRig().runtime;
        if (told != null) old.setAddons(told);
        await old.close();
        final next = runtimeRig().runtime..takeOverFrom(old);
        expect(next.addons, told ?? isEmpty);
        expect(next.isRegistryReady, told != null, reason: '$told');
      }
    });
  });
}
