// What a stranger's Nuvio manifest becomes on the shelf (plan 6G-1b): cut or
// left out, never thrown, and in time.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/shelf/nuvio_shelf_list.dart';
import 'package:sky_extensions/src/shelf/shelf_list.dart';
import 'package:sky_test/thread_time.dart';

const _url = 'https://a.test/manifest.json';

ShelfList? _read(List<Object?> scrapers, {String platform = 'android'}) =>
    nuvioShelfListOf(
      jsonEncode({
        'name': 'A',
        'version': '1.0.0',
        'description': 'Made up',
        'scrapers': scrapers,
      }),
      url: _url,
      platform: platform,
    );

Map<String, Object?> _scraper(String id) => {'id': id, 'filename': '$id.js'};

ShelfItem _one(Map<String, Object?> said) => _read([
  {..._scraper('one'), ...said},
])!.items!.single;

void main() {
  test('a scraper, whole', () {
    final item = _one({
      'name': 'The One',
      'version': '1.4.0',
      'description': 'Films\nand more',
      'author': 'Ann',
      'logo': 'https://a.test/i.png',
      'supportedTypes': ['movie', 'tv'],
      'contentLanguage': ['hi', 'en'],
      'formats': ['mkv', 'm3u8'],
      'enabled': false,
      'limited': true,
      'supportedPlatforms': ['ios'],
    });
    expect(item.id, ExtensionIds.nuvio(_url, 'one'));
    expect(item.token, shelfTokenOf(item.id.key));
    expect((item.name, item.version), ('The One', '1.4.0'));
    expect(item.description, 'Films and more');
    expect(item.icon, 'https://a.test/i.png');
    expect(item.authors, ['Ann']);
    expect(item.languages, ['hi', 'en']);
    expect(item.types, ['movie', 'tv']);
    expect(item.formats, ['mkv', 'm3u8']);
    expect(item.marks, ShelfMark.values.toSet());
    expect((item.bytes, item.status), (null, ShelfStatus.ok));
    expect(
      item.searchText,
      'the one\nann\nhi en\none\nfilms and more',
      reason: "its own id, without the slug of its repository's address",
    );
  });

  test('a scraper that says no more than it has to', () {
    final item = _one(const {});
    expect((item.name, item.version), ('one', '0.0.0'));
    expect(item.types, ['movie', 'tv'], reason: 'as it is run');
    expect(item.marks, isEmpty);
    expect((item.description, item.icon), (null, null));
    expect([...item.authors, ...item.languages, ...item.formats], isEmpty);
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
        for (final field in [
          'name', 'version', 'description', 'author', 'logo', //
          'supportedTypes', 'contentLanguage', 'formats', 'enabled', //
          'limited', 'supportedPlatforms', 'disabledPlatforms', //
        ])
          field: wrong,
      });
      expect((item.name, item.version), ('one', '0.0.0'), reason: '$wrong');
      expect((item.description, item.icon), (null, null));
      expect(item.authors, isEmpty);
      expect(item.languages, isEmpty);
      expect(item.marks, isEmpty);
    }
  });

  test('what it leaves out is what the catalog leaves out', () {
    final scrapers = [
      null,
      'text',
      <String, Object?>{},
      {'id': 'no file'},
      {'filename': 'noid.js'},
      _scraper('x' * (ExtensionIds.longestNuvioScraperId + 1)),
      _scraper('x' * ExtensionIds.longestNuvioScraperId),
      _scraper('good'),
    ];
    final list = _read(scrapers)!;
    expect(
      {for (final item in list.items!) item.id},
      {
        for (final scraper in NuvioManifest.parse({
          'scrapers': scrapers,
        }, repositoryUrl: _url)!.scrapers)
          scraper.id,
      },
    );
    expect(list.items, hasLength(2));
  });

  group('two entries of one id are one row,', () {
    Map<String, Object?> entry(
      String name, {
      bool? enabled,
      List<String>? on,
    }) => {
      ..._scraper('one'),
      'name': name,
      'enabled': ?enabled,
      'supportedPlatforms': ?on,
    };
    ShelfItem of(List<Map<String, Object?>> entries) {
      final list = _read(entries)!;
      final item = list.items!.single;
      expect(list[item.id.id], same(item));
      return item;
    }

    test('of the one that runs here', () {
      final item = of([
        entry('Phone', on: ['ios']),
        entry('Here', on: ['android']),
        entry('Later'),
      ]);
      expect(item.name, 'Here');
      expect(item.marks, isEmpty);
    });

    test('of the one that is on by itself', () {
      final item = of([
        entry('Off', enabled: false),
        entry('On'),
        entry('Elsewhere', on: ['ios']),
      ]);
      expect(item.name, 'On');
      expect(item.marks, isEmpty);
    });

    test('of the first, when none runs here', () {
      final item = of([
        entry('Phone', enabled: false, on: ['ios']),
        entry('Mac', on: ['macos']),
      ]);
      expect(item.name, 'Phone');
      expect(item.marks, {ShelfMark.offByDefault, ShelfMark.notHere});
    });
  });

  test('by name, whatever its case', () {
    final list = _read([
      for (final name in ['beta', 'Alpha', 'Gamma'])
        {..._scraper(name.toLowerCase()), 'name': name},
    ])!;
    expect(
      [for (final item in list.items!) item.name],
      ['Alpha', 'beta', 'Gamma'],
    );
    expect((list.name, list.description, list.cut), ('A', 'Made up', false));
  });

  test('texts of 100,000 characters are cut, in time', () {
    final long = 'long ' * 20000;
    late ShelfItem item;
    final took = threadTime(() {
      item = _one({
        for (final field in ['name', 'version', 'description', 'author'])
          field: long,
        for (final field in ['supportedTypes', 'contentLanguage', 'formats'])
          field: [for (var i = 0; i < 100; i++) '$i $long'],
      });
    });
    expect(item.name.length, lessThanOrEqualTo(80));
    expect(item.version!.length, lessThanOrEqualTo(40));
    expect(item.description!.length, lessThanOrEqualTo(400));
    expect(item.authors.single.length, lessThanOrEqualTo(40));
    for (final some in [item.types, item.languages, item.formats]) {
      expect(some.length, inInclusiveRange(1, 24));
      expect(some.every((one) => one.length <= 30), isTrue);
    }
    expect(took, lessThan(const Duration(seconds: 1)));
  });

  test('more than a shelf shows is cut, and it says so', () {
    final list = _read([
      for (var i = 0; i < kShelfMaxItems + 5; i++) _scraper('p$i'),
    ])!;
    expect(list.items, hasLength(kShelfMaxItems));
    expect(list.cut, isTrue);
  });

  test('what is no manifest is none', () {
    for (final text in ['', 'no', '[]', '7', '{"scrapers":', '[' * 100000]) {
      expect(
        nuvioShelfListOf(text, url: _url, platform: 'android'),
        isNull,
        reason: text.length < 20 ? text : null,
      );
    }
    expect(
      nuvioShelfListOf('{}', url: _url, platform: 'android')!.items,
      isEmpty,
    );
  });
}
