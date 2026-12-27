// The metadata clients against the real hosts (plan 3A, Task 3A-10; Ruling
// 3A-31; Ruling 3A-34, I4 and I5; Ruling 3A-35, N1 and N7): what the stand-ins
// can't show, that AniList takes the clients' queries, ani.zip answers v2's
// shape, and TMDB answers its calls.
//
// Over `createSkyDio`, the app's own client, against AniList's, ani.zip's and
// TMDB's own hosts. Tagged manual, so the default run skips it, and run by
// hand only. It lives in test/manual/, the one folder the manual tag may be
// given in (Ruling 2K-36, m2; `test/platform/test_tags_test.dart`), rather
// than at Ruling 3A-31's `test/common/metadata/`. Its shapes are asserted,
// never its counts: real catalogues change.
//
// - **AniList and ani.zip, with no key:** each section's first page for
//   today's quarters, a second page's `hasNextPage`, a section filtered by a
//   genre, this year and a least score (the final review's M5), a search, a
//   details and a mapping, and the gate's spacing: the client's sends at least
//   `kAniListMinGap` apart. It reports, with no assertion, the
//   `X-RateLimit-Limit` and `X-RateLimit-Remaining` of one raw request on the
//   client's own Dio, posting a minimal query of its own, since any answer of
//   AniList's carries them and a root test may not import sky_data's `src/`
//   (N1). Below a limit of 86, the rate rule's gap is ⌈60,000 ÷ limit⌉ ms,
//   capped at the gate's 10 s `maxWait`; the line gives the reading and that
//   gap. It reports the `topSeason` page's size and its scored items too
//   (M8).
// - **TMDB, only with a live key:** each test reads `TMDB_LIVE_KEY` from the
//   environment in its body, and marks itself skipped when it is absent or
//   blank, so a run of AniList's group alone passes. Its client takes that key
//   alone, never `TmdbConfig`, nor the build's key. Its calls are a list, a
//   discover, a discover filtered by a genre, this year, a least rating and a
//   language (M5), a details with its logo, a season, a `/find` and
//   suggestions. The filtered calls report how many of their items match each
//   filter, and assert shapes alone.
//
// Every failure is printed by its kind alone, never an address, a response, a
// key or a `DioException`. It prints one line after the last test,
// `METADATA-LIVE {json}`, of kinds, counts and headers only.
//
// A guard holds it to that (Ruling 3A-34, I5; 3A-10's review, I1). Every test,
// and the set-up and tear-down, runs with its prints guarded: a line that holds
// an address, `api_key` or the live key is withheld, and its test fails, naming
// how many lines it withheld and nothing of them. A failure whose text holds
// one is withheld too, and its test fails by the failure's kind alone. A line
// written to `stdout` or `stderr` goes through the same check, and an uncaught
// error is noted by its kind alone, never its text (plan 3A's final fix wave,
// item 25).
//
// AniList and ani.zip alone, with no key (each TMDB test skips itself):
//
//   env -u TMDB_LIVE_KEY \
//     LIBQUICKJSC_TEST_PATH="$PWD/build/quickjs_host/libquickjs_c_bridge_plugin.dylib" \
//     flutter test --run-skipped --tags manual test/manual/metadata_live_test.dart
//
// With TMDB too, its key read from the macOS login Keychain inside the
// command, so no command text, message or output holds it:
//
//   TMDB_LIVE_KEY="$(security find-generic-password -w -s skystream-tmdb-live)" \
//     LIBQUICKJSC_TEST_PATH="$PWD/build/quickjs_host/libquickjs_c_bridge_plugin.dylib" \
//     flutter test --run-skipped --tags manual test/manual/metadata_live_test.dart
//
// With no Keychain item, `security` finds nothing, the variable is empty, and
// each TMDB test skips itself. The item is added once, in a terminal of the
// owner's own: `security add-generic-password -a "$USER" -s
// skystream-tmdb-live -w`, which prompts without echo.
@Tags(['manual'])
@Timeout(Duration(minutes: 3))
library;

// The printed line is the check's report.
// ignore_for_file: avoid_print

import 'dart:async' show ZoneSpecification, runZoned;
import 'dart:convert' show Encoding, jsonEncode, utf8;
import 'dart:io' show IOOverrides, IOSink, Platform, Stdout, stderr, stdout;

import 'package:dio/dio.dart'
    show Dio, DioException, Headers, InterceptorsWrapper, Options, ResponseType;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel, TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListEndpoints,
        AniListFilters,
        AniListMedia,
        AniListSection,
        AniListTitleLanguage,
        AniZipMapping,
        TmdbClient,
        TmdbEndpoints,
        TmdbFilters,
        TmdbList,
        TmdbListItem,
        TmdbPage,
        TmdbRef,
        TmdbSeasonDetails,
        TmdbTitleDetails,
        kAniListMinGap,
        kAniListPageSize,
        skipClearanceExtra;
import 'package:sky_net/sky_net.dart'
    show SkyHttpConfig, SkyNetExtra, createSkyDio;

/// AniList's minimal query of this test's own (N1): an answer to anything
/// carries the rate headers, and a valid query is answered 200 (Ruling 3A-55).
/// It selects a list field, since a `Page` that asks `pageInfo` alone came back
/// 400. It is named `Section`, which AniList reads as a label, so that the
/// stand-in, which knows AniList's operations by name, answers it too.
const _rateQuery =
    'query Section { Page(perPage: 1) { pageInfo { hasNextPage } media { id } } }';

/// The extra that marks the raw request, which the gate never sees, so the
/// spacing leaves it out.
const _raw = 'metadata-live.raw';

/// The rate rule's ceiling on the gap: the gate's `maxWait`, past which a turn
/// fails as rate limited (3A-7b's re-review).
const _maxGap = Duration(seconds: 10);

/// The search's query: a common word, so the answer has items to read.
const _searchWord = 'love';

/// An IMDb id, as `find` takes one.
final _imdbId = RegExp(r'^tt\d+$');

/// HTML's tags, which a plain description holds none of.
final _tag = RegExp(r'<[a-zA-Z/!]');

/// AniList's host, whose requests the spacing counts.
final _aniListHost = Uri.parse(const AniListEndpoints().graphQl).host;

/// The live key: `TMDB_LIVE_KEY`, trimmed, or null when it is absent or blank.
/// Read in each test's body, and never from `TmdbConfig`.
String? _liveKey() {
  final key = Platform.environment['TMDB_LIVE_KEY']?.trim();
  return key == null || key.isEmpty ? null : key;
}

/// [error] by its kind alone: a type, or a `DioException`'s type of failure.
String _kindOf(Object error) => switch (error) {
  DioException(:final type) => 'DioException(${type.name})',
  _ => '${error.runtimeType}',
};

/// What no printed line may hold (Ruling 3A-34, I5): an address, `api_key`,
/// and the live key when one is set.
List<String> _unprintable() => ['://', 'api_key', ?_liveKey()];

/// Runs [body] with its prints guarded: a line that holds one of
/// [_unprintable] is withheld, never printed, and the test fails once the body
/// is done, naming how many lines it withheld and nothing of them. A line the
/// body writes to `stdout` or `stderr` goes through the same check
/// ([_GuardedSink], by `IOOverrides`). An uncaught error in the body's zone,
/// whose text the runner would print, is noted by its kind alone, and the test
/// fails naming the kinds; one that comes after the body is done is printed
/// by its kind. A failure whose text holds a needle is withheld too, and the
/// test fails by its kind alone; any other failure goes on as it is.
///
/// The body's own failure is caught inside the guarded zone, which handles
/// uncaught errors: a failed future can't cross out of such a zone, so the
/// guard would otherwise never see the body end.
Future<void> _printGuarded(Future<void> Function() body) async {
  var withheld = 0;
  final uncaught = <String>[];
  var over = false;
  (Object, StackTrace)? failed;
  bool printable(String line) {
    if (!_unprintable().any(line.contains)) return true;
    withheld++;
    return false;
  }

  final out = _GuardedSink(stdout, printable);
  final err = _GuardedSink(stderr, printable);
  await IOOverrides.runZoned(
    () => runZoned(
      () async {
        try {
          await body();
        } on Object catch (error, stack) {
          failed = (error, stack);
        }
      },
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) {
          if (printable(line)) parent.print(zone, line);
        },
        handleUncaughtError: (self, parent, zone, error, stack) {
          final kind = _kindOf(error);
          if (over) {
            parent.print(
              zone,
              'an uncaught error after the check, by its kind: $kind',
            );
          } else {
            uncaught.add(kind);
          }
        },
      ),
    ),
    stdout: () => out,
    stderr: () => err,
  );
  over = true;
  // A line written in pieces and never ended goes through the check now.
  out.end();
  err.end();
  // The messages name no needle, so the output's count of one means a leak.
  if (withheld > 0) {
    fail(
      'withheld $withheld printed line(s), each holding an address, the key '
      "or the key's parameter name",
    );
  }
  if (uncaught.isNotEmpty) {
    fail('an uncaught error, by its kind: ${uncaught.join(', ')}');
  }
  if (failed case (final error, final stack)) {
    final text = error is TestFailure ? error.message ?? '' : '$error';
    if (_unprintable().any(text.contains)) {
      fail(
        'failed as ${_kindOf(error)}; its text, holding an address, the key or '
        "the key's parameter name, was withheld",
      );
    }
    Error.throwWithStackTrace(error, stack);
  }
}

/// A live check: a `test` whose body runs under [_printGuarded].
void _liveTest(String description, Future<void> Function() body) =>
    test(description, () => _printGuarded(body));

/// `stdout` or `stderr` as [_printGuarded]'s body meets it: each line goes to
/// [_sink] only when [_printable] lets it, whole, so a needle written in
/// pieces is read as one line. Bytes are read as UTF-8. What is left of a
/// line at [end] is checked as a line. It never closes [_sink].
final class _GuardedSink implements Stdout {
  _GuardedSink(this._sink, this._printable);

  final Stdout _sink;
  final bool Function(String line) _printable;

  /// The line written so far, not yet ended.
  final StringBuffer _line = StringBuffer();

  /// Takes [text] in: each line it ends goes through the check.
  void _take(String text) {
    _line.write(text);
    final held = _line.toString();
    final last = held.lastIndexOf('\n');
    if (last < 0) return;
    _line
      ..clear()
      ..write(held.substring(last + 1));
    for (final line in held.substring(0, last).split('\n')) {
      if (_printable(line)) _sink.writeln(line);
    }
  }

  /// Checks what is left of a line, unended, and sends it when it may go.
  void end() {
    if (_line.isEmpty) return;
    final rest = _line.toString();
    _line.clear();
    if (_printable(rest)) _sink.write(rest);
  }

  @override
  void write(Object? object) => _take('$object');

  @override
  void writeln([Object? object = '']) => _take('$object\n');

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _take(objects.join(separator));

  @override
  void writeCharCode(int charCode) => _take(String.fromCharCode(charCode));

  @override
  void add(List<int> data) => _take(utf8.decode(data, allowMalformed: true));

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    if (_printable('$error')) _sink.addError(error, stackTrace);
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(add);

  // A line not yet ended stays for its end, so a flush can't split a needle.
  @override
  Future<void> flush() => _sink.flush();

  @override
  Future<void> close() async => end();

  @override
  Future<void> get done => _sink.done;

  @override
  Encoding get encoding => _sink.encoding;

  @override
  set encoding(Encoding value) => _sink.encoding = value;

  @override
  String get lineTerminator => _sink.lineTerminator;

  @override
  set lineTerminator(String value) => _sink.lineTerminator = value;

  @override
  bool get hasTerminal => _sink.hasTerminal;

  @override
  int get terminalColumns => _sink.terminalColumns;

  @override
  int get terminalLines => _sink.terminalLines;

  @override
  bool get supportsAnsiEscapes => _sink.supportsAnsiEscapes;

  @override
  IOSink get nonBlocking => this;
}

/// The gap the rate rule asks for [limit] requests a minute: ⌈60,000 ÷
/// limit⌉ ms below 86, capped at [_maxGap]; otherwise [kAniListMinGap] as it
/// is. Null when no limit was read.
int? _impliedGapMs(int? limit) {
  if (limit == null || limit <= 0) return null;
  if (limit >= 86) return kAniListMinGap.inMilliseconds;
  final gap = (60000 / limit).ceil();
  return gap > _maxGap.inMilliseconds ? _maxGap.inMilliseconds : gap;
}

/// Whether [media] has AniList's shape: an id, a title, a score out of 100,
/// covers on https, genres that are names.
bool _isMedia(AniListMedia media) =>
    media.id > 0 &&
    media.title(AniListTitleLanguage.english).trim().isNotEmpty &&
    (media.averageScore == null ||
        (media.averageScore! >= 0 && media.averageScore! <= 100)) &&
    (media.coverUrl?.startsWith('https://') ?? true) &&
    media.genres.every((genre) => genre.trim().isNotEmpty);

/// Whether [item] has TMDB's shape: an id, a title, a vote out of 10, a poster
/// on https.
bool _isListItem(TmdbListItem item) =>
    item.id > 0 &&
    item.title.trim().isNotEmpty &&
    (item.voteAverage == null ||
        (item.voteAverage! >= 0 && item.voteAverage! <= 10)) &&
    (item.posterUrl?.startsWith('https://') ?? true);

void main() {
  late Dio dio;
  // When each of the client's AniList requests left: first tries alone, the
  // raw one left out.
  final aniListSends = <DateTime>[];
  // The clients' log lines, which name a call and a kind alone.
  final logged = <String>[];
  // What the line reports, and each check that failed, by its kind.
  final line = <String, Object?>{};
  final failures = <String, String>{};

  void log(LogLevel level, String message) => logged.add(message);

  /// What [call] gave; or the test fails, naming the failure by its kind
  /// alone, which is kept for the line.
  Future<T> kindOnly<T>(String check, Future<T> Function() call) async {
    try {
      return await call();
    } on Object catch (error) {
      final kind = failures[check] = _kindOf(error);
      fail('$check failed: $kind');
    }
  }

  // One AniList client for the group, so that its gate spaces every send, and
  // its memo answers a page asked again.
  late AniListClient client;

  setUpAll(
    () => _printGuarded(() async {
      dio = createSkyDio(const SkyHttpConfig());
      client = AniListClient(
        dio: () => dio,
        endpoints: const AniListEndpoints(),
        log: log,
      );
      // The client's AniList sends, as they leave: its queries are POSTs, and
      // ani.zip's mappings GETs.
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'POST' &&
                options.uri.host == _aniListHost &&
                options.extra[_raw] != true &&
                options.extra[SkyNetExtra.attempt] == null) {
              aniListSends.add(DateTime.now());
            }
            handler.next(options);
          },
        ),
      );
    }),
  );

  // The line goes through the guard too.
  tearDownAll(
    () => _printGuarded(() async {
      dio.close(force: true);
      line['failures'] = failures;
      line['log'] = logged;
      print('METADATA-LIVE ${jsonEncode(line)}');
    }),
  );

  group('AniList and ani.zip', () {
    _liveTest("each section's first page, for today's quarters, has AniList's "
        'shape', () async {
      final counts = <String, int>{};
      for (final section in AniListSection.values) {
        final page = await kindOnly(
          'section ${section.name}',
          () => client.section(section),
        );
        counts[section.name] = page.items.length;
        expect(page.page, 1, reason: section.name);
        expect(page.items.length, lessThanOrEqualTo(kAniListPageSize));
        expect(page.items.every(_isMedia), isTrue, reason: section.name);
        if (section == AniListSection.topSeason) {
          line['top_season'] = {
            'items': page.items.length,
            'scored': page.items
                .where((media) => media.averageScore != null)
                .length,
          };
        }
      }
      line['sections'] = counts;
    });

    _liveTest("a second page says whether AniList has one after it", () async {
      final page = await kindOnly(
        'second page',
        () => client.section(AniListSection.trending, page: 2),
      );
      expect(page.page, 2);
      expect(page.items.every(_isMedia), isTrue);
      line['second_page_has_next'] = page.hasNextPage;
    });

    // The final review's M5: a filter AniList refuses would otherwise surface
    // first in 3F's filter overlay. One more request, well inside 30 a minute.
    _liveTest("a section filtered by a genre, this year and a least score has "
        "AniList's shape", () async {
      const genre = 'Action';
      const minScore = 60;
      final year = DateTime.now().year;
      final page = await kindOnly(
        'filtered section',
        () => client.section(
          AniListSection.trending,
          filters: AniListFilters(genre: genre, year: year, minScore: minScore),
        ),
      );
      expect(page.page, 1);
      expect(page.items.length, lessThanOrEqualTo(kAniListPageSize));
      expect(page.items.every(_isMedia), isTrue);
      line['filtered_section'] = {
        'items': page.items.length,
        'with_genre': page.items
            .where((media) => media.genres.contains(genre))
            .length,
        'above_score': page.items
            .where((media) => (media.averageScore ?? 0) > minScore)
            .length,
        'this_year': page.items
            .where((media) => media.seasonYear == year)
            .length,
      };
    });

    _liveTest("a search answers AniList's shape", () async {
      final page = await kindOnly('search', () => client.search(_searchWord));
      expect(page.page, 1);
      expect(page.items.every(_isMedia), isTrue);
      line['search_items'] = page.items.length;
    });

    _liveTest(
      "a details answers AniList's shape, its description plain text",
      () async {
        // The trending page the first test asked, from the memo.
        final trending = await kindOnly(
          'details: trending',
          () => client.section(AniListSection.trending),
        );
        expect(trending.items, isNotEmpty, reason: 'a title to ask after');
        final id = trending.items.first.id;
        final details = await kindOnly('details', () => client.details(id));
        expect(details.id, id);
        expect(_isMedia(details), isTrue);
        expect(
          details.description == null || !_tag.hasMatch(details.description!),
          isTrue,
          reason: 'the description holds no HTML',
        );
        expect((details.episodes ?? 0) >= 0, isTrue);
        expect((details.durationMinutes ?? 1) > 0, isTrue);
      },
    );

    _liveTest("a mapping answers ani.zip's shape, v2's", () async {
      final trending = await kindOnly(
        'mapping: trending',
        () => client.section(AniListSection.trending),
      );
      // The first of the trending titles that ani.zip maps: a new title may
      // not be mapped yet, and is an empty mapping, an answer too.
      AniZipMapping? mapped;
      for (final media in trending.items.take(5)) {
        final mapping = await kindOnly(
          'mapping',
          () => client.mapping(media.id),
        );
        expect(mapping.anilistId, media.id);
        expect(mapping.tmdbId == null || mapping.tmdbId! > 0, isTrue);
        expect(
          mapping.imdbId == null || _imdbId.hasMatch(mapping.imdbId!),
          isTrue,
        );
        expect(mapping.logoUrl?.startsWith('https://') ?? true, isTrue);
        expect(mapping.fanartUrl?.startsWith('https://') ?? true, isTrue);
        if (mapping.tmdbId != null || mapping.imdbId != null) {
          mapped = mapping;
          break;
        }
      }
      expect(mapped, isNotNull, reason: 'ani.zip mapped a trending title');
      line['mapping'] = {
        'tmdb_id': mapped?.tmdbId != null,
        'imdb_id': mapped?.imdbId != null,
        'logo': mapped?.logoUrl != null,
        'fanart': mapped?.fanartUrl != null,
      };
    });

    _liveTest(
      "the client's sends leave at least kAniListMinGap apart",
      () async {
        // Three pages asked at once, none asked before: the gate takes them one
        // at a time, as it took every send of the group's.
        await Future.wait([
          kindOnly(
            'spacing: movies',
            () => client.section(AniListSection.movies, page: 2),
          ),
          kindOnly(
            'spacing: coming soon',
            () => client.section(AniListSection.comingSoon, page: 2),
          ),
          kindOnly(
            'spacing: aired recently',
            () => client.section(AniListSection.airedRecently, page: 2),
          ),
        ]);
        final gaps = [
          for (var n = 1; n < aniListSends.length; n++)
            aniListSends[n].difference(aniListSends[n - 1]),
        ];
        expect(gaps, isNotEmpty);
        line['min_gap_seen_ms'] = gaps
            .map((gap) => gap.inMilliseconds)
            .reduce((a, b) => a < b ? a : b);
        expect(gaps.every((gap) => gap >= kAniListMinGap), isTrue);
      },
    );

    _liveTest(
      'the rate headers of one raw request, reported with no assertion',
      () async {
        // Spaced as the gate spaces a send, though the gate never sees it.
        await Future<void>.delayed(kAniListMinGap);
        line['gap_now_ms'] = kAniListMinGap.inMilliseconds;
        try {
          final response = await dio.postUri<Object?>(
            Uri.parse(const AniListEndpoints().graphQl),
            data: {'query': _rateQuery},
            options: Options(
              headers: {Headers.acceptHeader: Headers.jsonContentType},
              extra: {...skipClearanceExtra, _raw: true},
              // Any answer carries the headers, and its body is never read.
              responseType: ResponseType.plain,
              validateStatus: (_) => true,
            ),
          );
          String? header(String name) => response.headers.map[name]?.join(',');
          final limit = header('x-ratelimit-limit');
          final remaining = header('x-ratelimit-remaining');
          line['rate_status'] = response.statusCode;
          line['x_ratelimit_limit'] = int.tryParse(limit ?? '') ?? limit;
          line['x_ratelimit_remaining'] =
              int.tryParse(remaining ?? '') ?? remaining;
          line['implied_gap_ms'] = _impliedGapMs(int.tryParse(limit ?? ''));
        } on Object catch (error) {
          failures['rate headers'] = _kindOf(error);
        }
      },
    );
  });

  group('TMDB', () {
    // Each test reads the key in its body, and skips itself without it: a
    // `skip:` here would run anyway under --run-skipped.
    TmdbClient? tmdbOrSkip() {
      final key = _liveKey();
      if (key == null) {
        markTestSkipped('TMDB_LIVE_KEY is not set');
        return null;
      }
      return TmdbClient(
        dio: () => dio,
        apiKey: () => key,
        endpoints: const TmdbEndpoints(),
        log: log,
      );
    }

    /// The first of [list]'s items of [kind].
    Future<TmdbListItem> firstOf(
      TmdbClient tmdb,
      TmdbList list,
      TmdbKind kind,
      String check,
    ) async {
      final page = await kindOnly(check, () => tmdb.list(list));
      final item = page.items.where((item) => item.kind == kind).firstOrNull;
      return item ?? fail('$check: no ${kind.name} in the list');
    }

    _liveTest("one list answers TMDB's shape", () async {
      final tmdb = tmdbOrSkip();
      if (tmdb == null) return;
      final TmdbPage<TmdbListItem> page = await kindOnly(
        'tmdb list',
        () => tmdb.list(TmdbList.trendingAll),
      );
      expect(page.page, 1);
      expect(page.items.every(_isListItem), isTrue);
      line['tmdb_list_items'] = page.items.length;
    });

    _liveTest("one discover answers TMDB's shape", () async {
      final tmdb = tmdbOrSkip();
      if (tmdb == null) return;
      final page = await kindOnly(
        'tmdb discover',
        () => tmdb.list(TmdbList.popularMovies),
      );
      expect(page.page, 1);
      expect(
        page.items.every(
          (item) => _isListItem(item) && item.kind == TmdbKind.movie,
        ),
        isTrue,
      );
      line['tmdb_discover_items'] = page.items.length;
    });

    // M5: discover's filter parameters, as 3F's filter overlay sends them,
    // met by TMDB itself.
    _liveTest('a discover filtered by a genre, this year, a least rating and '
        "a language answers TMDB's shape", () async {
      final tmdb = tmdbOrSkip();
      if (tmdb == null) return;
      const language = 'hi';
      const minRating = 6.0;
      final year = DateTime.now().year;
      final page = await kindOnly(
        'tmdb filtered discover',
        () => tmdb.list(
          TmdbList.popularMovies,
          filters: TmdbFilters(
            genreId: 28,
            year: year,
            minRating: minRating,
            originalLanguage: language,
          ),
        ),
      );
      expect(page.page, 1);
      expect(
        page.items.every(
          (item) => _isListItem(item) && item.kind == TmdbKind.movie,
        ),
        isTrue,
      );
      line['tmdb_filtered_discover'] = {
        'items': page.items.length,
        'in_language': page.items
            .where((item) => item.originalLanguage == language)
            .length,
        'rated_at_least': page.items
            .where((item) => (item.voteAverage ?? 0) >= minRating)
            .length,
        'this_year': page.items
            .where((item) => item.releaseDate?.year == year)
            .length,
      };
    });

    _liveTest('a details answers with its logo', () async {
      final tmdb = tmdbOrSkip();
      if (tmdb == null) return;
      final film = await firstOf(
        tmdb,
        TmdbList.trendingAll,
        TmdbKind.movie,
        'tmdb details: list',
      );
      final TmdbTitleDetails details = await kindOnly(
        'tmdb details',
        () => tmdb.details(TmdbKind.movie, film.id, imageLanguage: 'en'),
      );
      expect((details.kind, details.id), (TmdbKind.movie, film.id));
      expect(details.title.trim().isNotEmpty, isTrue);
      expect(details.logoUrl?.startsWith('https://') ?? true, isTrue);
      expect(
        details.imdbId == null || _imdbId.hasMatch(details.imdbId!),
        isTrue,
      );
      expect(details.seasons, isEmpty, reason: 'a film has no seasons');
      line['tmdb_details_logo'] = details.logoUrl != null;
    });

    _liveTest("a season answers TMDB's shape", () async {
      final tmdb = tmdbOrSkip();
      if (tmdb == null) return;
      final series = await firstOf(
        tmdb,
        TmdbList.trendingTv,
        TmdbKind.tv,
        'tmdb season: list',
      );
      final details = await kindOnly(
        'tmdb season: details',
        () => tmdb.details(TmdbKind.tv, series.id),
      );
      final number = details.seasons
          .map((season) => season.number)
          .where((number) => number >= 1)
          .firstOrNull;
      if (number == null) fail('tmdb season: the series lists no season');
      final TmdbSeasonDetails season = await kindOnly(
        'tmdb season',
        () => tmdb.season(series.id, number),
      );
      expect((season.tvId, season.number), (series.id, number));
      expect(
        season.episodes.every(
          (episode) => episode.number >= 1 && episode.season == number,
        ),
        isTrue,
      );
      line['tmdb_season_episodes'] = season.episodes.length;
    });

    _liveTest('a /find answers the title of an IMDb id', () async {
      final tmdb = tmdbOrSkip();
      if (tmdb == null) return;
      final film = await firstOf(
        tmdb,
        TmdbList.trendingAll,
        TmdbKind.movie,
        'tmdb find: list',
      );
      final details = await kindOnly(
        'tmdb find: details',
        () => tmdb.details(TmdbKind.movie, film.id),
      );
      final imdbId = details.imdbId;
      if (imdbId == null) fail('tmdb find: the film has no IMDb id');
      final TmdbRef? found = await kindOnly(
        'tmdb find',
        () => tmdb.find(imdbId),
      );
      expect(found, TmdbRef(TmdbKind.movie, film.id));
      line['tmdb_find'] = found != null;
    });

    _liveTest('suggestions answer titles', () async {
      final tmdb = tmdbOrSkip();
      if (tmdb == null) return;
      final List<String> titles = await kindOnly(
        'tmdb suggestions',
        () => tmdb.suggestions('the'),
      );
      expect(titles.length, lessThanOrEqualTo(10));
      expect(titles.every((title) => title.trim().isNotEmpty), isTrue);
      line['tmdb_suggestions'] = titles.length;
    });
  });
}
