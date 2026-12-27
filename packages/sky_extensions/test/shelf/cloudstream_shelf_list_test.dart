// What a stranger's CloudStream list becomes on the shelf (plan 6D-5): cut or
// left out, never thrown, and in time.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/shelf/cloudstream_shelf_list.dart';
import 'package:sky_extensions/src/shelf/shelf_list.dart';
import 'package:sky_test/thread_time.dart';

const _url = 'https://a.test/repo.json';
final _slug = ExtensionIds.cloudStreamSlug(_url);

ShelfList? _read(List<Object?> plugins, {Object? name = 'A'}) =>
    cloudStreamShelfListOf(
      jsonEncode({
        'url': _url,
        'name': name,
        'description': 'Made up',
        'plugins': plugins,
      }),
      url: _url,
    );

Map<String, Object?> _plugin(String name, {Object? version = 1}) => {
  'internalName': name,
  'name': name,
  'url': 'https://a.test/$name.cs3',
  'version': version,
  'pluginList': 'https://a.test/plugins.json',
};

ShelfItem _one(Map<String, Object?> said) => _read([
  {..._plugin('One'), ...said},
])!.items!.single;

void main() {
  test('a plugin, whole', () {
    final item = _one({
      'name': 'The One',
      'version': 12,
      'description': 'Films\nand more',
      'iconUrl': 'https://a.test/i.png?size=%size%',
      'authors': ['Ann', 'Bob'],
      'language': 'hi',
      'tvTypes': ['Movie', 'TvSeries'],
      'fileSize': 2048,
      'status': 3,
    });
    expect(item.id, ExtensionId(ExtensionSystem.cloudstream, '$_slug/One'));
    expect((item.name, item.version), ('The One', '12'));
    expect(item.description, 'Films and more');
    expect(item.icon, 'https://a.test/i.png?size=128');
    expect(item.authors, ['Ann', 'Bob']);
    expect(item.languages, ['hi']);
    expect(item.types, ['Movie', 'TvSeries']);
    expect(item.bytes, 2048);
    expect(item.status, ShelfStatus.beta);
    expect(
      item.searchText,
      'the one\nann bob\nhi\none\nfilms and more',
      reason: 'its internal name, without the slug of its repository',
    );
  });

  test('each status the one who made it can give', () {
    expect(
      [
        for (final said in [0, 1, 2, 3, 9, 'x']) _one({'status': said}).status,
      ],
      [
        ShelfStatus.down,
        ShelfStatus.ok,
        ShelfStatus.slow,
        ShelfStatus.beta,
        ShelfStatus.ok,
        ShelfStatus.ok,
      ],
    );
  });

  test('a wrong type in every field leaves that field out', () {
    for (final wrong in <Object?>[
      null,
      7,
      true,
      {'a': 1},
      [
        {'a': 1},
        null,
      ],
    ]) {
      final item = _one({
        for (final field in [
          'name', 'description', 'iconUrl', 'authors', 'language', //
          'tvTypes', 'status',
        ])
          field: wrong,
        'fileSize': wrong is int ? -wrong : wrong,
      });
      expect(item.name, 'One', reason: '$wrong');
      expect((item.description, item.icon, item.bytes), (null, null, null));
      expect(item.authors, isEmpty);
      expect(item.languages, isEmpty);
      expect(item.types, isEmpty);
    }
  });

  test('what the catalog can not install is not shown', () {
    final list = _read([
      null,
      'text',
      <String, Object?>{},
      _plugin('Text', version: '1'),
      _plugin(''),
      _plugin('x' * 300),
      _plugin('Good'),
    ])!;
    expect([for (final item in list.items!) item.name], ['Good']);
  });

  test('two entries of one plugin are one row, of the higher version, the '
      'first of two that are alike', () {
    final list = _read([
      {..._plugin('One', version: 2), 'name': 'First'},
      {..._plugin('One', version: 3), 'name': 'Second'},
      {..._plugin('One', version: 3), 'name': 'Third'},
    ])!;
    expect(list.items!.single.name, 'Second');
    expect(list['$_slug/One'], same(list.items!.single));
    expect(list['One'], isNull);
  });

  test('by name, whatever its case', () {
    final list = _read([_plugin('beta'), _plugin('Alpha'), _plugin('Gamma')])!;
    expect(
      [for (final item in list.items!) item.name],
      ['Alpha', 'beta', 'Gamma'],
    );
    expect((list.name, list.description, list.cut), ('A', 'Made up', false));
  });

  test('a name and a description of 100,000 characters are cut, in time', () {
    final long = 'long ' * 20000;
    late ShelfItem item;
    final took = threadTime(() {
      item = _one({'name': long, 'description': long});
    });
    expect(item.name.length, lessThanOrEqualTo(80));
    expect(item.description!.length, lessThanOrEqualTo(400));
    expect(took, lessThan(const Duration(seconds: 1)));
  });

  test('more than a shelf shows is cut, and it says so', () {
    final list = _read([
      for (var i = 0; i < kShelfMaxItems + 5; i++) _plugin('P$i'),
    ])!;
    expect(list.items, hasLength(kShelfMaxItems));
    expect(list.cut, isTrue);
  });

  test('what is no listing is none', () {
    for (final text in ['', 'no', '[]', '7', '{"plugins":', '[' * 100000]) {
      expect(cloudStreamShelfListOf(text, url: _url), isNull);
    }
    expect(cloudStreamShelfListOf('{}', url: _url)!.items, isEmpty);
  });

  test('what an install left of a plugin, and nothing of one that left '
      'nothing readable', () {
    ExtensionId id(String name) =>
        ExtensionId(ExtensionSystem.cloudstream, '$_slug/$name');
    final read = cloudStreamShelfDetailsOf([
      (
        id('One'),
        jsonEncode({
          'info': {..._plugin('One'), 'name': 'The One', 'language': 'en'},
        }),
      ),
      (id('Two'), 'no json'),
      (id('Three'), '{"info":7}'),
      (id('Four'), '{"info":{}}'),
    ]);
    expect(read.keys, ['$_slug/One', '$_slug/Four']);
    expect(read['$_slug/One']!.name, 'The One');
    expect(read['$_slug/One']!.version, isNull);
    expect(read['$_slug/Four']!.name, 'Four');
  });
}
