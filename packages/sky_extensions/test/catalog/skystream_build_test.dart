// The building of a SkyStream repository's listing (plan 6C-1): the text it
// writes is, to the byte, what the builder before it wrote for the same
// answers (`skystream_build_reference.dart`), and it asks for the stored text
// only when it keeps something of it.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_json_text.dart'
    show kCatalogMaxJsonDepth;
import 'package:sky_extensions/src/catalog/skystream_listing.dart';

import 'skystream_build_reference.dart';

const _one = 'https://lists.test/one.json';
const _two = 'https://lists.test/two.json';
const _manifest = '{"name":"R","id":"r","pluginLists":["$_one","$_two"]}';

Uint8List _bytes(String text) => utf8.encode(text);

SkyStreamListFetched _fetched(String url, Object body, {String? etag}) =>
    SkyStreamListFetched(
      url,
      body: body is String ? _bytes(body) : body as Uint8List,
      etag: etag,
    );

/// A stored listing as a build writes one.
String _stored(Object? one, {Object? etag = '"1"', Object? two}) => jsonEncode({
  'manifest': jsonDecode(_manifest),
  'lists': [
    {'url': _one, 'etag': etag, 'plugins': one},
    if (two != null) {'url': _two, 'etag': null, 'plugins': two},
  ],
});

String _shown(SkyStreamEntry entry) =>
    [entry.packageName, entry.name, entry.version, entry.url].join('|');

/// Builds these answers and expects what the reference makes of them. Answers
/// what was built.
Future<SkyStreamBuiltListing> _sameAsBefore(
  List<SkyStreamListAnswer> lists, {
  Uint8List? manifest,
  String? stored,
  String? reason,
}) async {
  final before = referenceSkyStreamListing(manifest, stored, lists);
  final built = await buildSkyStreamListing(
    manifest: manifest,
    stored: () async => stored,
    lists: lists,
  );
  expect(built.listing, before.listing, reason: reason);
  expect(built.refusal, before.refusal, reason: reason);
  expect(built.refusals, before.refusals, reason: reason);
  expect(built.tooLarge, isFalse, reason: reason);
  expect(
    [for (final list in built.lists) list.entries.map(_shown).toList()],
    [for (final entries in before.entries) entries.map(_shown).toList()],
    reason: reason,
  );
  if (built.refusal != null) return built;
  final written = (jsonDecode(built.listing) as Map)['lists'] as List;
  expect(
    [for (final list in built.lists) (list.url, list.etag)],
    [for (final list in written) (list['url'], list['etag'])],
    reason: reason,
  );
  return built;
}

void main() {
  const alpha =
      '{"packageName":"com.example.alpha","name":"Alpha","version":2,'
      '"url":"https://files.test/a.sky"}';

  group('writes what the builder before it wrote:', () {
    final bodies = <String, Object>{
      'an entry': '[$alpha]',
      'an empty list': '[]',
      'an empty list with spaces': ' [ \n ] ',
      'spaces between tokens': '[ { "packageName" : "a.b" ,\n"x":[ 1 , 2 ] } ]',
      'escapes':
          r'[{"packageName":"a.b","name":"\"\\\/\b\f\n\r\t\u00e9\u0001"}]',
      'lone surrogates, escaped': r'[{"name":"\ud800 \udc00\ud800"}]',
      'a pair of surrogates': r'[{"name":"\ud83d\ude00 😀 é 漢"}]',
      'numbers': '[1e20,-0.0,-0,1.0,1E-7,0.1,9223372036854775808,-12,1.50]',
      'a number too large': '[$alpha,1e400]',
      'a key given twice': '[{"version":1,"packageName":"a.b","version":3}]',
      'entries of a wrong type':
          '[null,true,"x",3,[],{},[$alpha],{"packageName":5},'
          '{"packageName":"a.b","version":"2"},{"packageName":"../x"},$alpha]',
      'an object': '{"error":"rate limited"}',
      'a text': '"plugins"',
      'nothing': '',
      'no JSON': '<html></html>',
      'a comma too many': '[$alpha,]',
      'cut off after a good entry': '[$alpha',
      'cut off after a number too large': '[1e400,$alpha',
      'something after the list': '[$alpha] x',
      'a raw line break in a text': '[{"name":"a\nb"}]',
      'a BOM': Uint8List.fromList([0xEF, 0xBB, 0xBF, ..._bytes('[$alpha]')]),
      'two BOMs': Uint8List.fromList([
        ...[0xEF, 0xBB, 0xBF, 0xEF, 0xBB, 0xBF],
        ..._bytes('[$alpha]'),
      ]),
      'a BOM inside': '[\ufeff$alpha]',
      'malformed UTF-8 in a text': Uint8List.fromList([
        ..._bytes('[{"packageName":"a.b","name":"'),
        ...[0xFF, 0xC3, 0x20, 0xE0, 0xA4, 0xED, 0xA0, 0x80, 0xC0, 0xA2],
        ..._bytes('"}]'),
      ]),
      'malformed UTF-8 between tokens': Uint8List.fromList([
        ..._bytes('[1,'),
        0xFF,
        ..._bytes('2]'),
      ]),
    };
    for (final MapEntry(key: name, value: body) in bodies.entries) {
      test('$name, over nothing and over a stored list', () async {
        for (final stored in [
          null,
          _stored(jsonDecode('[$alpha,{"a":1e20}]')),
        ]) {
          await _sameAsBefore(
            [_fetched(_one, body, etag: '"\\new"'), _fetched(_two, '[$alpha]')],
            manifest: _bytes(_manifest),
            stored: stored,
            reason: '$stored',
          );
          // Beside a list that is kept, the stored text is there at once.
          await _sameAsBefore(
            [const SkyStreamListKept(_two), _fetched(_one, body)],
            stored: stored,
            reason: '$stored',
          );
        }
      });
    }

    final storedTexts = <String, String?>{
      'none': null,
      'a list': _stored(jsonDecode('[$alpha,"é\\n",1e20,-0.0,"\\ud800"]')),
      'both lists': _stored(const <Object?>[], two: jsonDecode('[$alpha]')),
      'an etag that is no text': _stored(const <Object?>[1], etag: 5),
      'plugins that are no list': _stored(const {'a': 1}),
      'no plugins': _stored(null),
      "a collection's addresses, as the v2 import wrote them": jsonEncode([
        'https://a.test/repo.json',
      ]),
      'a listing with more in it, and in another order': jsonEncode({
        'pad': 'x',
        'lists': [
          {
            'plugins': [jsonDecode(alpha)],
            'more': <Object?>[],
            'etag': 'e',
            'url': _one,
          },
          'no list',
          {'url': 5, 'plugins': <Object?>[]},
        ],
        'manifest': {'name': 'S'},
      }),
      'a list stored twice: the last counts': jsonEncode({
        'lists': [
          for (final etag in ['first', 'last'])
            {
              'url': _one,
              'etag': etag,
              'plugins': [etag],
            },
        ],
      }),
      'keys given twice, or written with escapes':
          '{"lists":1,"lists":[{"url":"x","\\u0075rl":"$_one","plugins":[1],'
          '"plugins":[2],"etag":"a","etag":"b"}],"manifest":1,"manifest":2}',
      'lists that are no list': '{"manifest":{"name":"S"},"lists":{"a":[]}}',
      'no JSON': '{"manifest":{"name":"S"},"lists":[{"url":"$_one"',
      'something after it': '${_stored(const <Object?>[1])} x',
      'no object': '"text"',
    };
    for (final MapEntry(key: name, value: stored) in storedTexts.entries) {
      test('what is kept of a stored listing: $name', () async {
        await _sameAsBefore(const [
          SkyStreamListKept(_one),
          SkyStreamListKept(_two),
        ], stored: stored);
        await _sameAsBefore(
          [const SkyStreamListKept(_one), _fetched(_two, '[$alpha]')],
          manifest: _bytes(_manifest),
          stored: stored,
        );
      });
    }

    test('a manifest that is no JSON, or will not encode again', () async {
      for (final manifest in ['{', '{"n":1e400}', '[' * 9]) {
        final built = await _sameAsBefore([
          _fetched(_one, '[1e400'),
        ], manifest: _bytes(manifest));
        expect(built.refusal, startsWith('it could not be read ('));
      }
    });

    test('random answers over random stored listings', () async {
      final random = Random(6);
      T any<T>(List<T> from) => from[random.nextInt(from.length)];
      String space() => any(['', '', '', ' ', '\n\t']);
      String text() =>
          '"${[
            for (var i = random.nextInt(4); i > 0; i--) any(['a', 'é', '漢', '😀', r'\n', r'\"', r'\/', r'\u00E9', r'\ud800', r'\\', '\ud83d', '\u007f']),
          ].join()}"';
      String value(int depth) => switch (random.nextInt(depth > 2 ? 4 : 6)) {
        0 => text(),
        1 => any([
          '1e20',
          '-0.0',
          '1.0',
          '-0',
          '7',
          '1E-9',
          '12345678901234567890',
        ]),
        2 => any(['null', 'true', 'false']),
        3 => text(),
        4 =>
          '[${[for (var i = random.nextInt(3); i > 0; i--) value(depth + 1)].join('${space()},${space()}')}]',
        _ =>
          '{${[for (var i = random.nextInt(3); i > 0; i--) '${text()}${space()}:${space()}${value(depth + 1)}'].join(',')}}',
      };
      String entry() => random.nextInt(4) == 0
          ? value(0)
          : '{${space()}"packageName":"com.example.p${random.nextInt(9)}",'
                '"version":${any(['1', '2', '3.0', 'null', '"4"'])}${space()},'
                '"name":${value(2)},"url":${text()},"more":${value(0)}}';
      Uint8List body() {
        final bytes = [
          ..._bytes(
            '${space()}[${[for (var i = random.nextInt(5); i > 0; i--) entry()].join(',')}${space()}]',
          ),
        ];
        // One in three is spoiled: a byte put in, taken out or changed.
        if (random.nextInt(3) == 0) {
          final at = random.nextInt(bytes.length);
          final unit = any([0xFF, 0xC3, 0x5D, 0x2C, 0x22, 0x20, 0x5C, 0x30]);
          switch (random.nextInt(3)) {
            case 0:
              bytes.insert(at, unit);
            case 1:
              bytes.removeAt(at);
            default:
              bytes[at] = unit;
          }
        }
        return Uint8List.fromList(bytes);
      }

      String? stored;
      var refused = 0;
      const runs = 400;
      for (var run = 0; run < runs; run++) {
        final manifest = stored == null || random.nextBool()
            ? _bytes('{"name":${text()},"x":${value(0)}}')
            : null;
        final built = await _sameAsBefore(
          [
            for (final url in [_one, _two])
              random.nextInt(3) == 0
                  ? SkyStreamListKept(url)
                  : _fetched(url, body(), etag: any([null, '"e$run"'])),
          ],
          manifest: manifest,
          stored: stored,
          reason: 'run $run over $stored',
        );
        if (built.refusals.any((refusal) => refusal != null)) refused++;
        // The next one is built over it, as a pass's is.
        if (built.refusal == null && random.nextInt(8) > 0) {
          stored = built.listing;
        } else {
          stored = null;
        }
      }
      expect(refused, inInclusiveRange(runs ~/ 10, runs ~/ 2));
    });
  });

  // Every stored listing is a build's or the v2 import's, both `jsonEncode`'s
  // own text, which a decode and an encode give back as it is. For any other
  // text the two builders differ, on purpose.
  test('copies the plugins it keeps as they stand, where the builder before '
      'it encoded them again', () async {
    const stored = '{"lists":[{"url":"$_one","plugins":[ 1e2,{"a": 1}]}]}';
    const lists = [SkyStreamListKept(_one)];
    final built = await buildSkyStreamListing(
      manifest: _bytes('{}'),
      stored: () async => stored,
      lists: lists,
    );
    String of(String plugins) =>
        '{"manifest":{},"lists":[{"url":"$_one","etag":null,'
        '"plugins":$plugins}]}';
    expect(built.listing, of('[ 1e2,{"a": 1}]'));
    expect(
      referenceSkyStreamListing(_bytes('{}'), stored, lists).listing,
      of('[100.0,{"a":1}]'),
    );
  });

  group('asks for the stored text', () {
    Future<int> asked(
      Uint8List? manifest,
      List<SkyStreamListAnswer> lists,
    ) async {
      var times = 0;
      await buildSkyStreamListing(
        manifest: manifest,
        stored: () async {
          times++;
          return _stored(const <Object?>[1]);
        },
        lists: lists,
      );
      return times;
    }

    test('only when it keeps something of it', () async {
      final manifest = _bytes(_manifest);
      final good = _fetched(_one, '[]');
      expect(await asked(manifest, [good]), 0);
      expect(await asked(null, [good]), 1, reason: 'the manifest is kept');
      expect(await asked(manifest, [good, const SkyStreamListKept(_two)]), 1);
      expect(
        await asked(manifest, [good, _fetched(_two, '{}')]),
        1,
        reason: 'the second is no list, so its stored plugins stay',
      );
    });
  });

  // What a build costs grows with how deep a text is nested, and everyone waits
  // at the one gate.
  group('a list nested too deep', () {
    String deep(int depth) => '${'[' * depth}1${']' * depth}';
    Future<SkyStreamBuiltListing> build(
      String body, {
      String manifest = _manifest,
    }) => buildSkyStreamListing(
      manifest: _bytes(manifest),
      stored: () async => _stored(jsonDecode('[$alpha]')),
      lists: [_fetched(_one, body), _fetched(_two, '[$alpha]')],
    );

    test('spoils itself alone and keeps its stored plugins, and one as deep as '
        'it may be is written as before', () async {
      final most = '[$alpha,${deep(kCatalogMaxJsonDepth - 1)}]';
      await _sameAsBefore([
        _fetched(_one, most),
        _fetched(_two, '[$alpha]'),
      ], manifest: _bytes(_manifest));
      final built = await build('[$alpha,${deep(kCatalogMaxJsonDepth)}]');
      expect(built.refusal, isNull);
      expect(built.refusals, ['it is nested too deep', null]);
      expect(built.codes, [CatalogFaultCode.broken, null]);
      expect(built.lists.first.entries, hasLength(1), reason: 'as stored');
      expect(built.lists.last.entries, hasLength(1), reason: 'as fetched');
    });

    test('a manifest nested so deep refuses the listing', () async {
      String manifest(int depth) =>
          '{"name":"R","pluginLists":["$_one","$_two"],"x":${deep(depth)}}';
      final most = await build(
        '[]',
        manifest: manifest(kCatalogMaxJsonDepth - 1),
      );
      expect(most.refusal, isNull);
      final built = await build('[]', manifest: manifest(kCatalogMaxJsonDepth));
      expect(built.refusal, 'it is nested too deep');
      expect(built.code, CatalogFaultCode.broken);
      final collection = await buildSkyStreamCollectionListing(
        _bytes(manifest(kCatalogMaxJsonDepth)),
      );
      expect(collection.refusal, 'it is nested too deep');
      expect(collection.code, CatalogFaultCode.broken);
    });

    test('that is no JSON either spoils itself alone', () async {
      final built = await build('[$alpha,${deep(5000)}');
      expect(built.refusal, isNull);
      expect(built.refusals, ['the answer is not JSON', null]);
      expect(built.lists.first.entries, hasLength(1), reason: 'as stored');
    });
  });

  // `1e999` is read as endless, which can't be written.
  test('whatever else throws in a build is unexpected, and nobody is blamed '
      'for it', () async {
    const why = 'it could not be read (JsonUnsupportedObjectError)';
    const manifest = '{"name":"R","id":"r","pluginLists":["$_one"],"x":1e999}';
    for (final (manifest, list) in [
      (manifest, '[$alpha]'),
      (_manifest, '[{"x":1e999}]'),
    ]) {
      final built = await buildSkyStreamListing(
        manifest: _bytes(manifest),
        stored: () async => null,
        lists: [_fetched(_one, list)],
      );
      expect(built.refusal, why);
      expect(built.code, CatalogFaultCode.unexpected);
    }
    final collection = await buildSkyStreamCollectionListing(_bytes(manifest));
    expect(collection.refusal, why);
    expect(collection.code, CatalogFaultCode.unexpected);
  });

  test('stops writing once the listing is past 8 MiB: numbers are written '
      'several times longer than they came', () async {
    // 3 MiB of `1e20`, each written as `100000000000000000000.0`.
    final body = '[${List.filled(600 * 1024, '1e20').join(',')}]';
    expect(body.length, lessThan(kCatalogListingMaxBytes));
    final built = await buildSkyStreamListing(
      manifest: _bytes(_manifest),
      stored: () async => null,
      lists: [_fetched(_one, body)],
    );
    expect(built.tooLarge, isTrue);
    expect(built.listing, isEmpty);
    expect(built.refusal, isNull);
  });

  group('holds at most 8 MiB:', () {
    // A list of [length] characters, one text in it.
    String list(int length) => '["${'x' * (length - 4)}"]';
    // One of [length] characters as it is fetched, and of three as it is
    // written: what goes into a build is what counts here, and not what comes
    // out.
    String spaced(int length) => '[1${' ' * (length - 3)}]';
    final manifest = _bytes(_manifest);
    final rest = kCatalogListingFetchMaxBytes - manifest.length;

    Future<bool> tooLarge(
      List<SkyStreamListAnswer> lists,
      String stored,
    ) async {
      final built = await buildSkyStreamListing(
        manifest: manifest,
        stored: () async => stored,
        lists: lists,
      );
      expect(built.refusal, isNull);
      expect(built.listing.isEmpty, built.tooLarge);
      return built.tooLarge;
    }

    test(
      'a body fetched and the plugins kept beside it, to the byte',
      () async {
        const kept = 5 * 1024 * 1024;
        final stored = _stored([jsonDecode(list(kept))[0]]);
        Future<bool> beside(int length) => tooLarge([
          const SkyStreamListKept(_one),
          _fetched(_two, spaced(length)),
        ], stored);
        expect(await beside(rest - kept), isFalse);
        expect(await beside(rest - kept + 1), isTrue);
      },
    );

    test('the plugins kept for a body that is no list, in place of that '
        'body', () async {
      const kept = 5 * 1024 * 1024;
      final stored = _stored([jsonDecode(list(kept))[0]]);
      Future<bool> beside(int length) => tooLarge([
        _fetched(_one, '{}'),
        _fetched(_two, spaced(length)),
      ], stored);
      expect(await beside(rest - kept), isFalse);
      expect(await beside(rest - kept + 1), isTrue);
    });
  });
}
