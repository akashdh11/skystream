// Trakt's playback list, read forgivingly (plan 3H, Ruling 3H-2; Review Focus
// 1): an answer that is no list is unreadable; an entry with no int id, no
// type the client knows, no time that parses or no title is skipped, and the
// rest kept; a progress held to 0 to 100, an id out of its range or form read
// as none, an episode read by its series, a title cut on a code-point
// boundary, at most 1,000 entries read, a pause held in UTC, one with no
// zone read as UTC whatever the device's zone, and an item equal by every
// field.
//
// Each answer is one the stand-in's `failNext(200, body:)` scripts (Task
// 3H-1), through the app's HTTP client (`metadataDio`) with sky_net's own
// adapter. Every title and id in them is made up. JSON carries no NaN, so one
// case reads a NaN its own transformer puts in the decoded answer.
import 'dart:convert' show jsonEncode, utf8;
import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart'
    show
        TrackerUnreadable,
        TraktClient,
        TraktEndpoints,
        TraktPlaybackItem,
        TraktPlaybackKind,
        kTraktPlaybackMaxEntries,
        kTraktTitleMaxUnits;
import 'package:sky_test/sky_test.dart' show TraktStandIn, TraktStandInEntry;

import '../metadata/support/metadata_rig.dart';

/// A made-up client id and token. No real one reaches a test.
const String _clientId = 'fake-3h2-trakt-client-0219';
const String _token = 'fake-3h2-trakt-token-0219';

/// What no log line may hold (Ruling 3H-9), by what each is.
const Map<String, String> _needles = {
  'the client id': _clientId,
  'the token': _token,
  'a bearer': 'Bearer ',
  "the list's path": '/sync/playback',
};

/// [log]'s lines are [lines], each a warning, once each line is checked to
/// hold no needle (Ruling 3H-25, I1): each check a truth value, so a line
/// that holds one fails the case without the matcher below printing it.
void _expectLog(RecordingLog log, List<String> lines) {
  for (final line in log.lines) {
    _needles.forEach((what, needle) {
      expect(line.contains(needle), isFalse, reason: 'a log line holds $what');
    });
  }
  expect(log.entries, [for (final line in lines) (LogLevel.warning, line)]);
}

/// Trakt's stand-in on the loopback, started with the made-up client id and
/// token, and a client over the app's HTTP client with sky_net's own adapter
/// and a log that keeps its lines.
final class _Rig {
  _Rig._(this.standIn);

  /// Starts a rig, closed when the case ends: the client first, then the
  /// stand-in.
  static Future<_Rig> start() async {
    final standIn = await TraktStandIn.start(
      clientId: _clientId,
      token: _token,
    );
    addTearDown(standIn.close);
    final rig = _Rig._(standIn);
    addTearDown(() => rig.dio.close(force: true));
    return rig;
  }

  final TraktStandIn standIn;
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio();
  late final TraktClient client = TraktClient(
    dio: () => dio,
    clientId: () => _clientId,
    endpoints: TraktEndpoints(api: '${standIn.api}'),
    log: log.call,
  );

  /// What the client reads of [answer], which the stand-in answers the list
  /// with, as a 200: JSON, or as it is written when it is a `String`, labelled
  /// [contentType] when one is given.
  Future<List<TraktPlaybackItem>> read(Object answer, {String? contentType}) {
    standIn.failNext(
      200,
      body: answer,
      headers: {'content-type': ?contentType},
    );
    return client.playback(token: _token);
  }
}

/// The process's time zone, set for a case through libc's `setenv` and
/// `tzset` (dart:ffi alone, no package added), and put back as it was when
/// the case ends: so a case reads times as a device in that zone would, on
/// any host, one in UTC among them. Dart reads the local zone from libc at
/// each conversion. POSIX only: Windows takes its zone from the system.
final class _ProcessZone {
  _ProcessZone._(DynamicLibrary libc)
    : _setenv = libc.lookupFunction<_SetenvNative, _SetenvDart>('setenv'),
      _unsetenv = libc.lookupFunction<_UnsetenvNative, _UnsetenvDart>(
        'unsetenv',
      ),
      _tzset = libc.lookupFunction<Void Function(), void Function()>('tzset'),
      _malloc = libc.lookupFunction<_MallocNative, _MallocDart>('malloc'),
      _free = libc.lookupFunction<_FreeNative, _FreeDart>('free');

  /// Whether this host's libc has `setenv` and reads `TZ`.
  static bool get supported => Platform.isMacOS || Platform.isLinux;

  /// The process's zone for the rest of the case, `TZ` as it was put back
  /// when the case ends.
  static _ProcessZone take() {
    final zone = _ProcessZone._(DynamicLibrary.process());
    final was = Platform.environment['TZ'];
    addTearDown(() => was == null ? zone._unset() : zone.set(was));
    return zone;
  }

  final _SetenvDart _setenv;
  final _UnsetenvDart _unsetenv;
  final void Function() _tzset;
  final _MallocDart _malloc;
  final _FreeDart _free;

  /// Sets `TZ` to [zone], a POSIX zone such as `IST-5:30`, and has libc read
  /// it.
  void set(String zone) {
    final name = _text('TZ');
    final value = _text(zone);
    try {
      if (_setenv(name, value, 1) != 0) throw StateError('setenv failed');
    } finally {
      _free(name);
      _free(value);
    }
    _tzset();
  }

  void _unset() {
    final name = _text('TZ');
    try {
      _unsetenv(name);
    } finally {
      _free(name);
    }
    _tzset();
  }

  /// [text] as a C string in memory of libc's, which the caller frees.
  Pointer<Uint8> _text(String text) {
    final bytes = utf8.encode(text);
    final memory = _malloc(bytes.length + 1);
    memory.asTypedList(bytes.length + 1)
      ..setAll(0, bytes)
      ..[bytes.length] = 0;
    return memory;
  }
}

typedef _SetenvNative = Int32 Function(Pointer<Uint8>, Pointer<Uint8>, Int32);
typedef _SetenvDart = int Function(Pointer<Uint8>, Pointer<Uint8>, int);
typedef _UnsetenvNative = Int32 Function(Pointer<Uint8>);
typedef _UnsetenvDart = int Function(Pointer<Uint8>);
typedef _MallocNative = Pointer<Uint8> Function(IntPtr);
typedef _MallocDart = Pointer<Uint8> Function(int);
typedef _FreeNative = Void Function(Pointer<Uint8>);
typedef _FreeDart = void Function(Pointer<Uint8>);

/// A film's entry as Trakt lists one, with every id Trakt gives.
Map<String, Object?> _film(int id, {String title = 'Stand-in Film'}) => {
  'id': id,
  'progress': 37.5,
  'paused_at': '2026-12-01T09:30:00.000Z',
  'type': 'movie',
  'movie': {
    'title': '$title $id',
    'year': 2024,
    'ids': {
      'trakt': 9000 + id,
      'slug': 'stand-in-film-$id',
      'imdb': 'tt900000001',
      'tmdb': 1,
    },
  },
};

/// What the client reads of [_film].
TraktPlaybackItem _filmItem(int id) => TraktPlaybackItem(
  playbackId: id,
  kind: TraktPlaybackKind.movie,
  title: 'Stand-in Film $id',
  tmdbId: 1,
  imdbId: 'tt900000001',
  progress: 37.5,
  pausedAt: DateTime.utc(2026, 12, 1, 9, 30),
);

/// An episode's entry as Trakt lists one: the episode, with its own title and
/// ids, beside its series.
Map<String, Object?> _episode(int id) => {
  'id': id,
  'progress': 62.5,
  'paused_at': '2026-12-01T08:15:00.000Z',
  'type': 'episode',
  'episode': {
    'season': 2,
    'number': 3,
    'title': 'Stand-in Episode 3',
    'ids': {'trakt': 5000 + id, 'tvdb': 6000 + id, 'imdb': 'tt919000401'},
  },
  'show': {
    'title': 'Stand-in Series 1001',
    'year': 2023,
    'ids': {
      'trakt': 7001,
      'slug': 'stand-in-series-1001',
      'imdb': 'tt910001001',
      'tmdb': 1001,
    },
  },
};

/// What the client reads of [_episode].
TraktPlaybackItem _episodeItem(int id) => TraktPlaybackItem(
  playbackId: id,
  kind: TraktPlaybackKind.episode,
  title: 'Stand-in Series 1001',
  tmdbId: 1001,
  imdbId: 'tt910001001',
  season: 2,
  episode: 3,
  episodeImdbId: 'tt919000401',
  progress: 62.5,
  pausedAt: DateTime.utc(2026, 12, 1, 8, 15),
);

/// [entry] without its [key].
Map<String, Object?> _without(Map<String, Object?> entry, String key) =>
    {...entry}..remove(key);

/// [entry] with its film's or series' object, under [object], given [fields]
/// in place of its own.
Map<String, Object?> _with(
  Map<String, Object?> entry,
  String object,
  Map<String, Object?> fields,
) => {...entry, object: fields};

/// The text a decoded answer holds where the case wants a NaN.
const String _nanMark = 'not-a-number-3h2';

/// sky_net's transformer, with each [_nanMark] of a decoded JSON answer read
/// as a NaN, which JSON can't carry: so the client's reader meets one.
final class _WithNaN extends Transformer {
  _WithNaN(this._inner);

  final Transformer _inner;

  @override
  Future<String> transformRequest(RequestOptions options) =>
      _inner.transformRequest(options);

  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody responseBody,
  ) async {
    final data = await _inner.transformResponse(options, responseBody);
    // The one call coalesced requests share asks for bytes, which each
    // request then decodes for itself through this.
    return options.responseType == ResponseType.json ? _nanFor(data) : data;
  }
}

Object? _nanFor(Object? value) => switch (value) {
  _nanMark => double.nan,
  final List<Object?> list => [for (final item in list) _nanFor(item)],
  final Map<String, Object?> map => {
    for (final MapEntry(:key, value: item) in map.entries) key: _nanFor(item),
  },
  _ => value,
};

void main() {
  setUp(holdToLoopback);

  test("an answer that is no list is TrackerUnreadable, logged with its parse "
      "error's type", () async {
    final rig = await _Rig.start();
    for (final (answer, type) in <(Object, String?)>[
      // An object, as an error body would be.
      ({'error': 'A made-up failure.'}, null),
      // A number, a string and null, as JSON.
      ('42', 'application/json'),
      ('"[]"', 'application/json'),
      ('null', 'application/json'),
      // An empty JSON answer, and one cut short.
      ('', 'application/json'),
      ('[{"id": 101, "type": "mov', 'application/json'),
    ]) {
      expect(
        await failureOf(rig.read(answer, contentType: type)),
        isA<TrackerUnreadable>(),
      );
    }
    _expectLog(rig.log, [
      for (var n = 0; n < 6; n++)
        'trakt: playback failed (unreadable: FormatException)',
    ]);
  });

  test(
    'an entry with no int id, a type other than movie or episode, no '
    'paused_at that parses or a blank title is skipped; the rest are kept',
    () async {
      final rig = await _Rig.start();
      final items = await rig.read([
        _film(101),
        // No int id of 1 or more.
        _without(_film(102), 'id'),
        {..._film(103), 'id': '103'},
        {..._film(104), 'id': 104.5},
        {..._film(105), 'id': 0},
        {..._film(106), 'id': -106},
        {..._film(107), 'id': null},
        // No type the client knows.
        {..._film(108), 'type': 'show'},
        {..._film(109), 'type': 'Movie'},
        _without(_film(110), 'type'),
        {..._episode(111), 'type': 'season'},
        // No time that parses.
        _without(_film(112), 'paused_at'),
        {..._film(113), 'paused_at': 'last Tuesday'},
        {..._film(114), 'paused_at': 1764581400},
        {..._film(115), 'paused_at': ''},
        // No title: blank, absent, no text, or no film or series to have it.
        _with(_film(117), 'movie', {'title': '   ', 'year': 2024}),
        _with(_film(118), 'movie', {'year': 2024}),
        _with(_film(119), 'movie', {'title': 42}),
        _without(_film(120), 'movie'),
        {..._film(121), 'movie': 'Stand-in Film 121'},
        // A film that carries a series' object alone (Ruling 3H-25, M3): a
        // film's title and ids are its movie's, never read from a show, so a
        // series' TMDB id never passes as a film's.
        {
          ..._without(_film(116), 'movie'),
          'show': {
            'title': 'Stand-in Series 1001',
            'year': 2023,
            'ids': {'imdb': 'tt910001001', 'tmdb': 1001},
          },
        },
        _with(_episode(122), 'show', {'title': '\t\n'}),
        _without(_episode(123), 'show'),
        _episode(124),
        // No entry at all.
        'Stand-in Film 125',
        125,
        null,
        [_film(126)],
        _film(127),
      ]);

      expect(items, [_filmItem(101), _episodeItem(124), _filmItem(127)]);
      // A list read is no failure.
      _expectLog(rig.log, const []);
    },
  );

  test('progress is held to 0 to 100, and a string or NaN reads 0', () async {
    final rig = await _Rig.start();
    rig.dio.transformer = _WithNaN(rig.dio.transformer);
    final progresses = <Object?>[
      37.5,
      0,
      100,
      42,
      99.9,
      0.3,
      250,
      -12.5,
      '50',
      true,
      null,
      _nanMark,
      'infinity',
      '-infinity',
    ];
    // JSON writes no infinity: 1e999 reads as one.
    final answer = jsonEncode([
      for (final (n, progress) in progresses.indexed)
        {..._film(201 + n), 'progress': progress},
      _without(_film(299), 'progress'),
    ]).replaceAll('"infinity"', '1e999').replaceAll('"-infinity"', '-1e999');
    final items = await rig.read(answer, contentType: 'application/json');

    expect(
      [for (final item in items) item.progress],
      [37.5, 0, 100, 42, 99.9, 0.3, 100, 0, 0, 0, 0, 0, 0, 0, 0],
    );
    expect(items.every((item) => item.progress.isFinite), isTrue);
    _expectLog(rig.log, const []);
  });

  test('a TMDB id outside 1 to 999,999,999, a string, or an IMDb id that '
      "isn't tt and digits reads as none", () async {
    final rig = await _Rig.start();
    Map<String, Object?> film(int id, Object? ids) =>
        _with(_film(id), 'movie', {'title': 'Stand-in Film $id', 'ids': ids});
    Map<String, Object?> episode(int id, Object? show, Object? own) => {
      ..._episode(id),
      'show': {'title': 'Stand-in Series 1001', 'ids': show},
      'episode': {'season': 2, 'number': 3, 'ids': own},
    };
    final items = await rig.read([
      film(301, {'tmdb': 1, 'imdb': 'tt900000001'}),
      film(302, {'tmdb': 999999999, 'imdb': 'tt1'}),
      film(303, {'tmdb': 0, 'imdb': 'nm0000001'}),
      film(304, {'tmdb': 1000000000, 'imdb': 'tt'}),
      film(305, {'tmdb': -4, 'imdb': 'tt12x'}),
      film(306, {'tmdb': '42', 'imdb': 'TT0000042'}),
      film(307, {'tmdb': 42.0, 'imdb': ' tt0000042'}),
      film(308, {'tmdb': null, 'imdb': 900000001}),
      film(309, {'imdb': 'tt0000042\n'}),
      film(310, 'no ids'),
      _with(_film(311), 'movie', {'title': 'Stand-in Film 311'}),
      episode(
        312,
        {'tmdb': 1001, 'imdb': 'tt910001001'},
        {'imdb': 'tt919000312'},
      ),
      episode(313, {'tmdb': 0, 'imdb': 'tt91x'}, {'imdb': 'nm1'}),
      episode(314, {'tmdb': '1001'}, ['tt919000314']),
    ]);

    // Every entry kept: an id read as none takes nothing else with it.
    expect(
      [
        for (final item in items)
          (item.playbackId, item.tmdbId, item.imdbId, item.episodeImdbId),
      ],
      [
        (301, 1, 'tt900000001', null),
        (302, 999999999, 'tt1', null),
        (303, null, null, null),
        (304, null, null, null),
        (305, null, null, null),
        (306, null, null, null),
        (307, null, null, null),
        (308, null, null, null),
        (309, null, null, null),
        (310, null, null, null),
        (311, null, null, null),
        (312, 1001, 'tt910001001', 'tt919000312'),
        (313, null, null, null),
        (314, null, null, null),
      ],
    );
    // A film's text names its kind, its TMDB id and its progress alone.
    expect('${items[0]}', 'TraktPlaybackItem(movie, tmdb 1, 37.5%)');
    expect('${items[2]}', 'TraktPlaybackItem(movie, tmdb none, 37.5%)');
    _expectLog(rig.log, const []);
  });

  test("an episode keeps its show's title and ids, its season and number, and "
      'its own IMDb id apart', () async {
    final rig = await _Rig.start();
    Map<String, Object?> episode(int id, Map<String, Object?> fields) => {
      ..._episode(id),
      'episode': fields,
    };
    Map<String, Object?> show(int id, Object? ids) => {
      ..._episode(id),
      'show': {'title': 'Stand-in Series 1001', 'ids': ids},
    };
    final items = await rig.read([
      // Its own title and TMDB id are the episode's, never the item's.
      {
        ..._episode(401),
        'episode': {
          'season': 2,
          'number': 3,
          'title': 'Stand-in Episode 3',
          'ids': {'trakt': 5401, 'imdb': 'tt919000401', 'tmdb': 777},
        },
      },
      // The specials are season 0. A season or number that is no int of 0
      // or more is none, the entry kept.
      episode(402, {'season': 0, 'number': 1}),
      episode(403, {'season': -1, 'number': '4'}),
      episode(404, {'season': 1.5, 'number': -2}),
      _without(_episode(405), 'episode'),
      // A series with its IMDb id alone; one with no ids, its episode with
      // its own.
      show(406, {'imdb': 'tt910001006'}),
      {
        ...show(407, const <String, Object?>{}),
        'episode': {
          'season': 1,
          'number': 1,
          'ids': {'imdb': 'tt919000407'},
        },
      },
    ]);

    expect(items.first, _episodeItem(401));
    expect(
      [
        for (final item in items.skip(1))
          (
            item.playbackId,
            item.kind,
            item.title,
            item.tmdbId,
            item.imdbId,
            item.season,
            item.episode,
            item.episodeImdbId,
          ),
      ],
      [
        (
          402,
          TraktPlaybackKind.episode,
          'Stand-in Series 1001',
          1001,
          'tt910001001',
          0,
          1,
          null,
        ),
        (
          403,
          TraktPlaybackKind.episode,
          'Stand-in Series 1001',
          1001,
          'tt910001001',
          null,
          null,
          null,
        ),
        (
          404,
          TraktPlaybackKind.episode,
          'Stand-in Series 1001',
          1001,
          'tt910001001',
          null,
          null,
          null,
        ),
        (
          405,
          TraktPlaybackKind.episode,
          'Stand-in Series 1001',
          1001,
          'tt910001001',
          null,
          null,
          null,
        ),
        (
          406,
          TraktPlaybackKind.episode,
          'Stand-in Series 1001',
          null,
          'tt910001006',
          2,
          3,
          'tt919000401',
        ),
        (
          407,
          TraktPlaybackKind.episode,
          'Stand-in Series 1001',
          null,
          null,
          1,
          1,
          'tt919000407',
        ),
      ],
    );

    // Its text names its kind, its series' TMDB id, its S E and its
    // progress: never its title or its playback id.
    expect('${items.first}'.contains('Stand-in'), isFalse);
    expect('${items.first}'.contains('401'), isFalse);
    expect(
      '${items.first}',
      'TraktPlaybackItem(episode, tmdb 1001, S2 E3, '
          '62.5%)',
    );
    expect(
      '${items[4]}',
      'TraktPlaybackItem(episode, tmdb 1001, S? E?, '
          '62.5%)',
    );
    _expectLog(rig.log, const []);
  });

  test(
    'a title of 2,000 units is cut to 512 on a code-point boundary',
    () async {
      final rig = await _Rig.start();
      // 2,000 units each: the 512th unit plain; the first half of a pair; the
      // second half of one.
      final plain = 'x' * 2000;
      final halved = '${'a' * 511}${'😀' * 744}b';
      final whole = '${'a' * 510}${'😀' * 745}';
      expect([plain, halved, whole].map((title) => title.length), [
        2000,
        2000,
        2000,
      ]);
      Map<String, Object?> film(int id, String title) =>
          _with(_film(id), 'movie', {'title': title});
      final items = await rig.read([
        film(501, plain),
        film(502, halved),
        film(503, whole),
        film(504, 'e' * 512),
        film(505, 'o' * 513),
        _with(_episode(506), 'show', {'title': plain}),
      ]);

      final titles = [for (final item in items) item.title];
      expect(titles, [
        'x' * 512,
        'a' * 511,
        '${'a' * 510}😀',
        'e' * 512,
        'o' * 512,
        'x' * 512,
      ]);
      for (final title in titles) {
        expect(title.length, lessThanOrEqualTo(kTraktTitleMaxUnits));
        final last = title.codeUnitAt(title.length - 1);
        expect(
          last & 0xFC00,
          isNot(0xD800),
          reason: 'no half of a pair ends it',
        );
      }
      expect(kTraktTitleMaxUnits, 512);
    },
  );

  test('at most 1,000 entries are read', () async {
    final rig = await _Rig.start();
    expect(kTraktPlaybackMaxEntries, 1000);

    // 1,200 entries: the first 1,000 are read.
    final first = await rig.read([
      for (var id = 1; id <= 1200; id++) _film(id),
    ]);
    expect(first, hasLength(1000));
    expect(
      [for (final item in first) item.playbackId],
      [for (var id = 1; id <= 1000; id++) id],
    );

    // The first 1,000 entries, not the first 1,000 kept: with the first
    // skipped, the 1,001st is never read.
    final second = await rig.read([
      {..._film(1), 'id': 'none'},
      for (var id = 2; id <= 1001; id++) _film(id),
    ]);
    expect(second, hasLength(999));
    expect(second.first.playbackId, 2);
    expect(second.last.playbackId, 1000);
    _expectLog(rig.log, const []);
  });

  test('paused_at is held in UTC', () async {
    final rig = await _Rig.start();
    final at = DateTime.utc(2026, 11, 30, 21, 15);
    // A local time the stand-in's own entry writes as UTC: [at] on the
    // device's clock, so what it is read as is [at], an instant built in UTC,
    // whatever the host's zone (Task 3H-3a's review, M4; Ruling 3H-26).
    final local = at.toLocal();
    final items = await rig.read([
      {..._film(601), 'paused_at': '2026-11-30T21:15:00.000Z'},
      {..._film(602), 'paused_at': '2026-11-30T21:15:00Z'},
      {..._film(603), 'paused_at': '2026-12-01T02:45:00+05:30'},
      {..._film(604), 'paused_at': '2026-11-30T16:15:00.000-05:00'},
      TraktStandInEntry.movie(
        id: 605,
        title: 'Stand-in Film 605',
        progress: 50,
        pausedAt: local,
      ).toJson(),
      // A time with no zone, which Trakt doesn't send, is read as UTC,
      // Trakt's zone, never the device's (Ruling 3H-25, M4): with or without
      // its seconds; a time a United States clock skips, which Dart's local
      // reading would move an hour on a device there; and a date alone, as
      // that day's start.
      {..._film(606), 'paused_at': '2026-11-30T21:15:00.000'},
      {..._film(607), 'paused_at': '2026-11-30 21:15'},
      {..._film(608), 'paused_at': '2026-03-08T02:30:00'},
      {..._film(609), 'paused_at': '2026-11-30'},
    ]);

    expect([
      for (final item in items) item.pausedAt.isUtc,
    ], everyElement(isTrue));
    // DateTime's equality holds only within one zone, UTC here.
    expect(
      [for (final item in items) item.pausedAt],
      [
        at,
        at,
        at,
        at,
        at,
        at,
        at,
        DateTime.utc(2026, 3, 8, 2, 30),
        DateTime.utc(2026, 11, 30),
      ],
    );
    _expectLog(rig.log, const []);
  });

  // Task 3H-3a's review, M4 (Ruling 3H-26): R8's zoneless rows move only
  // on a host off UTC, where a local reading differs from Trakt's. This case
  // sets the process's zone itself, so it binds on a host in UTC as well: in
  // India's +05:30 a local reading moves every zoneless row, and in a United
  // States zone a reading by the local fields moves the time its clock skips.
  test(
    "a zoneless paused_at is read as UTC whatever the device's zone",
    () async {
      final rig = await _Rig.start();
      final zone = _ProcessZone.take();
      const zones = [
        // India: +05:30 all year.
        ('IST-5:30', Duration(hours: 5, minutes: 30)),
        // United States Central: -06:00, and from 2:00 on 8 March 2026 -05:00,
        // its clock skipping 2:00 to 3:00.
        ('CST6CDT,M3.2.0,M11.1.0', Duration(hours: -6)),
      ];
      for (final (name, offset) in zones) {
        zone.set(name);
        // The zone took: a local November time is at its offset.
        expect(
          DateTime(2026, 11, 30, 21, 15).timeZoneOffset,
          offset,
          reason: name,
        );
        final items = await rig.read([
          {..._film(611), 'paused_at': '2026-11-30T21:15:00.000'},
          {..._film(612), 'paused_at': '2026-11-30 21:15'},
          {..._film(613), 'paused_at': '2026-03-08T02:30:00'},
          {..._film(614), 'paused_at': '2026-11-30'},
        ]);
        expect(
          [for (final item in items) item.pausedAt.isUtc],
          everyElement(isTrue),
          reason: name,
        );
        expect(
          [for (final item in items) item.pausedAt],
          [
            DateTime.utc(2026, 11, 30, 21, 15),
            DateTime.utc(2026, 11, 30, 21, 15),
            DateTime.utc(2026, 3, 8, 2, 30),
            DateTime.utc(2026, 11, 30),
          ],
          reason: name,
        );
      }
      _expectLog(rig.log, const []);
    },
    skip: _ProcessZone.supported
        ? false
        : "the zone is set through POSIX's setenv, which Windows doesn't read",
  );

  // Task 3H-2's review, M2 (Ruling 3H-25).
  test('a TraktPlaybackItem is equal to another by every field, and equal '
      'ones share a hashCode', () {
    TraktPlaybackItem item({
      int playbackId = 401,
      TraktPlaybackKind kind = TraktPlaybackKind.episode,
      String title = 'Stand-in Series 1001',
      int? tmdbId = 1001,
      String? imdbId = 'tt910001001',
      int? season = 2,
      int? episode = 3,
      String? episodeImdbId = 'tt919000401',
      double progress = 62.5,
      DateTime? pausedAt,
    }) => TraktPlaybackItem(
      playbackId: playbackId,
      kind: kind,
      title: title,
      tmdbId: tmdbId,
      imdbId: imdbId,
      season: season,
      episode: episode,
      episodeImdbId: episodeImdbId,
      progress: progress,
      pausedAt: pausedAt ?? DateTime.utc(2026, 12, 1, 8, 15),
    );

    final one = item();
    expect(item(), one);
    expect(item().hashCode, one.hashCode);
    expect(_episodeItem(401), one, reason: 'what the reader makes of one');

    // Each field changed alone, to another value or to none, is another item.
    final others = {
      'playbackId': item(playbackId: 402),
      'kind': item(kind: TraktPlaybackKind.movie),
      'title': item(title: 'Stand-in Series 1002'),
      'tmdbId': item(tmdbId: 1002),
      'no tmdbId': item(tmdbId: null),
      'imdbId': item(imdbId: 'tt910001002'),
      'no imdbId': item(imdbId: null),
      'season': item(season: 1),
      'no season': item(season: null),
      'episode': item(episode: 4),
      'no episode': item(episode: null),
      'episodeImdbId': item(episodeImdbId: 'tt919000402'),
      'no episodeImdbId': item(episodeImdbId: null),
      'progress': item(progress: 62.6),
      'pausedAt': item(pausedAt: DateTime.utc(2026, 12, 1, 8, 15, 0, 0, 1)),
    };
    for (final MapEntry(key: field, value: other) in others.entries) {
      expect(other == one, isFalse, reason: field);
      expect(one == other, isFalse, reason: field);
    }
  });
}
