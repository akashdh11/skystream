import 'dart:async';
import 'dart:io';

import 'stand_in_reply.dart';
import 'stand_in_request.dart';
import 'test_http_server.dart';

/// A Stremio add-on on the loopback interface, serving made-up catalogs, for
/// the tests of the add-ons' catalogs and for device suites.
///
/// It is a [TestHttpServer] with a route for its manifest and one for every
/// path under its catalogs. A client reaches it through [manifestUrl], the
/// address a person adds, whose path holds a key, as a configured add-on's
/// does. Two add-ons are two stand-ins.
///
/// ## The catalogs
///
/// They are the ones [start] is given, or [stremioStandInCatalogs]: one of
/// each kind an app meets. Everything in them is made up: no title, genre or
/// answer comes from an add-on.
/// - **A title** is a number from 1 in its type, and the same title in every
///   catalog of that type: `Stand-in Film <n>`, `Stand-in Series <n>`, or
///   `Stand-in <type> <n>` of any other type. Its id is
///   `stand-in:<type>:<n>`, which no rule reads as an IMDb or TMDB id, so
///   nothing asks another add-on for it.
/// - **Its years** (`releaseInfo`) are one, `2001`, or a series' `2001–2004`
///   and `2002–` by turns.
/// - **Its pictures** are `/poster/<n>.png`, or `/backdrop/<n>.png` in a
///   landscape catalog, and the background `/backdrop/<n>.png`, each under
///   the `art` [start] is given, else on the stand-in's own server, where
///   nothing serves them. Every third title has no background, and every
///   tenth no picture at all.
///
/// ## The routes, each under `/<key>`
///
/// - **`/manifest.json`** lists the catalogs, in their order, with the extras
///   each takes.
/// - **`/catalog/<type>/<id>.json`** and
///   **`/catalog/<type>/<id>/<extras>.json`**, with `skip`, `genre` and
///   `search` as `skip=100&genre=Drama`, answer a page of the catalog, as its
///   [StremioStandInCatalog] says. A genre that isn't the catalog's has no
///   title. A search finds the titles whose name holds it, whatever its case.
///   Any other extra is ignored. A catalog the manifest doesn't list is a 404.
/// - **`/meta/<type>/<id>.json`**, once [start] is given `titlePages`, answers
///   a title of its catalogs: what a catalog says of it, and a description. A
///   series has two episodes besides. A title no catalog has is a 404.
///
/// ## How a request is answered
///
/// 1. A slow catalog keeps it waiting, until [release].
/// 2. A failure armed with [failNext] answers it, whatever it is.
/// 3. A failing catalog answers 500, until [mend].
/// 4. A `skip` that is no count, or extras that can't be read, are a 400.
/// 5. Otherwise it is answered as above.
///
/// The stand-in's own errors are JSON, `{"err": <why>}`, in words of its own.
///
/// Each request to a route is recorded in [requests] before its answer goes. A
/// path with no route, one under another key among them, is answered 404, with
/// no body, by the server underneath. It is not recorded, and it takes no
/// armed failure.
///
/// ## Where it differs from an add-on
///
/// - It serves catalogs, and titles when it is told to: no `stream` or
///   `subtitles`.
/// - Its errors' statuses and words are its own.
/// - The method and the headers are not read, and it sends no `cacheMaxAge`.
///
/// It never prints.
final class StremioStandIn {
  StremioStandIn._(
    this._server,
    this.key,
    this.name,
    this._listed,
    this._art,
    this._titlePages,
  ) : _path = '/${Uri.encodeComponent(key)}' {
    for (final catalog in _listed) {
      _catalogs.putIfAbsent('${catalog.type}/${catalog.id}', () => catalog);
    }
    for (final MapEntry(key: at, value: catalog) in _catalogs.entries) {
      if (catalog.slow) _holds[at] = Completer<void>();
      if (catalog.failing) _failing.add(at);
    }
    _server
      ..route(
        '$_path/manifest.json',
        (request) => _serve(
          request,
          (_, _, _) => StandInReply.json(HttpStatus.ok, _manifest),
        ),
      )
      ..routeUnder('$_path/catalog/', (request) async {
        if (_holds[_askedOf(request)?.catalog] case final hold?) {
          _waiting++;
          await hold.future;
          _waiting--;
        }
        await _serve(request, (asked, _, _) => _page(asked));
      });
    if (_titlePages) {
      _server.routeUnder(
        '$_path/meta/',
        (request) => _serve(request, (asked, _, _) => _titlePage(asked)),
      );
    }
  }

  /// Starts the stand-in on the IPv4 loopback address, on a port the system
  /// picks: the add-on [name], with [catalogs] in that order. Two that are
  /// installed together have names of their own.
  ///
  /// [key] is in its address. It is made up, never a real one. An empty one is
  /// an [ArgumentError], which names the argument and not its value.
  ///
  /// The titles' pictures are under [art], a server's address with no slash at
  /// its end, or on the stand-in itself, where nothing serves them. With
  /// [titlePages] the add-on answers a title's page too.
  static Future<StremioStandIn> start({
    String key = 'stand-in-addon-key',
    String name = 'Stand-in Add-on',
    List<StremioStandInCatalog> catalogs = stremioStandInCatalogs,
    Uri? art,
    bool titlePages = false,
  }) async {
    if (key.isEmpty) throw ArgumentError('must not be empty', 'key');
    return StremioStandIn._(
      await TestHttpServer.start(),
      key,
      name,
      List.unmodifiable(catalogs),
      art,
      titlePages,
    );
  }

  final TestHttpServer _server;
  final List<StremioStandInCatalog> _listed;

  /// Where the pictures are, or null for the stand-in's own server.
  final Uri? _art;

  /// Whether it answers a title's page.
  final bool _titlePages;

  /// What every path of the add-on starts with: its key.
  final String _path;

  /// The catalogs, by `type/id`: the first of any listed twice.
  final Map<String, StremioStandInCatalog> _catalogs = {};

  /// What each slow catalog's requests wait for, until it is released.
  final Map<String, Completer<void>> _holds = {};
  final Set<String> _failing = {};
  final List<StandInRequest> _log = [];
  final List<StandInReply> _failures = [];
  int _waiting = 0;

  /// The key in the add-on's address: a test may compare it, as a truth value,
  /// but must never log or write it.
  final String key;

  /// The add-on's name, in its manifest.
  final String name;

  /// The manifest's id, made of [name]. The app takes two addresses with one id
  /// for two settings of one add-on, and puts the second in the first's place:
  /// two stand-ins of one test need names of their own.
  String get _id =>
      'test.${name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-')}';

  /// The add-on's address, as a person adds it:
  /// `http://127.0.0.1:<port>/<key>/manifest.json`. A test must never log or
  /// write it.
  String get manifestUrl => '${_server.base.resolve('$_path/manifest.json')}';

  /// Every request the routes answered so far, in the order they were
  /// answered, each with the status it was answered with.
  ///
  /// A record's path starts after the key: `/catalog/movie/popular.json`. A
  /// request that waits ([waiting]) isn't there yet.
  List<StandInRequest> get requests => List.unmodifiable([
    for (final request in _log)
      StandInRequest(
        method: request.method,
        path: request.path.substring(_path.length),
        query: request.query,
        headers: request.headers,
        body: request.body,
        at: request.at,
        status: request.status,
      ),
  ]);

  /// How many requests the slow catalogs keep waiting now.
  int get waiting => _waiting;

  /// Has the slow catalog [catalog], `type/id`, answer those that wait, and
  /// every other from now on at once. One that isn't slow is an
  /// [ArgumentError].
  void release(String catalog) {
    if (_catalogs[catalog]?.slow != true) {
      throw ArgumentError.value(catalog, 'catalog', 'is not a slow one');
    }
    _holds.remove(catalog)?.complete();
  }

  /// Has the failing catalog [catalog], `type/id`, answer its titles from now
  /// on. One that isn't failing is an [ArgumentError].
  void mend(String catalog) {
    if (_catalogs[catalog]?.failing != true) {
      throw ArgumentError.value(catalog, 'catalog', 'is not a failing one');
    }
    _failing.remove(catalog);
  }

  /// Answers the next [times] requests with [status], [headers] and [body],
  /// whatever they ask. After them the add-on answers again.
  ///
  /// [status] is an HTTP status, from 100 to 599. [body] goes as it is
  /// written when it is a `String`, as JSON when it is anything else, and not
  /// at all when it is null. JSON is labelled `application/json` unless
  /// [headers] give a content type of their own. [headers] with an empty name,
  /// or with `content-length` or `transfer-encoding` in any case, which the
  /// stand-in sets itself, are an [ArgumentError], and arm nothing. Failures
  /// armed by several calls answer in the order they were armed. Only a
  /// request to a routed path takes one.
  void failNext(
    int status, {
    int times = 1,
    Map<String, String> headers = const {},
    Object? body,
  }) => armStandInFailures(
    _failures,
    status,
    times: times,
    headers: headers,
    body: body,
  );

  /// Stops listening and drops the connections still open, those of the
  /// requests that wait among them.
  Future<void> close() => _server.close();

  Future<void> _serve(HttpRequest request, StandInAnswer answer) =>
      serveStandIn(
        request,
        failures: _failures,
        log: _log,
        answer: answer,
        error: _error,
      );

  Map<String, Object?> get _manifest => {
    'id': _id,
    'name': name,
    'version': '1.0.0',
    'description': 'Made-up catalogs.',
    'resources': ['catalog', if (_titlePages) 'meta'],
    'types': [
      ...{for (final catalog in _listed) catalog.type},
    ],
    'catalogs': [for (final catalog in _listed) catalog._listing],
  };

  /// The page a request under the catalogs' route asks.
  StandInReply _page(HttpRequest request) {
    final asked = _askedOf(request);
    final catalog = _catalogs[asked?.catalog];
    if (catalog == null) {
      return _error(HttpStatus.notFound, 'The add-on has no such catalog.');
    }
    if (_failing.contains(asked!.catalog)) {
      return _error(HttpStatus.internalServerError, 'This catalog fails.');
    }
    final Map<String, String> extras;
    try {
      extras = Uri.splitQueryString(asked.extras);
    } on Object {
      throw const StandInMalformed("The extras can't be read.");
    }
    return StandInReply.json(HttpStatus.ok, {
      'metas': catalog._titles(extras, _pictures),
    });
  }

  /// The address the pictures' paths follow.
  Uri get _pictures => switch (_art) {
    null => _server.base,
    final art => art.replace(path: '${art.path}/'),
  };

  /// The title a request under the titles' route asks.
  StandInReply _titlePage(HttpRequest request) {
    final path = request.uri.path.substring('$_path/meta/'.length);
    if (path.split('/') case [final type, final file]
        when file.endsWith('.json')) {
      final id = Uri.decodeComponent(file.substring(0, file.length - 5));
      for (final catalog in _listed) {
        if (catalog.type != type) continue;
        if (catalog._pageOf(id, _pictures) case final title?) {
          return StandInReply.json(HttpStatus.ok, {'meta': title});
        }
      }
    }
    return _error(HttpStatus.notFound, 'The add-on has no such title.');
  }

  /// The catalog a request asks, `type/id`, and its extras as they were sent;
  /// null for a path that is no catalog's.
  ({String catalog, String extras})? _askedOf(HttpRequest request) {
    final path = request.uri.path.substring('$_path/catalog/'.length);
    if (!path.endsWith('.json')) return null;
    return switch (path.substring(0, path.length - 5).split('/')) {
      [final type, final id] => (catalog: '$type/$id', extras: ''),
      [final type, final id, final extras] => (
        catalog: '$type/$id',
        extras: extras,
      ),
      _ => null,
    };
  }
}

/// An error the stand-in answers itself, with a message of its own.
StandInReply _error(int status, String message) =>
    StandInReply.json(status, {'err': message});

/// What a [StremioStandInCatalog] does with `skip`.
enum StremioStandInSkip {
  /// The manifest lists it, and a page starts after the entries it counts.
  served,

  /// The manifest lists it, and every page is the first.
  ignored,

  /// The manifest doesn't list it, and every page is the first.
  absent,
}

/// One catalog of a [StremioStandIn].
final class StremioStandInCatalog {
  /// The catalog [type]/[id], both as an address holds them, named [name].
  const StremioStandInCatalog(
    this.type,
    this.id, {
    required this.name,
    this.titles = 20,
    this.pageSize = 100,
    this.skip = StremioStandInSkip.served,
    this.genres = const [],
    this.needs,
    this.shape,
    this.doubles = false,
    this.slow = false,
    this.failing = false,
  }) : assert(titles >= 0, 'A catalog has no fewer than no titles.'),
       assert(pageSize > 0, 'A page has a title or more.');

  final String type;
  final String id;
  final String name;

  /// How many titles it has: 1 to [titles] of its [type].
  final int titles;

  /// The most entries a page has.
  final int pageSize;

  final StremioStandInSkip skip;

  /// The genres it can be asked by, each title in one, by turns.
  final List<String> genres;

  /// The extra a request must have, `search` or `genre`, or null for none:
  /// without it the answer has no title.
  final String? needs;

  /// Its titles' `posterShape`, `landscape` or `square`, or null to send none.
  final String? shape;

  /// Whether it lists titles twice: its first, and each page's last, which
  /// starts the next page again.
  final bool doubles;

  /// Whether its requests wait, until [StremioStandIn.release].
  final bool slow;

  /// Whether it answers 500, until [StremioStandIn.mend].
  final bool failing;

  /// It, as the manifest lists it.
  Map<String, Object?> get _listing => {
    'type': type,
    'id': id,
    'name': name,
    'extra': [
      if (needs == 'search') {'name': 'search', 'isRequired': true},
      if (genres.isNotEmpty)
        {
          'name': 'genre',
          if (needs == 'genre') 'isRequired': true,
          'options': genres,
        },
      if (skip != StremioStandInSkip.absent) {'name': 'skip'},
    ],
  };

  /// The page it answers to [extras], its pictures on [server].
  List<Map<String, Object?>> _titles(Map<String, String> extras, Uri server) {
    final from = int.tryParse(extras['skip'] ?? '0');
    if (from == null || from < 0) {
      throw const StandInMalformed('The skip is no count.');
    }
    if (needs != null && !extras.containsKey(needs)) return const [];
    final genre = extras['genre'];
    final search = extras['search']?.toLowerCase() ?? '';
    final entries = <int>[];
    for (var n = 1; n <= titles; n++) {
      if (genre != null && genre != _genreOf(n)) continue;
      if (!_nameOf(n).toLowerCase().contains(search)) continue;
      if (doubles && entries.isNotEmpty && entries.length % pageSize == 0) {
        entries.add(entries.last);
      }
      entries.add(n);
      if (doubles && entries.length == 1) entries.add(n);
    }
    return [
      for (final n
          in entries
              .skip(skip == StremioStandInSkip.served ? from : 0)
              .take(pageSize))
        _title(n, server),
    ];
  }

  /// The page of its title [id], or null for one it doesn't have.
  Map<String, Object?>? _pageOf(String id, Uri server) {
    for (var n = 1; n <= titles; n++) {
      if (id != 'stand-in:$type:$n') continue;
      return {
        ..._title(n, server),
        'description': 'What happens in ${_nameOf(n)}.',
        if (type == 'series')
          'videos': [
            for (var episode = 1; episode <= 2; episode++)
              {
                'id': '$id:1:$episode',
                'title': 'Episode $episode',
                'season': 1,
                'episode': episode,
              },
          ],
      };
    }
    return null;
  }

  Map<String, Object?> _title(int n, Uri server) {
    final poster = shape == 'landscape' ? 'backdrop' : 'poster';
    final year = 2000 + n % 20;
    return {
      'id': 'stand-in:$type:$n',
      'type': type,
      'name': _nameOf(n),
      if (n % 10 != 0) 'poster': '${server.resolve('$poster/$n.png')}',
      'posterShape': ?shape,
      if (n % 10 != 0 && n % 3 != 0)
        'background': '${server.resolve('backdrop/$n.png')}',
      'releaseInfo': type != 'series'
          ? '$year'
          : n.isOdd
          ? '$year–${year + 3}'
          : '$year–',
      'genres': [?_genreOf(n)],
    };
  }

  String _nameOf(int n) => switch (type) {
    'movie' => 'Stand-in Film $n',
    'series' => 'Stand-in Series $n',
    _ => 'Stand-in $type $n',
  };

  String? _genreOf(int n) =>
      genres.isEmpty ? null : genres[(n - 1) % genres.length];
}

/// The genres of [stremioStandInCatalogs]. The last holds what an address may
/// not.
const stremioStandInGenres = [
  'Stand-in Drama',
  'Stand-in Comedy',
  'Stand-in Crime',
  'Stand-in Sci-Fi & Fantasy',
];

/// The catalogs of a [StremioStandIn] that is given none, one of each kind an
/// app meets: several pages by `skip` with genres; the same name for another
/// type; landscape pictures; doubles; one that ignores `skip`; an empty, a
/// slow and a failing one; one listed twice; and two that can't be browsed,
/// since they need a search or a genre.
const stremioStandInCatalogs = [
  StremioStandInCatalog(
    'movie',
    'popular',
    name: 'Stand-in Popular',
    titles: 250,
    genres: stremioStandInGenres,
  ),
  StremioStandInCatalog(
    'series',
    'popular',
    name: 'Stand-in Popular',
    titles: 40,
    pageSize: 20,
  ),
  _wide,
  StremioStandInCatalog(
    'movie',
    'doubles',
    name: 'Stand-in Doubles',
    titles: 30,
    pageSize: 20,
    doubles: true,
  ),
  StremioStandInCatalog(
    'movie',
    'stuck',
    name: 'Stand-in Stuck',
    titles: 30,
    pageSize: 20,
    skip: StremioStandInSkip.ignored,
  ),
  StremioStandInCatalog('movie', 'empty', name: 'Stand-in Empty', titles: 0),
  StremioStandInCatalog('movie', 'slow', name: 'Stand-in Slow', slow: true),
  StremioStandInCatalog(
    'movie',
    'failing',
    name: 'Stand-in Failing',
    failing: true,
  ),
  _wide,
  StremioStandInCatalog(
    'movie',
    'search',
    name: 'Stand-in Search',
    needs: 'search',
  ),
  StremioStandInCatalog(
    'movie',
    'by-genre',
    name: 'Stand-in By genre',
    genres: stremioStandInGenres,
    needs: 'genre',
  ),
];

const _wide = StremioStandInCatalog(
  'movie',
  'wide',
  name: 'Stand-in Wide',
  skip: StremioStandInSkip.absent,
  shape: 'landscape',
);
