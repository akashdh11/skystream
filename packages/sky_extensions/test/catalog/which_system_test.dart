// Which of the other systems a file belongs to (plan 6C-R4): each system's file
// in each of its forms, looked at for each of the others, and what is nobody's
// for sure. What an add makes of it is in `catalog_fault_table_test`.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/src/catalog/catalog_error.dart';
import 'package:sky_extensions/src/catalog/catalog_fault.dart';
import 'package:sky_extensions/src/catalog/catalog_fetcher.dart';
import 'package:sky_extensions/src/catalog/cloudstream_listing.dart';
import 'package:sky_extensions/src/catalog/which_system.dart';
import 'package:sky_extensions/src/stremio/stremio_manifest.dart'
    show kStremioManifestMaxBytes;

import 'which_system_files.dart';

const _sky = ExtensionSystem.skystream;
const _cs = ExtensionSystem.cloudstream;
const _nuvio = ExtensionSystem.nuvio;
const _stremio = ExtensionSystem.stremio;

Uint8List _bytes(Object? file) =>
    utf8.encode(file is String ? file : jsonEncode(file));

/// Whose [file] is on [except]'s page: from its bytes, with the [lists] it
/// names where the page has read them, and, where it is JSON and alone, decoded
/// already, which must say the same.
Future<ExtensionSystem?> _whose(
  Object? file, {
  List<Object?> lists = const [],
  required ExtensionSystem except,
}) async {
  final its = await whichSystem(
    _bytes(file),
    lists: [for (final list in lists) _bytes(list)],
    except: except,
  );
  if (file is! String && lists.isEmpty) {
    expect(systemOfJson(jsonDecode(jsonEncode(file)), except: except), its);
  }
  return its;
}

void main() {
  test("each system's file, in each of its forms, is that system's on every "
      "other's page, and nobody's on its own; a bare list of SkyStream's "
      "archives, which its own page refuses, is nobody's at all", () async {
    for (final MapEntry(key: owner, value: forms) in systemFiles.entries) {
      for (final MapEntry(key: form, value: (:file, lists: _))
          in forms.entries) {
        for (final page in ExtensionSystem.values) {
          // CloudStream reads such a document itself: its lists say whose it is.
          final listed =
              page == _cs && file is Map && file.containsKey('pluginLists');
          expect(
            await _whose(file, except: page),
            page == owner || listed || file == skyList ? null : owner,
            reason: '$form of ${owner.name}, on the page of ${page.name}',
          );
        }
      }
    }
  });

  test('a list goes by the files it names', () async {
    for (final (entries, its) in [
      // A strange entry names no file, and says nothing.
      ([7, null, <String, Object?>{}, ...csList], _cs),
      (['x', ...skyList], null),
      // Both, or something else beside: nobody can be sure.
      ([...csList, ...skyList], null),
      ([...skyList, ...csList], null),
      ([...csList, csEntry('C', 'https://cdn.test/c.zip')], null),
      ([...skyList, skyEntry('c', 'https://cdn.test/download?id=c.sky')], null),
      // Without CloudStream's own name for it, a file of that kind is no word.
      (
        [
          {'name': 'A', 'url': 'https://cdn.test/a.cs3'},
        ],
        null,
      ),
      ([csEntry('A', '.cs3')], null),
      ([7, 'x'], null),
      (<Object?>[], null),
    ]) {
      expect(await _whose(entries, except: _nuvio), its, reason: '$entries');
    }
    // One of them is the page's own.
    expect(await _whose([...csList, ...skyList], except: _cs), isNull);
    expect(await _whose([...csList, ...skyList], except: _sky), isNull);
  });

  test('a document whose lists the page has read goes by them, where their '
      'system takes the document too', () async {
    const both = {
      'name': 'R',
      'id': 'r',
      'manifestVersion': 1,
      'pluginLists': [pluginListAt],
    };
    const noId = {
      'name': 'R',
      'manifestVersion': 1,
      'pluginLists': [pluginListAt],
    };
    for (final (document, lists, page, its) in [
      (both, [csList], _sky, _cs),
      (both, [skyList], _cs, _sky),
      (both, [skyList, skyList], _cs, _sky),
      // One that is no list is passed over, as each reader does.
      (
        both,
        [
          '<html>',
          {'a': 1},
          csList,
        ],
        _sky,
        _cs,
      ),
      // SkyStream takes no document without an id or a package name.
      (noId, [skyList], _cs, null),
      // CloudStream takes none whose lists are no texts.
      (
        {
          ...both,
          'pluginLists': [7],
        },
        [csList],
        _sky,
        null,
      ),
      // SkyStream reads not one of them: they name no package.
      (
        both,
        [
          [
            {'name': 'A', 'url': 'https://cdn.test/a.sky'},
          ],
        ],
        _cs,
        null,
      ),
      // They do not agree, or say nothing.
      (both, [csList, skyList], _sky, null),
      (both, [<Object?>[]], _sky, null),
      (both, ['<html>'], _cs, null),
      // They are the page's own.
      (both, [skyList], _sky, null),
      (both, [csList], _cs, null),
    ]) {
      expect(
        await _whose(document, lists: lists, except: page),
        its,
        reason: '$document, $lists, on the page of ${page.name}',
      );
    }
  });

  test(
    'a file that its own system would find too much in is nobody\'s',
    () async {
      Map<String, Object?> sky(String field, int count) => {
        'name': 'R',
        'packageName': 'r',
        field: [for (var i = 0; i < count; i++) 'https://one.test/$i.json'],
      };
      for (final (most, field) in [
        (kCatalogMaxListsPerRepository, 'pluginLists'),
        (kCatalogMaxRepositoriesPerCollection, 'repos'),
      ]) {
        expect(await _whose(sky(field, most), except: _nuvio), _sky);
        expect(await _whose(sky(field, most + 1), except: _nuvio), isNull);
      }
      final cs = sky('pluginLists', kCatalogMaxListsPerRepository + 1)
        ..remove('packageName');
      expect(
        await _whose({...cs, 'manifestVersion': 1}, except: _nuvio),
        isNull,
      );

      final addon = {
        ...systemFiles[_stremio]!.values.first.file! as Map<String, Object?>,
        'description': 'x' * kStremioManifestMaxBytes,
      };
      expect(await whichSystem(_bytes(addon), except: _nuvio), isNull);
      addon['description'] = 'x' * (kStremioManifestMaxBytes ~/ 2);
      expect(await whichSystem(_bytes(addon), except: _nuvio), _stremio);
    },
  );

  test(
    'a system is named only where its own add asks for the very address',
    () {
      const everybody = {_sky, _cs, _nuvio, _stremio};
      for (final (typed, at, asking) in [
        (
          'https://a.test/manifest.json?k=1#x',
          {'https://a.test/manifest.json?k=1'},
          everybody,
        ),
        (
          ' a.test/repo.json ',
          {'https://a.test/repo.json'},
          {_sky, _cs, _nuvio},
        ),
        ('https://a.test/x', {'https://a.test/x'}, {_sky, _cs}),
        (
          'https://a.test/x',
          {'https://a.test/x/manifest.json'},
          {_nuvio, _stremio},
        ),
        // Stremio takes no host without a dot.
        (
          'localhost/manifest.json',
          {'https://localhost/manifest.json'},
          {_sky, _cs, _nuvio},
        ),
        // CloudStream asks over https alone.
        (
          'http://a.test/repo.json',
          {'http://a.test/repo.json'},
          {_sky, _nuvio},
        ),
        ('http://a.test/repo.json', {'https://a.test/repo.json'}, {_cs}),
        // A code, at each of its short links, and at SkyStream's own alone.
        (
          'SomeCode',
          {'https://cutt.ly/SomeCode', 'https://cutt.ly/somecode'},
          {_sky, _cs},
        ),
        ('SomeCode', {'https://cutt.ly/sky-somecode'}, {_sky}),
        ('!somecode', {'https://py.md/somecode'}, {_cs}),
        // A link, which the others refuse, but for SkyStream's page: it takes
        // any scheme, and reads CloudStream's by its own rules.
        (
          'cloudstreamrepo://a.test/manifest.json',
          {'https://a.test/manifest.json'},
          {_sky, _cs},
        ),
        (
          'cloudstreamrepo://https://a.test/manifest.json',
          {'https://a.test/manifest.json'},
          {_cs},
        ),
        (
          'nuvio://a.test/manifest.json',
          {'https://a.test/manifest.json'},
          {_nuvio},
        ),
        (
          'stremio://a.test/manifest.json',
          {'https://a.test/manifest.json'},
          {_stremio},
        ),
        ('https://a.test/repo.json', <String>{}, <ExtensionSystem>{}),
      ]) {
        expect(
          {
            for (final system in ExtensionSystem.values)
              ?ifItsAddReads(system, typed, at: at),
          },
          asking,
          reason: '$typed at $at',
        );
      }
      expect(
        ifItsAddReads(null, 'a.test/x.json', at: {'https://a.test/x.json'}),
        isNull,
      );
    },
  );

  test("a file two systems may claim, or that has only some of one's marks, is "
      "nobody's", () async {
    Map<String, Object?> form(ExtensionSystem system) =>
        systemFiles[system]!.values.first.file! as Map<String, Object?>;
    for (final (name, file) in [
      // SkyStream takes it, and CloudStream does.
      (
        "an id and a manifest's version",
        {
          'name': 'R',
          'id': 'r',
          'manifestVersion': 1,
          'pluginLists': [pluginListAt],
        },
      ),
      ('two in one', {...form(_nuvio), ...form(_stremio)}),
      (
        'no mark of either',
        {
          'name': 'R',
          'pluginLists': [pluginListAt],
        },
      ),
      (
        'lists of no text',
        {
          'name': 'R',
          'id': 'r',
          'pluginLists': [7],
        },
      ),
      (
        'repositories of no text',
        {
          'name': 'R',
          'id': 'r',
          'repos': [
            {'url': 'https://one.test'},
          ],
        },
      ),
      (
        'no name',
        {
          'id': 'r',
          'name': null,
          'repos': ['https://one.test'],
        },
      ),
      (
        'lists of nothing',
        {'name': 'R', 'manifestVersion': 1, 'pluginLists': <Object?>[]},
      ),
      ('no scraper', {...form(_nuvio), 'scrapers': <Object?>[]}),
      (
        'no scraper with a file',
        {
          ...form(_nuvio),
          'scrapers': [
            {'id': 'a'},
          ],
        },
      ),
      for (final mark in ['id', 'version', 'resources', 'types'])
        ('an add-on without $mark', {...form(_stremio)}..remove(mark)),
      (
        'a package.json',
        {
          'name': 'x',
          'version': '1.0.0',
          'dependencies': {'a': '1'},
        },
      ),
      ('an empty object', <String, Object?>{}),
    ]) {
      for (final page in ExtensionSystem.values) {
        expect(
          await _whose(file, except: page),
          isNull,
          reason: '$name, on the page of ${page.name}',
        );
      }
    }
  });

  test('a page, a file of another kind, a cut one and one nested too deep are '
      "nobody's, and none throws", () async {
    final cut = jsonEncode(csList);
    for (final text in [
      '',
      ' \n',
      '7',
      'null',
      '"x"',
      'hello',
      '<!doctype html><title>Sign in',
      cut.substring(0, cut.length - 1),
      '$cut]',
      '${'[' * 100000}${']' * 100000}',
      '{"scrapers": ${'[' * 100}7${']' * 100}, "name": "R", "version": "1"}',
      '{"resources": {"a": 1}, "id": 7, "types": 3, "version": []}',
    ]) {
      for (final page in ExtensionSystem.values) {
        expect(await _whose(text, except: page), isNull);
      }
    }
    // Bytes that are no text.
    final bytes = Uint8List.fromList([0xFF, 0xFE, 0x00, 0x5B, 0xC3]);
    expect(await whichSystem(bytes, except: _sky), isNull);
    // One with a byte-order mark reads.
    expect(await _whose('\ufeff$cut', except: _sky), _cs);
  });

  test('a file of 4 MiB is looked at on a worker, as every file is', () async {
    for (final size in [1, 4 * 1024 * 1024]) {
      debugWhichSystemReadOn = null;
      final file = [
        for (var length = 0, i = 0; length < size; length += 1000, i++)
          {...csEntry('P$i'), 'description': 'x' * 1000},
      ];
      expect(await whichSystem(_bytes(file), except: _stremio), _cs);
      expect(debugWhichSystemReadOn, 'which system');
    }
  });

  group('a link', () {
    /// What adding [link] to [page] is refused with, null when it isn't.
    CatalogFault? refused(String link, ExtensionSystem page) {
      try {
        refuseLinkOfOtherSystem(link, system: page, subject: 'x');
      } on CatalogNotARepository catch (error) {
        return error.fault;
      }
      return null;
    }

    test('of one system is refused by the others, and names it', () {
      for (final MapEntry(key: owner, value: links) in systemLinks.entries) {
        for (final link in links) {
          for (final page in ExtensionSystem.values) {
            expect(
              refused(link, page),
              page == owner || page == _sky && link == linkBothAskFor
                  ? isNull
                  : CatalogFault(
                      kind: CatalogErrorKind.notARepository,
                      code: CatalogFaultCode.otherSystem,
                      otherSystem: owner,
                    ),
              reason: '$link, on the page of ${page.name}',
            );
          }
        }
      }
    });

    test('that its own system would refuse too names nobody', () {
      for (final link in [
        // What Stremio opens a film, or its board, by.
        'stremio:///detail/movie/tt0000001/tt0000001',
        'stremio://detail/movie/tt0000001/tt0000001',
        'stremio:///board',
        'stremio://localhost:11470/manifest.json',
        'stremio://',
        'cloudstreamrepo://',
        'cloudstreamrepo://localhost/repo.json',
        'https://cs.repo/',
        'https://cs.repo/?',
        'nuvio://',
        'nuvio:///manifest.json',
      ]) {
        for (final page in ExtensionSystem.values) {
          expect(
            refused(link, page),
            isNull,
            reason: '$link, on the page of ${page.name}',
          );
        }
      }
    });

    test('is one that its own reader knows', () {
      expect(
        ExtensionIds.normalizeStremioAddress('stremio://a.test'),
        'https://a.test/manifest.json',
      );
      expect(
        ExtensionIds.normalizeNuvioAddress('nuvio://a.test/m.json'),
        'https://a.test/m.json',
      );
      for (final link in systemLinks[_cs]!) {
        expect(isCloudStreamShareLink(link), isTrue, reason: link);
      }
    });

    test('that names nobody is no matter here', () {
      for (final link in [
        '',
        'somecode',
        'a.test/stremio://',
        'https://a.test/manifest.json',
        'http://cs.repo/x',
        'skystream://a.test/repo.json',
        'Stremio://a.test/manifest.json',
      ]) {
        for (final page in ExtensionSystem.values) {
          expect(refused(link, page), isNull, reason: link);
        }
      }
    });
  });
}
