// What the tests of "For you" (batch 2, part E) share: rows of a history, TMDB
// answered out of a map, and lists. Every title, address and id is made up.
import 'dart:convert' show jsonEncode;
import 'dart:typed_data' show Uint8List;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:sky_core/sky_core.dart' show TmdbKind, kTmdbItemSource;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        Bookmark,
        BookmarkStore,
        ForYouTitle,
        HistoryEntry,
        TmdbClient,
        TmdbListItem,
        TmdbRelated,
        TmdbRelatedTitle;

/// The clock's time in these tests.
final forYouNow = DateTime.utc(2026, 12, 28, 9);

int msAgo({int days = 0, int minutes = 0}) => forYouNow
    .subtract(Duration(days: days, minutes: minutes))
    .millisecondsSinceEpoch;

/// A film of TMDB's in the history, a quarter of it watched unless [part] says
/// something else.
HistoryEntry filmRow(
  int id, {
  String? title,
  double part = 0.25,
  int days = 0,
  int? atMs,
}) => HistoryEntry(
  titleUrl: 'tmdb:movie:$id',
  title: title ?? 'Film $id',
  posterUrl: 'https://img.test/$id.jpg',
  contentType: 'movie',
  source: kTmdbItemSource,
  tmdbId: id,
  positionMs: (6000000 * part).round(),
  durationMs: 6000000,
  updatedAtMs: atMs ?? msAgo(days: days),
);

/// A title of an extension's in the history.
HistoryEntry siteRow(
  String address, {
  String title = 'A title',
  String contentType = 'movie',
  String? provider = 'dev.skystream.test.films',
  String? source,
  String? addonUrl,
  int? tmdbId,
  String? imdbId,
  int? season,
  int? episode,
  double part = 0.25,
  int days = 0,
}) => HistoryEntry(
  titleUrl: address,
  title: title,
  posterUrl: '',
  contentType: contentType,
  provider: provider,
  source: source,
  addonUrl: addonUrl,
  tmdbId: tmdbId,
  imdbId: imdbId,
  season: season,
  episode: episode,
  positionMs: (6000000 * part).round(),
  durationMs: 6000000,
  updatedAtMs: msAgo(days: days),
);

Bookmark filmBookmark(int id, {String? title, int days = 0}) => Bookmark(
  url: 'tmdb:movie:$id',
  title: title ?? 'Film $id',
  posterUrl: '',
  contentType: 'movie',
  source: kTmdbItemSource,
  addedAtMs: msAgo(days: days),
);

Bookmark siteBookmark(
  String address, {
  String title = 'A title',
  String contentType = 'movie',
  String? provider = 'dev.skystream.test.films',
  String? source,
  String? addonRef,
  int days = 0,
}) => Bookmark(
  url: address,
  title: title,
  posterUrl: '',
  contentType: contentType,
  provider: provider,
  source: source,
  addonRef: addonRef,
  addedAtMs: msAgo(days: days),
);

/// No title is bookmarked, which a card's menu asks.
final class NoBookmarks extends Fake implements BookmarkStore {
  @override
  Stream<Bookmark?> watchMadeFrom(String address) => Stream.value(null);
}

/// One that is suggested, without a picture for an empty [poster].
ForYouTitle suggestion(
  int id, {
  TmdbKind kind = TmdbKind.movie,
  String? name,
  String? poster,
}) => ForYouTitle(
  kind: kind,
  id: id,
  name: name ?? 'Film $id',
  posterUrl: poster ?? 'https://img.test/$id.jpg',
  year: 2020,
);

/// One that TMDB recommends.
TmdbRelatedTitle recommended(
  int id, {
  TmdbKind kind = TmdbKind.movie,
  String? title,
  Set<int> genres = const {},
  String? language,
  String? poster = 'https://img.test/p.jpg',
  DateTime? released,
  bool hasNoDate = false,
}) => TmdbRelatedTitle(
  TmdbListItem(
    kind: kind,
    id: id,
    title: title ?? 'Film $id',
    originalLanguage: language,
    posterUrl: poster,
    releaseDate: hasNoDate ? null : released ?? DateTime.utc(2020),
  ),
  genres: genres,
);

TmdbRelated related(
  int id,
  List<TmdbRelatedTitle> titles, {
  TmdbKind kind = TmdbKind.movie,
  Set<int> genres = const {},
  String? language,
}) => TmdbRelated(
  kind: kind,
  id: id,
  title: 'Film $id',
  originalLanguage: language,
  genres: genres,
  titles: titles,
);

/// TMDB and ani.zip, answered out of [answers] by the path that is asked: what
/// isn't there is not found. [asked] is every path, in order, a search with what it
/// searches for.
final class MetadataWorld implements HttpClientAdapter {
  MetadataWorld([Map<String, Object?>? answers]) : answers = answers ?? {};

  final Map<String, Object?> answers;
  final List<String> asked = [];

  /// Runs before each answer, such as to fail or to hold it.
  Future<void> Function(String path)? before;

  /// How many requests were cancelled while [before] held them.
  int cancelled = 0;

  late final Dio _dio = Dio()..httpClientAdapter = this;
  late final TmdbClient tmdb = TmdbClient(
    dio: () => _dio,
    apiKey: () => hasKey ? 'made-up' : '',
  );
  late final AniListClient aniList = AniListClient(dio: () => _dio);
  bool hasKey = true;

  /// Has a film that [after] are recommended after.
  void film(
    int id, {
    String? title,
    Iterable<int> after = const [],
    bool adult = false,
    String released = '2019-01-01',
  }) => answers['/3/movie/$id'] = {
    'id': id,
    'title': title ?? 'Film $id',
    'release_date': released,
    'original_language': 'kn',
    'adult': adult,
    'genres': [
      {'id': 18},
    ],
    'recommendations': {
      'results': [for (final id in after) filmJson(id)],
    },
  };

  /// Has the film [id] under [imdbId].
  void find(String imdbId, {int? film, int? series}) =>
      answers['/3/find/$imdbId'] = {
        'movie_results': [if (film != null) filmJson(film)],
        'tv_results': [
          if (series != null) {'id': series, 'name': 'Series $series'},
        ],
      };

  /// Has [found] for a search for [name].
  void search(String name, List<Map<String, Object?>> found, {int pages = 1}) =>
      answers['search $name'] = {
        'page': 1,
        'total_pages': pages,
        'total_results': found.length,
        'results': found,
      };

  static Map<String, Object?> filmJson(
    int id, {
    String? title,
    String released = '2018-01-01',
  }) => {
    'id': id,
    'media_type': 'movie',
    'title': title ?? 'Film $id',
    'poster_path': '/$id.jpg',
    'release_date': released,
    'genre_ids': [18],
    'original_language': 'kn',
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path.startsWith('/3/search')
        ? 'search ${options.uri.queryParameters['query']}'
        : options.uri.path;
    asked.add(path);
    if (before case final before?) {
      var isCancelled = false;
      await Future.any([
        before(path),
        ?cancelFuture?.whenComplete(() => isCancelled = true),
      ]);
      if (isCancelled) {
        cancelled++;
        throw DioException.requestCancelled(
          requestOptions: options,
          reason: null,
        );
      }
    }
    final answer = answers[path];
    return ResponseBody.fromString(
      jsonEncode(answer ?? const {'status_code': 34}),
      answer == null ? 404 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
