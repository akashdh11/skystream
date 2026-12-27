// What a stranger's Stremio manifest becomes on the shelf (plan 6G-3b): cut or
// left out, never thrown, and nothing in it says the add-on's address, which
// can hold a person's key. So no matcher gets one here either.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/shelf/shelf_list.dart';
import 'package:sky_extensions/src/shelf/stremio_shelf_list.dart';

const _key = 'made-up-key';
const _url = 'https://one.invalid/$_key/manifest.json?k=$_key';

ShelfList? _read(Object? manifest) =>
    stremioShelfListOf(jsonEncode(manifest), url: _url);

ShelfItem _one(Map<String, Object?> manifest) => _read(manifest)!.items!.single;

/// Everything in [list] that a page or a log could show.
List<String?> _textsOf(ShelfList list) => [
  list.name,
  list.description,
  '$list',
  for (final item in list.items!) ...[
    item.name,
    item.version,
    item.description,
    item.icon,
    item.searchText,
    item.token,
    ...item.authors,
    ...item.languages,
    ...item.types,
    ...item.formats,
    '$item',
  ],
];

void main() {
  test('an add-on, whole', () {
    final list = _read({
      'id': 'invalid.one',
      'name': 'The One',
      'version': '1.4.0',
      'description': 'Films\nand more',
      'logo': 'https://one.invalid/i.png',
      'types': ['movie', 'series'],
      'resources': [
        'catalog',
        'meta',
        {
          'name': 'stream',
          'types': ['movie'],
        },
        'subtitles',
      ],
      'catalogs': [
        {'type': 'movie', 'id': 'top'},
      ],
      'behaviorHints': {'configurationRequired': true, 'configurable': true},
    })!;
    final item = list.items!.single;

    expect((list.name, list.description), ('The One', 'Films and more'));
    expect((list.follows, list.cut), (null, false));
    final id = ExtensionIds.stremio(_url);
    expect(item.id == id, isTrue, reason: 'its id is its address');
    expect(identical(list[id.id], item), isTrue, reason: 'found by its id');
    expect(item.token, shelfTokenOf(id.key));
    expect((item.name, item.version), ('The One', '1.4.0'));
    expect(item.description, 'Films and more');
    expect(item.icon, 'https://one.invalid/i.png');
    expect(item.types, ['movie', 'series']);
    expect(item.offers, StremioOffer.values.toSet());
    expect((item.needsSetup, item.configurable), (true, true));
    expect(item.builtIn == null, isTrue);
    expect([...item.authors, ...item.languages, ...item.formats], isEmpty);
    expect(item.marks, isEmpty);
    expect(item.bytes, isNull);
    expect((item.status, item.isNew), (ShelfStatus.ok, false));
    expect(item.searchText, 'the one\n\n\ninvalid.one\nfilms and more');

    final seen = item.withNew(true);
    expect(seen.offers, item.offers);
    expect((seen.needsSetup, seen.configurable), (true, true));
  });

  test("one of the app's own add-ons is known, at another address too", () {
    ExtensionId? builtInOf(String id, {String url = _url}) =>
        stremioShelfListOf(
          jsonEncode({'id': id, 'name': 'One'}),
          url: url,
        )!.items!.single.builtIn;
    final cinemeta = StremioBuiltIns.cinemeta;
    final subtitles = StremioBuiltIns.openSubtitles;
    expect(builtInOf(cinemeta.manifest!.id) == cinemeta.id, isTrue);
    expect(builtInOf(subtitles.manifest!.id) == subtitles.id, isTrue);
    expect(
      builtInOf('invalid.one', url: cinemeta.manifestUrl) == cinemeta.id,
      isTrue,
      reason: 'by its address',
    );
    final copy = _one({'id': cinemeta.manifest!.id});
    expect(copy.withNew(true).builtIn == cinemeta.id, isTrue);
  });

  test('an add-on that says no more than it has to', () {
    final item = _one({'id': 'invalid.one'});
    expect(
      (item.name, item.version),
      ('Add-on', '0.0.0'),
      reason: 'as it runs',
    );
    expect((item.description, item.icon), (null, null));
    expect([...item.types, ...item.offers], isEmpty);
    expect((item.needsSetup, item.configurable), (false, false));
  });

  test('a wrong type in every field leaves that field out', () {
    for (final wrong in <Object?>[
      null,
      {'a': 1},
      [
        {'a': 1},
        null,
      ],
    ]) {
      final item = _one({
        'id': 'invalid.one',
        for (final field in [
          'name', 'version', 'description', 'logo', 'types', //
          'resources', 'catalogs', 'idPrefixes', 'behaviorHints', //
        ])
          field: wrong,
      });
      expect((item.name, item.version), ('Add-on', '0.0.0'), reason: '$wrong');
      expect((item.description, item.icon), (null, null));
      expect([...item.types, ...item.offers], isEmpty);
      expect(item.needsSetup, isFalse);
    }
  });

  test('what is no manifest is no list', () {
    for (final text in [
      '',
      'no json',
      'null',
      '7',
      '[]',
      '{}',
      '{"name": "Neither an id nor a resource"}',
      '${'[' * 100000}${']' * 100000}',
    ]) {
      expect(
        stremioShelfListOf(text, url: _url) == null,
        isTrue,
        reason: text.length > 60 ? 'nested deep' : text,
      );
    }
  });

  group('it offers', () {
    Set<StremioOffer> of(
      List<Object?> resources, {
      List<Object?> catalogs = const [],
    }) => _one({
      'id': 'invalid.one',
      'resources': resources,
      'catalogs': catalogs,
    }).offers;
    const top = {'type': 'movie', 'id': 'top'};

    test('what the runtime would ask it for', () {
      expect(of(['stream']), {StremioOffer.links});
      expect(of(['subtitles', 'meta']), {
        StremioOffer.details,
        StremioOffer.subtitles,
      });
      expect(of(['addon_catalog', 'Stream']), isEmpty);
    });

    test('catalogs only with a catalog in it, and with the resource', () {
      expect(of(['catalog'], catalogs: [top]), {StremioOffer.catalogs});
      expect(of(['catalog']), isEmpty);
      expect(
        of(
          ['catalog'],
          catalogs: [
            {'type': 'movie'},
          ],
        ),
        isEmpty,
      );
      expect(of(['meta'], catalogs: [top]), {StremioOffer.details});
    });

    test('them in one order, however it lists them', () {
      expect(
        of(
          ['subtitles', 'stream', 'meta', 'catalog'],
          catalogs: [top],
        ).toList(),
        StremioOffer.values,
      );
    });
  });

  test('long texts are cut', () {
    final item = _one({
      'id': 'i' * 500,
      'name': 'n' * 500,
      'version': '1' * 500,
      'description': 'd' * 5000,
      'types': [for (var i = 0; i < 50; i++) '$i' * 60],
    });
    expect((item.name.length, item.version!.length), (80, 40));
    expect(item.description, hasLength(400));
    expect(item.types, hasLength(12));
    expect(item.types.every((one) => one.length <= 30), isTrue);
    expect(item.searchText.length, lessThan(600));
  });

  test('nothing says the address, not even of one without a name', () {
    for (final manifest in [
      {'id': 'invalid.one', 'name': 'One'},
      {'id': 'invalid.one', 'name': ' \n '},
    ]) {
      final list = _read(manifest)!;
      for (final (index, text) in _textsOf(list).indexed) {
        expect(
          text?.contains(_key) ?? false,
          isFalse,
          reason: 'text $index of ${manifest['name']}',
        );
      }
    }
    final list = _read({'id': 'invalid.one', 'name': ' '})!;
    expect(list.name, null, reason: 'the row of the repository names it');
    expect(list.items!.single.name, 'one.invalid');
    final keyed = stremioShelfListOf(
      '{"id": "invalid.one"}',
      url: 'https://0a1b2c3d4e5f6a7b8c9d.one.invalid/manifest.json',
    )!;
    expect(keyed.items!.single.name, 'Add-on', reason: "the manifest's own");
    final unnamed = stremioShelfListOf(
      '{"id": "invalid.one", "name": ""}',
      url: 'https://0a1b2c3d4e5f6a7b8c9d.one.invalid/manifest.json',
    )!;
    expect(unnamed.items!.single.name, '….one.invalid');
  });
}
