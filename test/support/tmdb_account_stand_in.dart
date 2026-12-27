// Somebody's account at TMDB for the tests (batch 2, part B): their two lists and their
// ratings in the network's place, under the app's own client and service. The session is
// a plain word, so that a failing test shows nothing that looks like a real one.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, TmdbAccountClient, TmdbOffline, TmdbRef, TrackerSyncStore;
import 'package:skystream/common/tmdb_account/tmdb_account.dart';
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerAccountProvider, trackerSessionProvider;

import '../features/accounts/support/reports_rig.dart' show StandInSession;

/// A film of TMDB's, called `Film <id>`, and a series, called `Show <id>`.
TmdbRef film(int id) => TmdbRef(TmdbKind.movie, id);
TmdbRef show(int id) => TmdbRef(TmdbKind.tv, id);

/// TMDB, with one account, for whoever [session] says is signed in.
final class StandInTmdb implements HttpClientAdapter {
  StandInTmdb({
    Iterable<TmdbRef> listed = const [],
    TrackerAccount account = TrackerAccount.connected,
  }) {
    this.listed.addAll(listed);
    session.account = account;
    addTearDown(_db.close);
    addTearDown(() => _account?.close());
  }

  final _db = AppDatabase.memory();
  final session = StandInSession();
  late final store = TrackerSyncStore(_db);

  /// The watchlist, the newest first, and the ratings.
  final listed = <TmdbRef>[];
  final ratings = <TmdbRef, double>{};

  /// How many titles a page has, and how long after a rating the title leaves the list,
  /// as TMDB takes a moment for it. Null where somebody has turned that off there.
  int perPage = 20;
  Duration? takesRatedOff = const Duration(seconds: 1);

  /// What TMDB answers everything with, instead of its own answer: a status, or 0 for
  /// no answer at all. Null for its own. [refuses] says it of some addresses alone.
  int? status;
  bool Function(String request)? refuses;

  /// The titles that an IMDb id finds, and the ids that were looked for.
  final found = <String, TmdbRef>{};
  final named = <String>[];

  /// Each request, `GET /account/548/watchlist/tv?page=1` and the like, without the key
  /// and the session.
  final asked = <String>[];

  /// The requests that changed something.
  List<String> get changed => [
    for (final request in asked)
      if (!request.startsWith('GET ')) request,
  ];

  Completer<void>? _held;

  bool Function(String request) _holds = (_) => true;

  /// From now on an answer waits, until [letGo], or that to the requests of [only].
  void hold({bool Function(String request)? only}) {
    _held = Completer<void>();
    _holds = only ?? (_) => true;
  }

  void letGo() {
    _held?.complete();
    _held = null;
  }

  late final _dio = Dio()..httpClientAdapter = this;
  late final client = TmdbAccountClient(
    dio: () => _dio,
    apiKey: () => 'the app',
  );

  /// The account of the sign-in that is in force, or was when it was made.
  TmdbAccount get account => _account ??= _make();
  TmdbAccount? _account;
  TmdbAccount _make() => TmdbAccount(
    session: session,
    client: () => client,
    find: (imdbId, {required prefer, cancelToken}) async {
      named.add(imdbId);
      if (status == 0) throw const TmdbOffline();
      return found[imdbId];
    },
    store: store,
  );

  /// The app with this account.
  List<Override> get overrides => [
    trackerSessionProvider(TitleAccount.tmdb).overrideWithValue(session),
    trackerAccountProvider(TitleAccount.tmdb).overrideWith((ref) {
      ref.onDispose(session.listen(ref.invalidateSelf));
      return session.account;
    }),
    tmdbAccountProvider.overrideWith((ref) {
      ref.watch(tmdbSignInProvider);
      final account = _account = _make();
      ref.onDispose(account.close);
      return account;
    }),
    signedInTmdbAccountProvider.overrideWith(signedInTmdbAccount),
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path.substring('/3'.length);
    final page = options.uri.queryParameters['page'];
    final request =
        '${options.method} $path${page == null ? '' : '?page=$page'}';
    asked.add(request);
    if (_held case final held? when _holds(request)) await held.future;
    final wrong = status ?? ((refuses?.call(request) ?? false) ? 0 : null);
    if (wrong == 0) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'no network',
      );
    }
    final (code, body) = wrong == null
        ? (200, _answer(options, path.split('/').skip(1).toList(), page))
        : (wrong, const <String, Object?>{});
    return ResponseBody.fromString(
      jsonEncode(body),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  Map<String, Object?> _answer(
    RequestOptions options,
    List<String> path,
    String? page,
  ) {
    final said = switch (options.data) {
      final Map<String, Object?> body => body,
      _ => const <String, Object?>{},
    };
    switch (path) {
      case ['account']:
        return {'id': 548};
      case ['authentication', 'session'] when options.method == 'DELETE':
        break;
      case ['account', _, 'watchlist', final list]:
        return _page(
          list == 'movies' ? TmdbKind.movie : TmdbKind.tv,
          int.parse(page!),
        );
      case ['account', _, 'watchlist']:
        final title = TmdbRef(
          TmdbKind.values.byName(said['media_type']! as String),
          said['media_id']! as int,
        );
        listed.remove(title);
        if (said['watchlist']! as bool) listed.insert(0, title);
      case [final kind, final id, final what]:
        final title = TmdbRef(TmdbKind.values.byName(kind), int.parse(id));
        if (what == 'account_states') {
          return {
            'watchlist': listed.contains(title),
            'rated': switch (ratings[title]) {
              null => false,
              final value => {'value': value},
            },
          };
        }
        if (options.method == 'DELETE') {
          ratings.remove(title);
        } else {
          ratings[title] = (said['value']! as num).toDouble();
          if (takesRatedOff case final after?) {
            Timer(after, () => listed.remove(title));
          }
        }
      default:
        throw StateError('${options.method} to ${path.join('/')}');
    }
    return {'success': true};
  }

  Map<String, Object?> _page(TmdbKind kind, int page) {
    final all = [
      for (final title in listed)
        if (title.kind == kind) title.id,
    ];
    final from = math.min((page - 1) * perPage, all.length);
    return {
      'page': page,
      'total_pages': (all.length / perPage).ceil(),
      'total_results': all.length,
      'results': [
        for (final id in all.skip(from).take(perPage))
          {
            'id': id,
            if (kind == TmdbKind.movie) 'title': 'Film $id',
            if (kind == TmdbKind.tv) 'name': 'Show $id',
          },
      ],
    };
  }

  @override
  void close({bool force = false}) {}
}
