// SkyStream's providers on the pool (plan 2D-12): each method on synthetic
// plugins, v2's call convention and unwrapping (facts §3.6), the caps, the
// special addresses (facts §4.6), where the parse runs (Review Focus 5), and
// the call's scope, priority and timeout (Rulings 2D-34 and 2D-43). Each test
// runs real worker isolates on the host QuickJS library.
@Timeout(Duration(seconds: 120))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/skystream/skystream_results.dart'
    show SkyStreamPluginError, debugSkyStreamParses, parseSkyStreamHome;

import 'skystream_rig.dart';

void main() {
  group('getHome', () {
    test('the success envelope gives each section of items', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) {
  cb(ok({ Trending: [item('a1')], Latest: [item('b1'), item('b2')] }));
}
''');
      final home = await provider.getHome(scope: CallScope());
      expect(home.keys, ['Trending', 'Latest']);
      expect(home['Latest']!.map((i) => i.title), ['b1', 'b2']);
      expect(home['Trending']!.single.url, 'https://site.test/a1');
    });

    test('a returned promise answers as cb does, and a JSON string is decoded '
        'as v2 decoded it', () async {
      final rig = skyRig();
      final promised = await rig.provider('''
function getHome() { return Promise.resolve(ok({ A: [item('p')] })); }
''');
      expect(
        (await promised.getHome(scope: CallScope()))['A']!.single.title,
        'p',
      );
      final text = await rig.provider('''
function getHome(cb) { cb(JSON.stringify(ok({ A: [item('s')] }))); }
''');
      expect((await text.getHome(scope: CallScope()))['A']!.single.title, 's');
    });

    test('a section that is not a list is skipped; an item that is not an '
        "object fails the call, as v2's parse did", () async {
      final rig = skyRig();
      final skipping = await rig.provider('''
function getHome(cb) { cb(ok({ A: [item('a')], B: 'no list', C: 3 })); }
''');
      expect((await skipping.getHome(scope: CallScope())).keys, ['A']);
      final malformed = await rig.provider('''
function getHome(cb) { cb(ok({ A: [item('a'), 7] })); }
''');
      expect(
        await failureOf(malformed.getHome(scope: CallScope())),
        failedWith(contains('getHome')),
      );
    });

    test('what is no map is no home data: a bare list, the void sentinel; a '
        'bare map is an envelope without success, as in v2', () async {
      final rig = skyRig();
      for (final body in ["cb([item('a')]);", 'cb();']) {
        final provider = await rig.provider('function getHome(cb) { $body }');
        expect(
          await failureOf(provider.getHome(scope: CallScope())),
          failedWith(contains('getHome')),
          reason: body,
        );
      }
      final bare = await rig.provider('''
function getHome(cb) { cb({ A: [item('a')] }); }
''');
      expect(
        await failureOf(bare.getHome(scope: CallScope())),
        failedWith('An unexpected plugin error occurred'),
      );
    });

    test("an error envelope is ExtensionFailed with the plugin's message, or "
        "v2's default", () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) {
  cb({ success: false, errorCode: 'E_TEST', message: 'the site is down' });
}
''');
      expect(
        await failureOf(provider.getHome(scope: CallScope())),
        failedWith('the site is down'),
      );
      final bare = await rig.provider('''
function getHome(cb) { cb({ success: false }); }
''');
      expect(
        await failureOf(bare.getHome(scope: CallScope())),
        failedWith('An unexpected plugin error occurred'),
      );
    });

    test('each section is capped at 5,000 items', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) {
  var a = [], b = [];
  for (var i = 0; i < 5100; i++) a.push(item('a' + i));
  for (var i = 0; i < 10; i++) b.push(item('b' + i));
  cb(ok({ A: a, B: b }));
}
''');
      final home = await provider.getHome(scope: CallScope());
      expect(home['A'], hasLength(5000));
      expect(home['A']!.last.title, 'a4999');
      expect(home['B'], hasLength(10));
    });

    test('parseSkyStreamHomeFeed keeps the first 24 sections and the first 40 '
        'items of each, and fails as parseSkyStreamHome fails', () {
      expect(kHomeFeedMaxSections, 24);
      expect(kHomeFeedMaxItems, 40);
      final data = <String, Object?>{};
      for (var s = 1; s <= 30; s++) {
        data['S$s'] = [for (var i = 1; i <= 50; i++) _homeItem('S$s-$i')];
        // A value that is no list, among the first 24: skipped, not counted.
        if (s == 2) data['No list'] = 'no list';
      }
      final home = _feedOf(_ok(data));
      expect(home.keys, [for (var s = 1; s <= 24; s++) 'S$s']);
      for (final MapEntry(:key, value: items) in home.entries) {
        expect(items.map((i) => i.title), [
          for (var i = 1; i <= 40; i++) '$key-$i',
        ], reason: key);
      }
      // Home data that is no object fails, as parseSkyStreamHome's does.
      for (final value in <Object?>[
        null,
        '[1]',
        _ok('text'),
        _ok([1, 2]),
      ]) {
        expect(
          () => parseSkyStreamHome(value),
          throwsFormatException,
          reason: '$value',
        );
        expect(
          () => parseSkyStreamHomeFeed(value),
          throwsFormatException,
          reason: '$value',
        );
      }
      // A plugin's error passes as it is, as parseSkyStreamHome's does.
      const error = {
        'success': false,
        'errorCode': 'E_TEST',
        'message': 'the site is down',
      };
      for (final parse in [parseSkyStreamHome, parseSkyStreamHomeFeed]) {
        expect(
          parse(error),
          isA<SkyStreamPluginError>()
              .having((e) => e.code, 'code', 'E_TEST')
              .having((e) => e.message, 'message', 'the site is down'),
        );
      }
    });

    test('parseSkyStreamHomeFeed skips empty lists and titles with no address '
        'before it counts', () {
      final data = <String, Object?>{
        for (var l = 1; l <= 3; l++) 'L$l': <Object?>[],
        'L4': [
          // Its first five have a blank address, or none.
          _homeItem('L4-1', ''),
          _homeItem('L4-2', '   '),
          {'title': 'L4-3', 'posterUrl': ''},
          _homeItem('L4-4', '\t'),
          _homeItem('L4-5', ''),
          for (var i = 6; i <= 50; i++) _homeItem('L4-$i'),
        ],
        // A list whose titles all lack an address: no section, and no place
        // among the 24.
        'No address': [
          _homeItem('N-1', ''),
          _homeItem('N-2', ' '),
          {'title': 'N-3', 'posterUrl': ''},
        ],
        for (var l = 5; l <= 33; l++)
          'L$l': [for (var i = 1; i <= 50; i++) _homeItem('L$l-$i')],
      };
      final home = _feedOf(_ok(data));
      expect(home.keys, [for (var l = 4; l <= 27; l++) 'L$l']);
      expect(home['L4']!.map((i) => i.title), [
        for (var i = 6; i <= 45; i++) 'L4-$i',
      ]);
      for (var l = 5; l <= 27; l++) {
        expect(home['L$l']!.map((i) => i.title), [
          for (var i = 1; i <= 40; i++) 'L$l-$i',
        ], reason: 'L$l');
      }
    });

    test("parseSkyStreamHomeFeed cuts a title's text to 512 UTF-16 units, on "
        'a code point boundary; every address and the section name stay '
        'whole', () {
      expect(kHomeFeedMaxTitleUnits, 512);
      // The section's name, and every address, far longer than the cut.
      final name = 'Section ${'n' * 1000}';
      String address(String key, String what) =>
          'https://site.test/$what/$key/${'a' * 1000}?k=v';
      final cases = [
        // A title of 100,000 units: its first 512.
        ('long', 'T' * 100000, 'T' * 512),
        // Exactly 512: whole.
        ('exact', 'W' * 512, 'W' * 512),
        // An emoji, a surrogate pair, at units 511 and 512: left out whole.
        ('straddling', '${'S' * 511}\u{1F600}tail', 'S' * 511),
        // An emoji that ends at unit 512: whole.
        ('ending', '${'E' * 510}\u{1F600}', '${'E' * 510}\u{1F600}'),
      ];
      final home = _feedOf(
        _ok({
          name: [
            for (final (key, title, _) in cases)
              {
                'title': title,
                'url': address(key, 'title'),
                'posterUrl': address(key, 'poster'),
                'bannerUrl': address(key, 'backdrop'),
                'logoUrl': address(key, 'logo'),
              },
          ],
        }),
      );
      expect(home.keys, [name], reason: 'the section name whole');
      final items = home[name]!;
      expect(items, hasLength(cases.length));
      for (final (index, (key, _, kept)) in cases.indexed) {
        final item = items[index];
        expect(item.title.length, kept.length, reason: key);
        expect(item.title, kept, reason: key);
        expect(item.url, address(key, 'title'), reason: key);
        expect(item.posterUrl, address(key, 'poster'), reason: key);
        expect(item.bannerUrl, address(key, 'backdrop'), reason: key);
        expect(item.logoUrl, address(key, 'logo'), reason: key);
      }
    });

    test("getHomeFeed's titles come from the worker cut to 512 UTF-16 units, "
        'their addresses whole', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) {
  cb(ok({ Picks: [
    { title: 'T'.repeat(100000), posterUrl: 'https://img.site.test/' +
      'p'.repeat(1000), url: 'https://site.test/long/' + 'a'.repeat(1000) },
    { title: 'S'.repeat(511) + '\\uD83D\\uDE00tail', posterUrl: '',
      url: 'https://site.test/emoji' },
  ] }));
}
''');
      final feed = await provider.getHomeFeed(scope: CallScope());
      final [long, emoji] = feed['Picks']!;
      expect(long.title.length, 512);
      expect(long.title, 'T' * 512);
      expect(long.url, 'https://site.test/long/${'a' * 1000}');
      expect(long.posterUrl, 'https://img.site.test/${'p' * 1000}');
      expect(emoji.title, 'S' * 511);
      expect(emoji.url, 'https://site.test/emoji');
    });

    test(
      'getHomeFeed answers the cut home, and getHome the whole one',
      () async {
        final rig = skyRig();
        final provider = await rig.provider('''
function getHome(cb) {
  var home = {};
  for (var s = 1; s <= 30; s++) {
    var items = [];
    for (var i = 1; i <= 50; i++) items.push(item('S' + s + '-' + i));
    home['S' + s] = items;
  }
  cb(ok(home));
}
''');
        final parsesHere = debugSkyStreamParses;
        final feed = await provider.getHomeFeed(scope: CallScope());
        expect(
          debugSkyStreamParses,
          parsesHere,
          reason: 'the cut ran in the worker, whose count is its own',
        );
        expect(feed.keys, [for (var s = 1; s <= 24; s++) 'S$s']);
        for (final MapEntry(:key, value: items) in feed.entries) {
          expect(items.map((i) => i.title), [
            for (var i = 1; i <= 40; i++) '$key-$i',
          ], reason: key);
        }
        final home = await provider.getHome(scope: CallScope());
        expect(home.keys, [for (var s = 1; s <= 30; s++) 'S$s']);
        expect(home.values.map((items) => items.length).toSet(), {50});

        // Items that are no object, past the cut: A's 42nd and the 25th
        // section's. Only a cut in the worker, which reads nothing past the
        // cut, answers this home; getHome's whole parse fails it, and so would
        // a cut made of getHome's answer on this isolate.
        final pastTheCut = await rig.provider('''
function getHome(cb) {
  var a = [];
  for (var i = 1; i <= 41; i++) a.push(item('A-' + i));
  a.push(7);
  var home = { A: a };
  for (var s = 2; s <= 24; s++) home['S' + s] = [item('S' + s + '-1')];
  home['S25'] = [7];
  cb(ok(home));
}
''');
        final cut = await pastTheCut.getHomeFeed(scope: CallScope());
        expect(cut.keys, ['A', for (var s = 2; s <= 24; s++) 'S$s']);
        expect(cut['A']!.map((i) => i.title), [
          for (var i = 1; i <= 40; i++) 'A-$i',
        ]);
        expect(
          await failureOf(pastTheCut.getHome(scope: CallScope())),
          failedWith(contains('getHome')),
        );

        // getHome's call, at the caller's priority.
        await provider.getHomeFeed(
          scope: CallScope(),
          priority: CallPriority.background,
        );
        final calls = rig.callsFor(provider.owner);
        expect(calls.map((c) => c.priority), [
          CallPriority.onScreen,
          CallPriority.onScreen,
          CallPriority.background,
        ]);
        expect(calls.last.timeout, SkyStreamProvider.backgroundTimeout);
      },
    );
  });

  group('getHomeSection (plan 3E, Ruling 3E-17)', () {
    test(
      "getHomeSection gives one section's first 1,000 titles with an "
      'address, each cut as the feed cuts it, parsed in the worker',
      () async {
        expect(kHomeSectionMaxItems, 1000);
        final rig = skyRig();
        // Three sections, the second of 1,200 titles: its 3rd and 10th have no
        // address, its 5th a title of 100,000 units, and its 1,100th is no
        // object, past the cut, which only a parse that stops there survives.
        final provider = await rig.provider('''
function getHome(cb) {
  var second = [];
  for (var i = 1; i <= 1200; i++) {
    if (i == 1100) { second.push(7); continue; }
    second.push({
      title: i == 5 ? 'L'.repeat(100000) : 'B-' + i,
      posterUrl: 'https://img.site.test/B-' + i + '.jpg',
      url: i == 3 || i == 10 ? ' ' : 'https://site.test/B-' + i,
    });
  }
  cb(ok({ First: [item('A-1')], Second: second, Third: [item('C-1')] }));
}
''');
        final parsesHere = debugSkyStreamParses;
        final section = await provider.getHomeSection(
          'Second',
          scope: CallScope(),
        );
        expect(
          debugSkyStreamParses,
          parsesHere,
          reason: 'the section was read in the worker, whose count is its own',
        );
        final expected = [
          for (var i = 1; i <= 1002; i++)
            if (i != 3 && i != 10) i,
        ];
        expect(section, hasLength(1000));
        expect(section!.map((item) => item.url), [
          for (final i in expected) 'https://site.test/B-$i',
        ]);
        expect(section.map((item) => item.title), [
          for (final i in expected) i == 5 ? 'L' * 512 : 'B-$i',
        ]);
        expect(section[3].posterUrl, 'https://img.site.test/B-5.jpg');
        // One call, getHome's, the only export the plugin has.
        expect(rig.callsFor(provider.owner), hasLength(1));
        // The whole home reads past the cut, and fails on the 1,100th.
        expect(
          await failureOf(provider.getHome(scope: CallScope())),
          failedWith(contains('getHome')),
        );
      },
    );

    test('a section whose name starts with U+FEFF matches its key without '
        'one, and the other way round', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) {
  var home = {};
  home['\\uFEFFMarked'] = [item('m1')];
  home['Plain'] = [item('p1')];
  home['\\uFEFF\\uFEFFTwice'] = [item('t1')];
  home['Mid\\uFEFFdle'] = [item('d1')];
  cb(ok(home));
}
''');
      Future<List<String>?> titlesOf(String key) async =>
          (await provider.getHomeSection(
            key,
            scope: CallScope(),
          ))?.map((item) => item.title).toList();
      expect(await titlesOf('Marked'), ['m1']);
      expect(await titlesOf('\uFEFFMarked'), ['m1']);
      expect(await titlesOf('\uFEFFPlain'), ['p1']);
      // Every leading mark, on either side: the rule Home's View all shares.
      expect(await titlesOf('Twice'), ['t1']);
      expect(await titlesOf('\uFEFFTwice'), ['t1']);
      expect(await titlesOf('\uFEFF\uFEFF\uFEFFPlain'), ['p1']);
      // A mark that doesn't lead is the name's.
      expect(await titlesOf('Middle'), isNull);
      expect(await titlesOf('Mid\uFEFFdle'), ['d1']);
    });

    test('a key no section has is null', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) { cb(ok({ A: [item('a1')], B: 'no list', C: [] })); }
''');
      expect(await provider.getHomeSection('Nope', scope: CallScope()), isNull);
      // A value that is no list is no section, as getHome skips it.
      expect(await provider.getHomeSection('B', scope: CallScope()), isNull);
      // An empty list is a section, of nothing.
      expect(await provider.getHomeSection('C', scope: CallScope()), isEmpty);
      // The parse, as the worker runs it.
      expect(parseSkyStreamHomeSection(_ok(<String, Object?>{}), 'A'), isNull);
    });

    test('getHome stays whole', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) {
  var home = {};
  for (var s = 1; s <= 30; s++) {
    var items = [];
    var count = s == 2 ? 1200 : 3;
    for (var i = 1; i <= count; i++) items.push(item('S' + s + '-' + i));
    home['S' + s] = items;
  }
  home['S1'].push({ title: 'L'.repeat(1000), url: 'https://site.test/L',
    posterUrl: '' });
  cb(ok(home));
}
''');
      final section = await provider.getHomeSection('S2', scope: CallScope());
      expect(section, hasLength(1000));
      final home = await provider.getHome(scope: CallScope());
      expect(home.keys, [for (var s = 1; s <= 30; s++) 'S$s']);
      expect(home['S2'], hasLength(1200));
      expect(home['S2']!.last.title, 'S2-1200');
      // Its titles whole: only Home's reads cut them.
      expect(home['S1']!.last.title, 'L' * 1000);
    });

    test("a plugin's error passes through as an extension failure, and data "
        'that is no object fails', () async {
      final rig = skyRig();
      final erring = await rig.provider('''
function getHome(cb) {
  cb({ success: false, errorCode: 'E_TEST', message: 'the site is down' });
}
''');
      expect(
        await failureOf(erring.getHomeSection('A', scope: CallScope())),
        failedWith('the site is down'),
      );
      for (final body in ["cb(ok([item('a')]));", 'cb();']) {
        final provider = await rig.provider('function getHome(cb) { $body }');
        expect(
          await failureOf(provider.getHomeSection('A', scope: CallScope())),
          failedWith(contains('getHome')),
          reason: body,
        );
      }
      // An item of the section that is no object fails it, as getHome's.
      final malformed = await rig.provider('''
function getHome(cb) { cb(ok({ A: [item('a'), 7] })); }
''');
      expect(
        await failureOf(malformed.getHomeSection('A', scope: CallScope())),
        failedWith(contains('getHome')),
      );

      // The parse, as its siblings': the plugin's error comes back as it is,
      // for the provider to fail the call with; what is no object throws.
      expect(
        parseSkyStreamHomeSection({
          'success': false,
          'errorCode': 'E_TEST',
          'message': 'the site is down',
        }, 'A'),
        isA<SkyStreamPluginError>()
            .having((e) => e.code, 'code', 'E_TEST')
            .having((e) => e.message, 'message', 'the site is down'),
      );
      expect(
        () => parseSkyStreamHomeSection(_ok(['A']), 'A'),
        throwsFormatException,
      );
    });
  });

  group('search', () {
    test('the success envelope, a bare list and a returned promise each give '
        'the items', () async {
      final rig = skyRig();
      for (final body in [
        "cb(ok([item(query), item('two')]));",
        "cb([item(query), item('two')]);",
        "return Promise.resolve(ok([item(query), item('two')]));",
      ]) {
        final provider = await rig.provider(
          'function search(query, cb) { $body }',
        );
        final items = await provider.search('found', scope: CallScope());
        expect(items.map((i) => i.title), ['found', 'two'], reason: body);
      }
    });

    test('the void sentinel and anything that is not a list give no items, as '
        'in v2', () async {
      final rig = skyRig();
      for (final body in ['cb();', "cb(ok('no list'));", 'cb(ok(null));']) {
        final provider = await rig.provider(
          'function search(query, cb) { $body }',
        );
        expect(
          await provider.search('q', scope: CallScope()),
          isEmpty,
          reason: body,
        );
      }
    });

    test('an export that declares two parameters is called (query, cb), and '
        'one that declares three (query, 1, cb) (Ruling 2D-12c)', () async {
      final rig = skyRig();
      final two = await rig.provider('''
function search(query, cb) { cb(ok([item(query + ':' + arguments.length)])); }
''');
      expect((await two.search('q', scope: CallScope())).single.title, 'q:2');
      final three = await rig.provider('''
function search(query, page, cb) { cb(ok([item(query + ':' + page)])); }
''');
      expect((await three.search('q', scope: CallScope())).single.title, 'q:1');
    });

    test("an error envelope is ExtensionFailed with the plugin's message; an "
        'item that is not an object fails the call', () async {
      final rig = skyRig();
      final failing = await rig.provider('''
function search(query, cb) {
  cb({ success: false, errorCode: 'E', message: 'no results today' });
}
''');
      expect(
        await failureOf(failing.search('q', scope: CallScope())),
        failedWith('no results today'),
      );
      final malformed = await rig.provider('''
function search(query, cb) { cb(ok([item('a'), 'b'])); }
''');
      expect(
        await failureOf(malformed.search('q', scope: CallScope())),
        failedWith(contains('search')),
      );
    });

    test('a thrown error is ExtensionFailed', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function search(query, cb) { throw new Error('broken plugin'); }
''');
      expect(
        await failureOf(provider.search('q', scope: CallScope())),
        failedWith(contains('broken plugin')),
      );
    });

    test('the items are capped at 5,000', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function search(query, cb) {
  var all = [];
  for (var i = 0; i < 6000; i++) all.push(item('i' + i));
  cb(ok(all));
}
''');
      final items = await provider.search('q', scope: CallScope());
      expect(items, hasLength(5000));
      expect(items.last.title, 'i4999');
    });
  });

  group('load', () {
    test("the success envelope gives the item; one with no address of its own "
        'gets the one it was asked for, as in v2', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function load(url, cb) {
  if (url.indexOf('own') >= 0) {
    cb(ok({ title: 'Own', url: 'https://site.test/elsewhere', posterUrl: '',
      year: 2024, episodes: [{ name: 'E2', url: 'e2', season: 1, episode: 2 },
        { name: 'E1', url: 'e1', season: 1, episode: 1 }] }));
  } else {
    cb(ok({ title: 'Asked', url: '', posterUrl: '' }));
  }
}
''');
      final own = await provider.load(
        'https://site.test/own',
        scope: CallScope(),
      );
      expect(own.url, 'https://site.test/elsewhere');
      expect(own.year, 2024);
      expect(own.episodes!.map((e) => e.name), ['E1', 'E2']);
      final asked = await provider.load(
        'https://site.test/asked',
        scope: CallScope(),
      );
      expect(asked.title, 'Asked');
      expect(asked.url, 'https://site.test/asked');
    });

    test('a returned promise answers; the void sentinel and a bare list are '
        'no item; a bare map is an envelope without success', () async {
      final rig = skyRig();
      final promised = await rig.provider('''
function load(url) { return Promise.resolve(ok({ title: 'P', url: url })); }
''');
      expect((await promised.load('u', scope: CallScope())).title, 'P');
      for (final body in ['cb();', "cb([item('a')]);"]) {
        final provider = await rig.provider('function load(url, cb) { $body }');
        expect(
          await failureOf(provider.load('u', scope: CallScope())),
          failedWith(contains('load')),
          reason: body,
        );
      }
      final bare = await rig.provider('''
function load(url, cb) { cb({ title: 'Bare', url: url }); }
''');
      expect(
        await failureOf(bare.load('u', scope: CallScope())),
        failedWith('An unexpected plugin error occurred'),
      );
    });

    test(
      "an error envelope is ExtensionFailed with the plugin's message",
      () async {
        final rig = skyRig();
        final provider = await rig.provider('''
function load(url, cb) {
  cb({ success: false, errorCode: 'GONE', message: 'the title was removed' });
}
''');
        expect(
          await failureOf(provider.load('u', scope: CallScope())),
          failedWith('the title was removed'),
        );
      },
    );
  });

  group('loadStreams', () {
    test("the success envelope gives each stream with v2's fields and "
        'defaults', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function loadStreams(url, cb) {
  cb(ok([
    { url: 'https://cdn.test/a.m3u8', quality: '1080p',
      headers: { Referer: 'https://site.test' },
      subtitles: [{ url: 'https://cdn.test/a.vtt', label: 'English', lang: 'en' }],
      drmKid: 'kid', drmKey: 'key', licenseUrl: 'https://lic.test' },
    { url: 'https://cdn.test/b.mp4', source: 'Mirror', quality: 720 }
  ]));
}
''');
      final streams = await provider.loadStreams('u', scope: CallScope());
      expect(streams, hasLength(2));
      final a = streams[0];
      expect(a.url, 'https://cdn.test/a.m3u8');
      expect(a.source, 'Auto', reason: "v2's default source");
      expect(a.quality, 1080);
      expect(a.headers, {'Referer': 'https://site.test'});
      expect(a.subtitles!.single.url, 'https://cdn.test/a.vtt');
      expect(a.subtitles!.single.label, 'English');
      expect(a.subtitles!.single.lang, 'en');
      expect(
        (a.drmKid, a.drmKey, a.licenseUrl),
        ('kid', 'key', 'https://lic.test'),
      );
      expect(streams[1].source, 'Mirror');
      expect(streams[1].quality, 720);
      expect(streams[1].headers, isNull);
      expect(streams[1].subtitles, isNull);
      expect(rig.addresses.proxied, isEmpty, reason: 'plain addresses');
    });

    test('a bare list and a returned promise answer; the void sentinel and '
        'what is no list give no streams', () async {
      final rig = skyRig();
      for (final body in [
        "cb([{ url: 'https://cdn.test/x' }]);",
        "return Promise.resolve(ok([{ url: 'https://cdn.test/x' }]));",
      ]) {
        final provider = await rig.provider(
          'function loadStreams(url, cb) { $body }',
        );
        expect(
          (await provider.loadStreams('u', scope: CallScope())).single.url,
          'https://cdn.test/x',
          reason: body,
        );
      }
      for (final body in ['cb();', "cb(ok({ url: 'x' }));"]) {
        final provider = await rig.provider(
          'function loadStreams(url, cb) { $body }',
        );
        expect(
          await provider.loadStreams('u', scope: CallScope()),
          isEmpty,
          reason: body,
        );
      }
    });

    test("an error envelope is ExtensionFailed with the plugin's message; a "
        'stream with no address fails the call', () async {
      final rig = skyRig();
      final failing = await rig.provider('''
function loadStreams(url, cb) {
  cb({ success: false, errorCode: 'E', message: 'no streams yet' });
}
''');
      expect(
        await failureOf(failing.loadStreams('u', scope: CallScope())),
        failedWith('no streams yet'),
      );
      final malformed = await rig.provider('''
function loadStreams(url, cb) { cb(ok([{ source: 'no url' }])); }
''');
      expect(
        await failureOf(malformed.loadStreams('u', scope: CallScope())),
        failedWith(contains('loadStreams')),
      );
    });

    test('the streams are capped at 200, and resolved 8 at a time, in their '
        'order', () async {
      final rig = skyRig();
      rig.addresses.delay = const Duration(milliseconds: 5);
      final provider = await rig.provider(r'''
function loadStreams(url, cb) {
  var all = [];
  for (var i = 0; i < 250; i++) {
    all.push({ url: 'MAGIC_PROXY_v1' + btoa('https://cdn.test/' + i) });
  }
  cb(ok(all));
}
''');
      final streams = await provider.loadStreams('u', scope: CallScope());
      expect(streams, hasLength(200));
      expect(rig.addresses.proxied, hasLength(200));
      expect(rig.addresses.proxied[199].url, 'https://cdn.test/199');
      expect(rig.addresses.peak, 8);
      expect(streams.first.url, 'http://127.0.0.1:9/proxy/1');
      expect(streams.last.url, 'http://127.0.0.1:9/proxy/200');
    });

    test(
      "a MAGIC_PROXY_v2 stream resolves through StreamAddresses with its own "
      "headers and rules, the stream's own site's clearance merged, and the "
      "clearance's cookie names",
      () async {
        final rig = skyRig();
        // The plugin's site has one too: its cookies stay with it.
        rig.clearance.cookies['site.test'] = {'cf_clearance': 'plugin'};
        rig.clearance.cookies['cdn.test'] = {'cf_clearance': 'abc'};
        final provider = await rig.provider(r'''
function loadStreams(url, cb) {
  var config = {
    url: 'https://cdn.test/master.m3u8',
    headers: { Referer: 'https://site.test/', Cookie: 'session=1' },
    options: { mirrorHosts: ['mirror.test'], keepCookies: ['hd'],
      referer: 'https://site.test/' }
  };
  cb(ok([{ url: 'MAGIC_PROXY_v2' + btoa(JSON.stringify(config)),
    headers: { Referer: 'https://entry.test/' } }]));
}
''');
        final stream = (await provider.loadStreams(
          'u',
          scope: CallScope(),
        )).single;
        expect(stream.url, 'http://127.0.0.1:9/proxy/1');
        expect(stream.headers, {'Referer': 'https://entry.test/'});
        final proxied = rig.addresses.proxied.single;
        expect(proxied.url, 'https://cdn.test/master.m3u8');
        expect(proxied.headers, {
          'Referer': 'https://site.test/',
          'Cookie': 'session=1; cf_clearance=abc',
          'User-Agent': FakeClearance.agent,
        });
        expect(proxied.rules!.mirrorHosts, ['mirror.test']);
        expect(proxied.rules!.keepCookies, ['hd']);
        expect(proxied.rules!.referer, 'https://site.test/');
        expect(proxied.clearanceCookies, ['cf_clearance']);
      },
    );

    test("MAGIC_PROXY_v1 and MAGIC_PROXY: take the entry's headers, magic_m3u8 "
        'is served as a playlist, subtitles resolve alike, and an address that '
        'will not decode is kept as it is', () async {
      final rig = skyRig();
      final provider = await rig.provider(r'''
function loadStreams(url, cb) {
  var headers = { Referer: 'https://entry.test/' };
  cb(ok([
    { url: 'MAGIC_PROXY_v1' + btoa('https://cdn.test/one'), headers: headers,
      subtitles: [{ url: 'MAGIC_PROXY:' + btoa('https://cdn.test/one.vtt'),
        label: 'EN' }, { url: 'https://cdn.test/plain.vtt', label: 'FR' }] },
    { url: 'MAGIC_PROXY:' + btoa('https://cdn.test/two') },
    { url: 'magic_m3u8:' + btoa('#EXTM3U\n#EXT-X-ENDLIST') },
    { url: 'MAGIC_PROXY_v2' + 'not base64 at all' }
  ]));
}
''');
      final streams = await provider.loadStreams('u', scope: CallScope());
      // The eight of a chunk resolve at once, so the proxy's order is theirs.
      final proxied = {
        for (final (i, p) in rig.addresses.proxied.indexed)
          p.url: (n: i + 1, p: p),
      };
      expect(proxied.keys.toSet(), {
        'https://cdn.test/one',
        'https://cdn.test/one.vtt',
        'https://cdn.test/two',
      });
      expect(proxied['https://cdn.test/one']!.p.headers, {
        'Referer': 'https://entry.test/',
      });
      expect(proxied['https://cdn.test/one.vtt']!.p.headers, {
        'Referer': 'https://entry.test/',
      }, reason: "a subtitle takes its stream's headers");
      expect(proxied['https://cdn.test/two']!.p.headers, isEmpty);
      expect(proxied.values.every((v) => v.p.rules == null), isTrue);
      expect(
        proxied.values.every((v) => v.p.clearanceCookies.isEmpty),
        isTrue,
        reason: 'the site holds no clearance',
      );
      final one = proxied['https://cdn.test/one']!.n;
      expect(streams[0].url, 'http://127.0.0.1:9/proxy/$one');
      final vtt = proxied['https://cdn.test/one.vtt']!.n;
      expect(streams[0].subtitles!.map((s) => s.url), [
        'http://127.0.0.1:9/proxy/$vtt',
        'https://cdn.test/plain.vtt',
      ]);
      expect(streams[0].subtitles!.first.label, 'EN');
      expect(rig.addresses.playlists, ['#EXTM3U\n#EXT-X-ENDLIST']);
      expect(streams[2].url, 'http://127.0.0.1:9/1.m3u8');
      expect(streams[3].url, 'MAGIC_PROXY_v2not base64 at all');
      expect(
        rig.logs,
        contains(
          '${provider.owner.label}: a stream address would not decode '
          '(FormatException); it is kept as given',
        ),
      );
      expect(
        rig.logs.where((line) => line.contains('not base64')),
        isEmpty,
        reason: 'no log line carries the address',
      );
    });
  });

  group('getProviders and getSettings', () {
    test("getProviders gives v2's sub-providers, skipping what is no object "
        'and an empty id', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getProviders(cb) {
  cb(ok([
    { id: 'one', name: 'One', baseUrl: 'https://one.test' },
    { id: 'two', baseUrl: '' },
    { name: 'no id' }, 'text', 3
  ]));
}
''');
      final subs = await provider.getProviders(scope: CallScope());
      expect(subs.map((s) => (s.id, s.name, s.baseUrl)), [
        ('one', 'One', 'https://one.test'),
        ('two', 'two', null),
      ]);
    });

    test('getProviders answers a bare list and a returned promise as it '
        'answers cb', () async {
      final rig = skyRig();
      for (final body in [
        "cb([{ id: 'one', name: 'One' }, { id: 'two' }]);",
        "return Promise.resolve(ok([{ id: 'one', name: 'One' }, { id: 'two' }]));",
      ]) {
        final provider = await rig.provider(
          'function getProviders(cb) { $body }',
        );
        expect(
          (await provider.getProviders(scope: CallScope()))
              .map((s) => (s.id, s.name)),
          [('one', 'One'), ('two', 'two')],
          reason: body,
        );
      }
    });

    test('getSettings answers a returned promise as it answers cb', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getSettings() {
  return Promise.resolve(ok({ settings: [{ key: 'quality', type: 'toggle' }] }));
}
''');
      final setting = (await provider.getSettings(scope: CallScope())).single;
      expect(setting.key, 'quality');
      expect(setting.type, SkyStreamSettingType.toggle);
    });

    test(
      "getSettings takes a list or {settings: [...]}, the first 100 entries, "
      'and skips what is no object or has no key',
      () async {
        final rig = skyRig();
        final wrapped = await rig.provider('''
function getSettings(cb) {
  cb(ok({ settings: [{ key: 'quality', type: 'select',
    options: ['720', { value: '1080', label: 'Full HD' }], default: '720' },
    { title: 'no key' }, 'text'] }));
}
''');
        final settings = await wrapped.getSettings(scope: CallScope());
        final quality = settings.single;
        expect(quality.key, 'quality');
        expect(quality.type, SkyStreamSettingType.select);
        expect(quality.defaultValue, '720');
        expect(quality.options.map((o) => (o.value, o.label)), [
          ('720', '720'),
          ('1080', 'Full HD'),
        ]);
        final capped = await rig.provider('''
function getSettings(cb) {
  var all = [];
  for (var i = 0; i < 150; i++) all.push(i % 2 ? { key: 'k' + i } : 'skip');
  cb(all);
}
''');
        expect(
          await capped.getSettings(scope: CallScope()),
          hasLength(50),
          reason: 'the cap counts the first 100 entries, as v2 took them',
        );
      },
    );

    test("an error envelope is ExtensionFailed with the plugin's message, and "
        'the void sentinel gives none', () async {
      final rig = skyRig();
      final failing = await rig.provider('''
function getProviders(cb) { cb({ success: false, message: 'no list' }); }
function getSettings(cb) { cb({ success: false, message: 'no settings' }); }
''');
      expect(
        await failureOf(failing.getProviders(scope: CallScope())),
        failedWith('no list'),
      );
      expect(
        await failureOf(failing.getSettings(scope: CallScope())),
        failedWith('no settings'),
      );
      final empty = await rig.provider('''
function getProviders(cb) { cb(); }
function getSettings(cb) { cb(); }
''');
      expect(await empty.getProviders(scope: CallScope()), isEmpty);
      expect(await empty.getSettings(scope: CallScope()), isEmpty);
    });
  });

  group('an export the plugin does not define (Ruling 2D-48)', () {
    test('no search, getSettings or getProviders answers []: the wrapper '
        'gives the plugin one', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) { cb(ok({})); }
''');
      expect(await provider.search('q', scope: CallScope()), isEmpty);
      expect(await provider.getSettings(scope: CallScope()), isEmpty);
      expect(await provider.getProviders(scope: CallScope()), isEmpty);
    });

    test(
      'no getHome, load or loadStreams is a broken plugin, and fails',
      () async {
        final rig = skyRig();
        final provider = await rig.provider('''
function search(query, cb) { cb(ok([])); }
''');
        for (final (export, call) in <(String, Future<Object?> Function())>[
          ('getHome', () => provider.getHome(scope: CallScope())),
          ('load', () => provider.load('u', scope: CallScope())),
          ('loadStreams', () => provider.loadStreams('u', scope: CallScope())),
        ]) {
          expect(
            await failureOf(call()),
            failedWith(contains('${provider.namespace}.$export not found')),
            reason: export,
          );
        }
      },
    );
  });

  group('the template plugin (assets/plugins/)', () {
    test('its getHome, search, load and loadStreams answer, and its '
        'getSettings, which it does not define, answers []', () async {
      final rig = skyRig();
      final source = await SkyStreamPluginSource.read(
        Directory('../../assets/plugins'),
      );
      expect(source, isNotNull);
      await rig.runtime.register(source!);
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(source.packageName),
      )!;
      final home = await provider.getHome(scope: CallScope());
      expect(home.keys, ['Trending', 'Latest Series']);
      expect(home['Trending']!.single.url, 'https://example.com/movie');
      final found = await provider.search('anything', scope: CallScope());
      expect(found.map((i) => i.title), [
        'Example Movie (Search Result)',
        'Example Series (Search Result)',
      ]);
      final details = await provider.load(
        'https://example.com/series',
        scope: CallScope(),
      );
      expect(details.title, 'Example Series Full Details');
      expect(details.episodes, hasLength(2));
      final streams = await provider.loadStreams(
        'https://example.com/watch/1',
        scope: CallScope(),
      );
      expect(streams.single.source, 'Direct Quality');
      expect(streams.single.headers, {'Referer': 'https://example.com'});
      final settings = rig.runtime.provider(
        SkyStreamRuntime.settingsNamespaceOf(source.packageName),
      )!;
      expect(await settings.getSettings(scope: CallScope()), isEmpty);
    });
  });

  group('where the work runs (Review Focus 5)', () {
    test('a 3 MB search result is parsed in the worker, never here', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function search(query, cb) {
  var text = new Array(1025).join('d');
  var all = [];
  for (var i = 0; i < 3000; i++) {
    all.push({ title: 't' + i, url: 'https://site.test/' + i, posterUrl: '',
      description: text });
  }
  cb(ok(all));
}
''');
      final parsesHere = debugSkyStreamParses;
      final items = await provider.search('q', scope: CallScope());
      expect(items, hasLength(3000));
      expect(items.last.description, hasLength(1024));
      expect(
        debugSkyStreamParses,
        parsesHere,
        reason: 'the parse ran in the worker, whose count is its own',
      );
    });
  });

  group("the call's scope, priority and timeout", () {
    test(
      'load and loadStreams mark their namespace as having a person waiting, '
      'and search does not',
      () async {
        final rig = skyRig();
        final provider = await rig.provider('''
function fetchThen(cb) {
  http_get('https://site.test/page', {}).then(function () { cb(ok([])); });
}
function search(query, cb) { fetchThen(cb); }
function loadStreams(url, cb) { fetchThen(cb); }
function load(url, cb) {
  http_get('https://site.test/page', {}).then(function () {
    cb(ok({ title: 'T', url: url }));
  });
}
''');
        await provider.search('q', scope: CallScope());
        await provider.load('u', scope: CallScope());
        await provider.loadStreams('u', scope: CallScope());
        expect(rig.http.requests.map((r) => r.personWaiting), [
          false,
          true,
          true,
        ]);
        expect(rig.http.requests.map((r) => r.checkSource).toSet(), {
          'js:${provider.namespace}',
        });
      },
    );

    // Task 4B-10: the player asks for the next episode's links while this one
    // still plays.
    test('streams asked for in the background have nobody waiting: no check '
        'and no captcha of theirs asks a person, and the same ones asked for '
        'by a person do', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function loadStreams(url, cb) {
  http_get('https://site.test/page', {}).then(function () {
    return solveCaptcha('k', 'https://site.test/');
  }).then(function () { cb(ok([])); });
}
''');
      for (final priority in [CallPriority.background, CallPriority.sources]) {
        await provider.loadStreams('u', scope: CallScope(), priority: priority);
      }
      expect(rig.http.requests.map((r) => r.personWaiting), [false, true]);
      expect(rig.clearance.captchas, [false, true]);
    });

    test('loadStreams runs at sources priority and the rest on screen, each '
        "with the pool's timeout; a background call gets 20 s", () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) { cb(ok({})); }
function search(query, cb) { cb(ok([])); }
function load(url, cb) { cb(ok({ title: 'T', url: url })); }
function loadStreams(url, cb) { cb(ok([])); }
function getProviders(cb) { cb(ok([])); }
function getSettings(cb) { cb(ok([])); }
''');
      final scope = CallScope();
      await provider.getHome(scope: scope);
      await provider.search('q', scope: scope);
      await provider.load('u', scope: scope);
      await provider.loadStreams('u', scope: scope);
      await provider.getProviders(scope: scope);
      await provider.getSettings(scope: scope);
      await provider.getHome(scope: scope, priority: CallPriority.background);
      final calls = rig.callsFor(provider.owner);
      expect(calls.map((c) => c.priority), [
        CallPriority.onScreen,
        CallPriority.onScreen,
        CallPriority.onScreen,
        CallPriority.sources,
        CallPriority.onScreen,
        CallPriority.onScreen,
        CallPriority.background,
      ]);
      expect(calls.take(6).map((c) => c.timeout).toSet(), {
        rig.pool.callTimeout,
      });
      expect(calls.last.timeout, SkyStreamProvider.backgroundTimeout);
      expect(SkyStreamProvider.backgroundTimeout, const Duration(seconds: 20));
      expect(calls.map((c) => c.exclusiveKey).toSet(), {
        (provider.owner, provider.namespace),
      });
    });

    test("a person's call waits for a running background call of its "
        'namespace (Ruling 2D-34)', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function getHome(cb) {
  globalThis.order = (globalThis.order || '') + 'h';
  setTimeout(function () {
    globalThis.order += 'H';
    cb(ok({}));
  }, 300);
}
function search(query, cb) {
  globalThis.order += 's';
  cb(ok([item(globalThis.order)]));
}
''');
      final background = provider.getHome(
        scope: CallScope(),
        priority: CallPriority.background,
      );
      await rig.eventually(() => rig.callsFor(provider.owner).isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final found = await provider.search('q', scope: CallScope());
      await background;
      expect(found.single.title, 'hHs', reason: 'search ran after getHome');
    });

    test('a cancelled scope ends the call as ExtensionCancelled', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function search(query, cb) { return new Promise(function () {}); }
''');
      final scope = CallScope();
      final call = provider.search('q', scope: scope);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      scope.cancel();
      expect(await failureOf(call), isA<ExtensionCancelled>());
      expect(
        await failureOf(provider.search('q', scope: scope)),
        isA<ExtensionCancelled>(),
      );
    });

    test('a scope cancelled already opens nothing', () async {
      final rig = skyRig();
      final provider = await rig.provider('''
function search(query, cb) { cb(ok([])); }
''');
      final scope = CallScope()..cancel();
      expect(
        await failureOf(provider.search('q', scope: scope)),
        isA<ExtensionCancelled>(),
      );
      // Long enough for an open that started to read its snapshot and place
      // its slot.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(rig.pool.stats.workers, 0);
      expect(rig.pool.stats.slotsPerWorker, [0]);
    });
  });
}

/// [data] in v2's success envelope, as a plugin answers.
Map<String, Object?> _ok(Object? data) => {'success': true, 'data': data};

/// A home item titled [title], at [url], else at an address of its own.
Map<String, Object?> _homeItem(String title, [String? url]) => {
  'title': title,
  'url': url ?? 'https://site.test/$title',
  'posterUrl': '',
};

/// The home [parseSkyStreamHomeFeed] makes of [value].
Map<String, List<MultimediaItem>> _feedOf(Object? value) =>
    parseSkyStreamHomeFeed(value)! as Map<String, List<MultimediaItem>>;
