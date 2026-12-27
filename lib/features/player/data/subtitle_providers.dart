import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:skystream/common/accounts/service_check.dart';

import '../domain/entity/subtitle_model.dart';
import '../domain/subtitle_archive.dart';
import '../domain/subtitle_source_fault.dart';

/// What a search at [source] comes to that ended in [error]: nothing found, or
/// a [SubtitleSourceFault], thrown. [refusal] is the one of [serviceCheckOf].
///
/// Nothing of [error] is printed: its words may hold the address, and SubDL's
/// addresses hold the key.
List<OnlineSubtitle> _endOf(
  Object error,
  String source, {
  required ServiceRefusal? Function(int status) refusal,
}) {
  if (error is! DioException) {
    // An answer that isn't built the way this service builds it.
    if (kDebugMode) print("[$source] Unreadable answer: ${error.runtimeType}");
    throw SubtitleSourceFault(
      source,
      const ServiceNotChecked(ServiceSilence.unreadable),
    );
  }
  if (error.type == DioExceptionType.cancel) return const [];
  final check = serviceCheckOf(error, refusal: refusal);
  if (kDebugMode) {
    print("[$source] Search failed: ${error.response?.statusCode}, $check");
  }
  // It has no list by this name.
  if (error.response?.statusCode == 404 &&
      check is ServiceNotChecked &&
      check.why == ServiceSilence.unreadable) {
    return const [];
  }
  throw SubtitleSourceFault(source, check);
}

/// The no that SubDL and SubSource give to a key they don't know (2026-12-26:
/// 403 and 401).
ServiceRefusal? _keyRefusal(int status) =>
    status == 401 || status == 403 ? ServiceRefusal.key : null;

/// The player's language [code] as OpenSubtitles and SubDL take it: their
/// ISO 639-1 codes. Filipino has only an ISO 639-2 code (`fil`); both file it
/// as Tagalog.
String _twoLetterCode(String code) => code == 'fil' ? 'tl' : code;

/// The player's language [code] as SubDL files it: Brazil's Portuguese and
/// Chinese beside another language apart (2026-10-11: `pt` alone found 1
/// subtitle of Top Gun: Maverick, `br_pt,pt` 6).
String _subdlLanguages(String code) => switch (code.toLowerCase()) {
  'pt' => 'br_pt,pt',
  'zh' => 'zh,zh_bg',
  final other => _twoLetterCode(other),
};

/// The player's language [code] as OpenSubtitles files it: Chinese and
/// Portuguese only by their variants - `zh` and `pt` alone find nothing
/// (2026-10-11: Top Gun: Maverick, 7 and 12 by their variants) - sorted, as
/// its documentation asks.
String _openSubtitlesLanguages(String code) => switch (code.toLowerCase()) {
  'zh' => 'ze,zh-cn,zh-tw',
  'pt' => 'pt-br,pt-pt',
  final other => _twoLetterCode(other),
};

final _unescape = HtmlUnescape();

/// The first of [names] that says something, else [query]: a service lists
/// files with an empty name too, and a row needs one. SubSource's come as its
/// page has them, with `&amp;` for an "&" (2026-12-26).
String _nameOf(Iterable<Object?> names, String query) => names
    .expand((name) => name is Iterable ? name : [name])
    .map((name) => _unescape.convert('${name ?? ''}').trim())
    .firstWhere((name) => name.isNotEmpty, orElse: () => query);

class OpenSubtitlesProvider extends SubtitleProvider {
  final Dio _dio;
  final String? _apiKey;
  static const String baseUrl = "https://api.opensubtitles.com/api/v1";

  /// Build-time fallback key, supplied by the build rather than the source.
  ///
  /// Pass via: flutter build --dart-define=OPENSUBTITLES_API_KEY=your_key
  ///
  /// This used to be a literal in this file. A key committed to a public
  /// repository is a published key: it is in the history, in every fork and in
  /// every clone, and rotating it is the only remedy. The user's own key from
  /// Settings still takes precedence over this, exactly as before; when neither
  /// is set the provider is simply skipped, which the search flow already
  /// handles because SubDL behaves the same way without a key.
  ///
  /// Public because the Accounts screen has to answer "can this provider run
  /// at all" and must read the same define rather than a second copy of its
  /// name.
  static const String buildTimeApiKey = String.fromEnvironment(
    'OPENSUBTITLES_API_KEY',
  );

  // Auth state
  final String? _username;
  final String? _password;
  String? _token;
  DateTime? _tokenExpiry;

  /// Where requests go: [baseUrl] until a login names the account's own
  /// server - a VIP account's is another - which the documentation says the
  /// rest of the session must use.
  String _apiBase = baseUrl;

  OpenSubtitlesProvider(
    this._dio, {
    String? username,
    String? password,
    String? apiKey,
    super.appVersion,
  }) : _username = username,
       _password = password,
       _apiKey = apiKey;

  /// Whether a person gave a name and a password for it.
  bool get _hasSignIn =>
      (_username?.isNotEmpty ?? false) && (_password?.isNotEmpty ?? false);

  /// Whether it said no to them. It answers searches all the same, and gives
  /// the few files a day that it gives without a sign-in.
  bool _isSignInRefused = false;

  String get _effectiveApiKey =>
      (_apiKey != null && _apiKey!.isNotEmpty) ? _apiKey! : buildTimeApiKey;

  Future<void> _loginIfNeeded() async {
    if (!_hasSignIn) {
      if (kDebugMode) {
        print("[OpenSubtitles] Skipping login: Credentials not set.");
      }
      return;
    }
    // The same name and password get the same no: others come with a new
    // provider.
    if (_isSignInRefused) return;

    // Token is valid for 24 hours. We re-login if it's missing or expiring in < 5 mins.
    if (_token != null &&
        _tokenExpiry != null &&
        _tokenExpiry!.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      return;
    }

    try {
      final response = await _dio.post<dynamic>(
        "$baseUrl/login",
        data: {'username': _username, 'password': _password},
        options: Options(
          headers: {
            ...commonHeaders,
            'Content-Type': 'application/json',
            'Api-Key': _effectiveApiKey,
          },
        ),
      );

      if (response.data != null && response.data['token'] != null) {
        _token = response.data?['token'] as String?;
        final host = response.data?['base_url'];
        if (host is String && host.isNotEmpty) {
          final origin = host.startsWith('http') ? host : 'https://$host';
          _apiBase = origin.endsWith('/api/v1') ? origin : '$origin/api/v1';
        }
        _tokenExpiry = DateTime.now().add(
          const Duration(hours: 23),
        ); // OS tokens last 24h
        if (kDebugMode) print("[OpenSubtitles] Signed in.");
      }
    } catch (e) {
      final status = e is DioException ? e.response?.statusCode : null;
      if (status == 401) _isSignInRefused = true;
      if (kDebugMode) {
        print("[OpenSubtitles] Sign-in failed: ${e.runtimeType}, $status");
      }
    }
  }

  /// Verifies if the credentials are valid by performing a login.
  Future<bool> verifyCredentials() async {
    if (!_hasSignIn) return false;
    try {
      final response = await _dio.post<dynamic>(
        "$baseUrl/login",
        data: {'username': _username, 'password': _password},
        options: Options(
          headers: {
            ...commonHeaders,
            'Content-Type': 'application/json',
            'Api-Key': _effectiveApiKey,
          },
        ),
      );
      return response.data != null && response.data['token'] != null;
    } catch (e) {
      return false;
    }
  }

  @override
  String get name => "OpenSubtitles";

  @override
  String get idPrefix => "opensubtitles";

  @override
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async {
    // No key, no request. The key now comes from the build or the viewer's
    // own Settings entry rather than from a literal in this file, so a build
    // with neither must degrade the way SubDL already does - return nothing
    // and let the other providers answer - rather than send an empty Api-Key
    // header and surface the 401 as "search failed".
    if (_effectiveApiKey.isEmpty) return const <OnlineSubtitle>[];
    if (kDebugMode) {
      print(
        "[OpenSubtitles] Search: query=$query, imdb=$imdbId, lang=$language",
      );
    }
    try {
      final String langTag = _twoLetterCode(language ?? "en");

      // As the documentation asks: an episode by its show's id with the
      // season and episode, ids without leading zeros, the text in lower
      // case and the parameters in alphabetical order - or the search is
      // redirected first.
      final params = SplayTreeMap<String, dynamic>();
      params['languages'] = _openSubtitlesLanguages(language ?? "en");
      final episodic =
          isFilm == false ||
          (season != null && season > 0) ||
          (episode != null && episode > 0);
      final imdb = imdbId == null
          ? null
          : int.tryParse(imdbId.replaceAll('tt', ''));
      if (imdb != null) {
        params[episodic ? 'parent_imdb_id' : 'imdb_id'] = imdb;
      } else if (tmdbId != null) {
        params[episodic ? 'parent_tmdb_id' : 'tmdb_id'] = tmdbId;
      } else {
        params['query'] = query.toLowerCase();
      }

      if (season != null && season > 0) params['season_number'] = season;
      if (episode != null && episode > 0) params['episode_number'] = episode;

      await _loginIfNeeded();

      final Map<String, String> headers = {
        ...commonHeaders,
        'Api-Key': _effectiveApiKey,
      };

      if (_token != null) {
        headers['Authorization'] = 'Bearer $_token';
      }

      try {
        final response = await _dio.get<dynamic>(
          "$_apiBase/subtitles",
          queryParameters: params,
          cancelToken: cancelToken,
          options: Options(headers: headers),
        );

        if (response.data == null || response.data['data'] == null) return [];

        final List<dynamic> results = response.data['data'] as List;
        if (kDebugMode) {
          debugPrint("[OpenSubtitles] Found ${results.length} results.");
        }

        return results.map((dynamic item) {
          final attr = (item as Map)['attributes'] as Map<String, dynamic>;
          final files = attr['files'] as List;
          final file = files.isNotEmpty ? files.first as Map : null;
          final featureDetails = attr['feature_details'] as Map?;

          final name = _nameOf([
            attr['release'],
            featureDetails?['title'],
            featureDetails?['movie_name'],
          ], query);

          return OnlineSubtitle(
            id: file != null
                ? file['file_id'].toString()
                : item['id'].toString(),
            name: name,
            language: (attr['language'] as String?) ?? langTag,
            source: this.name,
            downloadUrl: "", // Requires getDownloadUrl
            isHearingImpaired: (attr['hearing_impaired'] as bool?) ?? false,
            metadata: {'file_id': file != null ? file['file_id'] : null},
          );
        }).toList();
      } on DioException catch (e) {
        // If 401/403, our token might be invalid. Clear and retry once.
        if (_hasSignIn &&
            (e.response?.statusCode == 401 || e.response?.statusCode == 403)) {
          if (kDebugMode) {
            print(
              "[OpenSubtitles] Refused (${e.response?.statusCode}). Signing in again...",
            );
          }
          _token = null;
          _tokenExpiry = null;
          await _loginIfNeeded();

          // Refresh headers with new token
          final Map<String, String> retryHeaders = {
            ...commonHeaders,
            'Api-Key': _effectiveApiKey,
          };
          if (_token != null) {
            retryHeaders['Authorization'] = 'Bearer $_token';
          }

          final retryResponse = await _dio.get<dynamic>(
            "$_apiBase/subtitles",
            queryParameters: params,
            cancelToken: cancelToken,
            options: Options(headers: retryHeaders),
          );

          if (retryResponse.data == null ||
              retryResponse.data['data'] == null) {
            return [];
          }

          final List<dynamic> results = retryResponse.data['data'] as List;
          return results.map((dynamic item) {
            final attr = (item as Map)['attributes'] as Map<String, dynamic>;
            final files = attr['files'] as List;
            final file = files.isNotEmpty ? files.first as Map : null;
            return OnlineSubtitle(
              id: file != null
                  ? file['file_id'].toString()
                  : item['id'].toString(),
              name: _nameOf([attr['release']], query),
              language: (attr['language'] as String?) ?? langTag,
              source: name,
              downloadUrl: "",
              isHearingImpaired: (attr['hearing_impaired'] as bool?) ?? false,
              metadata: {'file_id': file != null ? file['file_id'] : null},
            );
          }).toList();
        }
        rethrow;
      }
    } catch (e) {
      return _endOf(e, name, refusal: _refusal);
    }
  }

  /// What this service's no means: 401 to the sign-in, 403 to the key. A no to
  /// the app's own key, or to nobody's sign-in, says nothing of what a person
  /// typed.
  ServiceRefusal? _refusal(int status) => switch (status) {
    401 when _hasSignIn => ServiceRefusal.signIn,
    403 when _apiKey?.isNotEmpty ?? false => ServiceRefusal.key,
    _ => null,
  };

  @override
  Future<String?> getDownloadUrl(OnlineSubtitle subtitle) async {
    final fileId = subtitle.metadata?['file_id'];
    if (fileId == null) return null;

    try {
      await _loginIfNeeded();
      final Map<String, String> headers = {
        ...commonHeaders,
        'Content-Type': 'application/json',
        'Api-Key': _effectiveApiKey,
      };
      if (_token != null) {
        headers['Authorization'] = 'Bearer $_token';
      }

      final response = await _dio.post<dynamic>(
        "$_apiBase/download",
        data: {'file_id': fileId},
        options: Options(headers: headers),
      );

      if (response.data != null && response.data?['link'] != null) {
        return response.data?['link'] as String?;
      }
    } on DioException catch (e) {
      // 406 is this service's word for a day's number of files that is used up.
      // It is soon used up without a sign-in, so one that is refused comes
      // first.
      final check = switch (e.response?.statusCode) {
        406 when _isSignInRefused => const ServiceRefused(
          ServiceRefusal.signIn,
        ),
        406 => const ServiceNotChecked(ServiceSilence.tooOften),
        _ => serviceCheckOf(e, refusal: _refusal),
      };
      if (kDebugMode) print("[OpenSubtitles] Download failed: $check");
      final fault = SubtitleSourceFault(name, check);
      if (fault.needsPerson) throw fault;
    } catch (e) {
      // An answer that isn't built the way this service builds it.
      if (kDebugMode) print("[OpenSubtitles] No address: ${e.runtimeType}");
    }
    return null;
  }

  @override
  Map<String, String> getDownloadHeaders(OnlineSubtitle subtitle) {
    // OpenSubtitles download links are CDN URLs that don't need auth headers
    return commonHeaders;
  }
}

/// Provider for SubDL.com.
class SubDLProvider extends SubtitleProvider {
  final Dio _dio;
  static const String baseUrl = "https://api.subdl.com/api/v1/subtitles";
  static const String downloadBaseUrl = "https://dl.subdl.com";
  static const String authUrl = "https://apiold.subdl.com";
  String? _apiKey;
  String? _email;
  String? _password;

  SubDLProvider(
    this._dio, {
    String? apiKey,
    String? email,
    String? password,
    super.appVersion,
  }) : _apiKey = apiKey,
       _email = email,
       _password = password;

  String? get searchApiKey => _apiKey;

  @override
  String get name => "SubDL";

  @override
  String get idPrefix => "subdl";

  @override
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async {
    try {
      if (_apiKey == null || _apiKey!.isEmpty) {
        if (kDebugMode) print("[SubDL] Skipping search: API Key not set.");
        return [];
      }

      final String langCode = _twoLetterCode(language ?? "en");
      final bool isEpisodic = season != null && season > 0;
      final kind = isFilm == true
          ? 'movie'
          : isFilm == false || isEpisodic || (episode ?? 0) > 0
          ? 'tv'
          : null;
      final Map<String, dynamic> params = {
        'api_key': _apiKey!,
        'languages': _subdlLanguages(language ?? "en"),
        // The most SubDL gives at once. Its default of ten was often all
        // season packs and nothing of the episode itself.
        'subs_per_page': 30,
      };

      if (imdbId != null) {
        params['imdb_id'] = imdbId.startsWith('tt') ? imdbId : 'tt$imdbId';
      } else if (tmdbId != null) {
        params['tmdb_id'] = tmdbId;
        // SubDL finds nothing by a number that a film and a series share, as
        // The Matrix' (603), unless it is told which is meant.
        if (kind != null) params['type'] = kind;
      } else {
        params['film_name'] = query;
        if (kind == 'tv') params['type'] = kind;
      }

      if (isEpisodic) params['season_number'] = season;
      if (episode != null && episode > 0) params['episode_number'] = episode;

      if (kDebugMode) {
        print("[SubDL] Search: query=$query, imdb=$imdbId, lang=$langCode");
      }

      Future<dynamic> ask(Map<String, dynamic> params) async =>
          (await _dio.get<dynamic>(
            baseUrl,
            queryParameters: params,
            cancelToken: cancelToken,
            options: Options(
              headers: commonHeaders,
              receiveTimeout: const Duration(seconds: 10),
              sendTimeout: const Duration(seconds: 10),
            ),
          )).data;

      var answer = await ask(params);
      if (params.containsKey('film_name') &&
          kind == 'movie' &&
          _titleOf(answer)?.type == 'tv') {
        // By a name alone SubDL gives a series before a film, as with Fargo.
        // The film is taken where there is one of just this name: for "Breaking
        // Bad" SubDL's nearest film is another one. Without an answer to this
        // the first one stands.
        try {
          final film = await ask({...params, 'type': 'movie'});
          if (_isNamed(_titleOf(film)?.name, query)) answer = film;
        } on DioException catch (e) {
          if (e.type == DioExceptionType.cancel) rethrow;
        }
      }

      if (params.containsKey('film_name') &&
          kind == 'tv' &&
          _titleOf(answer) == null) {
        // An extension may send a film as the first episode of a series.
        try {
          answer = await ask({...params}..remove('type'));
        } on DioException catch (e) {
          if (e.type == DioExceptionType.cancel) rethrow;
        }
      }

      final List<dynamic> data = _subtitlesOf(answer);
      if (kDebugMode) debugPrint("[SubDL] Found ${data.length} results.");

      final exact = <OnlineSubtitle>[];
      final packs = <OnlineSubtitle>[];
      for (final item in data.whereType<Map<dynamic, dynamic>>()) {
        final fit = _fits(item, episode);
        if (fit == _Fit.other) continue;
        final String rawUrl = (item['url'] as String?) ?? "";
        // SubDL returns relative paths like /subtitle/123.zip
        // Must prepend the download CDN base URL
        final String fullUrl = rawUrl.isNotEmpty
            ? "$downloadBaseUrl${rawUrl.startsWith('/') ? rawUrl : '/$rawUrl'}"
            : "";
        final release = _nameOf([
          item['release_name'],
          item['fileName'],
        ], query);
        final subtitle = OnlineSubtitle(
          // SubDL gives its results no id: the file's name in its download
          // path is each one's own.
          id: _idOf(rawUrl) ?? release,
          name: release,
          language: (item['language'] as String?) ?? langCode,
          source: name,
          downloadUrl: fullUrl,
          isHearingImpaired: item['hi'] == true || item['hi'] == 1,
          metadata: {'url': fullUrl},
        );
        (fit == _Fit.exact ? exact : packs).add(subtitle);
      }
      return [..._titleFirst(exact, query), ..._titleFirst(packs, query)];
    } on SubtitleSourceFault {
      rethrow;
    } catch (e) {
      return _endOf(e, name, refusal: _keyRefusal);
    }
  }

  /// [found] with those first whose name holds the longest word of [title], the
  /// rest behind them: under some titles SubDL lists whatever was uploaded
  /// there, and 23 of The Matrix's first thirty are songs (2026-12-26). None is
  /// left out, as a name in another language is no fault.
  static Iterable<OnlineSubtitle> _titleFirst(
    List<OnlineSubtitle> found,
    String title,
  ) {
    final word = title
        .toLowerCase()
        .split(_betweenWords)
        .reduce((a, b) => b.length > a.length ? b : a);
    bool named(OnlineSubtitle one) => one.name.toLowerCase().contains(word);
    return [...found.where(named), ...found.where((one) => !named(one))];
  }

  /// The subtitles in SubDL's [answer]. It says "can't find movie or tv" with a
  /// status of 200 where it doesn't know the title. Any other failure that it
  /// answers so is none that says "nothing found": nobody has seen what it says
  /// once the day's number of requests is used up (2026-12-26).
  List<dynamic> _subtitlesOf(dynamic answer) {
    if (answer is Map && answer['status'] == true) {
      return (answer['subtitles'] as List?) ?? const <dynamic>[];
    }
    final said = answer is Map ? '${answer['error'] ?? ''}' : '';
    if (_nothingWords.hasMatch(said)) return const <dynamic>[];
    throw SubtitleSourceFault(
      name,
      ServiceNotChecked(
        _limitWords.hasMatch(said)
            ? ServiceSilence.tooOften
            : ServiceSilence.unreadable,
      ),
    );
  }

  static final RegExp _nothingWords = RegExp(
    'find|found',
    caseSensitive: false,
  );

  static final RegExp _limitWords = RegExp(
    'limit|quota|too many|exceed',
    caseSensitive: false,
  );

  /// The film or series whose subtitles [answer] lists.
  static ({String? name, String? type})? _titleOf(dynamic answer) {
    final titles = answer is Map ? answer['results'] : null;
    final first = titles is List ? titles.firstOrNull : null;
    if (first is! Map) return null;
    final name = first['name'];
    final type = first['type'];
    return (
      name: name is String ? name : null,
      type: type is String ? type : null,
    );
  }

  static final RegExp _betweenWords = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  /// Whether [name] is [title], whatever stands between the words. A title may
  /// have its year behind it: `Fargo (1996)`.
  static bool _isNamed(String? name, String title) {
    if (name == null) return false;
    String plain(String text) =>
        text.toLowerCase().replaceAll(_betweenWords, ' ').trim();
    final wanted = plain(title);
    return plain(name) == wanted ||
        plain(name) == wanted.replaceFirst(RegExp(r' (19|20)\d\d$'), '');
  }

  /// The name of the file [url] downloads - `3602674-8520054` of
  /// `/subtitle/3602674-8520054.zip?api_key=…` - or null.
  static String? _idOf(String url) {
    final file = (Uri.tryParse(url)?.path ?? '').split('/').last;
    final dot = file.lastIndexOf('.');
    final id = dot > 0 ? file.substring(0, dot) : file;
    return id.isEmpty ? null : id;
  }

  /// How a result of an [episode]'s search fits it. SubDL lists the season's
  /// other episodes too (2026-10-11: Breaking Bad S02E05 came with two of
  /// E01 and 21 season packs beside its own six): one naming an episode must
  /// name this one, a range must take it in, and one naming none is a pack,
  /// kept for its file of the episode.
  static _Fit _fits(Map<dynamic, dynamic> item, int? episode) {
    if (episode == null || episode <= 0) return _Fit.pack;
    final own = item['episode'];
    if (own is int && own > 0) return own == episode ? _Fit.exact : _Fit.other;
    final from = item['episode_from'];
    final to = item['episode_end'];
    if (from is int && to is int && from > 0 && to >= from) {
      return episode >= from && episode <= to ? _Fit.pack : _Fit.other;
    }
    return _Fit.pack;
  }

  @override
  Future<String?> getDownloadUrl(OnlineSubtitle subtitle) async {
    return subtitle.metadata?['url'] as String?;
  }

  @override
  Map<String, String> getDownloadHeaders(OnlineSubtitle subtitle) {
    return commonHeaders;
  }

  /// The address of a file holds the key.
  @override
  ServiceRefusal? fileRefusal(int status) => _keyRefusal(status);

  /// Verifies if the API key is valid by performing a dummy search.
  Future<bool> verifyKey() async {
    if (_apiKey != null && _apiKey!.isNotEmpty) {
      try {
        final response = await _dio.get<dynamic>(
          baseUrl,
          queryParameters: {
            'api_key': _apiKey!,
            'film_name': 'Inception',
            'languages': 'en',
          },
          options: Options(headers: commonHeaders),
        );
        final bool isValid =
            response.data != null && response.data?['status'] == true;
        return isValid;
      } catch (e) {
        if (kDebugMode) print("[SubDL] Key check failed: ${e.runtimeType}");
        // Fall through to login if key fails
      }
    }

    if (_email != null && _password != null) {
      return (await login(_email!, _password!)).key != null;
    }

    return false;
  }

  /// Authenticats with SubDL using Email/Password and fetches the user's API key.

  Future<({String? key, String? error})> login(
    String email,
    String password,
  ) async {
    try {
      // 1. Post to login
      final loginResponse = await _dio.post<Map<String, dynamic>>(
        "$authUrl/login",
        data: {'email': email, 'password': password},
      );

      if (kDebugMode) {
        print("[SubDL] Login Status: ${loginResponse.statusCode}");
      }

      if (loginResponse.data == null || loginResponse.data?['token'] == null) {
        final errorMsg =
            loginResponse.data?['error'] ?? "Login failed. Check credentials.";
        if (kDebugMode) print("[SubDL] The sign-in was refused.");
        return (key: null as String?, error: errorMsg as String?);
      }

      final String jwtToken = loginResponse.data?['token'] as String;

      // 2. Fetch API Key
      final apiResponse = await _dio.get<Map<String, dynamic>>(
        "$authUrl/user/userApi",
        options: Options(
          headers: {
            'Authorization': 'Bearer $jwtToken',
            'Accept': 'application/json',
          },
        ),
      );

      if (apiResponse.data != null && apiResponse.data?['api_key'] != null) {
        _apiKey = apiResponse.data?['api_key'] as String?;
        _email = email;
        _password = password;
        if (kDebugMode) print("[SubDL] Signed in, and the key is there.");
        return (key: _apiKey, error: null);
      }
    } catch (e) {
      if (kDebugMode) print("[SubDL] Sign-in failed: ${e.runtimeType}");
    }
    return (key: null as String?, error: "Authentication failed." as String?);
  }
}

/// How a SubDL result fits the episode searched for: its own subtitle, one
/// of its season's packs, or another episode's.
enum _Fit { exact, pack, other }

/// Provider for SubSource.net.
/// Supports dual-mode: keyless (the site's own API) and authenticated (v1).
class SubSourceProvider extends SubtitleProvider {
  final Dio _dio;
  static const String baseUrlV1 = "https://api.subsource.net/api/v1";

  /// The API subsource.net's own pages use, which needs no key. The keyless
  /// endpoints SkyStream used before (`/api/searchMovie` and the rest) answer
  /// 404 since 2026.
  static const String baseUrlSite = "https://api.subsource.net/v1";

  /// V1 lists twenty subtitles at a time unless asked for more, a hundred at
  /// most (2026-10-11: The Matrix has 134 in English); a search reads up to
  /// [_maxPages] of them.
  static const int _pageSize = 100;
  static const int _maxPages = 5;
  final String? _apiKey;

  SubSourceProvider(this._dio, {String? apiKey, super.appVersion})
    : _apiKey = apiKey;

  @override
  String get name => "SubSource";

  @override
  String get idPrefix => "subsource";

  String _parseString(dynamic value, String defaultValue) {
    if (value == null) return defaultValue;
    if (value is String) return value;
    if (value is Iterable && value.isNotEmpty) return value.first.toString();
    return value.toString();
  }

  /// The one of [releases], the names a subtitle has, by which it fits, and
  /// whether it is a pack. Neither SubSource endpoint filters by episode, so both
  /// paths look for it in the names: see [releaseFor].
  ///
  /// The list [isOfSeason] where the site has it of that season alone: without a
  /// key always, with one where the show's entry is the season's. There a name
  /// that says no season fits as well. Without an episode everything fits that
  /// doesn't name another season, and in such a list even that, as the site put
  /// it there.
  static ({String name, bool isPack})? _fit(
    Iterable<String> releases, {
    required bool isOfSeason,
    int? season,
    int? episode,
  }) {
    final wanted = (season ?? 0) > 0 ? season : null;
    if (episode != null && episode > 0) {
      return releaseFor(
        releases,
        episode: episode,
        season: wanted,
        isOfSeason: isOfSeason,
      );
    }
    for (final name in releases) {
      final named = wanted == null ? null : seasonOf(name);
      if (named == null || named == wanted) return (name: name, isPack: false);
    }
    return isOfSeason && releases.isNotEmpty
        ? (name: releases.first, isPack: false)
        : null;
  }

  /// The search result to list subtitles for: the best match's entry for
  /// [season] when its show is listed once per season, as SubSource lists
  /// them - each season its own id, and /subtitles only ever sees the one id
  /// asked for. Taking the first entry found subtitles for season one alone.
  ///
  /// Only the same show's seasons are considered ([_meant]): a text search
  /// lists other shows too, and their season [season] is no answer. The first
  /// entry otherwise - a film, or a show listed once.
  static Map<dynamic, dynamic>? _entryForSeason(
    List<dynamic> listed,
    String? title,
    int? season,
    bool? isFilm,
  ) {
    final entries = _meant(listed, title, isFilm);
    final wanted = season != null && season > 0 ? season : null;
    return entries
            .where(
              (e) => wanted != null && int.tryParse('${e['season']}') == wanted,
            )
            .firstOrNull ??
        entries.firstOrNull;
  }

  /// Those of [listed] that go by [title], or by the first one's name where
  /// none does or no title was asked for. A film and a show may have one name,
  /// as Fargo: of the two it is the one that [isFilm] means, as far as the
  /// entries name their `type`. One of another name is another title, whatever
  /// its kind.
  static List<Map<dynamic, dynamic>> _meant(
    List<dynamic> listed,
    String? title,
    bool? isFilm,
  ) {
    final entries = listed.whereType<Map<dynamic, dynamic>>();
    List<Map<dynamic, dynamic>> named(String? name) => [
      for (final entry in entries)
        if ('${entry['title']}'.trim().toLowerCase() ==
            name?.trim().toLowerCase())
          entry,
    ];
    var meant = title == null ? const <Map<dynamic, dynamic>>[] : named(title);
    if (meant.isEmpty) meant = named('${entries.firstOrNull?['title']}');
    final ofKind = [
      for (final entry in meant)
        if (isFilm == null ||
            entry['type'] == null ||
            (entry['type'] == 'movie') == isFilm)
          entry,
    ];
    return ofKind.isEmpty ? meant : ofKind;
  }

  /// Neither SubSource path has a TMDb parameter: [tmdbId] is ignored, so a
  /// TMDb-only target is a plain title search here (`searchType=text` on V1,
  /// `searchMovie` by title keyless). IMDb ids are sent with their `tt`
  /// prefix. [episode] is applied client-side by release name on both paths,
  /// and on V1 so is [season] (its `/subtitles` endpoint has no season
  /// parameter, so it returns every season of the show at once).
  @override
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async {
    // If API key is provided, use the v1 authenticated logic (Mode B)
    if (_apiKey != null && _apiKey!.isNotEmpty) {
      return _searchV1(
        query: query,
        imdbId: imdbId,
        season: season,
        episode: episode,
        isFilm: isFilm,
        language: language,
        cancelToken: cancelToken,
      );
    }

    // Otherwise, as the site's own pages ask (Mode A)
    return _searchKeyless(
      query: query,
      imdbId: imdbId,
      season: season,
      episode: episode,
      isFilm: isFilm,
      language: language,
      cancelToken: cancelToken,
    );
  }

  /// Original v1 implementation for authenticated users.
  Future<List<OnlineSubtitle>> _searchV1({
    required String query,
    String? imdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async {
    if (kDebugMode) {
      print("[SubSource V1] Search: query=$query, imdb=$imdbId");
    }

    try {
      final Map<String, dynamic> searchParams = {};
      if (imdbId != null) {
        searchParams['searchType'] = 'imdb';
        searchParams['imdb'] = imdbId.startsWith('tt') ? imdbId : 'tt$imdbId';
      } else {
        searchParams['searchType'] = 'text';
        searchParams['q'] = query;
      }

      final searchResponse = await _dio.get<Map<String, dynamic>>(
        "$baseUrlV1/movies/search",
        queryParameters: searchParams,
        cancelToken: cancelToken,
        options: Options(headers: {...commonHeaders, 'X-API-Key': _apiKey!}),
      );

      if (searchResponse.data == null || searchResponse.data?['data'] == null) {
        return [];
      }
      final List<dynamic> movies = searchResponse.data?['data'] as List? ?? [];
      if (movies.isEmpty) return [];

      final movie = _entryForSeason(
        movies,
        imdbId == null ? query : null,
        season,
        isFilm,
      );
      if (movie == null) return [];
      final movieId = movie['movieId'] ?? movie['id'];

      final Map<String, dynamic> subParams = {
        'movieId': movieId,
        'limit': _pageSize,
      };
      if (language != null) {
        subParams['language'] = _siteLanguages(language).join(',');
      }

      // Every page of a long list: the first twenty of Breaking Bad's second
      // season held two of E05's six.
      final subs = <dynamic>[];
      for (var page = 1; page <= _maxPages; page++) {
        final Response<Map<String, dynamic>> subsResponse;
        try {
          subsResponse = await _dio.get<Map<String, dynamic>>(
            "$baseUrlV1/subtitles",
            queryParameters: {...subParams, 'page': page},
            cancelToken: cancelToken,
            options: Options(
              headers: {...commonHeaders, 'X-API-Key': _apiKey!},
            ),
          );
        } on DioException catch (e) {
          // The pages before are of use without this one.
          if (page == 1 || e.type == DioExceptionType.cancel) rethrow;
          break;
        }
        final data = subsResponse.data?['data'];
        subs.addAll(
          (data is Map && data['results'] != null)
              ? data['results'] as List<dynamic>
              : (data is List ? data : const <dynamic>[]),
        );
        final pagination = subsResponse.data?['pagination'];
        final pages = pagination is Map ? pagination['pages'] : null;
        if (pages is! int || page >= pages) break;
      }

      final results = <OnlineSubtitle>[];
      final packs = <OnlineSubtitle>[];
      for (final s in subs.whereType<Map<dynamic, dynamic>>()) {
        // A subtitle lists every release it fits, and the episode may be
        // named in any of them. The V1 subtitles endpoint takes movieId +
        // language only, so both the season and the episode have to be
        // applied here.
        final raw = s['releaseInfo'] ?? s['release_name'] ?? s['file_name'];
        final names = [
          for (final n in raw is Iterable ? raw : [raw])
            if (_nameOf([n], '') case final named when named.isNotEmpty) named,
        ];
        final fit = _fit(
          names.isEmpty ? [query] : names,
          isOfSeason:
              season != null && int.tryParse('${movie['season']}') == season,
          season: season,
          episode: episode,
        );
        if (fit == null) continue;
        final subId = s['subtitleId'] ?? s['id'];
        // Labelled with the language asked for, as without a key.
        final subLang = language ?? _parseString(s['language'], "Unknown");

        (fit.isPack ? packs : results).add(
          OnlineSubtitle(
            id: subId.toString(),
            name: fit.name,
            language: subLang,
            source: name,
            downloadUrl: "$baseUrlV1/subtitles/$subId/download",
            isHearingImpaired: s['hearingImpaired'] == true || s['hi'] == 1,
            metadata: {'id': subId, 'mode': 'v1'},
          ),
        );
      }

      if (kDebugMode) {
        debugPrint(
          "[SubSource V1] Found ${results.length} results"
          "${episode != null && episode > 0 ? ' for E$episode' : ''}"
          " and ${packs.length} season packs.",
        );
      }
      return [...results, ...packs];
    } catch (e) {
      return _endOf(e, name, refusal: _keyRefusal);
    }
  }

  /// The keyless path, as subsource.net's own pages ask: a search by the tt
  /// id - or the title - names the film or show, and a show's season is a
  /// list of its own (`the-show/season-2`), so a release name need only say the
  /// episode. Results are labelled with [language], the code they were asked in,
  /// as the other providers' are.
  Future<List<OnlineSubtitle>> _searchKeyless({
    required String query,
    String? imdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async {
    final String searchStr = imdbId != null
        ? (imdbId.startsWith('tt') ? imdbId : 'tt$imdbId')
        : query;
    if (searchStr.trim().isEmpty) {
      if (kDebugMode) {
        print(
          "[SubSource Keyless] Skipping search: Query or IMDb ID required.",
        );
      }
      return [];
    }

    if (kDebugMode) {
      final logMode = imdbId != null ? "IMDb" : "Title Fallback";
      print("[SubSource Keyless] Search Start: $searchStr (Mode: $logMode)");
    }

    try {
      final searchResponse = await _dio.post<Map<String, dynamic>>(
        "$baseUrlSite/movie/search",
        data: {'query': searchStr, 'includeSeasons': true, 'limit': 15},
        cancelToken: cancelToken,
        options: Options(headers: _keylessHeaders),
      );
      final found = searchResponse.data?['results'];
      if (searchResponse.data?['success'] != true ||
          found is! List ||
          found.isEmpty) {
        return [];
      }
      final list = _keylessList(
        found,
        imdbId == null ? query : null,
        season,
        isFilm,
      );
      if (list == null) return [];

      final code = language ?? "en";
      final listResponse = await _dio.get<Map<String, dynamic>>(
        "$baseUrlSite/subtitles/$list",
        queryParameters: {
          'language': _siteLanguages(code).join(','),
          'sort_by_date': 'false',
        },
        cancelToken: cancelToken,
        options: Options(headers: _keylessHeaders),
      );
      final subs = listResponse.data?['subtitles'];
      if (subs is! List) return [];

      final results = <OnlineSubtitle>[];
      final packs = <OnlineSubtitle>[];
      for (final s in subs.whereType<Map<dynamic, dynamic>>()) {
        if (s['link'] is! String) continue;
        final fit = _fit(
          [_parseString(s['release_info'], '')],
          isOfSeason: true,
          season: season,
          episode: episode,
        );
        if (fit == null) continue;
        (fit.isPack ? packs : results).add(
          OnlineSubtitle(
            id: '${s['id']}',
            name: _nameOf([s['release_info']], query),
            language: code,
            source: name,
            downloadUrl: "", // The token comes from getDownloadUrl.
            isHearingImpaired:
                s['hearing_impaired'] == 1 || s['hearing_impaired'] == true,
            metadata: {'id': s['id'], 'link': s['link'], 'mode': 'keyless'},
          ),
        );
      }

      if (kDebugMode) {
        print(
          "[SubSource Keyless] Found ${results.length} results"
          " and ${packs.length} season packs.",
        );
      }
      return [...results, ...packs];
    } catch (e) {
      // There is no key that it could say no to.
      return _endOf(e, name, refusal: (_) => null);
    }
  }

  /// The list a keyless search opens, as a path under `/subtitles`: a film's
  /// own (`the-film-1999`), or a show's season (`the-show/season-2`) when the
  /// site lists that season - none when it doesn't. A title search takes the
  /// entry named [title] over the first one: the site ranks "Escape The
  /// Matrix" above "The Matrix" for "the matrix". Of a film and a show with one
  /// name it takes the one that [isFilm] says is meant.
  static String? _keylessList(
    List<dynamic> found,
    String? title,
    int? season,
    bool? isFilm,
  ) {
    final entry = _meant(found, title, isFilm).firstOrNull;
    if (entry == null) return null;
    final slug = '${entry['link'] ?? ''}'
        .split('/')
        .where((part) => part.isNotEmpty)
        .lastOrNull;
    if (slug == null) return null;
    final path = Uri.encodeComponent(slug);
    if (entry['type'] != 'tvseries' || season == null || season <= 0) {
      return path;
    }
    final seasons = entry['seasons'];
    if (seasons is List &&
        seasons.isNotEmpty &&
        !seasons.any((s) => s is Map && s['season'] == season)) {
      return null;
    }
    return '$path/season-$season';
  }

  /// The names subsource.net files [code]'s subtitles under, as its own
  /// language table gives them: every Chinese it has for Chinese (on popular
  /// films mostly chinese_bg_code, Simplified, and big_5_code, Traditional),
  /// both of Filipino's, and Brazil's Portuguese beside Portugal's (2026-12-26:
  /// The Matrix has four in each).
  List<String> _siteLanguages(String code) => switch (code.toLowerCase()) {
    'zh' => const [
      'chinese',
      'chinese_simplified',
      'chinese_traditional',
      'chinese_bg_code',
      'big_5_code',
      'chinese_bilingual',
      'chinese_cantonese',
    ],
    'fil' => const ['filipino', 'tagalog'],
    'pt' => const ['portuguese', 'brazilian_portuguese'],
    _ => [_getLanguageFull(code)],
  };

  @override
  Future<String?> getDownloadUrl(OnlineSubtitle subtitle) async {
    final mode = subtitle.metadata?['mode'] ?? 'v1';

    if (mode == 'v1') {
      return subtitle.downloadUrl;
    }

    // Keyless: the subtitle's own page hands out its download token.
    final link = subtitle.metadata?['link'];
    if (link is! String || link.isEmpty) return null;

    try {
      final page = link.split('/').map(Uri.encodeComponent).join('/');
      final response = await _dio.get<Map<String, dynamic>>(
        "$baseUrlSite/subtitle/$page",
        options: Options(headers: _keylessHeaders),
      );
      final sub = response.data?['subtitle'];
      final token = sub is Map ? sub['download_token'] : null;
      if (token is String && token.isNotEmpty) {
        return "$baseUrlSite/subtitle/download/$token";
      }
    } catch (e) {
      if (kDebugMode) {
        print("[SubSource Keyless] Download failed: ${e.runtimeType}");
      }
    }
    return null;
  }

  /// Without a key there is none to say no to.
  @override
  ServiceRefusal? fileRefusal(int status) =>
      (_apiKey?.isNotEmpty ?? false) ? _keyRefusal(status) : null;

  /// The browser the keyless path presents itself as.
  static const String _browserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/116.0.0.0 Safari/537.36';

  /// Browser-mimicking headers for keyless SubSource
  static const Map<String, String> _keylessBrowserHeaders = {
    'User-Agent': _browserAgent,
    'Referer': 'https://subsource.net/',
    'Origin': 'https://subsource.net/',
    'Accept': '*/*',
  };

  /// What the keyless path sends the site's API, as its own pages do.
  static const Map<String, String> _keylessHeaders = {
    'User-Agent': _browserAgent,
    'Accept': 'application/json',
    'Referer': 'https://subsource.net/',
    'Origin': 'https://subsource.net/',
  };

  @override
  Map<String, String> getDownloadHeaders(OnlineSubtitle subtitle) {
    final mode = subtitle.metadata?['mode'] ?? 'v1';
    if (mode == 'keyless') {
      return _keylessBrowserHeaders;
    }
    // V1 mode needs the API key
    return {
      ...commonHeaders,
      if (_apiKey != null && _apiKey!.isNotEmpty) 'X-API-Key': _apiKey!,
    };
  }

  /// Helper to convert language tag to full English name.
  String _getLanguageFull(String tag) {
    const Map<String, String> langMap = {
      'en': 'english',
      'hi': 'hindi',
      'te': 'telugu',
      'ta': 'tamil',
      'ml': 'malayalam',
      'kn': 'kannada',
      'bn': 'bengali',
      'mr': 'marathi',
      'gu': 'gujarati',
      'pa': 'punjabi',
      'ar': 'arabic',
      'as': 'assamese',
      'be': 'belarusian',
      'bg': 'bulgarian',
      'cs': 'czech',
      'de': 'german',
      'el': 'greek',
      'es': 'spanish',
      'fi': 'finnish',
      'fr': 'french',
      'he': 'hebrew',
      'hr': 'croatian',
      'hu': 'hungarian',
      'id': 'indonesian',
      'it': 'italian',
      'ja': 'japanese',
      'ko': 'korean',
      'lv': 'latvian',
      'mk': 'macedonian',
      'nl': 'dutch',
      'pl': 'polish',
      'pt': 'portuguese',
      'ro': 'romanian',
      'ru': 'russian',
      'sv': 'swedish',
      'tr': 'turkish',
      'uk': 'ukrainian',
      'ur': 'urdu',
      'vi': 'vietnamese',
      // subsource.net's own names, from its language table: Simplified
      // Chinese is "chinese_bg_code" (Traditional is "big_5_code"), Persian
      // "farsi_persian", and Filipino is filed as "tagalog" (and "filipino").
      'zh': 'chinese_bg_code',
      'fa': 'farsi_persian',
      'th': 'thai',
      'az': 'azerbaijani',
      'fil': 'tagalog',
    };
    return langMap[tag.toLowerCase()] ?? tag.toLowerCase();
  }

  /// Verifies if the API key is valid (for v1) or if the endpoint is reachable (for keyless).
  Future<bool> verifyKey() async {
    if (_apiKey != null && _apiKey!.isNotEmpty) {
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          "$baseUrlV1/movies/search",
          queryParameters: {'searchType': 'text', 'q': 'Inception'},
          options: Options(headers: {...commonHeaders, 'X-API-Key': _apiKey}),
        );
        return response.statusCode == 200;
      } catch (e) {
        if (kDebugMode) {
          print("[SubSource V1] Key check failed: ${e.runtimeType}");
        }
        return false;
      }
    } else {
      // Keyless: the site's own search answers.
      if (kDebugMode) {
        print("[SubSource Keyless] Verifying Connectivity (Mode: site API)...");
      }
      try {
        final response = await _dio.post<Map<String, dynamic>>(
          "$baseUrlSite/movie/search",
          data: {'query': 'tt0133093', 'limit': 1}, // The Matrix
          options: Options(headers: _keylessHeaders),
        );
        return response.statusCode == 200 && response.data?['success'] == true;
      } catch (e) {
        return false;
      }
    }
  }
}
