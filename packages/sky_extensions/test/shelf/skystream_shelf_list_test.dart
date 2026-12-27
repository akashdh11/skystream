// What a stranger's list becomes on the shelf (plan 6C-4): cut or left out,
// never thrown, and in time.

import 'dart:convert';

import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/shelf/shelf_list.dart';
import 'package:sky_extensions/src/shelf/shelf_text.dart';
import 'package:sky_extensions/src/shelf/skystream_shelf_list.dart';
import 'package:sky_test/thread_time.dart';

const _url = 'https://a.test/repo.json';

ShelfList? _read(
  List<Object?> entries, {
  Map<String, Object?> manifest = const {},
}) => skyStreamShelfListOf(
  jsonEncode({
    'manifest': {
      'name': 'A',
      'id': 'a',
      'pluginLists': ['https://a.test/l.json'],
      ...manifest,
    },
    'lists': [
      {'url': 'https://a.test/l.json', 'plugins': entries},
    ],
  }),
  url: _url,
);

ShelfItem _one(Map<String, Object?> entry) => _read([
  {'packageName': 'x.one', 'version': 1, ...entry},
])!.items!.single;

void main() {
  test('an entry, whole', () {
    final item = _one({
      'name': 'One',
      'version': 12,
      'description': 'Films\nand more',
      'iconUrl': 'https://a.test/i.png',
      'authors': ['Ann', 'Bob'],
      'languages': ['en', 'hi'],
      'categories': ['Movie'],
      'fileSize': 2048,
      'status': 2,
    });

    expect((item.name, item.version), ('One', '12'));
    expect(item.description, 'Films and more');
    expect(item.icon, 'https://a.test/i.png');
    expect(item.authors, ['Ann', 'Bob']);
    expect(item.languages, ['en', 'hi']);
    expect(item.types, ['Movie']);
    expect(item.bytes, 2048);
    expect(item.status, ShelfStatus.slow);
    expect(item.searchText, 'one\nann bob\nen hi\nx.one\nfilms and more');
  });

  test('its words under their older names', () {
    final item = _one({
      'lang': 'en',
      'tvTypes': ['Anime'],
    });
    expect(item.languages, ['en']);
    expect(item.types, ['Anime']);
  });

  test('a wrong type in every field leaves that field out', () {
    for (final wrong in <Object?>[
      null,
      7,
      -1.5,
      true,
      {'a': 1},
      [
        {'a': 1},
        null,
        3,
      ],
    ]) {
      final item = _one({
        for (final field in [
          'name', 'description', 'iconUrl', 'authors', 'languages', //
          'categories', 'types', 'status',
        ])
          field: wrong,
        'fileSize': wrong is int ? -wrong : wrong,
      });
      expect(item.name, 'x.one', reason: '$wrong');
      expect((item.description, item.icon, item.bytes), (null, null, null));
      expect(item.authors, isEmpty);
      expect(item.languages, isEmpty);
      expect(item.types, isEmpty);
      expect(item.status, ShelfStatus.ok);
    }
  });

  test('what the catalog would not install is not shown', () {
    final list = _read([
      null,
      'text',
      <String, Object?>{},
      {'packageName': '../up', 'version': 1},
      {'packageName': 'x.text', 'version': '1'},
      {'packageName': 'x' * 300, 'version': 1},
      {'packageName': 'x.none'},
    ])!;
    expect([for (final item in list.items!) item.id.id], ['x.none']);
  });

  test('two entries of one id are one row, of the higher version', () {
    final list = _read([
      {'packageName': 'x.one', 'name': 'First', 'version': 2},
      {'packageName': 'x.one', 'name': 'Second', 'version': 3},
      {'packageName': 'x.one', 'name': 'Third', 'version': 3},
    ])!;
    expect(list.items!.single.name, 'Second');
    expect(list['x.one']!.version, '3');
  });

  test('by name, whatever its case', () {
    final list = _read([
      for (final (id, name) in [
        ('x.1', 'beta'),
        ('x.2', 'Alpha'),
        ('x.3', 'Beta'),
      ])
        {'packageName': id, 'name': name, 'version': 1},
    ])!;
    expect(
      [for (final item in list.items!) item.name],
      ['Alpha', 'beta', 'Beta'],
    );
  });

  test('names of 100,000 characters, 60 languages', () {
    final long = 'न' * 100000;
    final item = _one({
      'name': long,
      'description': long,
      'authors': [for (var i = 0; i < 60; i++) '$i$long'],
      'languages': [for (var i = 0; i < 60; i++) 'l$i'],
    });
    expect(item.name.characters.length, 80);
    expect(item.description!.characters.length, 400);
    expect(item.authors, hasLength(8));
    expect(item.authors.first.characters.length, 40);
    expect(item.languages, hasLength(24));
  });

  group('a text', () {
    test('is cut between whole characters', () {
      const family = '\u{1F468}‍\u{1F469}‍\u{1F467}';
      expect(shelfText('ab$family$family', max: 3), 'ab$family');
      expect(shelfText('कि' * 9, max: 2), 'किकि');
    });

    test('loses what turns the words around it, and its line ends', () {
      expect(shelfText('a\u202Eb\u2066c\n\n\td\u0000 e', max: 40), 'abc d e');
      expect(shelfText('\u202E\u200F \n', max: 40), isNull);
      // What joins letters stays: Hindi and Kannada are written with it.
      expect(shelfText('क्‍ष', max: 40), 'क्‍ष');
    });

    // Each block of the marks that go on any letter, by one of its own.
    test('keeps three of the general marks on a letter', () {
      for (final mark in ['\u0301', '\u1AB0', '\u1DC4', '\u20D7', '\uFE20']) {
        final reason = mark.codeUnitAt(0).toRadixString(16);
        expect(
          shelfText('a${mark * 31}b$mark', max: 40),
          'a${mark * 3}b$mark',
          reason: reason,
        );
        expect(
          shelfText('a${mark * 100000}', max: 40),
          'a${mark * 3}',
          reason: reason,
        );
      }
      expect(
        shelfText('a\u0301\u1AB0\u1DC4\u20D7\uFE20', max: 40),
        'a\u0301\u1AB0\u1DC4',
        reason: 'three of them all together',
      );
      // Vietnamese, taken apart: two on one letter.
      expect(shelfText('Vie\u0323\u0302t', max: 40), 'Vie\u0323\u0302t');
    });

    test('keeps eight of a script\'s own marks on a letter', () {
      for (final (letter, mark) in [
        ('ก', '\u0E49'),
        ('ب', '\u064E'),
        ('ཀ', '\u0F71'),
      ]) {
        expect(shelfText('$letter${mark * 9}', max: 40), '$letter${mark * 8}');
        expect(shelfText('$letter${mark * 8}', max: 40), '$letter${mark * 8}');
      }
      expect(
        shelfText('ก${'\u0E49' * 9}${'\u0301' * 9}', max: 40),
        'ก${'\u0E49' * 8}${'\u0301' * 3}',
      );
    });

    test('counts no mark anew behind one that joins', () {
      const joined = '\u0301\u200D';
      expect(
        '\u0301'.allMatches(shelfText('a${joined * 12}', max: 40)!),
        hasLength(3),
      );
    });

    test('keeps a word of joined letters, and an emoji, whole', () {
      // Four letters under one line, each with a mark of its own.
      for (final whole in [
        'न्त्स्र्यीं',
        'ಕ್ಷ್ಮಿ',
        '\u{1F9D1}\u{1F3FD}\u200D\u2764\uFE0F\u200D\u{1F9D1}\u{1F3FB}',
        '1\uFE0F\u20E3',
      ]) {
        expect(shelfText(whole, max: 40), whole);
      }
    });

    test('of half a pair is left out', () {
      expect(shelfText('a\uD83Db', max: 40), 'ab');
    });

    test('of any length takes the time of a short one', () {
      final long = 'a\u0301\u202E ' * 1000000;
      final time = threadTime(() => shelfText(long, max: 80));
      expect(time, lessThan(const Duration(milliseconds: 50)));
    });
  });

  test('a picture has a web address, or none', () {
    expect(shelfIcon('https://a.test/i.png'), 'https://a.test/i.png');
    for (final wrong in <Object?>[
      'file:///etc/hosts',
      'data:image/png;base64,AAAA',
      'i.png',
      'https://',
      'https://a.test/${'i' * 3000}',
      4,
    ]) {
      expect(
        shelfIcon(wrong),
        isNull,
        reason: '$wrong'.characters.take(30).string,
      );
    }
  });

  test('20,000 entries are cut to 10,000, and it says so, in time', () {
    final entries = [
      for (var i = 0; i < 20000; i++)
        {
          'packageName': 'x.p$i',
          'name': 'Name $i',
          'version': 1,
          'description': 'What number $i does, in a few words.',
          'authors': ['Ann'],
        },
    ];
    ShelfList? list;
    final time = threadTime(() => list = _read(entries));
    expect(list!.items, hasLength(kShelfMaxItems));
    expect(list!.cut, isTrue);
    expect(time, lessThan(const Duration(seconds: 3)));
  });

  test('what is no listing is none', () {
    for (final text in ['', '{', '7', '"a"', '{}', '{"manifest": 3}']) {
      expect(skyStreamShelfListOf(text, url: _url), isNull, reason: text);
    }
  });
}
