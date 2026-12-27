import 'dart:async';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel, TmdbKind;
import 'package:sky_net/sky_net.dart' show HttpCachePolicy, SkyNetExtra;

import '../bounded_memo.dart';
import '../metadata_support.dart';
import 'tmdb_failure.dart';
import 'tmdb_lists.dart';
import 'tmdb_logo.dart';
import 'tmdb_models.dart';
import 'tmdb_related.dart';

part 'tmdb_readers.dart';

/// TMDB's API, on sky_net's client (plan 3A; D1): its lists, genres, search
/// and suggestions, and a title's details, its page and videos (plan 4D), a
/// season and `/find`.
///
/// ## The key
///
/// Every call reads the key first, `apiKey()` trimmed, once (Ruling 3A-13).
/// Empty is [TmdbNoKey], with no request and no log line, whatever the call
/// would do next: an empty search, a suggestion under 2 characters, one the
/// memo holds and a `find` of an id that is no IMDb id are [TmdbNoKey] too,
/// so a screen meets one answer to no key (Ruling 3A-16; R3-43). A key that
/// changes while the app runs is the next call's. [hasKey] reads it the same
/// way, and asks nothing (Ruling 3G-5).
///
/// ## The request core
///
/// Every call that asks TMDB goes through one private method, which, in order:
/// 1. **builds the address** on the endpoints' `api`, with the key as its
///    `api_key`, the one place the key goes: no header, cache key, log line,
///    model or failure holds it;
/// 2. **marks the request:** with the clearance's opt-out
///    ([skipClearanceExtra]), so a check page met on it files nothing; with
///    the client's own cache key ([tmdbCacheKey]), on every request, so no
///    stored row and no shared call keys an answer by an address holding the
///    key; and, for a stored call, with drift's policy: its age from
///    [TmdbCacheTimes], and a rule that stores only a JSON object, so a page
///    of HTML or an answer that is no object never stands in for the call
///    (Rulings 3A-8, 3A-14). A search and a suggestion are never stored, so
///    nothing of a query reaches the disk;
/// 3. **sends it** with a cancel token of the call's own, which the caller's
///    cancels while the call runs: dio keeps the address on the token it is
///    given, so the caller's token never holds the key. The link
///    (`linkCancel`) is one listener a call on the caller's token, kept until
///    that token is cancelled: so a caller passes a token per request, or one
///    per provider that it cancels when the request is no longer wanted;
/// 4. **maps a failure** by `metadataOutcomeOf` to one of [TmdbFailure]'s
///    kinds, or to [MetadataCancelled] for a cancel, but for a 403 that is no
///    bot check, which is offline and [TmdbBlocked] (`_tmdbOutcomeOf`; plan
///    3F, Rulings 3F-7 and 3F-35); logs it once by its kind alone
///    (`tmdb: <call> failed (<kind>)`), and throws it with the failed call's
///    stack, dropping the error, which may hold the address (Rulings 3A-6,
///    3A-7). A cancel logs nothing.
///
/// sky_net's client retries an outage, a 5xx and a short 429 itself, and a
/// stored answer stands in for a failed request for 7 days past its age,
/// unless a [list] call turns that off.
///
/// ## Reading an answer
///
/// In `tmdb_readers.dart`, a part of this library, so that each read stays
/// private to it. Forgiving (Ruling 3A-18): an item keeps what it can, a field
/// of the wrong type is absent, an item with no int `id` or no title is
/// skipped, and only an answer that is no object, or whose list is no list, is
/// [TmdbUnreadable], as are a title's details with no title. Art addresses are
/// composed on the endpoints' `images`: posters and logos at `w500`, backdrops
/// at `w1280`, stills at `w300` (Ruling 3A-12), and people's photos and
/// companies' logos at `w185`.
final class TmdbClient {
  /// A client that reads its HTTP client from [dio] and its key from [apiKey]
  /// at each call: the app's are `skyDioProvider`'s client and
  /// `TmdbConfig.apiKey`.
  ///
  /// [log] is bound to the zone the client is made in, and one that throws is
  /// ignored.
  TmdbClient({
    required this._dio,
    required this._apiKey,
    this._endpoints = const TmdbEndpoints(),
    this._cacheTimes = const TmdbCacheTimes(),
    MetadataLog? log,
  }) : _log = log == null ? null : Zone.current.bindBinaryCallback(log);

  final Dio Function() _dio;
  final String Function() _apiKey;
  final TmdbEndpoints _endpoints;
  final TmdbCacheTimes _cacheTimes;
  final MetadataLog? _log;

  /// The suggestions of the last day, by `'<language>\n<query>'`, the query
  /// trimmed and in lower case: 64 at most, 64 KiB at most (Ruling 3A-11).
  final BoundedMemo<List<String>> _suggestions = BoundedMemo(
    maxEntries: 64,
    maxBytes: 64 * 1024,
    maxAge: const Duration(hours: 24),
    weigh: _weighTitles,
  );

  /// Page [page] of [list] in [language], filtered by [filters]: its direct
  /// path, or discover's (`tmdbListRequest`, Ruling 3A-15). Stored for
  /// [TmdbCacheTimes.list].
  ///
  /// The films and series of `/trending/all/day` are each of the kind they
  /// name, a person skipped; every other list's are of its kind.
  ///
  /// [notBefore] gets a refresh by hand past drift's copy: an answer stored
  /// before it is asked after (`HttpCachePolicy.notBefore`). With
  /// [staleIfError] off, no stored answer stands in for a request that fails,
  /// so a caller that already shows the list learns of the failure in place of
  /// taking what it has for a new answer.
  Future<TmdbPage<TmdbListItem>> list(
    TmdbList list, {
    TmdbFilters filters = const TmdbFilters(),
    int page = 1,
    String language = 'en-US',
    DateTime? notBefore,
    bool staleIfError = true,
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final request = tmdbListRequest(
      list,
      filters,
      page: page,
      language: language,
      today: clock.now(),
    );
    final kind = tmdbListKind(list, filters);
    final images = _endpoints.images;
    return _get(
      'list',
      request.path,
      request.query,
      key: key,
      ttl: _cacheTimes.list,
      notBefore: notBefore,
      staleIfError: staleIfError,
      cancelToken: cancelToken,
      read: (data) => _pageOf(
        data,
        asked: page,
        items: (results) => kind == null
            ? _kindedItemsOf(results, images)
            : _itemsOf(results, kind, images),
      ),
    );
  }

  /// [kind]'s genres, named in [language]: `/genre/<kind>/list`. Stored for
  /// [TmdbCacheTimes.genres].
  Future<List<TmdbGenreItem>> genres(
    TmdbKind kind, {
    String language = 'en-US',
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    return _get(
      'genres',
      '/genre/${kind.name}/list',
      {'language': language},
      key: key,
      ttl: _cacheTimes.genres,
      cancelToken: cancelToken,
      read: _genresOf,
    );
  }

  /// Page [page] of the films and series matching [query], in [language]:
  /// `/search/multi`, the query trimmed, without adult titles (Ruling 3A-16).
  ///
  /// A person gives the titles they are known for, one without its kind taken
  /// as a film, and a title found twice is kept the first time, by its kind
  /// and id. Once the key is read, an empty query is an empty page, asked of
  /// nobody. Never stored: drift would keep the query past "Clear recent
  /// searches" (Ruling 3A-14).
  Future<TmdbPage<TmdbListItem>> search(
    String query, {
    int page = 1,
    String language = 'en-US',
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return TmdbPage(
        items: const [],
        page: page,
        totalPages: 0,
        totalResults: 0,
      );
    }
    final images = _endpoints.images;
    return _get(
      'search',
      '/search/multi',
      {
        'query': trimmed,
        'page': '$page',
        'language': language,
        'include_adult': 'false',
      },
      key: key,
      cancelToken: cancelToken,
      read: (data) => _pageOf(
        data,
        asked: page,
        items: (results) => _searchItemsOf(results, images),
      ),
    );
  }

  /// The titles of [kind] that TMDB finds by [name] and that came out, or began, in
  /// [year]: `/search/movie` or `/search/tv` with that year, [name] trimmed, named
  /// in [language], without adult titles (plan 4G, 4G-R3). TMDB looks through every
  /// name a title has, so what it finds need not be called [name].
  ///
  /// It is the first page alone: [TmdbPage.hasMore] says that there are more. An
  /// empty name is an empty page, asked of nobody, and nothing is stored, as with
  /// [search].
  Future<TmdbPage<TmdbListItem>> named(
    TmdbKind kind,
    String name, {
    required int year,
    String language = 'en-US',
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return const TmdbPage(items: [], page: 1, totalPages: 0, totalResults: 0);
    }
    final images = _endpoints.images;
    return _get(
      'named',
      '/search/${kind.name}',
      {
        'query': trimmed,
        switch (kind) {
          TmdbKind.movie => 'primary_release_year',
          TmdbKind.tv => 'first_air_date_year',
        }: '$year',
        'language': language,
        'include_adult': 'false',
      },
      key: key,
      cancelToken: cancelToken,
      read: (data) => _pageOf(
        data,
        asked: 1,
        items: (results) => _itemsOf(results, kind, images),
      ),
    );
  }

  /// Titles to suggest as a person types [query], in [language] (Ruling
  /// 3A-16): those of the films and series `/search/multi` finds, trimmed,
  /// none empty, each once, at most 10, in TMDB's order.
  ///
  /// The key is read first, so with none it is [TmdbNoKey] whatever the
  /// query, a remembered one too. Then, under 2 characters after trimming,
  /// there are none and nothing is asked. Then a cancelled [cancelToken] is
  /// [MetadataCancelled] before the memo is read, as AniList's calls refuse
  /// one, so the outcome never turns on what the memo holds (Ruling 3A-49;
  /// the final fix wave, item 19). An answer is kept in memory for a day
  /// under the query in any case, and never stored in drift.
  Future<List<String>> suggestions(
    String query, {
    String language = 'en-US',
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];
    if (cancelToken?.isCancelled ?? false) throw const MetadataCancelled();
    final memoKey = '$language\n${trimmed.toLowerCase()}';
    final remembered = _suggestions[memoKey];
    if (remembered != null) return remembered;
    final titles = await _get(
      'suggestions',
      '/search/multi',
      {'query': trimmed, 'language': language, 'include_adult': 'false'},
      key: key,
      cancelToken: cancelToken,
      read: _suggestionsOf,
    );
    _suggestions[memoKey] = titles;
    return titles;
  }

  /// [kind]'s title [id], its text in [language] and its logo in
  /// [imageLanguage], or in [language] when that is null: `/<kind>/<id>` with
  /// `external_ids` and `images` appended (Ruling 3A-17; I2). Stored for
  /// [TmdbCacheTimes.details].
  ///
  /// The images asked are the logo's language's, the textless ones and,
  /// unless that language is English, English's (`tmdbImageLanguages`), as
  /// v2's hero asked them, and the logo is [bestTmdbLogo]'s pick of them. 3F's
  /// hero asks English text with the Explore language's logo; 3H's posters
  /// and 3K's title page keep the defaults, and so share one stored answer.
  ///
  /// The IMDb id is `external_ids`', else a film's own `imdb_id`. A series
  /// lists its seasons; a film has none. A title TMDB lacks is
  /// [TmdbNotFound], and an answer with no title [TmdbUnreadable].
  Future<TmdbTitleDetails> details(
    TmdbKind kind,
    int id, {
    String language = 'en-US',
    String? imageLanguage,
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final logoLanguage = imageLanguage ?? language;
    final images = _endpoints.images;
    return _get(
      'details',
      '/${kind.name}/$id',
      {
        'language': language,
        'append_to_response': 'external_ids,images',
        'include_image_language': tmdbImageLanguages(logoLanguage),
      },
      key: key,
      ttl: _cacheTimes.details,
      cancelToken: cancelToken,
      read: (data) => _detailsOf(
        data,
        kind: kind,
        id: id,
        images: images,
        logoLanguage: logoLanguage,
      ),
    );
  }

  /// The page of [kind]'s title [id] (plan 4D, 4D-R4), its texts in
  /// [language] and its logo in [imageLanguage], or in [language] when that is
  /// null: `/<kind>/<id>` in one request, which appends the people, the videos,
  /// the certificates and the recommendations to what [details] asks. Stored for
  /// [TmdbCacheTimes.details] under an address of its own, so [details]'
  /// stored answer, Explore's and Home's, stays as it is.
  ///
  /// The videos asked are the language's and, unless it is English, English's
  /// (`tmdbVideoLanguages`). TMDB documents that for a series alone, so a
  /// film's page may bring its own language's only: [videos] asks for another.
  ///
  /// A title TMDB lacks is [TmdbNotFound], and an answer with no title
  /// [TmdbUnreadable], as [details]' are.
  Future<TmdbTitlePage> page(
    TmdbKind kind,
    int id, {
    String language = 'en-US',
    String? imageLanguage,
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final logoLanguage = imageLanguage ?? language;
    final images = _endpoints.images;
    return _get(
      'page',
      '/${kind.name}/$id',
      {
        'language': language,
        'append_to_response': switch (kind) {
          TmdbKind.movie =>
            'external_ids,images,credits,videos,release_dates,recommendations',
          TmdbKind.tv =>
            'external_ids,images,aggregate_credits,videos,content_ratings,'
                'recommendations',
        },
        'include_image_language': tmdbImageLanguages(logoLanguage),
        'include_video_language': tmdbVideoLanguages(language),
      },
      key: key,
      ttl: _cacheTimes.details,
      cancelToken: cancelToken,
      read: (data) => _titlePageOf(
        data,
        kind: kind,
        id: id,
        images: images,
        logoLanguage: logoLanguage,
      ),
    );
  }

  /// The videos on YouTube of [kind]'s title [id] in [language]:
  /// `/<kind>/<id>/videos`, in the order a page has them. Stored for
  /// [TmdbCacheTimes.details].
  ///
  /// For the trailers a page brought none of. It names its one language and
  /// nothing more, so it turns on nothing TMDB leaves unwritten. A title TMDB
  /// lacks is [TmdbNotFound].
  Future<List<TmdbVideo>> videos(
    TmdbKind kind,
    int id, {
    String language = 'en-US',
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    return _get(
      'videos',
      '/${kind.name}/$id/videos',
      {'language': language},
      key: key,
      ttl: _cacheTimes.details,
      cancelToken: cancelToken,
      read: (data) => _videosOf(_listOf(_objectOf(data), 'results')),
    );
  }

  /// What [kind]'s title [id] is, and what TMDB recommends after it, named in
  /// [language]: `/<kind>/<id>` with `recommendations` appended, the first page of
  /// them, twenty at most. Stored for [TmdbCacheTimes.related].
  ///
  /// It is a small part of what [page] brings: "For you" asks it for twenty titles
  /// in a row (batch 2, part E). A title TMDB lacks is [TmdbNotFound].
  Future<TmdbRelated> related(
    TmdbKind kind,
    int id, {
    String language = 'en-US',
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final images = _endpoints.images;
    return _get(
      'related',
      '/${kind.name}/$id',
      {'language': language, 'append_to_response': 'recommendations'},
      key: key,
      ttl: _cacheTimes.related,
      cancelToken: cancelToken,
      read: (data) => _relatedOf(data, kind: kind, id: id, images: images),
    );
  }

  /// Season [seasonNumber] of the series [tvId], in [language]:
  /// `/tv/<id>/season/<n>` (Ruling 3A-17). Stored for
  /// [TmdbCacheTimes.season].
  ///
  /// Its episodes come in TMDB's order, each with its still. One without a
  /// number is left out, and one without its season's number is of the
  /// season asked. A season TMDB lacks is [TmdbNotFound].
  Future<TmdbSeasonDetails> season(
    int tvId,
    int seasonNumber, {
    String language = 'en-US',
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    final images = _endpoints.images;
    return _get(
      'season',
      '/tv/$tvId/season/$seasonNumber',
      {'language': language},
      key: key,
      ttl: _cacheTimes.season,
      cancelToken: cancelToken,
      read: (data) =>
          _seasonOf(data, tvId: tvId, number: seasonNumber, images: images),
    );
  }

  /// The title whose IMDb id is [imdbId]: `/find/<imdb id>` with
  /// `external_source=imdb_id` (Ruling 3A-17). Stored for
  /// [TmdbCacheTimes.find].
  ///
  /// Once the key is read, an id that is not `tt` and digits finds nothing,
  /// asked of nobody. Of what TMDB finds, a film comes first, then a series,
  /// then the series of an episode, whose IMDb id answers in a list of its
  /// own; with [prefer] [TmdbKind.tv], a series first, then an episode's
  /// series, then a film. Null when TMDB finds none, as it answers an id it
  /// knows nothing of.
  Future<TmdbRef?> find(
    String imdbId, {
    TmdbKind? prefer,
    CancelToken? cancelToken,
  }) async {
    final key = _key();
    if (!_imdbId.hasMatch(imdbId)) return null;
    return _get(
      'find',
      '/find/$imdbId',
      {'external_source': 'imdb_id'},
      key: key,
      ttl: _cacheTimes.find,
      cancelToken: cancelToken,
      read: (data) => _refOf(data, prefer: prefer),
    );
  }

  /// Asks TMDB whether it takes this client's key: `/authentication`, which is
  /// there for that. It ends when TMDB does.
  ///
  /// A wrong key is [TmdbRefused], and an answer that says neither yes nor no is
  /// [TmdbUnreadable]. The question is asked once, stored nowhere and shared with
  /// nobody: two keys' questions look alike to the cache.
  Future<void> checkKey({CancelToken? cancelToken}) async => _get(
    'key',
    '/authentication',
    const {},
    key: _key(),
    alone: true,
    cancelToken: cancelToken,
    read: (data) {
      if (_objectOf(data)['success'] == true) return;
      throw const FormatException('The answer is neither yes nor no.');
    },
  );

  /// Empties the suggestions' memo at [MemoryPressureLevel.critical], and
  /// keeps it at [MemoryPressureLevel.background] (Ruling 3A-11).
  void onMemoryPressure(MemoryPressureLevel level) {
    switch (level) {
      case MemoryPressureLevel.critical:
        _suggestions.clear();
      case MemoryPressureLevel.background:
        // A quick return to the app finds what it typed still suggested.
        break;
    }
  }

  /// How many answers the client keeps in memory: its suggestions'.
  int get cachedEntries => _suggestions.length;

  /// What the answers the client keeps in memory weigh, by the memo's rule.
  int get cachedBytes => _suggestions.bytes;

  /// Whether there is a key to ask with (Ruling 3G-5): the key read as each
  /// call reads it, trimmed, its truth value alone kept. It sends nothing and
  /// logs nothing, so a screen can leave out what would only meet
  /// [TmdbNoKey]: Search's TMDB section, say.
  bool get hasKey => _apiKey().trim().isNotEmpty;

  /// The key, read once and trimmed: what every call does first. Empty is
  /// [TmdbNoKey], thrown before anything else (Ruling 3A-13).
  String _key() {
    final key = _apiKey().trim();
    if (key.isEmpty) throw const TmdbNoKey();
    return key;
  }

  /// The request core: asks [path] with [query] and [key], the call's one
  /// reading of the key, and gives [read]'s reading of the answer. [call] is
  /// the log's word for the call. [ttl] stores the answer in drift for that
  /// long; without it nothing is stored, and [notBefore] and [staleIfError],
  /// which are [list]'s, mean nothing. One that goes [alone] is sent once, and
  /// joins no other request.
  Future<T> _get<T>(
    String call,
    String path,
    Map<String, String> query, {
    required String key,
    required T Function(Object? data) read,
    Duration? ttl,
    DateTime? notBefore,
    bool staleIfError = true,
    bool alone = false,
    CancelToken? cancelToken,
  }) async {
    // dio keeps a request's options on the token it is given, and builds a
    // cancel's error from them, so it gets a token of the call's own: the
    // caller's never holds the address, whose query holds the key (M3). The
    // caller's cancel reaches the call's token while the call runs, through
    // `linkCancel`'s listener, whose closure holds nothing else of the call's;
    // after it, the caller's token reaches nothing of the call.
    final token = CancelToken();
    final unlink = linkCancel(cancelToken, token);
    try {
      final address = Uri.parse('${_endpoints.api}$path')
          .replace(queryParameters: {...query, 'api_key': key});
      final options = Options(
        extra: {
          ...skipClearanceExtra,
          SkyNetExtra.cacheKey: tmdbCacheKey(address),
          if (alone) ...const {
            SkyNetExtra.noRetry: true,
            SkyNetExtra.noCoalesce: true,
          },
          if (ttl != null)
            SkyNetExtra.cache: HttpCachePolicy(
              ttl: ttl,
              staleIfError: staleIfError,
              notBefore: notBefore,
              storeIf: _isJsonObject,
            ),
        },
      );
      final response = await _dio().getUri<Object?>(
        address,
        options: options,
        cancelToken: token,
      );
      return read(response.data);
    } catch (error, stackTrace) {
      final (outcome, failure) = _tmdbOutcomeOf(error);
      logFailure(_log, 'tmdb', call, outcome);
      Error.throwWithStackTrace(failure, stackTrace);
    } finally {
      unlink();
    }
  }
}

/// Page [asked] of the titles of [kind] in [data], an answer that lists somebody's
/// own, with their art on [images]. Titles for adults are left out, as every list
/// of [TmdbClient]'s leaves them out. For the account's client: the package doesn't
/// export it. An answer that is no page is a [FormatException].
TmdbPage<TmdbListItem> tmdbTitlesOf(
  Object? data, {
  required TmdbKind kind,
  required int asked,
  required String images,
}) => _pageOf(
  data,
  asked: asked,
  items: (results) => _itemsOf(
    [
      for (final result in results)
        if (result case {'adult': true}) ...[] else result,
    ],
    kind,
    images,
  ),
);

/// The key drift keeps [uri]'s answer under (Ruling 3A-14):
/// `'GET <address>'`, the address without `api_key` and without discover's
/// date bounds, `release_date.lte` and `first_air_date.lte`, and with its
/// other query parameters sorted by name, a repeated one keeping its values'
/// order.
///
/// So the key holds no secret, a key changed between two calls finds the same
/// answer, and a discover answer stored one day stands in the next, whose
/// bound is a day on. A bound a day old is harmless under a list's 3 hours.
String tmdbCacheKey(Uri uri) {
  final kept = [
    for (final MapEntry(:key, :value) in uri.queryParametersAll.entries)
      if (!_unkeyed.contains(key)) MapEntry(key, value),
  ]..sort((a, b) => a.key.compareTo(b.key));
  final address = Uri(
    scheme: uri.scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
    queryParameters: kept.isEmpty
        ? null
        : {for (final MapEntry(:key, :value) in kept) key: value},
  );
  return 'GET $address';
}

/// An IMDb id `find` asks after: `tt` and digits, nothing before or after.
final RegExp _imdbId = RegExp(r'^tt\d+$');

/// The query parameters [tmdbCacheKey] leaves out: the key, and discover's
/// date bounds, which change at local midnight.
const Set<String> _unkeyed = {
  'api_key',
  'release_date.lte',
  'first_air_date.lte',
};

/// Whether drift may keep an answer TMDB gave, by its [body] and [headers]:
/// JSON by its content type, and an object, its first byte past white space
/// a `{` (the review of Task 3A-4, concern 4).
///
/// sky_net stores a 200 before the client reads it, and the store keeps a row
/// until it expires: a page from a proxy or a CDN, or an answer that is no
/// object, would answer `unreadable` for the call's whole age, 7 days for
/// genres. Kept out, the next call asks again. A JSON object of the wrong
/// shape, which would be TMDB's own bug, is still stored.
bool _isJsonObject(Uint8List body, Map<String, List<String>> headers) {
  if (!_isJson(headers)) return false;
  for (final byte in body) {
    if (byte == 0x7B) return true;
    if (!_blank.contains(byte)) return false;
  }
  return false;
}

/// Whether [headers] give a JSON content type: `application/json`, or a type
/// ending `+json`, whatever its parameters, such as a charset.
bool _isJson(Map<String, List<String>> headers) {
  for (final MapEntry(:key, :value) in headers.entries) {
    if (key.toLowerCase() != 'content-type') continue;
    final type = value.firstOrNull?.split(';').first.trim().toLowerCase();
    return type == 'application/json' || (type?.endsWith('+json') ?? false);
  }
  return false;
}

/// The bytes JSON allows as white space: tab, line feed, carriage return and
/// space.
const Set<int> _blank = {0x09, 0x0A, 0x0D, 0x20};

/// [error] as the client logs it and throws it: `metadataOutcomeOf`'s outcome
/// with [_failureOf]'s failure for it, but for one row (plan 3F, Rulings 3F-7
/// and 3F-35).
///
/// A `refused` outcome whose answer is a 403 is no bot check, since the shared
/// triage reads a bot check's 403 as offline before its refused row; and TMDB
/// refuses a key with a 401. So it is a network or a region refusing TMDB:
/// `offline` for the log, as an outage is, and [TmdbBlocked] for the throw. A
/// 401 stays [TmdbRefused]. The shared triage keeps its row, for AniList's and
/// Trakt's 403s.
(MetadataOutcome, Exception) _tmdbOutcomeOf(Object error) {
  final outcome = metadataOutcomeOf(error);
  if (outcome.kind == MetadataOutcomeKind.refused &&
      error is DioException &&
      error.response?.statusCode == 403) {
    return (
      const MetadataOutcome(MetadataOutcomeKind.offline),
      const TmdbBlocked(),
    );
  }
  return (outcome, _failureOf(outcome));
}

/// The failure the client throws for [outcome]: one of [TmdbFailure]'s kinds,
/// or [MetadataCancelled] for a cancel.
Exception _failureOf(MetadataOutcome outcome) => switch (outcome.kind) {
  MetadataOutcomeKind.cancelled => const MetadataCancelled(),
  MetadataOutcomeKind.refused => const TmdbRefused(),
  MetadataOutcomeKind.rateLimited => TmdbRateLimited(
    retryAfter: outcome.retryAfter,
  ),
  MetadataOutcomeKind.offline => const TmdbOffline(),
  MetadataOutcomeKind.notFound => const TmdbNotFound(),
  MetadataOutcomeKind.unreadable => const TmdbUnreadable(),
};

/// What a memo entry's suggestions weigh: the list and each title.
int _weighTitles(List<String> titles) =>
    listWeight(titles.length) +
    titles.fold(0, (sum, title) => sum + stringWeight(title));
