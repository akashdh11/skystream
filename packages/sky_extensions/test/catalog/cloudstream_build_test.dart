// The building of a CloudStream repository's listing (plan 6C-1): the text it
// writes is, to the byte, what the builder before it wrote for the same
// answers (`cloudstream_build_reference.dart`), over what this app stores and
// over what the import from v2 stored, and it asks for the stored text only
// when it keeps something of it.
@Timeout(Duration(seconds: 120))
library;

import 'dart:collection';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_json_text.dart'
    show kCatalogMaxJsonDepth;
import 'package:sky_extensions/src/catalog/cloudstream_listing.dart';

import 'cloudstream_build_reference.dart';

const _url = 'https://a.test/repo.json';
const _one = 'https://a.test/one.json';
const _two = 'https://a.test/two.json';
const _gone = 'https://a.test/gone.json';

Uint8List _bytes(String text) => utf8.encode(text);

CloudStreamListFetched _fetched(String url, Object body, {String? etag}) =>
    CloudStreamListFetched(
      url,
      body: body is String ? _bytes(body) : body as Uint8List,
      etag: etag,
    );

/// An address nothing can be read of.
final class _BrokenUri implements Uri {
  @override
  Object? noSuchMethod(Invocation invocation) => throw StateError('broken');
}

/// Answers that throw as they are gone through.
final class _BrokenList extends ListBase<CloudStreamListAnswer> {
  @override
  int length = 0;

  @override
  Iterator<CloudStreamListAnswer> get iterator => throw StateError('broken');

  @override
  CloudStreamListAnswer operator [](int index) => throw StateError('broken');

  @override
  void operator []=(int index, CloudStreamListAnswer value) {}
}

Future<CloudStreamBuiltListing> _build(
  List<CloudStreamListAnswer> lists, {
  String? stored,
  int counted = 0,
}) => buildCloudStreamListing(
  url: _url,
  name: 'R "quoted" \u0915',
  description: null,
  iconUrl: 'https://a.test/\u{1F600}.png',
  stored: () async => stored,
  lists: lists,
  counted: counted,
);

/// [entries], what each says.
List<String> _shown(List<CloudStreamEntry> entries) => [
  for (final entry in entries)
    [
      entry.list,
      entry.internalName,
      entry.name,
      entry.version,
      entry.url,
    ].join('|'),
];

List<String> _shownBefore(List<ReferenceEntry> entries) => [
  for (final ReferenceEntry(:info, :list) in entries)
    [
      list,
      info['internalName'],
      info['name'],
      info['version'],
      info['url'],
    ].join('|'),
];

/// Builds these answers over [stored] and expects what the reference makes of
/// them. Answers what was built.
Future<CloudStreamBuiltListing> _sameAsBefore(
  List<CloudStreamListAnswer> lists, {
  String? stored,
  String? reason,
}) async {
  final before = referenceCloudStreamListing(
    url: _url,
    name: 'R "quoted" \u0915',
    description: null,
    iconUrl: 'https://a.test/\u{1F600}.png',
    stored: stored,
    lists: lists,
  );
  final built = await _build(lists, stored: stored);
  expect(before.refusal, isNull, reason: reason);
  expect(built.listing, before.listing, reason: reason);
  expect(built.refusal, isNull, reason: reason);
  expect(built.refusals, before.refusals, reason: reason);
  expect(built.tooLarge, isFalse, reason: reason);
  expect(_shown(built.entries), _shownBefore(before.entries), reason: reason);
  // All of a plugin, as an install reads it of the listing: the first of its
  // name and version.
  final infos = await readCloudStreamInfos(built.listing, built.entries);
  for (final (index, entry) in built.entries.indexed) {
    final info = infos[index];
    final first = before.entries.firstWhere(
      (one) =>
          one.internalName == entry.internalName &&
          one.info['version'] == entry.version,
    );
    expect(jsonEncode(info), jsonEncode(first.info), reason: reason);
  }
  return built;
}

/// [name] as v2's `CsPluginInfo.toJson` wrote it.
Map<String, Object?> _info(String name, [int version = 1]) => {
  'internalName': name,
  'name': name,
  'url': 'https://files.test/$name.cs3',
  'version': version,
  'status': 1,
  'authors': ['somebody'],
  'description': 'Of $name',
  'tvTypes': ['Movie'],
  'language': 'en',
  'iconUrl': null,
  'fileSize': 5,
};

/// A stored listing as a build writes one.
String _stored(
  List<Map<String, Object?>> plugins, {
  Object? etags = const {_one: '"1"', _two: null},
}) => jsonEncode({
  'url': _url,
  'name': 'R',
  'description': null,
  'iconUrl': null,
  'plugins': plugins,
  'listEtags': etags,
});

/// A stored listing as the import from v2 left one: v2's own text, encoded
/// again, which names no list and records no etag.
String _imported(List<Object?> plugins) => jsonEncode({
  'url': _url,
  'name': 'R',
  'description': 'Of v2',
  'iconUrl': 'https://a.test/icon.png',
  'plugins': plugins,
});

/// An entry of a list as a repository serves it, by what is odd about it.
const _served = {
  'a full one':
      '{"internalName":"Alpha","name":"Alpha","url":"u","version":2,'
      '"status":3,"authors":["x","y"],"description":"d","tvTypes":["Movie"],'
      '"language":"en","iconUrl":"https://i.test/%size%.png","fileSize":7}',
  'the least one': '{"url":"","name":""}',
  'one with an internal name alone': '{"url":"u","internalName":"Only"}',
  'fields in another order, and more of them':
      '{"zeta":{"deep":[1,{"x":null}]},"fileSize":1,"version":1,"url":"u",'
      '"apiVersion":1,"name":"Order","repositoryUrl":"https://other.test"}',
  'numbers written otherwise':
      '{"url":"u","name":"Numbers","version":1.0,"status":2.9,"fileSize":1e3}',
  'numbers past what a number holds':
      '{"url":"u","name":"Huge","version":1e20,"status":-1e20,"fileSize":1e19}',
  'a version that is endless': '{"url":"u","name":"Endless","version":1e999}',
  'a version that is text': '{"url":"u","name":"Text","version":"1"}',
  'fields of a wrong type':
      '{"url":"u","internalName":"Wrong","name":5,"status":"1","authors":"x",'
      '"description":[],"tvTypes":{},"language":1,"iconUrl":2,"fileSize":"3"}',
  'lists that hold other things':
      '{"url":"u","name":"Mixed","authors":["a",1,null,["b"]],'
      '"tvTypes":[true,"Movie"]}',
  'no url': '{"name":"Nowhere"}',
  'a url that is no text': '{"name":"Nowhere","url":5}',
  'escapes, and a half of a pair':
      r'{"\u0075rl":"a\/b\u0020","name":"\ud800\u0915\n\"\\","description":""}',
  'other scripts': '{"url":"u","name":"\u0915\u0916 \u{1F600}"}',
  'one name given twice': '{"url":"u","name":"First","name":"Second"}',
  'a list of its own': '{"url":"u","name":"Claims","pluginList":"$_gone"}',
  'spaces': ' \n\t{ "url" : "u" , "name" : "Spaced" }\r\n',
  'names that differ in case alone':
      '{"url":"1","name":"same"},{"url":"2","name":"SAME"},'
      '{"url":"3","name":"Same"}',
  'no object': 'null,1,"text",[{"url":"u","name":"Inner"}],true',
};

/// What a list's address may answer that is no list of plugins.
final _refused = {
  'a web page': _bytes(' \n<html></html>'),
  'a web page after a byte-order mark': _bytes('\ufeff<html>'),
  'no JSON': _bytes('not JSON'),
  'nothing': _bytes(''),
  'spaces alone': _bytes('  \n'),
  'an object': _bytes('{"plugins":[]}'),
  'a number': _bytes('5'),
  'a list cut off': _bytes('[{"url":"u","name":"Cut"}'),
  'a comma too many': _bytes('[{"url":"u","name":"Comma"},]'),
  'something after the list': _bytes('[] []'),
};

/// Stored listings, by what they are.
final _storedListings = {
  'nothing': null,
  'what a build wrote': _stored([
    {..._info('Alpha'), 'pluginList': _one},
    {..._info('beta'), 'pluginList': _two},
    {..._info('Beta'), 'pluginList': _one},
    {..._info('Old'), 'pluginList': _gone},
  ]),
  'a bare list': _stored([_info('Alpha'), _info('Beta')], etags: const {}),
  "the import's": _imported([_info('Alpha'), _info('Zeta'), _info('Beta')]),
  "the import's, fields missing, more, and in another order": _imported([
    {'url': 'u', 'version': 1, 'name': 'Few', 'internalName': 'Few'},
    {'extra': 1, ..._info('More'), 'iconUrl': 'https://i.test/%size%'},
    {..._info('Alpha', 9), 'version': 9.0, 'status': 1.5},
    {..._info('Doubled'), 'version': 1},
    {..._info('Doubled'), 'version': 2},
  ]),
  'one with plugins that do not read': _imported([
    5,
    null,
    {'name': 'No url'},
    {..._info('Text version'), 'version': '1'},
    _info('Good'),
  ]),
  'named and unnamed plugins together': _stored([
    _info('Unnamed'),
    {..._info('Alpha'), 'pluginList': _one},
    {..._info('Number'), 'pluginList': 5},
    _info('Alpha'),
  ]),
  'etags that are no text': _stored(
    [],
    etags: const {
      _one: 5,
      _two: ['x'],
    },
  ),
  'etags that are no map': _stored([_info('Alpha')], etags: 'x'),
  'no plugins': '{"url":"$_url"}',
  'plugins that are no list': '{"plugins":{"url":"u","name":"n"}}',
  'plugins given twice':
      '{"plugins":[{"url":"u","name":"First"}],'
      '"plugins":[{"url":"u","name":"Second"}]}',
  'spaces and escapes':
      ' {"\\u0070lugins" : [ {"url":"u","name":"\\u0041"} ,\n'
      '{"url":"u","name":"\u0915","pluginList":"$_one"} ] } ',
  'a list': '[{"url":"u","name":"n"}]',
  'text cut off': '{"plugins":[{"url":"u","name":"n"}',
  'no JSON': 'x',
};

void main() {
  group('writes what the builder before it wrote:', () {
    for (final MapEntry(key: name, value: served) in _served.entries) {
      test('a list with $name', () async {
        // Beside others, so that its place shows too.
        final body = '[{"url":"u","name":"M"},$served,{"url":"u","name":"m"}]';
        await _sameAsBefore([_fetched(_one, body, etag: '"n"')]);
        await _sameAsBefore([
          _fetched(_one, body),
          const CloudStreamListKept(_two),
        ], stored: _storedListings['what a build wrote']);
        // And stored: as an import holds it, and as a build then writes it.
        final raw = '{"url":"$_url","plugins":$body}';
        final built = await _sameAsBefore(const [
          CloudStreamListKept(_one),
        ], stored: raw);
        await _sameAsBefore(const [
          CloudStreamListKept(_one),
        ], stored: built.listing);
      });
    }

    for (final MapEntry(key: name, value: stored) in _storedListings.entries) {
      test('what is kept of a stored listing: $name', () async {
        const list = '[{"url":"n","name":"Alpha"},{"url":"n","name":"New"}]';
        for (final (index, lists) in [
          const [CloudStreamListKept(_one)],
          const [CloudStreamListKept(_one), CloudStreamListKept(_two)],
          [const CloudStreamListKept(_one), _fetched(_two, list)],
          [_fetched(_one, list, etag: '"n"'), const CloudStreamListKept(_two)],
          [_fetched(_one, list), _fetched(_two, 'x')],
          [_fetched(_one, list), _fetched(_two, '[]')],
          <CloudStreamListAnswer>[],
        ].indexed) {
          await _sameAsBefore(lists, stored: stored, reason: '$index');
        }
      });
    }

    for (final MapEntry(key: name, value: body) in _refused.entries) {
      test('a list that is none, kept as it is stored: $name', () async {
        for (final stored in _storedListings.values) {
          final built = await _sameAsBefore([
            _fetched(_one, body, etag: '"n"'),
            _fetched(_two, '[{"url":"u","name":"Good"}]'),
          ], stored: stored);
          expect(built.refusals.first, isNotNull);
          expect(built.refusals.last, isNull);
        }
      });
    }

    test('bytes that are no UTF-8', () async {
      final body = Uint8List.fromList([
        ..._bytes('[{"url":"u","name":"'),
        0xFF, 0xC3, 0x28, // no character
        ..._bytes('"}]'),
      ]);
      await _sameAsBefore([_fetched(_one, body)]);
      await _sameAsBefore([
        _fetched(_one, _bytes('\ufeff[{"url":"u","name":"Marked"}]')),
      ]);
    });

    test('random answers over random stored listings', () async {
      final random = Random(6);
      T one<T>(List<T> of) => of[random.nextInt(of.length)];
      List<T> some<T>(int most, T Function() make) => [
        for (var i = random.nextInt(most + 1); i > 0; i--) make(),
      ];
      final entries = _served.values.toList();
      String entry() => switch (random.nextInt(3)) {
        0 => one(entries),
        // Few names, so that lists and stored plugins meet.
        1 => jsonEncode(_info(one(['Alpha', 'alpha', 'Beta', 'C', '\u0915']))),
        _ => jsonEncode({
          ..._info('N${random.nextInt(6)}', random.nextInt(4)),
          if (random.nextBool()) 'pluginList': one([_one, _two, _gone]),
        }),
      };
      for (var run = 0; run < 300; run++) {
        final stored = switch (random.nextInt(4)) {
          0 => one(_storedListings.values.toList()),
          1 => '{"plugins":[${some(8, entry).join(',')}]}',
          _ =>
            '{"plugins":[${some(8, entry).join(' ,')}],"listEtags":'
                '{"$_one":"\\"1\\"","$_two":${one(['null', '5', '"2"'])}}}',
        };
        final answers = [
          for (final url in [_one, _two].take(1 + random.nextInt(2)))
            switch (random.nextInt(4)) {
              0 => CloudStreamListKept(url),
              1 => _fetched(url, one(_refused.values.toList())),
              _ => _fetched(
                url,
                '[${some(6, entry).join(',')}]',
                etag: one([null, '"n"']),
              ),
            },
        ];
        await _sameAsBefore(answers, stored: stored, reason: 'run $run');
      }
    });

    test('a bare list, whatever is in it', () async {
      final at = Uri.parse(_url);
      for (final MapEntry(key: name, value: served) in _served.entries) {
        final body = _bytes('[{"url":"u","name":"M"},$served]');
        final before = referenceCloudStreamBareListing(body, url: _url, at: at);
        final document = await readCloudStreamDocument(body, url: _url, at: at);
        final built = document.built!;
        expect(document.refusal, isNull, reason: name);
        expect(document.name, 'a.test', reason: name);
        expect(built.listing, before.listing, reason: name);
        expect(
          _shown(built.entries),
          _shownBefore(before.entries),
          reason: name,
        );
        expect(built.tooLarge, isFalse, reason: name);
      }
    });
  });

  test('a document is read past what is none of its own, of a name given '
      'twice the last', () async {
    final document = await readCloudStreamDocument(
      _bytes(
        '{"pluginLists":["$_two"],"more":{"name":"Inner"},"name":"First",'
        '"n\\u0061me":"R","description":"D","iconUrl":"I",'
        '"pluginLists":["$_one",5,"$_one"]}',
      ),
      url: _url,
      at: Uri.parse(_url),
    );
    expect(document.refusal, isNull);
    expect(document.built, isNull);
    expect(
      [document.name, document.description, document.iconUrl],
      ['R', 'D', 'I'],
    );
    expect(document.pluginLists, [_one]);
  });

  group('asks for the stored text', () {
    Future<(int, CloudStreamBuiltListing)> asked(
      List<CloudStreamListAnswer> lists,
    ) async {
      var asked = 0;
      final built = await buildCloudStreamListing(
        url: _url,
        name: 'R',
        description: null,
        iconUrl: null,
        stored: () async {
          asked++;
          return _storedListings['what a build wrote'];
        },
        lists: lists,
      );
      return (asked, built);
    }

    test('only when it keeps something of it', () async {
      final fetched = _fetched(_one, '[]');
      expect((await asked([fetched])).$1, 0);
      expect((await asked([fetched, const CloudStreamListKept(_two)])).$1, 1);

      final (times, built) = await asked([
        _fetched(_one, 'x'),
        _fetched(_two, '[]'),
      ]);
      expect(times, 1, reason: 'the first is kept, as its answer is no list');
      expect(built.refusals, ['the answer is not JSON', null]);
      expect(
        [for (final entry in built.entries) entry.name],
        ['Alpha', 'Beta'],
      );
    });
  });

  // No file makes a reading or a build here throw but by its depth, so what
  // they are handed throws on their worker: a fault of the app's own.
  test('whatever else throws in a reading or a build is unexpected, and nobody '
      'is blamed for it', () async {
    const why = 'it could not be read (StateError)';
    final document = await readCloudStreamDocument(
      _bytes('[]'),
      url: _url,
      at: _BrokenUri(),
    );
    expect(document.refusal, why);
    expect(document.code, CatalogFaultCode.unexpected);
    final built = await _build(_BrokenList());
    expect(built.refusal, why);
    expect(built.code, CatalogFaultCode.unexpected);
  });

  group('nested too deep', () {
    // An entry nested [levels] deep in its list, itself counted.
    String nested(int levels) =>
        '[{"url":"u","name":"Deep","more":'
        '${'[' * (levels - 2)}1${']' * (levels - 2)}}]';

    test('a list keeps its stored plugins, the others are read; one as deep '
        'as it may be is read', () async {
      final stored = _storedListings['what a build wrote'];
      final built = await _build([
        _fetched(_one, nested(kCatalogMaxJsonDepth + 1)),
        _fetched(_two, '[{"url":"u","name":"Good"}]'),
      ], stored: stored);
      expect(built.refusal, isNull);
      expect(built.refusals, ['it is nested too deep', null]);
      expect(built.codes, [CatalogFaultCode.broken, null]);
      expect(
        [for (final entry in built.entries) entry.name],
        ['Alpha', 'Beta', 'Good'],
      );

      await _sameAsBefore([_fetched(_one, nested(kCatalogMaxJsonDepth))]);
    });

    test('a document is refused, a bare list and a map', () async {
      Future<CloudStreamDocument> read(String text) =>
          readCloudStreamDocument(_bytes(text), url: _url, at: Uri.parse(_url));
      String map(int levels) =>
          '{"pluginLists":["$_one"],"more":'
          '${'[' * (levels - 1)}1${']' * (levels - 1)}}';
      for (final text in [
        nested(kCatalogMaxJsonDepth + 1),
        map(kCatalogMaxJsonDepth + 1),
      ]) {
        final document = await read(text);
        expect(document.refusal, 'it is nested too deep');
        expect(document.code, CatalogFaultCode.broken);
      }
      expect((await read(nested(kCatalogMaxJsonDepth))).refusal, isNull);
      expect((await read(map(kCatalogMaxJsonDepth))).refusal, isNull);
    });
  });

  group('takes in at most 8 MiB:', () {
    // A stored listing whose plugin Alpha is [length] long in its text, of
    // [list] when given.
    String storing(int length, {String? list}) {
      String plugin(int pad) => jsonEncode({
        ..._info('Alpha'),
        'more': 'x' * pad,
        'pluginList': ?list,
      });
      final text = plugin(length - plugin(0).length);
      expect(text.length, length);
      return '{"plugins":[$text]}';
    }

    // An empty list of [length] bytes.
    CloudStreamListFetched spaces(String url, int length) =>
        _fetched(url, '[${' ' * (length - 2)}]');

    const half = kCatalogListingFetchMaxBytes ~/ 2;

    Future<bool> tooLarge(
      List<CloudStreamListAnswer> lists, {
      String? stored,
      int counted = 0,
    }) async {
      final built = await _build(lists, stored: stored, counted: counted);
      expect(built.refusal, isNull);
      expect(built.listing.isEmpty, built.tooLarge);
      return built.tooLarge;
    }

    test('the document, a list fetched and the plugins of one kept, '
        'together', () async {
      final stored = storing(half, list: _two);
      Future<bool> over(int document) => tooLarge(
        [spaces(_one, half - 100), const CloudStreamListKept(_two)],
        stored: stored,
        counted: document,
      );
      expect(await over(100), isFalse);
      expect(await over(101), isTrue);
    });

    test('the plugins kept that name no list', () async {
      final stored = storing(half);
      Future<bool> over(int length) => tooLarge([
        spaces(_one, length),
        const CloudStreamListKept(_two),
      ], stored: stored);
      expect(await over(half), isFalse);
      expect(await over(half + 1), isTrue);
    });

    test('not the plugins that are replaced, nor a body that is no list, in '
        'whose place the stored plugins count', () async {
      final stored = storing(kCatalogListingFetchMaxBytes - 1000, list: _one);
      expect(
        await tooLarge([
          spaces(_one, half),
          const CloudStreamListKept(_two),
        ], stored: stored),
        isFalse,
      );
      final page = _bytes('<${' ' * half}');
      Future<bool> over(int document) =>
          tooLarge([_fetched(_one, page)], stored: stored, counted: document);
      expect(await over(1000), isFalse);
      expect(await over(1001), isTrue);
    });
  });

  test('stops once the listing is past 8 MiB: v2 writes the shortest entry '
      'many times its length', () async {
    const entry = '{"url":"","name":""}';
    final full = jsonEncode({
      ...parseCloudStreamPlugins([jsonDecode(entry)]).single,
      'pluginList': _one,
    }).length;
    final count = kCatalogListingFetchMaxBytes ~/ full + 1;
    final body = '[${List.filled(count, entry).join(',')}]';
    expect(body.length, lessThan(kCatalogListingFetchMaxBytes ~/ 4));
    expect((await _build([_fetched(_one, body)])).tooLarge, isTrue);

    final document = await readCloudStreamDocument(
      _bytes('[${List.filled(count * 2, entry).join(',')}]'),
      url: _url,
      at: Uri.parse(_url),
    );
    expect(document.refusal, isNull);
    expect(document.built!.tooLarge, isTrue);
  });
}
