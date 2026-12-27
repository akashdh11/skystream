import 'dart:async';
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
// The version-1 body's encoder, which the store runs on its worker: the trim's
// test encodes one section more than the store kept.
import 'package:sky_data/src/stores/home_snapshot_store.dart'
    show encodeHomeSnapshotBody;

/// The fixture's provider, a SkyStream plugin's own: its id is its plugin's
/// key.
const String _alpha = 'skystream:dev.skystream.home.alpha';
const String _beta = 'skystream:dev.skystream.home.beta';
const String _gamma = 'skystream:dev.skystream.home.gamma';
const String _delta = 'skystream:dev.skystream.home.delta';
const String _epsilon = 'skystream:dev.skystream.home.epsilon';
const String _zeta = 'skystream:dev.skystream.home.zeta';

/// When the fixture was saved.
const int _savedAt = 1700000000000;

/// The poster of a fixture's title: the [i]th of the section [key].
String _poster(String key, int i) =>
    'https://img.home.test/$key/$i.jpg?w=342&s=a%20b';

/// The fixture: a home of `Popular` (3 titles) and `New` (2), each title with
/// its poster, one named `Ünïcode ✓`, and every other field set on some titles
/// and left out of others. [_alpha]'s, saved at [_savedAt], unless the
/// arguments say otherwise; its plugin is its provider's id unless [plugin]
/// says otherwise.
HomeSnapshot _fixture({
  String providerId = _alpha,
  String? plugin,
  int savedAtMs = _savedAt,
}) => HomeSnapshot(
  providerId: providerId,
  plugin: plugin ?? providerId,
  savedAtMs: savedAtMs,
  sections: [
    HomeSnapshotSection('Popular', [
      HomeSnapshotItem(
        address: 'https://p.home.test/title/popular-1?from=home',
        title: 'Popular 1',
        posterUrl: _poster('Popular', 1),
        backdropUrl: 'https://img.home.test/Popular/1-backdrop.jpg',
        logoUrl: 'https://img.home.test/Popular/1-logo.png',
        type: 'movie',
        year: 2001,
        score: 8.25,
      ),
      HomeSnapshotItem(
        address: 'https://p.home.test/title/popular-2?from=home',
        title: 'Ünïcode ✓',
        posterUrl: _poster('Popular', 2),
      ),
      HomeSnapshotItem(
        address: 'https://p.home.test/title/popular-3?from=home',
        title: 'Popular 3',
        posterUrl: _poster('Popular', 3),
        type: 'series',
        year: 1999,
        score: 6.4,
      ),
    ]),
    HomeSnapshotSection('New', [
      HomeSnapshotItem(
        address: 'https://p.home.test/title/new-1?from=home',
        title: 'New 1',
        posterUrl: _poster('New', 1),
        backdropUrl: 'https://img.home.test/New/1-backdrop.jpg',
        year: 2024,
      ),
      HomeSnapshotItem(
        address: 'https://p.home.test/title/new-2?from=home',
        title: 'New 2',
        posterUrl: _poster('New', 2),
        logoUrl: 'https://img.home.test/New/2-logo.png',
        type: 'anime',
        score: 9.0,
      ),
    ]),
  ],
);

/// Another home of [_alpha]'s, saved after the fixture: one section of one
/// title.
HomeSnapshot _other({int savedAtMs = _savedAt + 60000}) => HomeSnapshot(
  providerId: _alpha,
  plugin: _alpha,
  savedAtMs: savedAtMs,
  sections: [
    HomeSnapshotSection('Trending', const [
      HomeSnapshotItem(
        address: 'https://p.home.test/title/trending-1',
        title: 'Trending 1',
      ),
    ]),
  ],
);

/// Every word and address of [sections], section by section and field by
/// field: a comparison that leans on no `==` of the values.
List<Object?> _fieldsOf(List<HomeSnapshotSection> sections) => [
  for (final section in sections)
    [
      section.key,
      for (final t in section.items)
        [
          t.address,
          t.title,
          t.posterUrl,
          t.backdropUrl,
          t.logoUrl,
          t.type,
          t.year,
          t.score,
        ],
    ],
];

/// [length] random hex characters from [random].
String _hex(Random random, int length) {
  const digits = '0123456789abcdef';
  return String.fromCharCodes([
    for (var i = 0; i < length; i++) digits.codeUnitAt(random.nextInt(16)),
  ]);
}

/// [count] sections of [titles] titles each, whose four addresses (the
/// title's own, its poster's, backdrop's and logo's) are each [length] random
/// hex characters from [random]: text gzip can at best halve.
List<HomeSnapshotSection> _randomSections(
  Random random, {
  required int count,
  required int titles,
  required int length,
}) => [
  for (var s = 1; s <= count; s++)
    HomeSnapshotSection('Section $s', [
      for (var i = 1; i <= titles; i++)
        HomeSnapshotItem(
          address: _hex(random, length),
          title: 'Title $s.$i',
          posterUrl: _hex(random, length),
          backdropUrl: _hex(random, length),
          logoUrl: _hex(random, length),
        ),
    ]),
];

/// The trim's home: 24 sections of 40 titles whose four addresses are each
/// 400 random hex characters (`Random(1)`), far past 256 KiB however gzip
/// does. Made once.
final List<HomeSnapshotSection> _bigSections = _randomSections(
  Random(1),
  count: 24,
  titles: 40,
  length: 400,
);

/// The trim's home as [providerId]'s snapshot.
HomeSnapshot _big(String providerId) => HomeSnapshot(
  providerId: providerId,
  plugin: providerId,
  savedAtMs: _savedAt,
  sections: _bigSections,
);

/// [sections] as [providerId]'s snapshot, saved at [_savedAt].
HomeSnapshot _home(String providerId, List<HomeSnapshotSection> sections) =>
    HomeSnapshot(
      providerId: providerId,
      plugin: providerId,
      savedAtMs: _savedAt,
      sections: sections,
    );

/// How many leading [sections] fit [kHomeSnapshotMaxBytes], found by brute
/// force: one section more at a time from the first, so at most one encode a
/// section, 24 for a home of 24. A body grows with its sections, so the first
/// count past the bound ends the scan.
int _scanned(List<HomeSnapshotSection> sections) {
  var count = 0;
  while (count < sections.length &&
      encodeHomeSnapshotBody(sections.sublist(0, count + 1)).length <=
          kHomeSnapshotMaxBytes) {
    count++;
  }
  return count;
}

/// Whether the store's halving over [sections] sections, when [answer] is
/// the most that fit, comes to a range of two counts with [answer] in its
/// middle: the count a halving that stops at a range of two misses.
bool _endsOnRangeOfTwo(int answer, {int sections = 24}) {
  var fits = 0;
  var tooMany = sections;
  while (tooMany - fits > 1) {
    if (tooMany - fits == 2 && answer == fits + 1) return true;
    final count = (fits + tooMany) ~/ 2;
    if (count <= answer) {
      fits = count;
    } else {
      tooMany = count;
    }
  }
  return false;
}

/// 600,000 random hex characters from `Random(seed)`, made once a seed.
final Map<int, String> _hexRuns = {};

/// [lead], then one section more, so that the version-1 body of them all is
/// exactly [bytes] long: one title whose address is the first characters of a
/// run of random hex, as many as a search finds. A body grows by about half a
/// byte a character, so an exact length sits by the first whose body reaches
/// [bytes]; another seed is tried should gzip's output skip that size.
List<HomeSnapshotSection> _withBody(
  int bytes, {
  List<HomeSnapshotSection> lead = const [],
}) {
  HomeSnapshotSection tuned(String run, int length) => HomeSnapshotSection(
    'Tuned',
    [HomeSnapshotItem(address: run.substring(0, length), title: 'Tuned')],
  );
  int sizeOf(String run, int length) =>
      encodeHomeSnapshotBody([...lead, tuned(run, length)]).length;
  for (final seed in [5, 6, 7, 8]) {
    final run = _hexRuns.putIfAbsent(seed, () => _hex(Random(seed), 600000));
    // The first length whose body reaches [bytes] is in (low, high].
    var low = 0;
    var high = run.length;
    expect(sizeOf(run, low), lessThan(bytes));
    expect(sizeOf(run, high), greaterThanOrEqualTo(bytes));
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      if (sizeOf(run, middle) >= bytes) {
        high = middle;
      } else {
        low = middle;
      }
    }
    for (var length = high - 2; length <= high + 2; length++) {
      if (sizeOf(run, length) == bytes) return [...lead, tuned(run, length)];
    }
  }
  fail('no body of exactly $bytes bytes was found');
}

/// [json] as UTF-8 JSON, gzipped: a body by hand.
Uint8List _gzipJson(Object? json) =>
    Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode(json))));

/// A worker that runs each computation here and counts the calls: the store's
/// trips to a worker isolate, without the isolates. [hold] makes the next call
/// wait until [release].
final class _Worker {
  int calls = 0;
  bool _armed = false;
  Completer<void> _gate = Completer<void>();
  Completer<void> _waiting = Completer<void>();

  /// Makes the next call wait, once it has started, until [release].
  void hold() {
    _armed = true;
    _gate = Completer<void>();
    _waiting = Completer<void>();
  }

  /// Completes when the held call has started waiting.
  Future<void> get waiting => _waiting.future;

  /// Lets the held call go on.
  void release() => _gate.complete();

  Future<R> run<R>(FutureOr<R> Function() computation) async {
    calls++;
    if (_armed) {
      _armed = false;
      _waiting.complete();
      await _gate.future;
    }
    return computation();
  }
}

void main() {
  late AppDatabase db;
  late _Worker worker;
  late HomeSnapshotStore store;

  setUp(() {
    db = AppDatabase.memory();
    worker = _Worker();
    store = HomeSnapshotStore(db, runInWorker: worker.run);
  });

  tearDown(() => db.close());

  /// The providers with a stored row, in the order of their ids.
  Future<List<String>> ids() async => [
    for (final row
        in await db
            .customSelect(
              'SELECT provider_id FROM home_snapshots ORDER BY provider_id',
            )
            .get())
      row.read<String>('provider_id'),
  ];

  /// [providerId]'s row as the database holds it, or null for none.
  Future<Map<String, Object?>?> rowOf(String providerId) async =>
      (await db
              .customSelect(
                'SELECT * FROM home_snapshots WHERE provider_id = ?',
                variables: [Variable.withString(providerId)],
              )
              .getSingleOrNull())
          ?.data;

  /// Puts a row in by SQL, as a build that writes another version, or a
  /// damaged file, leaves one.
  Future<void> put(
    String providerId, {
    int version = 1,
    required List<int> body,
  }) => db.customStatement(
    'INSERT INTO home_snapshots '
    '(provider_id, plugin, saved_at_ms, version, body) VALUES (?, ?, ?, ?, ?)',
    [providerId, providerId, _savedAt, version, Uint8List.fromList(body)],
  );

  test('a snapshot reads back as it was saved: its sections in order, each '
      "title's words and addresses exactly", () async {
    expect(await store.save(_fixture()), isTrue);

    final back = await store.read(_alpha);
    expect(back, isNotNull);
    expect(back!.providerId, _alpha);
    expect(back.plugin, _alpha);
    expect(back.savedAtMs, _savedAt);
    expect(back.sections.map((s) => s.key), ['Popular', 'New']);
    expect(_fieldsOf(back.sections), _fieldsOf(_fixture().sections));
    expect(back.sections[0].items[1].title, 'Ünïcode ✓');
    expect(back, _fixture());
    expect(await store.read(_beta), isNull, reason: 'none stored');
  });

  test('it is stored as gzip, and storedBytes is its stored length', () async {
    expect(await store.save(_fixture()), isTrue);

    final row = (await rowOf(_alpha))!;
    final body = row['body']! as Uint8List;
    expect(body.take(2), [0x1f, 0x8b], reason: "gzip's magic number");
    expect(await store.storedBytes(_alpha), body.length);
    expect(await store.storedBytes(_beta), isNull, reason: 'none stored');
    expect(row['plugin'], _alpha);
    expect(row['saved_at_ms'], _savedAt);
    expect(row['version'], 1);
    expect(kHomeSnapshotVersion, 1);

    // The version-1 body: UTF-8 JSON of each section's key and titles, each
    // title's fields under their letters, an absent field left out.
    final text = utf8.decode(gzip.decode(body));
    expect(text, contains('Ünïcode ✓'), reason: 'UTF-8, not escapes');
    expect(jsonDecode(text), {
      's': [
        {
          'k': 'Popular',
          'i': [
            {
              'a': 'https://p.home.test/title/popular-1?from=home',
              't': 'Popular 1',
              'p': _poster('Popular', 1),
              'b': 'https://img.home.test/Popular/1-backdrop.jpg',
              'l': 'https://img.home.test/Popular/1-logo.png',
              'c': 'movie',
              'y': 2001,
              'r': 8.25,
            },
            {
              'a': 'https://p.home.test/title/popular-2?from=home',
              't': 'Ünïcode ✓',
              'p': _poster('Popular', 2),
            },
            {
              'a': 'https://p.home.test/title/popular-3?from=home',
              't': 'Popular 3',
              'p': _poster('Popular', 3),
              'c': 'series',
              'y': 1999,
              'r': 6.4,
            },
          ],
        },
        {
          'k': 'New',
          'i': [
            {
              'a': 'https://p.home.test/title/new-1?from=home',
              't': 'New 1',
              'p': _poster('New', 1),
              'b': 'https://img.home.test/New/1-backdrop.jpg',
              'y': 2024,
            },
            {
              'a': 'https://p.home.test/title/new-2?from=home',
              't': 'New 2',
              'p': _poster('New', 2),
              'l': 'https://img.home.test/New/2-logo.png',
              'c': 'anime',
              'r': 9.0,
            },
          ],
        },
      ],
    });
  });

  test('the worker encodes each save, a trimming one too, and decodes each '
      'read', () async {
    expect(await store.save(_fixture()), isTrue);
    expect(worker.calls, 1);

    // The trim case's 24 × 40: the most that fit is found inside the one call.
    expect(await store.save(_big(_beta)), isTrue);
    expect(worker.calls, 2, reason: 'one call for the trimming save');
    expect(
      await store.storedBytes(_beta),
      lessThanOrEqualTo(kHomeSnapshotMaxBytes),
    );

    expect(await store.read(_alpha), _fixture());
    expect(worker.calls, 3);
    final trimmed = await store.read(_beta);
    expect(trimmed!.sections.length, lessThan(24), reason: 'it was trimmed');
    expect(worker.calls, 4);

    // A read of none has nothing to decode.
    expect(await store.read(_gamma), isNull);
    expect(worker.calls, 4);
  });

  test('the real worker isolate round-trips a snapshot', () async {
    final real = HomeSnapshotStore(db, runInWorker: Isolate.run);

    expect(await real.save(_fixture()), isTrue);
    final back = await real.read(_alpha);

    expect(_fieldsOf(back!.sections), _fieldsOf(_fixture().sections));
    expect(back, _fixture());
  });

  test('a snapshot past 256 KiB keeps the most leading sections that fit, in '
      'order', () async {
    expect(kHomeSnapshotMaxBytes, 262144);
    expect(
      encodeHomeSnapshotBody(_bigSections).length,
      greaterThan(kHomeSnapshotMaxBytes),
      reason: 'the whole home does not fit',
    );

    expect(await store.save(_big(_alpha)), isTrue);

    final stored = await store.storedBytes(_alpha);
    expect(stored, lessThanOrEqualTo(kHomeSnapshotMaxBytes));
    final kept = (await store.read(_alpha))!;
    final n = kept.sections.length;
    expect(n, inInclusiveRange(1, 23));
    // The first n sections, whole and in order.
    expect(_fieldsOf(kept.sections), _fieldsOf(_bigSections.sublist(0, n)));
    expect(kept.sections, _bigSections.sublist(0, n));
    expect(kept.savedAtMs, _savedAt);
    expect(stored, encodeHomeSnapshotBody(_bigSections.sublist(0, n)).length);
    // And no more would have fitted.
    expect(
      encodeHomeSnapshotBody(_bigSections.sublist(0, n + 1)).length,
      greaterThan(kHomeSnapshotMaxBytes),
      reason: 'one section more would not have fitted',
    );
  });

  test('the trim keeps as many leading sections as a scan from the first '
      'finds, on homes whose answers differ', () async {
    // Homes of 24 sections of 40 titles whose addresses are 150, 600 and
    // 1,200 hex characters: each keeps another count, and one count is the
    // middle of the halving's last range of two.
    final kept = <int>[];
    for (final (seed, length) in [(2, 150), (3, 600), (4, 1200)]) {
      final id = 'skystream:dev.skystream.home.length$length';
      final sections = _randomSections(
        Random(seed),
        count: 24,
        titles: 40,
        length: length,
      );
      expect(
        encodeHomeSnapshotBody(sections).length,
        greaterThan(kHomeSnapshotMaxBytes),
        reason: '$length: the whole home does not fit',
      );

      expect(await store.save(_home(id, sections)), isTrue, reason: '$length');

      final scanned = _scanned(sections);
      expect(
        (await store.read(id))!.sections,
        sections.sublist(0, scanned),
        reason: '$length: the first $scanned sections',
      );
      kept.add(scanned);
    }
    expect(kept.toSet(), hasLength(3), reason: 'counts kept: $kept');
    expect(kept.any(_endsOnRangeOfTwo), isTrue, reason: 'counts kept: $kept');
  });

  test('a body of exactly 256 KiB is kept, and one a byte longer is not: '
      'alone, and as the leading sections the trim keeps', () async {
    // Alone: the whole home is the body.
    final exact = _withBody(kHomeSnapshotMaxBytes);
    expect(encodeHomeSnapshotBody(exact).length, kHomeSnapshotMaxBytes);
    expect(await store.save(_home(_alpha, exact)), isTrue);
    expect(await store.storedBytes(_alpha), kHomeSnapshotMaxBytes);
    expect((await store.read(_alpha))!.sections, exact);

    final over = _withBody(kHomeSnapshotMaxBytes + 1);
    expect(encodeHomeSnapshotBody(over).length, kHomeSnapshotMaxBytes + 1);
    expect(await store.save(_home(_beta, over)), isFalse);
    expect(await store.storedBytes(_beta), isNull);

    // Within the trim: two sections, a third that brings their body to the
    // bound or a byte past it, and a fourth past the bound with them.
    final lead = _randomSections(Random(9), count: 2, titles: 10, length: 2000);
    final last = _randomSections(
      Random(10),
      count: 1,
      titles: 10,
      length: 2000,
    );
    final toBound = _withBody(kHomeSnapshotMaxBytes, lead: lead);
    expect(
      encodeHomeSnapshotBody([...toBound, ...last]).length,
      greaterThan(kHomeSnapshotMaxBytes),
      reason: 'the whole home does not fit',
    );
    expect(await store.save(_home(_gamma, [...toBound, ...last])), isTrue);
    expect(await store.storedBytes(_gamma), kHomeSnapshotMaxBytes);
    expect((await store.read(_gamma))!.sections, toBound);

    final pastBound = _withBody(kHomeSnapshotMaxBytes + 1, lead: lead);
    expect(await store.save(_home(_delta, [...pastBound, ...last])), isTrue);
    expect((await store.read(_delta))!.sections, lead);
  });

  test('a snapshot whose first section alone is past the bound is not '
      "written, and the provider's old one goes", () async {
    expect(await store.save(_fixture()), isTrue);
    expect(await store.save(_fixture(providerId: _beta)), isTrue);
    final huge = _randomSections(
      Random(1),
      count: 1,
      titles: 40,
      length: 8000,
    ).single;
    expect(
      encodeHomeSnapshotBody([huge]).length,
      greaterThan(kHomeSnapshotMaxBytes),
      reason: 'the first section alone does not fit',
    );

    // Sections after it that would fit alone change nothing: the store keeps
    // leading sections.
    final snapshot = HomeSnapshot(
      providerId: _alpha,
      plugin: _alpha,
      savedAtMs: _savedAt + 1,
      sections: [huge, ..._fixture().sections],
    );
    expect(await store.save(snapshot), isFalse);

    expect(await store.read(_alpha), isNull);
    expect(await store.storedBytes(_alpha), isNull);
    expect(await ids(), [_beta]);
    expect(
      await store.read(_beta),
      _fixture(providerId: _beta),
      reason: "another provider's stays",
    );
  });

  test(
    'a snapshot with no section is not written, and the stored one stays',
    () async {
      expect(await store.save(_fixture()), isTrue);
      final calls = worker.calls;

      expect(
        await store.save(
          HomeSnapshot(
            providerId: _alpha,
            plugin: _alpha,
            savedAtMs: _savedAt + 1,
            sections: const [],
          ),
        ),
        isFalse,
      );
      expect(worker.calls, calls, reason: 'there was nothing to encode');
      expect(await store.read(_alpha), _fixture());

      // Nor is one written for a provider that has none.
      expect(
        await store.save(
          HomeSnapshot(
            providerId: _beta,
            plugin: _beta,
            savedAtMs: _savedAt,
            sections: const [],
          ),
        ),
        isFalse,
      );
      expect(await ids(), [_alpha]);
    },
  );

  test('a section with no titles is left out of a save: a home of only such '
      'is not written, and one before a section past the bound changes '
      'nothing', () async {
    expect(await store.save(_fixture()), isTrue);
    final calls = worker.calls;
    final empty = HomeSnapshotSection('Empty', const []);

    // Sections with no titles alone: nothing written, with no worker call,
    // and the stored one stays.
    expect(await store.save(_home(_alpha, [empty, empty])), isFalse);
    expect(worker.calls, calls, reason: 'there was nothing to encode');
    expect(await store.read(_alpha), _fixture());

    // Among others, they are left out of the body.
    final sections = _fixture().sections;
    expect(
      await store.save(
        _home(_beta, [empty, sections.first, empty, sections.last]),
      ),
      isTrue,
    );
    expect((await store.read(_beta))!.sections, sections);
    expect(
      await store.storedBytes(_beta),
      encodeHomeSnapshotBody(sections).length,
    );

    // Before a section past the bound, the big one alone decides: nothing
    // written, and the provider's old row deleted.
    final huge = _randomSections(
      Random(1),
      count: 1,
      titles: 40,
      length: 8000,
    ).single;
    expect(await store.save(_home(_alpha, [empty, huge])), isFalse);
    expect(await store.read(_alpha), isNull);
    expect(await store.storedBytes(_alpha), isNull);
  });

  test('four providers at most: a fifth save drops the oldest, ties by '
      'id', () async {
    expect(kHomeSnapshotMax, 4);
    // beta and alpha share the oldest time, beta saved first: neither the
    // order of the saves nor that of the rows decides between them.
    for (final (id, at) in [
      (_beta, 1),
      (_alpha, 1),
      (_gamma, 2),
      (_delta, 3),
    ]) {
      expect(await store.save(_fixture(providerId: id, savedAtMs: at)), isTrue);
    }
    expect(await ids(), [_alpha, _beta, _delta, _gamma]);

    // A fifth: of the two oldest, the smaller id stays.
    expect(
      await store.save(_fixture(providerId: _epsilon, savedAtMs: 4)),
      isTrue,
    );
    expect(await ids(), [_alpha, _delta, _epsilon, _gamma]);
    expect(await store.read(_beta), isNull);

    // A sixth: alpha is the oldest now.
    expect(await store.save(_fixture(providerId: _zeta, savedAtMs: 5)), isTrue);
    expect(await ids(), [_delta, _epsilon, _gamma, _zeta]);

    // Saving one of the four again drops none.
    expect(
      await store.save(_fixture(providerId: _delta, savedAtMs: 6)),
      isTrue,
    );
    expect(await ids(), [_delta, _epsilon, _gamma, _zeta]);
    expect(
      await store.read(_epsilon),
      _fixture(providerId: _epsilon, savedAtMs: 4),
    );
  });

  test('a save stamped before the four kept stays, and the oldest of the '
      'others goes', () async {
    for (final (id, at) in [
      (_alpha, 10),
      (_beta, 20),
      (_gamma, 30),
      (_delta, 40),
    ]) {
      expect(await store.save(_fixture(providerId: id, savedAtMs: at)), isTrue);
    }

    // A clock that runs behind stamps the fifth before them all.
    expect(
      await store.save(_fixture(providerId: _epsilon, savedAtMs: 5)),
      isTrue,
    );

    expect(await ids(), [_beta, _delta, _epsilon, _gamma]);
    expect(
      await store.read(_epsilon),
      _fixture(providerId: _epsilon, savedAtMs: 5),
    );
  });

  test('saving a provider again replaces its snapshot', () async {
    expect(await store.save(_fixture()), isTrue);
    expect(await store.save(_fixture(providerId: _beta)), isTrue);

    expect(await store.save(_other()), isTrue);

    final back = await store.read(_alpha);
    expect(back, _other());
    expect(_fieldsOf(back!.sections), _fieldsOf(_other().sections));
    expect(await ids(), [_alpha, _beta]);
    expect(
      await store.storedBytes(_alpha),
      encodeHomeSnapshotBody(_other().sections).length,
    );
    expect(await store.read(_beta), _fixture(providerId: _beta));
  });

  test('a snapshot of another version, or one that won\'t decode, reads as '
      'none and is deleted', () async {
    expect(await store.save(_fixture(providerId: _beta)), isTrue);
    final calls = worker.calls;

    // A later build's row: its body would decode, but its version is not
    // this build's.
    const later = 'skystream:dev.skystream.home.later';
    await put(
      later,
      version: 2,
      body: encodeHomeSnapshotBody(_fixture().sections),
    );
    // A damaged file's rows: no gzip at all, gzip of no UTF-8, of text that
    // is no JSON, and of JSON of another shape.
    final damaged = <String, List<int>>{
      'skystream:dev.skystream.home.bytes': [1, 2, 3],
      'skystream:dev.skystream.home.utf8': gzip.encode([0xff, 0xfe, 0xfd]),
      'skystream:dev.skystream.home.text': gzip.encode(utf8.encode('{"s": [')),
      'skystream:dev.skystream.home.list': _gzipJson([1, 2]),
      'skystream:dev.skystream.home.shape': _gzipJson({'x': <Object?>[]}),
    };
    for (final MapEntry(key: id, value: body) in damaged.entries) {
      await put(id, body: body);
    }

    expect(await store.read(later), isNull);
    expect(await rowOf(later), isNull, reason: 'deleted');
    expect(worker.calls, calls, reason: 'another version is not decoded');
    for (final id in damaged.keys) {
      expect(await store.read(id), isNull, reason: id);
      expect(await rowOf(id), isNull, reason: '$id: deleted');
    }
    expect(worker.calls, calls + damaged.length);
    expect(await ids(), [_beta]);
    expect(await store.read(_beta), _fixture(providerId: _beta));
  });

  test('on reading, a section with no key or no title left, or a title with '
      'no address or no name, is left out', () async {
    await put(
      _alpha,
      body: _gzipJson({
        's': [
          {
            'k': 'Kept',
            'i': [
              {
                'a': 'https://p.home.test/1',
                't': 'One',
                'p': 'https://img.home.test/1.jpg',
                'y': 2001,
                'r': 7,
              },
              {'a': 5, 't': 'An address that is no text'},
              {'t': 'No address'},
              {'a': 'https://p.home.test/3', 'name': 'No title'},
              'no title at all',
              // Every other field of the wrong type reads as none.
              {
                'a': 'https://p.home.test/4',
                't': 'Four',
                'p': 4,
                'b': true,
                'l': <Object?>[],
                'c': 1,
                'y': '2004',
                'r': '8',
              },
            ],
          },
          {
            'i': [
              {'a': 'https://p.home.test/x', 't': 'No key'},
            ],
          },
          {'k': 7, 'i': <Object?>[]},
          'no section at all',
          {'k': 'No titles'},
          {
            'k': 'No title left',
            'i': [
              {'t': 'No address'},
              5,
            ],
          },
        ],
      }),
    );

    final back = await store.read(_alpha);

    expect(back!.sections, [
      HomeSnapshotSection('Kept', const [
        HomeSnapshotItem(
          address: 'https://p.home.test/1',
          title: 'One',
          posterUrl: 'https://img.home.test/1.jpg',
          year: 2001,
          score: 7.0,
        ),
        HomeSnapshotItem(address: 'https://p.home.test/4', title: 'Four'),
      ]),
    ]);
    expect(back.sections.first.items.first.score, isA<double>());
    expect(await rowOf(_alpha), isNotNull, reason: 'it decoded, so it stays');
  });

  test('a body that holds no section with a title reads as none and is '
      'deleted', () async {
    expect(await store.save(_fixture(providerId: _beta)), isTrue);
    final calls = worker.calls;
    // A body of no section, and one whose sections all go on reading.
    final empty = <String, Object?>{
      'skystream:dev.skystream.home.none': {'s': <Object?>[]},
      'skystream:dev.skystream.home.junk': {
        's': [
          {
            'i': [
              {'a': 'https://p.home.test/x', 't': 'No key'},
            ],
          },
          {'k': 7, 'i': <Object?>[]},
          'no section at all',
          {'k': 'No titles'},
          {
            'k': 'No title left',
            'i': [
              {'t': 'No address'},
              5,
            ],
          },
        ],
      },
    };
    for (final MapEntry(key: id, value: json) in empty.entries) {
      await put(id, body: _gzipJson(json));
    }

    for (final id in empty.keys) {
      expect(await store.read(id), isNull, reason: id);
      expect(await rowOf(id), isNull, reason: '$id: deleted');
    }
    expect(worker.calls, calls + empty.length, reason: 'one decode each');
    expect(await ids(), [_beta]);
    expect(await store.read(_beta), _fixture(providerId: _beta));
  });

  test('a score JSON cannot hold is left out, and its title kept', () async {
    final odd = HomeSnapshot(
      providerId: _alpha,
      plugin: _alpha,
      savedAtMs: _savedAt,
      sections: [
        HomeSnapshotSection('Odd', const [
          HomeSnapshotItem(
            address: 'https://p.home.test/nan',
            title: 'NaN',
            score: double.nan,
          ),
          HomeSnapshotItem(
            address: 'https://p.home.test/infinity',
            title: 'Infinity',
            score: double.infinity,
          ),
          HomeSnapshotItem(
            address: 'https://p.home.test/minus',
            title: 'Minus infinity',
            score: double.negativeInfinity,
          ),
          HomeSnapshotItem(
            address: 'https://p.home.test/fine',
            title: 'Fine',
            score: 7.5,
          ),
        ]),
      ],
    );

    expect(await store.save(odd), isTrue);

    final back = await store.read(_alpha);
    expect(
      [for (final t in back!.sections.single.items) (t.title, t.score)],
      [
        ('NaN', null),
        ('Infinity', null),
        ('Minus infinity', null),
        ('Fine', 7.5),
      ],
    );
  });

  test('delete and retainPlugins remove a provider\'s snapshot, and every '
      'snapshot of a plugin no longer kept', () async {
    // A sub-provider of alpha's plugin, and a CloudStream provider.
    const kids = 'skystream:dev.skystream.home.alpha::kids';
    const cloud = 'cs3:home-repo/HomePlugin/Home Main';
    expect(await store.save(_fixture()), isTrue);
    expect(
      await store.save(_fixture(providerId: kids, plugin: _alpha)),
      isTrue,
    );
    expect(
      await store.save(
        _fixture(providerId: cloud, plugin: 'cloudstream:home-repo/HomePlugin'),
      ),
      isTrue,
    );
    expect(await store.save(_fixture(providerId: _beta)), isTrue);
    expect(await ids(), [cloud, _alpha, kids, _beta]);

    await store.delete(_beta);
    expect(await store.read(_beta), isNull);
    expect(await ids(), [cloud, _alpha, kids]);
    // A provider with none: nothing changes.
    await store.delete(_gamma);
    expect(await ids(), [cloud, _alpha, kids]);

    // CloudStream's plugin went; alpha's stays, with both its providers.
    await store.retainPlugins({_alpha, 'skystream:dev.skystream.home.other'});
    expect(await ids(), [_alpha, kids]);
    expect(await store.read(kids), _fixture(providerId: kids, plugin: _alpha));

    // No plugin kept: none stays.
    await store.retainPlugins(const {});
    expect(await ids(), isEmpty);
  });

  test('totalBytes is every body together, and clear deletes them all in its '
      'turn: a save asked for after it stays', () async {
    expect(await store.totalBytes(), 0);
    await store.clear();
    expect(await store.save(_fixture()), isTrue);
    expect(await store.save(_fixture(providerId: _beta)), isTrue);
    expect(
      await store.totalBytes(),
      (await store.storedBytes(_alpha))! + (await store.storedBytes(_beta))!,
    );

    final save = store.save(_fixture());
    final clear = store.clear();
    final later = store.save(_fixture(providerId: _gamma));
    await Future.wait([save, clear, later]);
    expect(await ids(), [_gamma]);
    expect(await store.totalBytes(), await store.storedBytes(_gamma));
  });

  test('saves run one at a time, in the order called', () async {
    // The first save's trip to the worker is held. A store that ran its
    // writes as they came would make the second's trip, and write it,
    // meanwhile, and the first would then land over it.
    worker.hold();
    final first = store.save(_fixture());
    final second = store.save(_other());
    await pumpEventQueue();
    expect(worker.calls, 1, reason: 'the second save waits for the first');
    worker.release();
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(await store.read(_alpha), _other());

    // A delete called after a save lands after it, and so does a
    // retainPlugins.
    worker.hold();
    final saved = store.save(_fixture());
    final deleted = store.delete(_alpha);
    await pumpEventQueue();
    worker.release();
    expect(await saved, isTrue);
    await deleted;
    expect(await store.read(_alpha), isNull);

    worker.hold();
    final savedAgain = store.save(_fixture());
    final retained = store.retainPlugins(const {});
    await pumpEventQueue();
    worker.release();
    expect(await savedAgain, isTrue);
    await retained;
    expect(await ids(), isEmpty);
  });

  test('a snapshot saved while a damaged one is read stays', () async {
    await put(_alpha, body: [1, 2, 3]);

    // The read has its row, and its decode is held while a save lands.
    worker.hold();
    final reading = store.read(_alpha);
    await worker.waiting;
    expect(await store.save(_fixture()), isTrue);
    worker.release();

    expect(await reading, isNull, reason: 'the row it read did not decode');
    expect(await store.read(_alpha), _fixture(), reason: 'the new one stays');
  });

  test('toString names the provider and counts, and an item its title and '
      "its address's host", () {
    final fixture = _fixture();
    expect(
      '$fixture',
      'HomeSnapshot(skystream:dev.skystream.home.alpha, 2 sections, '
          '5 titles)',
    );
    expect(
      '${fixture.sections.first}',
      'HomeSnapshotSection(Popular, 3 titles)',
    );
    final unicode = fixture.sections.first.items[1];
    expect('$unicode', 'HomeSnapshotItem(Ünïcode ✓, p.home.test)');
    for (final text in ['$fixture', ...fixture.sections.map((s) => '$s')]) {
      expect(text, isNot(contains('img.home.test')), reason: text);
    }
    for (final item in fixture.sections.expand((s) => s.items)) {
      expect('$item', isNot(contains(item.address)), reason: '$item');
      expect('$item', isNot(contains('/title/')), reason: '$item');
      expect('$item', isNot(contains('img.home.test')), reason: '$item');
    }

    // An address that names no host shows none, and an address in a title is
    // cut to its host.
    expect(
      '${const HomeSnapshotItem(address: 'title/12?k=v', title: 'Relative')}',
      'HomeSnapshotItem(Relative)',
    );
    expect(
      '${const HomeSnapshotItem(address: 'https://p.home.test/t/1', title: 'See https://q.home.test/a/b?c=d')}',
      'HomeSnapshotItem(See https://q.home.test/…, p.home.test)',
    );

    // So is an address in a section's key, and in a provider's id.
    expect(
      '${HomeSnapshotSection('See https://q.home.test/a/b?c=d', const [])}',
      'HomeSnapshotSection(See https://q.home.test/…, 0 titles)',
    );
    expect(
      '${_home('See https://q.home.test/a/b?c=d', const [])}',
      'HomeSnapshot(See https://q.home.test/…, 0 sections, 0 titles)',
    );
  });

  group("a section's shape", () {
    HomeSnapshotSection of(String key, {bool? wide, bool judgeAgain = false}) =>
        HomeSnapshotSection(
          key,
          [
            HomeSnapshotItem(
              address: 'https://p.home.test/$key',
              title: key,
              posterUrl: 'https://img.home.test/$key.jpg',
            ),
          ],
          wide: wide,
          judgeAgain: judgeAgain,
        );

    /// Each section's `w` in the body stored for [_alpha], null for none.
    Future<List<Object?>> stored() async {
      final body = (await rowOf(_alpha))!['body']! as Uint8List;
      final json =
          jsonDecode(utf8.decode(gzip.decode(body))) as Map<String, Object?>;
      return [
        for (final section in json['s']! as List<Object?>)
          (section! as Map<String, Object?>)['w'],
      ];
    }

    test(
      'reads back as it was saved, and one that nobody knew takes no room',
      () async {
        final sections = [
          of('Unknown'),
          of('Posters', wide: false),
          of('Wide', wide: true),
          of('Posters once', wide: false, judgeAgain: true),
          of('Wide once', wide: true, judgeAgain: true),
        ];
        await store.save(
          HomeSnapshot(
            providerId: _alpha,
            plugin: _alpha,
            savedAtMs: _savedAt,
            sections: sections,
          ),
        );

        expect((await store.read(_alpha))!.sections, sections);
        expect(await stored(), [null, 0, 1, 2, 3]);
      },
    );

    test(
      'is none in a body from before it was kept, and where it is no shape',
      () async {
        const odd = [null, 4, -1, 1.0, true, 'wide', <Object?>[]];
        await put(
          _alpha,
          body: _gzipJson({
            's': [
              for (final (index, shape) in odd.indexed)
                {
                  'k': 'Row $index',
                  'i': [
                    {'a': 'https://p.home.test/$index', 't': 'One'},
                  ],
                  'w': ?shape,
                },
            ],
          }),
        );

        final back = (await store.read(_alpha))!.sections;

        expect(back, hasLength(odd.length), reason: 'every row stays');
        expect({for (final section in back) section.wide}, {null});
        expect({for (final section in back) section.judgeAgain}, {false});
      },
    );

    test('counts in its equality', () {
      final all = [
        of('Row'),
        of('Row', wide: false),
        of('Row', wide: true),
        of('Row', wide: false, judgeAgain: true),
        of('Row', wide: true, judgeAgain: true),
      ];
      expect(all.toSet(), hasLength(all.length));
      expect(of('Row', wide: true), of('Row', wide: true));
    });
  });

  test('the values are equal by every field, and cannot be changed', () {
    HomeSnapshotItem item({
      String address = 'https://p.home.test/1',
      String title = 'One',
      String? posterUrl = 'https://img.home.test/p.jpg',
      String? backdropUrl = 'https://img.home.test/b.jpg',
      String? logoUrl = 'https://img.home.test/l.png',
      String? type = 'movie',
      int? year = 2001,
      double? score = 7.5,
    }) => HomeSnapshotItem(
      address: address,
      title: title,
      posterUrl: posterUrl,
      backdropUrl: backdropUrl,
      logoUrl: logoUrl,
      type: type,
      year: year,
      score: score,
    );
    final base = item();
    expect(item(), base);
    expect(item().hashCode, base.hashCode);
    final items = <String, HomeSnapshotItem>{
      'address': item(address: 'https://p.home.test/2'),
      'title': item(title: 'Two'),
      'poster': item(posterUrl: 'https://img.home.test/q.jpg'),
      'no poster': item(posterUrl: null),
      'backdrop': item(backdropUrl: 'https://img.home.test/c.jpg'),
      'no backdrop': item(backdropUrl: null),
      'logo': item(logoUrl: 'https://img.home.test/m.png'),
      'no logo': item(logoUrl: null),
      'type': item(type: 'series'),
      'no type': item(type: null),
      'year': item(year: 2002),
      'no year': item(year: null),
      'score': item(score: 7.6),
      'no score': item(score: null),
    };
    for (final MapEntry(key: field, value: other) in items.entries) {
      expect(other, isNot(base), reason: field);
    }

    final section = HomeSnapshotSection('Popular', [base, item(title: 'Two')]);
    expect(
      HomeSnapshotSection('Popular', [item(), item(title: 'Two')]),
      section,
    );
    expect(
      HomeSnapshotSection('Popular', [item(), item(title: 'Two')]).hashCode,
      section.hashCode,
    );
    final sections = <String, HomeSnapshotSection>{
      'key': HomeSnapshotSection('New', [base, item(title: 'Two')]),
      'order': HomeSnapshotSection('Popular', [item(title: 'Two'), base]),
      'a title': HomeSnapshotSection('Popular', [base, item(title: 'Three')]),
      'a title more': HomeSnapshotSection('Popular', [
        base,
        item(title: 'Two'),
        item(title: 'Three'),
      ]),
    };
    for (final MapEntry(key: field, value: other) in sections.entries) {
      expect(other, isNot(section), reason: field);
    }

    HomeSnapshot snapshot({
      String providerId = _alpha,
      String plugin = _alpha,
      int savedAtMs = _savedAt,
      List<HomeSnapshotSection>? of,
    }) => HomeSnapshot(
      providerId: providerId,
      plugin: plugin,
      savedAtMs: savedAtMs,
      sections: of ?? [section],
    );
    expect(snapshot(), snapshot());
    expect(snapshot().hashCode, snapshot().hashCode);
    final snapshots = <String, HomeSnapshot>{
      'provider': snapshot(providerId: _beta),
      'plugin': snapshot(plugin: _beta),
      'time': snapshot(savedAtMs: _savedAt + 1),
      'sections': snapshot(of: [section, section]),
      'no sections': snapshot(of: const []),
    };
    for (final MapEntry(key: field, value: other) in snapshots.entries) {
      expect(other, isNot(snapshot()), reason: field);
    }

    // Each keeps a copy of the list it was given, which cannot be changed.
    final given = [base];
    final copied = HomeSnapshotSection('Popular', given);
    given.add(item(title: 'Two'));
    expect(copied.items, [base]);
    expect(() => copied.items.add(base), throwsUnsupportedError);
    final givenSections = [section];
    final kept = snapshot(of: givenSections);
    givenSections.clear();
    expect(kept.sections, [section]);
    expect(() => kept.sections.add(section), throwsUnsupportedError);
  });

  test('a NaN-scored title equals a title with no score', () async {
    HomeSnapshotItem scored(double? score) => HomeSnapshotItem(
      address: 'https://p.home.test/1',
      title: 'One',
      score: score,
    );
    bool equal(Object a, Object b) => a == b;

    // A score JSON cannot hold reads as none, as the body leaves it out.
    final nan = scored(double.nan);
    expect(nan.score, isNull);
    expect(equal(nan, nan), isTrue);
    expect(nan, scored(null));
    expect(nan.hashCode, scored(null).hashCode);
    for (final score in [double.infinity, double.negativeInfinity]) {
      expect(scored(score).score, isNull, reason: '$score');
      expect(scored(score), nan, reason: '$score');
      expect(scored(score).hashCode, nan.hashCode, reason: '$score');
    }
    // An item built const reads it so too.
    expect(
      const HomeSnapshotItem(
        address: 'https://p.home.test/1',
        title: 'One',
        score: double.nan,
      ),
      scored(null),
    );
    // A score is still another.
    expect(scored(7.5).score, 7.5);
    expect(nan, isNot(scored(7.5)));

    // A section that holds one equals its copy, and a snapshot of it reads
    // back equal to the one saved.
    final section = HomeSnapshotSection('Popular', [nan]);
    expect(equal(section, section), isTrue);
    expect(HomeSnapshotSection('Popular', [scored(double.nan)]), section);
    final saved = _home(_alpha, [section]);
    expect(await store.save(saved), isTrue);
    expect(await store.read(_alpha), saved);
  });
}
