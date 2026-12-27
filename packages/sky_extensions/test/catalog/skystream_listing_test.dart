// SkyStream's repositories and collections as v2 read them (plan 2H-6,
// Ruling 2H-17): v2's address rules (`RepositoryService._resolve`), its
// GitHub proxy (`_normalizeUrl`), its repository validation, its package-name
// rule, the listing's entries read tolerantly, and the listing codec.
//
// Ported from v2's test/core/extensions/repository_service_test.dart (the
// address cases), plugin_storage_service_test.dart (names) and
// github_proxy_setting_test.dart (the switch, read at each fetch, is the
// catalog's: skystream_catalog_test.dart). Hosts are synthetic, and every
// manifest is a Dart map.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/skystream_listing.dart';
import 'package:sky_test/thread_time.dart';

/// What [run] threw. One that answers fails the test.
Object _thrown(Object? Function() run) {
  try {
    run();
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// The best of five runs of [run], in milliseconds.
int _bestOfFive(void Function() run) {
  var best = 1 << 30;
  for (var i = 0; i < 5; i++) {
    final used = threadTime(run).inMilliseconds;
    if (used < best) best = used;
  }
  return best;
}

String _hash(String address) =>
    sha256.convert(utf8.encode(address)).toString().substring(0, 10);

void main() {
  // v2's repository_service_test.dart, "repository url parsing": the address
  // a stored text is fetched at, and the codes a bare one is looked up as.
  group('repository url parsing', () {
    String direct(String input) =>
        (skyStreamAddressOf(input) as SkyStreamDirectAddress).url;

    test('keeps a full url as-is', () {
      expect(
        direct(' https://repo.test/repo.json '),
        'https://repo.test/repo.json',
      );
      expect(
        direct('http://repo.test/repo.json'),
        'http://repo.test/repo.json',
      );
    });

    test('adds the scheme to a bare host or path', () {
      expect(
        direct('raw.githubusercontent.com/owner/repo/main/x.json'),
        'https://raw.githubusercontent.com/owner/repo/main/x.json',
      );
      expect(direct('repo.test'), 'https://repo.test');
      expect(
        direct('host.test/k3y/repo.json'),
        'https://host.test/k3y/repo.json',
      );
    });

    test('accepts a custom scheme share link', () {
      expect(
        direct('skystream://repo.test/repo.json'),
        'https://repo.test/repo.json',
      );
      // v2's https rule is case-sensitive: another case is a custom scheme.
      expect(direct('HTTPS://repo.test/x'), 'https://repo.test/x');
    });

    test('an empty value asks for input instead of crashing', () {
      expect(skyStreamAddressOf('   '), isA<SkyStreamRefusedAddress>());
    });

    test('anything else is no address', () {
      expect(skyStreamAddressOf('has space'), isA<SkyStreamRefusedAddress>());
      expect(skyStreamAddressOf('a\nb'), isA<SkyStreamRefusedAddress>());
    });

    // v2's "a shortcode" group: SkyStream's own codes first, as typed then in
    // lower case, then the bare code the same way, each spelling once.
    test("a code is looked up in SkyStream's codes, then bare, each as typed "
        'and then in lower case', () {
      expect(
        (skyStreamAddressOf('Faraway') as SkyStreamCodeAddress).shortLinks,
        [
          'https://cutt.ly/sky-Faraway',
          'https://cutt.ly/sky-faraway',
          'https://cutt.ly/Faraway',
          'https://cutt.ly/faraway',
        ],
      );
    });

    test('a code typed in lower case is looked up as typed, and only that', () {
      expect(
        (skyStreamAddressOf('nosuchcode') as SkyStreamCodeAddress).shortLinks,
        ['https://cutt.ly/sky-nosuchcode', 'https://cutt.ly/nosuchcode'],
      );
      expect(
        (skyStreamAddressOf('a!b_c-d') as SkyStreamCodeAddress).shortLinks,
        ['https://cutt.ly/sky-a!b_c-d', 'https://cutt.ly/a!b_c-d'],
      );
    });

    test('a scheme whose rest holds a line break is not a share link', () {
      // `(.+)$` reads no line terminator, so it falls to the next rules:
      // it holds a `/`, so it is an address missing its scheme.
      expect(
        direct('skystream://repo.test/a\nb'),
        'https://skystream://repo.test/a\nb',
      );
    });
  });

  // v2's `_normalizeUrl`: the switch rewrites raw GitHub to jsDelivr.
  group("the GitHub proxy (v2's _normalizeUrl)", () {
    const raw = 'https://raw.githubusercontent.com/owner/repo/main/repo.json';

    test('rewrites a raw GitHub address only when switched on', () {
      expect(skyStreamFetchAddress(raw, githubProxy: false), raw);
      expect(
        skyStreamFetchAddress(raw, githubProxy: true),
        'https://cdn.jsdelivr.net/gh/owner/repo@main/repo.json',
      );
    });

    test("leaves what v2's pattern does not match", () {
      for (final address in const [
        'http://raw.githubusercontent.com/owner/repo/main/repo.json',
        'https://raw.githubusercontent.com/own_er/repo/main/list.txt',
        'https://raw.githubusercontent.com/owner/repo',
        'https://raw.githubusercontent.com/owner/repo/main/a\nb.json',
        'https://repo.test/raw.githubusercontent.com/owner/repo/x',
      ]) {
        expect(
          skyStreamFetchAddress(address, githubProxy: true),
          address,
          reason: address,
        );
      }
    });

    test('keeps an empty path', () {
      expect(
        skyStreamFetchAddress(
          'https://raw.githubusercontent.com/owner/re.po_1/',
          githubProxy: true,
        ),
        'https://cdn.jsdelivr.net/gh/owner/re.po_1@',
      );
    });
  });

  // v2's validation (`RepositoryService.fetchRepository`), typed.
  test("where GitHub's addresses lead is told by the file, not by how its "
      'branch is written', () {
    const file = 'https://raw.githubusercontent.com/u/r/main/a/list.txt?t=1';
    for (final same in [
      file,
      'https://raw.githubusercontent.com/u/r/refs/heads/main/a/list.txt?t=1',
      'https://github.com/u/r/raw/main/a/list.txt?t=1',
      ' https://GitHub.com/u/r/raw/refs/heads/main/a/list.txt?t=1 ',
    ]) {
      expect(skyStreamFileKeyOf(same), file, reason: same);
    }
    for (final other in [
      'https://raw.githubusercontent.com/u/r/main/a/list.txt?t=2',
      'https://raw.githubusercontent.com/u/r/dev/a/list.txt?t=1',
      'https://raw.githubusercontent.com/u/r/refs/tags/main/a/list.txt?t=1',
      'https://raw.githubusercontent.com/u/raw/main/a/list.txt?t=1',
      'https://github.com/u/r/blob/main/a/list.txt?t=1',
      'https://git.test/u/r/raw/main/a/list.txt?t=1',
      'https://git.test/u/r/refs/heads/main/a/list.txt?t=1',
      'https://github.com/u/r/raw',
      'https://raw.githubusercontent.com',
      'not an address',
    ]) {
      expect(skyStreamFileKeyOf(other), isNot(file), reason: other);
    }
  });

  group("a repository's manifest (v2's validation)", () {
    const stored = 'https://repo.test/repo.json';

    test('reads the name, the declared ids and the lists', () {
      final parsed = parseSkyStreamRepository({
        'name': 'Repo',
        'packageName': 'repo.pkg',
        'id': 'repo.id',
        'pluginLists': ['https://repo.test/plugins.json'],
      }, storedAddress: stored);
      expect(parsed.name, 'Repo');
      expect(parsed.declaredIds, {'repo.pkg', 'repo.id', _hash(stored)});
      expect(parsed.pluginLists, ['https://repo.test/plugins.json']);
      expect(parsed.repos, isEmpty);
    });

    test('a repository with no declared id has its hash alone', () {
      final parsed = parseSkyStreamRepository({
        'name': 'Repo',
        'packageName': null,
        'repos': ['https://a.test/repo.json'],
      }, storedAddress: stored);
      expect(parsed.declaredIds, {_hash(stored)});
      expect(parsed.repos, ['https://a.test/repo.json']);
    });

    test('a name that is null is "Unknown Repository", as v2 named it', () {
      final parsed = parseSkyStreamRepository({
        'name': null,
        'id': 'x',
        'pluginLists': ['https://repo.test/p.json'],
      }, storedAddress: stored);
      expect(parsed.name, 'Unknown Repository');
    });

    for (final (kind, json) in <(String, Object?)>[
      ('a list', ['https://repo.test/p.json']),
      (
        'no name',
        {
          'id': 'x',
          'pluginLists': ['https://repo.test/p.json'],
        },
      ),
      (
        'no id',
        {
          'name': 'R',
          'pluginLists': ['https://repo.test/p.json'],
        },
      ),
      ('neither lists', {'name': 'R', 'id': 'x'}),
      ('empty lists', {'name': 'R', 'id': 'x', 'pluginLists': <Object?>[]}),
      (
        'both lists',
        {
          'name': 'R',
          'id': 'x',
          'pluginLists': ['https://repo.test/p.json'],
          'repos': ['https://a.test/repo.json'],
        },
      ),
      ('lists that are no list', {'name': 'R', 'id': 'x', 'pluginLists': 'x'}),
      (
        'a name that is no text',
        {
          'name': 5,
          'id': 'x',
          'pluginLists': ['https://repo.test/p.json'],
        },
      ),
      (
        'a packageName that is no text',
        {
          'name': 'R',
          'packageName': 5,
          'pluginLists': ['https://p.test/p'],
        },
      ),
      // v2's ExtensionRepository.fromJson cast these too (Ruling 2H-39).
      (
        'a description that is no text',
        {
          'name': 'R',
          'id': 'x',
          'description': 5,
          'pluginLists': ['https://p.test/p'],
        },
      ),
      (
        'an iconUrl that is no text',
        {
          'name': 'R',
          'id': 'x',
          'iconUrl': false,
          'pluginLists': ['https://p.test/p'],
        },
      ),
      (
        'a manifestVersion that is text',
        {
          'name': 'R',
          'id': 'x',
          'manifestVersion': '2',
          'pluginLists': ['https://p.test/p'],
        },
      ),
      (
        'a manifestVersion that is no whole number',
        {
          'name': 'R',
          'id': 'x',
          'manifestVersion': 2.5,
          'pluginLists': ['https://p.test/p'],
        },
      ),
    ]) {
      test('$kind is not a repository, typed', () {
        final error = _thrown(
          () => parseSkyStreamRepository(json, storedAddress: stored),
        );
        expect(error, isA<CatalogNotARepository>(), reason: kind);
        expect((error as CatalogNotARepository).subject, 'skystream:repo.test');
      });
    }

    test('a description, an iconUrl and a manifestVersion of their types, or '
        'null, are read', () {
      for (final fields in <Map<String, Object?>>[
        {
          'description': 'd',
          'iconUrl': 'https://p.test/i.png',
          'manifestVersion': 2,
        },
        {'description': null, 'iconUrl': null, 'manifestVersion': null},
      ]) {
        final parsed = parseSkyStreamRepository({
          'name': 'R',
          'id': 'x',
          ...fields,
          'pluginLists': ['https://p.test/p'],
        }, storedAddress: stored);
        expect(parsed.name, 'R', reason: '$fields');
      }
    });

    // Ruling 2H-76 (the final review's I1), as CloudStream's parser keeps
    // them (Ruling 2H-55 I1): a list named twice is fetched once.
    test('keeps the first of each plugin list, in order', () {
      const a = 'https://repo.test/a.json';
      const b = 'https://repo.test/b.json';
      const c = 'https://repo.test/c.json';
      final parsed = parseSkyStreamRepository({
        'name': 'Repo',
        'packageName': 'repo.pkg',
        'pluginLists': [a, b, a, c, b, a],
      }, storedAddress: stored);
      expect(parsed.pluginLists, [a, b, c]);
    });

    test("a manifest's own plugins list is not read", () {
      final parsed = parseSkyStreamRepository({
        'name': 'A',
        'packageName': 'repo.a',
        'pluginLists': ['https://repo.test/plugins.json'],
        'plugins': [
          {'packageName': 'com.example.inline', 'url': 'https://p.test/i.sky'},
        ],
      }, storedAddress: stored);
      expect(parsed.pluginLists, ['https://repo.test/plugins.json']);
    });

    // Ruling 2H-44 (a): any address, a schemeless one a manifest or a list
    // gives too, is named by its host alone, or `skystream`.
    test('any address is named by its host alone, or skystream', () {
      for (final (address, label) in [
        ('https://a.test/k3y?x=1', 'skystream:a.test'),
        ('cdn.test/k3y/alpha.sky?t=1', 'skystream:cdn.test'),
        ('//cdn.test/k3y', 'skystream:cdn.test'),
        ('https://user:pa55@a.test/k3y', 'skystream:a.test'),
        ('lists.test', 'skystream:lists.test'),
        ('k3y-token', 'skystream'),
        ('mailto:k3y@a.test', 'skystream'),
        ('data:text/plain,k3y', 'skystream'),
        ('', 'skystream'),
      ]) {
        expect(skyStreamHostLabelOf(address), label, reason: address);
      }
    });

    test('the subject of a stored address never holds its path', () {
      final error = _thrown(
        () => parseSkyStreamRepository(const {
          'name': 'R',
        }, storedAddress: 'host.test/k3y/repo.json'),
      );
      expect((error as CatalogNotARepository).subject, 'skystream:host.test');
      expect(error.message, isNot(contains('k3y')));
    });
  });

  // v2's plugin_storage_service_test.dart, isSafePluginPackageName: the
  // package names an install accepts, as synthetic names.
  group('isSafePluginPackageName', () {
    test('accepts the reverse-DNS names real plugins actually use', () {
      for (final name in const [
        'com.example.alpha',
        'dev.example.stars.template',
        'plugin',
        'Plugin_2',
        'a-b.c_d',
        '9lives',
      ]) {
        expect(isSkyStreamPackageName(name), isTrue, reason: name);
      }
    });

    test('has no length cap, so a long legitimate name still installs', () {
      expect(isSkyStreamPackageName('com.${'a' * 300}.plugin'), isTrue);
    });

    test('rejects traversal, absolute paths and separators', () {
      for (final name in const [
        '..',
        '.',
        '../../../../Documents',
        '../evil',
        '/tmp/pwned',
        '/Users/someone/.zshrc',
        r'..\..\evil',
        r'a\b',
        'a/b',
        '',
        '.hidden',
        ' leading',
        'has space',
        'null\u0000byte',
      ]) {
        expect(isSkyStreamPackageName(name), isFalse, reason: '"$name"');
      }
    });
  });

  // A listing entry read tolerantly: a bad one is dropped alone, where v2
  // dropped its whole plugin list.
  group('a plugin list', () {
    test('drops alone an entry with no text packageName, an unsafe one, or a '
        'version that is no integer', () {
      final entries = readSkyStreamEntries([
        {
          'packageName': 'com.example.alpha',
          'name': 'Alpha',
          'version': 2,
          'url': 'https://p.test/a.sky',
        },
        {'name': 'No package', 'version': 1, 'url': 'https://p.test/x.sky'},
        {'packageName': 5, 'version': 1},
        {'packageName': '../evil', 'version': 1},
        {'packageName': 'com.example.bravo', 'version': '2'},
        {'packageName': 'com.example.charlie', 'version': 2.5},
        'not an object',
        {'packageName': 'com.example.delta', 'url': 'https://p.test/d.sky'},
        {
          'packageName': 'com.example.echo',
          'name': 7,
          'version': 3,
          'url': {'a': 1},
          'repositoryUrl': 'https://evil.test/repo.json',
        },
      ]);
      expect(
        [for (final e in entries) (e.packageName, e.name, e.version, e.url)],
        [
          ('com.example.alpha', 'Alpha', 2, 'https://p.test/a.sky'),
          ('com.example.delta', 'Unknown Plugin', 1, 'https://p.test/d.sky'),
          ('com.example.echo', 'Unknown Plugin', 3, ''),
        ],
      );
    });

    test('that is no list offers nothing', () {
      expect(readSkyStreamEntries({'packageName': 'a'}), isEmpty);
      expect(readSkyStreamEntries(null), isEmpty);
    });
  });

  // The listing codec: {"manifest", "lists": [{"url", "etag", "plugins"}]}
  // for a repository, {"manifest"} for a collection, and an imported
  // collection's array of addresses read alike.
  group('the listing codec', () {
    const url = 'https://repo.test/repo.json';

    String repositoryListing() => jsonEncode({
      'manifest': {
        'name': 'Repo',
        'packageName': 'repo.pkg',
        'pluginLists': ['https://repo.test/a.json', 'https://repo.test/b.json'],
      },
      'lists': [
        {
          'url': 'https://repo.test/a.json',
          'etag': '"a1"',
          'plugins': [
            {
              'packageName': 'com.example.alpha',
              'name': 'Alpha',
              'version': 2,
              'url': 'https://p.test/a.sky',
            },
          ],
        },
        {
          'url': 'https://repo.test/b.json',
          'etag': null,
          'plugins': [
            {
              'packageName': 'com.example.bravo',
              'name': 'Bravo',
              'version': 1,
              'url': 'https://p.test/b.sky',
            },
          ],
        },
      ],
    });

    test("reads a repository's manifest, lists, etags and packages", () {
      final listing = readSkyStreamListing(
        repositoryListing(),
        url: url,
        kind: 'repository',
      )!;
      expect(listing.name, 'Repo');
      expect(listing.declaredIds, {'repo.pkg', _hash(url)});
      expect(listing.recordedId, 'repo.pkg');
      expect(listing.hasManifest, isTrue);
      expect(
        [for (final l in listing.lists) (l.url, l.etag)],
        [
          ('https://repo.test/a.json', '"a1"'),
          ('https://repo.test/b.json', null),
        ],
      );
      expect(listing.packages, {'com.example.alpha', 'com.example.bravo'});
    });

    test("reads a collection's manifest, and an imported collection's "
        'addresses alike', () {
      final fetched = readSkyStreamListing(
        jsonEncode({
          'manifest': {
            'name': 'Faraway',
            'id': 'u',
            'repos': ['https://a.test/repo.json', 'b'],
          },
        }),
        url: url,
        kind: 'collection',
      )!;
      expect(fetched.repos, ['https://a.test/repo.json', 'b']);
      expect(fetched.name, 'Faraway');
      final imported = readSkyStreamListing(
        jsonEncode(['https://a.test/repo.json', 5, 'b']),
        url: url,
        kind: 'collection',
      )!;
      expect(imported.repos, ['https://a.test/repo.json', 'b']);
      expect(imported.name, isNull);
      expect(imported.declaredIds, {_hash(url)});
    });

    test('none, or one that will not read, is no listing', () {
      expect(readSkyStreamListing(null, url: url, kind: 'repository'), isNull);
      expect(readSkyStreamListing('{', url: url, kind: 'repository'), isNull);
      expect(
        readSkyStreamListing(
          '{"manifest":{"name":"x"}}',
          url: url,
          kind: 'repository',
        ),
        isNull,
      );
    });

    test('the id an install records is the packageName, else the id, else '
        'the hash', () {
      String recorded(Map<String, Object?> manifest) => readSkyStreamListing(
        jsonEncode({'manifest': manifest, 'lists': <Object?>[]}),
        url: url,
        kind: 'repository',
      )!.recordedId;
      const lists = ['https://repo.test/p.json'];
      expect(
        recorded({
          'name': 'R',
          'packageName': 'p',
          'id': 'i',
          'pluginLists': lists,
        }),
        'p',
      );
      expect(recorded({'name': 'R', 'id': 'i', 'pluginLists': lists}), 'i');
      expect(
        recorded({'name': 'R', 'id': null, 'pluginLists': lists}),
        _hash(url),
      );
    });

    Uint8List bytesOf(String text) => Uint8List.fromList(utf8.encode(text));

    test('a fetched manifest is read, decoded only: in place under 16 KiB, '
        'on the worker at it', () async {
      Uint8List manifest(int bytes) {
        const text =
            '{"name":"Repo","packageName":"repo.pkg",'
            '"pluginLists":["https://repo.test/a.json"]}';
        final body = bytesOf('$text${' ' * (bytes - text.length)}');
        expect(body.length, bytes);
        return body;
      }

      final small = await readSkyStreamManifest(
        manifest(16383),
        storedAddress: url,
      );
      expect(small.refusal, isNull);
      expect(small.manifest!.name, 'Repo');
      expect(small.manifest!.pluginLists, ['https://repo.test/a.json']);
      expect(debugSkyStreamListingReadOn, Isolate.current.debugName);

      final large = await readSkyStreamManifest(
        manifest(16384),
        storedAddress: url,
      );
      expect(large.manifest!.name, 'Repo');
      expect(debugSkyStreamListingReadOn, 'skystream listing');
    });

    test('a fetched manifest that is no JSON, or no repository, is refused '
        'with why', () async {
      final notJson = await readSkyStreamManifest(
        Uint8List.fromList(utf8.encode('<html>')),
        storedAddress: url,
      );
      expect(notJson.manifest, isNull);
      expect(notJson.refusal, isNotNull);
      final notRepo = await readSkyStreamManifest(
        Uint8List.fromList(utf8.encode('{"name":"x"}')),
        storedAddress: url,
      );
      expect(notRepo.manifest, isNull);
      expect(notRepo.refusal, isNotNull);
    });

    // Ruling 2H-39 I1.
    test('a fresh manifest, with one list answering a JSON object, keeps '
        "that list's stored plugins and etag", () async {
      final built = await buildSkyStreamListing(
        manifest: bytesOf(
          jsonEncode({
            'name': 'Repo',
            'packageName': 'repo.pkg',
            'pluginLists': [
              'https://repo.test/a.json',
              'https://repo.test/b.json',
            ],
          }),
        ),
        stored: () async => repositoryListing(),
        lists: [
          SkyStreamListFetched(
            'https://repo.test/a.json',
            body: Uint8List.fromList(utf8.encode('{"error":"rate limited"}')),
            etag: '"a2"',
          ),
          SkyStreamListFetched(
            'https://repo.test/b.json',
            body: Uint8List.fromList(utf8.encode('[]')),
            etag: '"b2"',
          ),
        ],
      );
      expect(built.refusal, isNull);
      expect(built.refusals, ['it is not a list of plugins', null]);
      expect(built.lists.first.etag, '"a1"');
      expect(
        [for (final entry in built.lists.first.entries) entry.packageName],
        ['com.example.alpha'],
      );
      expect(built.lists.last.etag, '"b2"');
      expect(built.lists.last.entries, isEmpty);
      final listing = readSkyStreamListing(
        built.listing,
        url: url,
        kind: 'repository',
      )!;
      expect(listing.packages, {'com.example.alpha'});
    });

    // The construction rule (the final review's Stage 3).
    test("a repository's listing is built on the worker, whatever its size: "
        'from a small stored one, or from a manifest of a few bytes, which '
        'it encodes again', () async {
      final kept = await buildSkyStreamListing(
        manifest: null,
        stored: () async => repositoryListing(),
        lists: const [
          SkyStreamListKept('https://repo.test/a.json'),
          SkyStreamListKept('https://repo.test/b.json'),
        ],
      );
      expect(kept.refusal, isNull);
      expect(debugSkyStreamListingReadOn, 'skystream listing');
      expect(
        readSkyStreamListing(
          kept.listing,
          url: url,
          kind: 'repository',
        )!.packages,
        {'com.example.alpha', 'com.example.bravo'},
      );

      debugSkyStreamListingReadOn = 'unset';
      final fresh = await buildSkyStreamListing(
        manifest: bytesOf(
          '{"name":"R","id":"x","n":1e20,'
          '"pluginLists":["https://repo.test/a.json"]}',
        ),
        stored: () async => null,
        lists: [
          SkyStreamListFetched('https://repo.test/a.json', body: bytesOf('[]')),
        ],
      );
      expect(debugSkyStreamListingReadOn, 'skystream listing');
      expect(
        fresh.listing,
        '{"manifest":{"name":"R","id":"x","n":100000000000000000000.0,'
        '"pluginLists":["https://repo.test/a.json"]},'
        '"lists":[{"url":"https://repo.test/a.json","etag":null,'
        '"plugins":[]}]}',
      );
    });

    test("a collection's listing is built on the worker, whatever its size, "
        'its manifest encoded again', () async {
      final built = await buildSkyStreamCollectionListing(
        bytesOf('{"name":"C", "repos":["https://a.test/r.json"], "n":1e20}'),
      );
      expect(built.refusal, isNull);
      expect(
        built.listing,
        '{"manifest":{"name":"C","repos":["https://a.test/r.json"],'
        '"n":100000000000000000000.0}}',
      );
      expect(debugSkyStreamListingReadOn, 'skystream listing');
    });

    test("an installed row's details, given a new address, are encoded "
        'again on the worker, whatever their size', () async {
      debugSkyStreamListingReadOn = 'unset';
      final moved = await withSkyStreamRepositoryUrl(
        '{"repositoryId":"r","repositoryUrl":"https://a.test/old.json"}',
        'https://a.test/new.json',
      );
      expect(
        moved,
        '{"repositoryId":"r","repositoryUrl":"https://a.test/new.json"}',
      );
      expect(debugSkyStreamListingReadOn, 'skystream listing');
    });

    // Ruling 2H-38 I1: the workers never throw.
    group('never throws', () {
      String deep(int depth) => '${'[' * depth}${']' * depth}';

      test('a manifest nested too deep to encode again refuses its '
          "listing, a repository's or a collection's, as it is read only to "
          'say what it holds', () async {
        final repository = bytesOf(
          '{"name":"R","id":"x","pluginLists":["https://repo.test/a.json"],'
          '"x":${deep(100000)}}',
        );
        final read = await readSkyStreamManifest(
          repository,
          storedAddress: url,
        );
        expect(read.refusal, isNull);
        expect(read.manifest!.pluginLists, ['https://repo.test/a.json']);

        final built = await buildSkyStreamListing(
          manifest: repository,
          stored: () async => null,
          lists: [
            SkyStreamListFetched(
              'https://repo.test/a.json',
              body: bytesOf('[]'),
            ),
          ],
        );
        expect(built.refusal, 'it is nested too deep');
        expect(debugSkyStreamListingReadOn, 'skystream listing');

        final collection = await buildSkyStreamCollectionListing(
          bytesOf(
            '{"name":"C","repos":["https://a.test/r.json"],'
            '"x":${deep(100000)}}',
          ),
        );
        expect(collection.refusal, 'it is nested too deep');
        expect(debugSkyStreamListingReadOn, 'skystream listing');
      });

      test('a manifest that throws as it is read is unexpected, and nobody is '
          'blamed for it', () async {
        final read = await readSkyStreamManifest(
          bytesOf('{"name":"R","id":"x","pluginLists":[${deep(100000)}]}'),
          storedAddress: url,
        );
        expect(read.manifest, isNull);
        // Where the stack ends is chance: in the `finally` of the SDK's own
        // `List.toString`, a debug build's assertion fails in its place.
        expect(
          read.refusal,
          isIn([
            'it could not be read (StackOverflowError)',
            'it could not be read (_AssertionError)',
          ]),
        );
        expect(read.code, CatalogFaultCode.unexpected);
      });

      test('a plugin list nested too deep to encode again is refused '
          'alone', () async {
        final built = await buildSkyStreamListing(
          manifest: bytesOf(
            '{"name":"R","id":"x","pluginLists":["https://repo.test/a.json"]}',
          ),
          stored: () async => null,
          lists: [
            SkyStreamListFetched(
              'https://repo.test/a.json',
              body: Uint8List.fromList(utf8.encode('[${deep(100000)}]')),
            ),
          ],
        );
        expect(built.refusal, isNull);
        expect(built.refusals, ['it is nested too deep']);
        expect(debugSkyStreamListingReadOn, 'skystream listing');
      });

      test('a stored listing with a list entry nested too deep to name '
          'reads as none', () async {
        final stored =
            '{"manifest":{"name":"R","id":"x","pluginLists":'
            '["https://repo.test/a.json",${deep(100000)}]},"lists":[]}';
        expect(
          await readSkyStreamRow(stored, url: url, kind: 'repository'),
          isNull,
        );
      });

      test('details nested too deep to encode again are none', () async {
        final details = '{"repositoryId":"r","x":${deep(100000)}}';
        expect(
          await withSkyStreamRepositoryUrl(details, 'https://a.test/r.json'),
          isNull,
        );
      });
    });

    test('a listing of 16 KiB or more is read off the UI isolate', () async {
      final big = jsonEncode({
        'manifest': {
          'name': 'Big',
          'id': 'big',
          'pluginLists': ['https://repo.test/a.json'],
        },
        'lists': [
          {
            'url': 'https://repo.test/a.json',
            'etag': null,
            'plugins': [
              for (var i = 0; i < 400; i++)
                {
                  'packageName': 'com.example.p$i',
                  'name': 'P$i',
                  'version': 1,
                  'url': 'https://p.test/$i.sky',
                },
            ],
          },
        ],
      });
      expect(big.length, greaterThan(16 * 1024));
      final read = await readSkyStreamRow(big, url: url, kind: 'repository');
      expect(read!.packages, hasLength(400));
      expect(debugSkyStreamListingReadOn, 'skystream listing');

      await readSkyStreamRow(repositoryListing(), url: url, kind: 'repository');
      expect(debugSkyStreamListingReadOn, Isolate.current.debugName);
    });
  });

  group('each search over fetched text is linear', () {
    test('the GitHub proxy rewrite over 64 KiB', () {
      final inputs = [
        'https://raw.githubusercontent.com/${'a' * (64 * 1024)}',
        'https://raw.githubusercontent.com/a/${'b' * (64 * 1024)}',
        'https://raw.githubusercontent.com/a/b/${'c/' * (32 * 1024)}\n',
        'raw.githubusercontent.com' * (64 * 1024 ~/ 25),
      ];
      for (final input in inputs) {
        final ms = _bestOfFive(
          () => skyStreamFetchAddress(input, githubProxy: true),
        );
        expect(ms, lessThan(200));
      }
    });

    test("_resolve's patterns over a collection's 64 KiB addresses", () {
      final inputs = [
        '${'a' * (64 * 1024)}!',
        '${'a-' * (32 * 1024)} ',
        '${'a.' * (32 * 1024)} ',
        'a${'+' * (64 * 1024)}x',
        '${'a' * (64 * 1024)}://',
        'x://${'y' * (64 * 1024)}\n',
        '${'!_-' * (21 * 1024)} ',
      ];
      for (final input in inputs) {
        final ms = _bestOfFive(() => skyStreamAddressOf(input));
        expect(ms, lessThan(200));
      }
    });

    test('the package-name check over 64 KiB', () {
      final inputs = [
        '${'a' * (64 * 1024)}!',
        '${'a.' * (32 * 1024)}/',
        '.${'a' * (64 * 1024)}',
      ];
      for (final input in inputs) {
        final ms = _bestOfFive(() => isSkyStreamPackageName(input));
        expect(ms, lessThan(200));
      }
    });
  });
}
