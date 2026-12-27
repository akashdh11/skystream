// What the tests of the trackers' reports share (plan 6E, task 6E-6a): the four
// services in the network's place, sign-ins that a test changes, the one text the
// queue keeps on the disk, and the app over as many launches as a test needs.
//
// A test runs in fakeAsync, so that its clock moves the queue's timers too.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart' show clock;
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show
        AniListAccountClient,
        MalClient,
        PrefKeys,
        Preferences,
        SimklClient,
        TrackerEnded,
        TrackerOffline,
        TrackerRefused,
        TrackerTokens,
        TrackerUnreadable,
        TraktClient,
        V2Importer;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/accounts_watch_tracker.dart';
import 'package:skystream/features/accounts/application/tracker_reports.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart';

import 'anime_lists_stand_in.dart';

/// The time every case starts at.
final DateTime rigStart = DateTime.utc(2026, 12, 23, 12);

/// A case over a [ReportsRig], on a clock of its own, with the log empty and
/// quiet.
///
/// Nothing waits there only because a service takes one thing a second, but in a
/// [pacedTest].
void reportsTest(
  String description,
  void Function(ReportsRig rig) body, {
  Duration breath = Duration.zero,
}) => test(description, () {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  talker.cleanHistory();
  addTearDown(talker.cleanHistory);
  FakeAsync(initialTime: rigStart).run((async) {
    final rig = ReportsRig._(async, breath)..launch();
    body(rig);
    rig.reports.close();
    async.flushMicrotasks();
  });
});

/// A [reportsTest] with the wait between two things that a service is told, as the
/// app has it.
void pacedTest(String description, void Function(ReportsRig rig) body) =>
    reportsTest(description, body, breath: kTrackerBreath);

/// What a request is for. The last four ask whose a sign-in is.
enum Asked {
  trakt,
  places,
  simkl,
  lookup,
  aniList,
  mal,
  traktOwner,
  simklOwner,
  malOwner,
  aniListOwner,
}

/// The question whose the sign-in at each service is.
const Map<Tracker, Asked> ownerAsked = {
  Tracker.trakt: Asked.traktOwner,
  Tracker.simkl: Asked.simklOwner,
  Tracker.myAnimeList: Asked.malOwner,
  Tracker.aniList: Asked.aniListOwner,
};

/// The word that signs a request of [person], who are numbered from 1.
String wordOf(int person) => person == 1 ? signedIn : '$signedIn as $person';

int _personOf(RequestOptions options) {
  final word = '${options.headers['Authorization']}'.replaceFirst(
    'Bearer ',
    '',
  );
  return word == signedIn ? 1 : int.parse(word.split(' ').last);
}

/// The id of [person] at [tracker] as the app keeps it, and what each holds.
String ownerOf(Tracker tracker, int person) =>
    tracker == Tracker.trakt ? 'trakt $_ids$person' : '$_ids$person';
const String ownersHold = _ids;
const String _ids = '7704400';

/// An answer a test gives instead of the service's own.
typedef Reply = ({int status, Object? body, Map<String, List<String>> headers});

/// The four services. Trakt and Simkl take what they are told and keep it in
/// [told]; Simkl's lookup knows [ids]; AniList and MyAnimeList keep [lists].
final class TrackerServices implements HttpClientAdapter {
  final AnimeListsStandIn lists = AnimeListsStandIn();

  /// Every request, in turn.
  final List<Asked> asked = [];

  /// What Trakt and Simkl took: `trakt stop 100 tt9 s1e4`,
  /// `simkl watched #9 s1e4`, `simkl watching tt9`.
  final List<String> told = [];

  /// Who has asked for what in their name, each once, and whether anything that
  /// went out held the id of one of them.
  final Set<(int person, Asked what)> askedAs = {};
  bool saidAnId = false;

  /// What Trakt holds paused, in its order: [pausedFilm]s and [pausedEpisode]s. It
  /// adds what it is told was paused, and a start takes a title off again.
  final List<Map<String, Object?>> paused = [];
  int _places = 0;

  /// What Trakt shows as on, as in [told], or null for nothing.
  String? on;

  /// How many episodes Trakt has in each season of a title, by its IMDb id, the
  /// first season first. Of one that isn't here it knows every episode.
  final Map<String, List<int>> traktSeasons = {};

  /// The titles, by IMDb id, of which Simkl has each season apart: it knows no
  /// later one unless it is told whose number that is.
  final Set<String> simklSplits = {};

  /// When Trakt was told each thing, a place to forget too.
  final List<DateTime> traktToldAt = [];

  /// When Simkl was told each thing.
  final List<DateTime> simklToldAt = [];

  /// The ids Simkl gives for the title with an IMDb id or a TMDB number.
  final Map<String, Map<String, Object?>> ids = {
    'tt9': {'simkl': 9, 'mal': '1', 'anilist': '2'},
  };

  /// Those that don't answer, and those that nobody gets through to.
  final Set<Asked> down = {};
  final Set<Asked> cut = {};

  /// Whether Simkl takes nothing more in its old app's name.
  bool oldAppOver = false;

  /// What it answers in that name then.
  int oldAppStatus = 412;

  /// A title that Trakt breaks over, by its IMDb id: a 500.
  String? breaksOver;

  final Map<Asked, List<Reply>> _replies = {};
  final Map<Asked, List<HeldRequest>> _holds = {};

  /// Answers the next [times] of [what] with this instead. The service doesn't
  /// take what it was told then.
  void reply(
    Asked what, {
    required int status,
    Object? body,
    Map<String, List<String>> headers = const {},
    int times = 1,
  }) => (_replies[what] ??= []).addAll([
    for (var i = 0; i < times; i++)
      (status: status, body: body, headers: headers),
  ]);

  /// Holds the next [what] once it has arrived.
  HeldRequest hold(Asked what) {
    final held = HeldRequest();
    (_holds[what] ??= []).add(held);
    return held;
  }

  int count(Asked what) => asked.where((each) => each == what).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final sent = Uint8List.fromList([
      if (requestStream != null)
        await for (final chunk in requestStream) ...chunk,
    ]);
    final uri = options.uri;
    final isRead = options.method == 'GET';
    final what = switch (uri.host) {
      'api.trakt.tv' when uri.path == '/users/settings' => Asked.traktOwner,
      'api.trakt.tv' => isRead ? Asked.places : Asked.trakt,
      'api.simkl.com' when uri.path == '/users/settings' => Asked.simklOwner,
      'api.simkl.com' => isRead ? Asked.lookup : Asked.simkl,
      'graphql.anilist.co' when utf8.decode(sent).contains('Viewer') =>
        Asked.aniListOwner,
      'graphql.anilist.co' => Asked.aniList,
      'api.myanimelist.net' when uri.path == '/v2/users/@me' => Asked.malOwner,
      'api.myanimelist.net' => Asked.mal,
      final host => throw StateError('${options.method} to $host'),
    };
    asked.add(what);
    final person = options.headers.containsKey('Authorization')
        ? _personOf(options)
        : 0;
    if (person > 0) askedAs.add((person, what));
    saidAnId |= '$uri ${utf8.decode(sent)}'.contains(_ids);
    if (_holds[what] case final holds? when holds.isNotEmpty) {
      await holds.removeAt(0).wait();
    }
    if (cut.contains(what)) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'no network',
      );
    }
    if (down.contains(what)) return _json(503, null);
    if (_replies[what] case final replies? when replies.isNotEmpty) {
      final reply = replies.removeAt(0);
      return _json(reply.status, reply.body, reply.headers);
    }
    switch (what) {
      case Asked.traktOwner:
        return _json(200, {
          'user': {
            'username': 'a name',
            'ids': {'slug': 'a name', 'uuid': ownerOf(Tracker.trakt, person)},
          },
        });
      case Asked.simklOwner:
        return _json(200, {
          'account': {'id': int.parse('$_ids$person')},
        });
      case Asked.malOwner:
        return _json(200, {'id': int.parse('$_ids$person'), 'name': 'a name'});
      case Asked.aniListOwner:
        return _json(200, {
          'data': {
            'Viewer': {'id': int.parse('$_ids$person')},
          },
        });
      case Asked.aniList || Asked.mal:
        // They keep one account's list, whoever that is.
        options.headers['Authorization'] = 'Bearer $signedIn';
        return lists.fetch(options, Stream.value(sent), cancelFuture);
      case Asked.lookup:
        if (oldAppOver && uri.queryParameters['client_id'] == 'old app') {
          return _json(oldAppStatus, {'error': 'client_id_failed'});
        }
        return _json(200, _found(uri));
      case Asked.places:
        expect(uri.path, '/sync/playback');
        return _json(200, paused);
      case Asked.trakt:
        traktToldAt.add(clock.now());
        if (options.method == 'DELETE') return _forgotten(uri);
        final body = jsonDecode(utf8.decode(sent)) as Map<String, Object?>;
        final title = _nameOf((body['movie'] ?? body['show'])!);
        if (title == breaksOver) return _json(500, null);
        final play = uri.pathSegments.last;
        final progress = body['progress']! as num;
        // As its contract has it.
        if (play == 'stop' && progress < 1) return _json(422, null);
        if (!_traktHas(title, body['episode'])) return _json(404, null);
        final name = '$title${_episodeOf(body['episode'])}';
        told.add('trakt $play ${progress.round()} $name');
        on = play == 'start' ? name : null;
        _placed(play, progress, body);
        return _json(201, {'id': 1});
      case Asked.simkl:
        simklToldAt.add(clock.now());
        final body = jsonDecode(utf8.decode(sent)) as Map<String, Object?>;
        final title =
            ((body['movies'] ?? body['shows'])! as List).single as Map;
        final episode = switch (title) {
          {
            'seasons': [
              {
                'number': final int season,
                'episodes': [{'number': final int number}],
              },
            ],
          } =>
            ' s${season}e$number',
          {'episodes': [{'number': final int number}]} => ' s1e$number',
          _ => '',
        };
        final numbers = switch (title) {
          {'use_tvdb_anime_seasons': true} => ' by tvdb',
          {'use_tmdb_seasons': true} => ' by tmdb',
          _ => '',
        };
        if (numbers.isEmpty &&
            simklSplits.contains(_nameOf(title)) &&
            episode.isNotEmpty &&
            !episode.startsWith(' s1e')) {
          return _json(201, {
            'not_found': {
              'shows': [title],
            },
          });
        }
        told.add(
          'simkl ${uri.path == '/sync/history' ? 'watched' : title['to']} '
          '${_nameOf(title)}$episode$numbers',
        );
        return _json(201, {'added': <String, Object?>{}});
    }
  }

  bool _traktHas(String title, Object? episode) {
    final seasons = traktSeasons[title];
    if (seasons == null || episode is! Map) return true;
    final season = episode['season'] as int;
    return season >= 1 &&
        season <= seasons.length &&
        (episode['number'] as int) <= seasons[season - 1];
  }

  /// Keeps what became of [play] in [paused], as Trakt does.
  void _placed(String play, num progress, Map<String, Object?> body) {
    final kind = body.containsKey('movie') ? 'movie' : 'episode';
    final titled = kind == 'movie' ? 'movie' : 'show';
    final ids = (body[titled]! as Map)['ids'] as Map;
    paused.removeWhere(
      (place) =>
          ((place[titled] as Map?)?['ids'] as Map?)?['imdb'] == ids['imdb'] &&
          _episodeOf(place['episode']) == _episodeOf(body['episode']),
    );
    if (play == 'start' || progress >= 80) return;
    paused.insert(0, {
      'id': 900 + ++_places,
      'type': kind,
      'progress': progress,
      'paused_at': clock.now().toIso8601String(),
      titled: {'title': 'A title', 'ids': ids},
      'episode': ?body['episode'],
    });
  }

  ResponseBody _forgotten(Uri uri) {
    final id = int.parse(uri.pathSegments.last);
    final count = paused.length;
    paused.removeWhere((place) => place['id'] == id);
    return _json(paused.length < count ? 204 : 404, null);
  }

  Object _found(Uri uri) {
    final query = uri.queryParameters;
    if (uri.path != '/search/id') {
      final id = int.parse(uri.pathSegments.last);
      return {'ids': ids.values.firstWhere((ids) => ids['simkl'] == id)};
    }
    final known = ids[query['imdb'] ?? '${query['type']} ${query['tmdb']}'];
    return [
      if (known != null)
        {
          'ids': {'simkl': known['simkl']},
        },
    ];
  }

  static String _nameOf(Object title) {
    final ids = (title as Map)['ids'] as Map;
    if (ids['simkl'] case final own?) return '#$own';
    return '${ids['imdb'] ?? ids['tmdb']}';
  }

  static String _episodeOf(Object? episode) =>
      episode is Map ? ' s${episode['season']}e${episode['number']}' : '';

  static ResponseBody _json(
    int status,
    Object? body, [
    Map<String, List<String>> headers = const {},
  ]) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );

  @override
  void close({bool force = false}) {}
}

/// A request that has arrived, and is answered once it is let go.
final class HeldRequest {
  final Completer<void> _arrived = Completer<void>();
  final Completer<void> _letGo = Completer<void>();

  bool get hasArrived => _arrived.isCompleted;

  void letGo() => _letGo.complete();

  Future<void> wait() {
    _arrived.complete();
    return _letGo.future;
  }
}

/// A sign-in that the test changes, with the promises of the real one that the
/// reports lean on.
final class StandInSession implements TrackerSession {
  TrackerAccount _account = TrackerAccount.notConnected;
  int _signIn = 0;
  final Set<void Function()> _listeners = {};

  /// Whether it is one of Simkl's old app.
  bool old = false;

  /// Who is signed in, and what of their id the device keeps for the next launch.
  int person = 1;
  String? keptOwner;
  Future<void>? _learning;

  @override
  String? owner;

  /// [who] signs in, over whoever was. The device has it at once.
  void begin(int who) {
    _over();
    account = TrackerAccount.unknown;
    person = who;
    account = TrackerAccount.connected;
  }

  /// The next launch of the app.
  void launch() {
    _learning = null;
    owner = keptOwner;
  }

  void _over() {
    _signIn++;
    _learning = null;
    owner = keptOwner = null;
  }

  @override
  Future<void> learnOwner(
    Future<String> Function(TrackerAccess access) ask, {
    required Future<bool> Function(String owner) claim,
  }) {
    if (_learning case final running?) return running;
    late final Future<void> learning;
    learning = _learn(ask, claim).whenComplete(() {
      if (identical(_learning, learning)) _learning = null;
    });
    return _learning = learning;
  }

  Future<void> _learn(
    Future<String> Function(TrackerAccess access) ask,
    Future<bool> Function(String owner) claim,
  ) async {
    final at = _signIn;
    final learned = await call((access) async {
      try {
        return await ask(access);
      } on TrackerRefused {
        // As the real one has it: a no to this question ends no sign-in that
        // nothing renews (`tracker_sessions_test.dart` holds it to that).
        if (access.old) throw const TrackerUnreadable();
        rethrow;
      }
    });
    if (at != _signIn) throw const TrackerRefused();
    owner = learned;
    if (await claim(learned) && at == _signIn) keptOwner = learned;
  }

  /// The sign-ins that the service was asked to forget.
  final List<TrackerTokens> givenBack = [];

  @override
  void giveBack(TrackerTokens tokens) => givenBack.add(tokens);

  @override
  TrackerAccount get account => _account;

  set account(TrackerAccount account) {
    _account = account;
    for (final listener in [..._listeners]) {
      listener();
    }
  }

  @override
  int get signIn => _signIn;

  @override
  void Function() listen(void Function() changed) {
    void listener() => changed();
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  @override
  Future<T> call<T>(
    Future<T> Function(TrackerAccess access) send, {
    CancelToken? cancelToken,
  }) async {
    final at = _signIn;
    switch (_account) {
      case TrackerAccount.notConnected:
        throw const TrackerRefused();
      case TrackerAccount.ended:
        throw const TrackerEnded();
      case TrackerAccount.unknown || TrackerAccount.stuck:
        throw const TrackerOffline();
      case TrackerAccount.connected:
        final T answer;
        try {
          answer = await send(TrackerAccess(wordOf(person), old: old));
        } on TrackerRefused {
          if (!old) rethrow;
          // Nothing renews such a sign-in: a refusal is its end.
          account = TrackerAccount.ended;
          throw const TrackerEnded();
        }
        if (at != _signIn) throw const TrackerRefused();
        return answer;
    }
  }

  /// What a look finds out, or null when it changes nothing, and how each look
  /// was asked for: true for somebody's press.
  TrackerAccount? found;
  final List<bool> looks = [];

  @override
  Future<TrackerAccount> look({bool pressed = false}) async {
    looks.add(pressed);
    if (found case final found?) account = found;
    return _account;
  }

  /// Whether the device can't keep a sign-in, and what keeping one waits for, or
  /// null for nothing.
  bool keepFails = false;
  Completer<void>? keeping;

  @override
  Future<void> connected(TrackerTokens tokens) async {
    // As the real one has it: a number of its own, before anything is written.
    _over();
    final at = _signIn;
    await keeping?.future;
    if (keepFails) throw StateError('the device');
    // Signed out, or another signed in, meanwhile.
    if (at != _signIn) return;
    account = TrackerAccount.connected;
  }

  @override
  Future<void> signOut() async {
    _over();
    account = TrackerAccount.notConnected;
  }
}

/// The app's reports, on one device.
final class ReportsRig {
  ReportsRig._(this.async, this._breath);

  final FakeAsync async;
  final Duration _breath;
  final TrackerServices services = TrackerServices();
  final Map<Tracker, StandInSession> sessions = {
    for (final tracker in Tracker.values) tracker: StandInSession(),
  };

  /// The queue's text on the disk, how often it was written, and whether the
  /// disk can be read and written.
  String? disk;
  int writes = 0;
  bool diskFails = false;

  /// What each write waits for before it is on the disk, or null for nothing.
  Completer<void>? diskHeld;

  /// Says that the network is back.
  late StreamController<void> networkReturns;

  late TrackerTeller teller;
  late TrackerReports reports;
  late AccountsWatchTracker tracker;

  /// What TMDB's account heard was watched to its end.
  final toldTmdb = <MultimediaItem>[];
  bool _runs = false;
  final List<void Function()> _ends = [];

  /// Starts the app, over whatever the last run left on the disk. That one is
  /// killed: nothing more comes of it, not even its answers.
  void launch() {
    if (_runs) {
      reports.close();
      for (final end in _ends) {
        end();
      }
      _ends.clear();
    }
    _runs = true;
    for (final session in sessions.values) {
      session.launch();
    }
    final launch = Object();
    _launch = launch;
    networkReturns = StreamController<void>.broadcast();
    final dio = Dio()..httpClientAdapter = services;
    teller = TrackerTeller(
      session: (tracker) => sessions[tracker]!,
      trakt: () => TraktClient(dio: () => dio, clientId: () => 'app'),
      simkl: () => simkl,
      mal: () => MalClient(dio: () => dio, clientId: () => 'app'),
      aniList: () =>
          AniListAccountClient(dio: () => dio, clientId: () => 'app'),
      breath: _breath,
    );
    simkl = SimklClient(
      dio: () => dio,
      clientId: () => 'app',
      oldClientId: () => 'old app',
      appVersion: () async => '3.0.0',
    );
    reports = TrackerReports(
      readKept: () async {
        if (diskFails) throw StateError('the disk');
        return disk;
      },
      keep: (kept) async {
        if (diskFails) throw StateError('the disk');
        await diskHeld?.future;
        if (_launch != launch) return;
        writes++;
        disk = kept;
      },
      session: (tracker) => sessions[tracker]!,
      teller: teller,
      networkReturns: () => networkReturns.stream,
    );
    for (final session in sessions.values) {
      _ends.add(session.listen(() => unawaited(reports.wake())));
    }
    tracker = AccountsWatchTracker(
      accountOf: (tracker) => sessions[tracker]!.account,
      teller: teller,
      reports: reports,
      filmWatched: (item) async => toldTmdb.add(item),
    );
  }

  Object? _launch;
  late SimklClient simkl;

  /// Signs somebody in at each of [trackers].
  void signIn(Iterable<Tracker> trackers) {
    for (final tracker in trackers) {
      sessions[tracker]!.account = TrackerAccount.connected;
    }
    settle();
  }

  /// [person] signs in at each of [trackers], and it is asked whose that is, as
  /// the sessions have it asked. Nobody has to wait for the answer.
  void signInAs(int person, [Iterable<Tracker> trackers = Tracker.values]) {
    for (final tracker in trackers) {
      sessions[tracker]!.begin(person);
      unawaited(reports.learnOwner(tracker));
    }
    settle();
  }

  /// The sign-in at each of [trackers] is over by the service's word.
  void end([Iterable<Tracker> trackers = Tracker.values]) {
    for (final tracker in trackers) {
      sessions[tracker]!.account = TrackerAccount.ended;
    }
    settle();
  }

  /// The round, for the sign-ins without an owner.
  void round() {
    for (final MapEntry(key: tracker, value: session) in sessions.entries) {
      if (session.account == TrackerAccount.connected &&
          session.owner == null) {
        unawaited(reports.learnOwner(tracker));
      }
    }
    settle();
  }

  /// Signs out at [tracker], as its session does.
  void signOut(Tracker tracker) {
    unawaited(sessions[tracker]!.signOut());
    unawaited(reports.drop(tracker));
    settle();
  }

  /// Lets everything run that needs no time, timers of none too: dio starts each
  /// request from one.
  void settle() => async.elapse(Duration.zero);

  /// Lets [time] go by.
  void wait(Duration time) => async.elapse(time);

  /// [call], run to its end, which it has to reach without any time.
  T done<T>(Future<T> call) {
    late T value;
    var isDone = false;
    unawaited(
      call.then<void>((it) {
        value = it;
        isDone = true;
      }),
    );
    settle();
    expect(isDone, isTrue, reason: 'it should not have to wait');
    return value;
  }

  /// [item] was watched to its end, and everything is sent that can be. Every
  /// viewing is the same one unless [session] names it.
  void watched(MultimediaItem item, Episode? episode, {String session = ''}) {
    done(tracker.markWatched(item, episode, sessionKey: session));
    settle();
  }

  /// [item] was left at [progress], and everything is sent that can be.
  void stopped(
    MultimediaItem item,
    Episode? episode,
    double progress, {
    String session = '',
  }) {
    done(tracker.scrobbleStop(item, episode, progress, sessionKey: session));
    settle();
  }

  /// [item] starts, and everything is sent that can be.
  void started(MultimediaItem item, Episode? episode, [double at = 0.01]) =>
      done(tracker.scrobbleStart(item, episode, at));

  /// The owners in each row of the queue on the disk, by service.
  List<Object?> get ownersOnDisk => [
    for (final row in jsonDecode(disk ?? '[]') as List<Object?>)
      (row! as Map<String, Object?>)['owners'],
  ];

  /// The network is back.
  void online() {
    networkReturns.add(null);
    settle();
  }

  /// What waits, and for whom: `watched s1e4: trakt mal`.
  List<String> get waiting => [
    for (final report in reports.waiting)
      '${report.event.name} ${report.item.imdbId ?? report.item.url} '
          's${report.episode?.season}e${report.episode?.episode}: '
          '${report.owed.map((tracker) => tracker.storedName).join(' ')}',
  ];
}

/// A film as Trakt holds it, paused [at] at [percent].
Map<String, Object?> pausedFilm(int tmdbId, num percent, DateTime at) => {
  'id': tmdbId,
  'type': 'movie',
  'progress': percent,
  'paused_at': at.toIso8601String(),
  'movie': {
    'title': 'Film $tmdbId',
    'ids': {'tmdb': tmdbId, 'imdb': 'tt$tmdbId'},
  },
};

/// Episode [number] of season [season] of the series [tmdbId], paused [at] at
/// [percent].
Map<String, Object?> pausedEpisode(
  int tmdbId,
  int season,
  int number,
  num percent,
  DateTime at,
) => {
  'id': tmdbId + number,
  'type': 'episode',
  'progress': percent,
  'paused_at': at.toIso8601String(),
  'episode': {
    'season': season,
    'number': number,
    'title': 'Episode $number',
    'ids': <String, Object?>{},
  },
  'show': {
    'title': 'Series $tmdbId',
    'ids': {'tmdb': tmdbId, 'imdb': 'tt$tmdbId'},
  },
};

/// Episode [number] of season [season].
Episode episodeAt(int season, int number, {int? seasonStart}) => Episode(
  name: 'E$number',
  url: 's${season}e$number',
  season: season,
  episode: number,
  seasonStart: seasonStart,
);

/// Season [season] as a list has it, numbered [from] to [to].
List<Episode> seasonOf(int season, int from, int to) => [
  for (var number = from; number <= to; number++) episodeAt(season, number),
];

/// A series that every service knows by [imdbId].
MultimediaItem showOf({
  String? imdbId = 'tt9',
  int? tmdbId,
  String url = 'show',
  List<Episode>? episodes,
  String? source,
  Map<String, String>? ids,
}) => MultimediaItem(
  title: 'A show nobody may read of',
  url: url,
  posterUrl: 'poster',
  contentType: MultimediaContentType.anime,
  imdbId: imdbId,
  tmdbId: tmdbId,
  source: source,
  episodes: episodes,
  syncData: ids,
);

/// A film that every service knows by [imdbId].
MultimediaItem filmOf({String? imdbId = 'tt9', int? tmdbId}) => MultimediaItem(
  title: 'A film nobody may read of',
  url: 'film $imdbId',
  posterUrl: 'poster',
  imdbId: imdbId,
  tmdbId: tmdbId,
);

/// The settings of an app that has nothing of v2's to wait for: until then the
/// queue isn't read.
Future<Preferences> settingsAfterTheImport() async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  final prefs = await Preferences.open();
  await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
  return prefs;
}
