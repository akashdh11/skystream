import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:skystream/core/services/torrent_service.dart';

/// A TorrServer for the torrent service's tests: the plugin's calls on one
/// side, the server's HTTP API on the other ([client]), over one state.
///
/// Its `/settings` does what TorrServer's does (`web/api/settings.go`,
/// `settings/btsets.go`): the token or 401, a known action or 400; `get`
/// answers the whole struct; `set` replaces it, zeroing every field it wasn't
/// sent and applying the four failsafes, then drops every torrent.
class FakeTorrServer implements FlutterTorrentServer {
  FakeTorrServer({
    Map<String, Object?> settings = const {},
    this.acceptToken,
    this.mobile = false,
    this.port = 8090,
  }) : settings = <String, Object?>{...defaultSettings, ...settings};

  /// Android's and iOS's server, in the app's process, whose token stays the
  /// app's. A desktop's is a process for each start, with a token of its own. On
  /// all of them each start and stop waits for the one before.
  ///
  /// Here a mobile `set` also stands for one that isn't TorrServer's quick
  /// path: it stores the values, drops every torrent, then rebuilds the client
  /// while [holdSet] holds, turning adds away meanwhile (`SetSettings`: "BT
  /// client not connected").
  final bool mobile;

  /// What `start` answers: the server's port, or -1 when it didn't start.
  final int port;

  /// Whether a mobile `set` is rebuilding the client now.
  bool rebuilding = false;

  /// Whether a server runs: from a start until the next stop, and one started
  /// after a stop is a new one, with nothing loaded and nothing rebuilding.
  bool get running => _life != null;

  /// The running server's life, which ends with its [stop]: what was asked of
  /// it and still waits fails then, as its connections close.
  Completer<void>? _life;

  /// The native starts and stops, one after the other.
  Future<void> _lane = Future<void>.value();

  /// TorrServer's defaults, as a `get` on a fresh database answers them.
  static const Map<String, Object?> defaultSettings = <String, Object?>{
    'CacheSize': 67108864,
    'ReaderReadAHead': 95,
    'PreloadCache': 50,
    'UseDisk': false,
    'TorrentsSavePath': '',
    'RemoveCacheOnDrop': false,
    'ForceEncrypt': false,
    'RetrackersMode': 1,
    'TorrentDisconnectTimeout': 30,
    'EnableDebug': false,
    'EnableDLNA': false,
    'FriendlyName': '',
    'EnableIPv6': false,
    'DisableTCP': false,
    'DisableUTP': false,
    'DisableUPNP': false,
    'DisableDHT': false,
    'DisablePEX': false,
    'DisableUpload': false,
    'DownloadRateLimit': 0,
    'UploadRateLimit': 0,
    'ConnectionsLimit': 25,
    'PeersListenPort': 0,
  };

  /// What a `get` answers now.
  final Map<String, Object?> settings;

  /// The token the server takes, when it isn't the one it handed out.
  final String? acceptToken;

  /// Every call and request, in order: `start`, `stop`, `external` (its hold
  /// asked for), `echo`, `get`, `set`,
  /// `set done` (mobile), `adding`, `add refused`, `add:<hash>`,
  /// `status:<hash>`, `playlist`.
  final List<String> log = <String>[];

  /// Every `/settings` request, for its headers.
  final List<http.Request> settingsRequests = <http.Request>[];

  /// The `sets` of the last `set`.
  Map<String, Object?>? lastSet;

  /// The torrents loaded now.
  final Set<String> loaded = <String>{};

  /// When set, each add, each set, or each native start or stop waits for it.
  Completer<void>? holdAdd;
  Completer<void>? holdSet;

  /// When set, a read's answer arrives once it completes: also after a stop,
  /// when it was on its way by then.
  Completer<void>? holdGet;
  Completer<void>? holdStart;
  Completer<void>? holdStop;

  /// When set, every set answers this status and applies nothing.
  int? setStatus;

  /// Every set answers 200 and applies nothing.
  bool ignoreSet = false;

  /// Whether `/echo` answers.
  bool echoes = true;

  /// How many of the next `/echo`s go unanswered.
  int missedEchoes = 0;

  /// Whether every add is turned away.
  bool refuseAdds = false;

  /// Whether the torrents' metadata has come: until then a status lists no
  /// files.
  bool metadata = true;

  /// The files of every torrent, as a status lists them.
  List<Map<String, Object?>> files = const [
    // File 0 has no id: TorrServer's ids are 0-based and omitempty.
    {'path': 'Film/poster.jpg', 'length': 10},
    {'id': 1, 'path': 'Film/Film.mp4', 'length': 1000},
    {'id': 2, 'path': 'Film/Trailer.mkv', 'length': 900},
  ];

  /// How many of the next statuses fail, as one that took too long does.
  int missedStatuses = 0;

  /// What the platform was told of an external player's hold, in order.
  final List<bool> externalHolds = <bool>[];

  /// The words that came with the last of these holds.
  ExternalPlayerWords? externalWords;

  /// Whether Android lets the app run on behind another one.
  bool allowsExternal = true;

  /// When set, that answer waits for it.
  Completer<void>? holdExternal;

  /// Ends the external player's hold, as the notification's button does.
  final StreamController<void> externalEnds =
      StreamController<void>.broadcast();

  String? _token;

  @override
  String? get authToken => _token;

  @override
  Future<int> start() => _inTurn(_start);

  Future<int> _start() async {
    log.add('start');
    await holdStart?.future;
    if (port <= 0) return port;
    if (!running) {
      _life = Completer<void>();
      loaded.clear();
      rebuilding = false;
      _token = mobile ? 'the app token' : 'token-${log.length}';
    }
    return port;
  }

  @override
  Future<void> stop() => _inTurn(() async {
    log.add('stop');
    await holdStop?.future;
    _life?.complete();
    _life = null;
    _token = null;
  });

  @override
  Future<bool> externalPlayer({
    required bool holds,
    ExternalPlayerWords? words,
  }) async {
    externalHolds.add(holds);
    if (!holds) return true;
    log.add('external');
    externalWords = words;
    await holdExternal?.future;
    return allowsExternal;
  }

  @override
  Stream<void> get externalPlayerEnded => externalEnds.stream;

  Future<T> _inTurn<T>(Future<T> Function() body) {
    final turn = _lane.then((_) => body());
    _lane = turn.then((_) {}, onError: (_) {});
    return turn;
  }

  /// Waits for [held], if anything; fails once the server is stopped.
  Future<void> _whileItRuns(Completer<void>? held) async {
    final life = _life;
    if (life == null) throw http.ClientException('Connection refused');
    if (held != null) await Future.any([held.future, life.future]);
    if (!identical(life, _life)) throw http.ClientException('Connection reset');
  }

  @override
  Future<String?> addTorrent(String link) async {
    log.add('adding');
    await _whileItRuns(null);
    if (rebuilding || refuseAdds) {
      log.add('add refused');
      throw Exception('Failed to add torrent: BT client not connected');
    }
    await _whileItRuns(holdAdd);
    final hash = infoHashOf(link) ?? 'f' * 40;
    loaded.add(hash);
    log.add('add:$hash');
    return hash;
  }

  @override
  Future<Map<String, dynamic>?> getTorrentStatus(String hash) async {
    log.add('status:$hash');
    await _whileItRuns(null);
    if (missedStatuses > 0) {
      missedStatuses -= 1;
      throw Exception('Read timed out');
    }
    // Desktop's client throws on the 404 an unloaded torrent gets.
    if (!loaded.contains(hash)) throw Exception('404');
    return <String, dynamic>{
      'hash': hash,
      'active_peers': 12,
      'total_peers': 80,
      if (metadata) 'file_stats': <dynamic>[...files],
    };
  }

  /// Waits until [entry] is in [log].
  Future<void> reached(String entry) async {
    for (var i = 0; i < 1000 && !log.contains(entry); i++) {
      await Future<void>.delayed(Duration.zero);
    }
    if (!log.contains(entry)) fail('never reached $entry: $log');
  }

  /// The server's HTTP API.
  http.Client get client => MockClient((request) async {
    switch (request.url.path) {
      case '/echo':
        log.add('echo');
        await _whileItRuns(null);
        if (!echoes) throw http.ClientException('Connection refused');
        if (missedEchoes > 0) {
          missedEchoes -= 1;
          throw http.ClientException('Connection refused');
        }
        return http.Response('Kuukiyomi torrserver', 200);
      case '/playlist':
        log.add('playlist');
        return http.Response('hash is empty', 400);
      case '/settings':
        settingsRequests.add(request);
        await _whileItRuns(null);
        final token = acceptToken ?? _token;
        if (token == null ||
            request.headers[FlutterTorrentServer.authTokenHeader] != token) {
          return http.Response('', 401);
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        switch (body['action']) {
          case 'get':
            log.add('get');
            final answer = http.Response(jsonEncode(settings), 200);
            await holdGet?.future;
            return answer;
          case 'set':
            log.add('set');
            lastSet = Map<String, Object?>.of(
              body['sets'] as Map<String, dynamic>,
            );
            if (mobile) {
              // SetBTSets first, then the drop and the rebuild.
              if (!ignoreSet) _apply(lastSet!);
              loaded.clear();
              rebuilding = true;
              await _whileItRuns(holdSet);
              rebuilding = false;
              log.add('set done');
              return http.Response('', 200);
            }
            await _whileItRuns(holdSet);
            if (setStatus case final status?) return http.Response('', status);
            if (!ignoreSet) _apply(lastSet!);
            loaded.clear();
            return http.Response('', 200);
        }
        return http.Response('action is empty', 400);
    }
    return http.Response('', 404);
  });

  /// `SetBTSets`: the struct replaced, a field it wasn't sent zeroed, then
  /// the failsafes. encoding/json matches keys case-insensitively and drops
  /// what matches no field.
  void _apply(Map<String, Object?> sets) {
    Object? zero(Object? value) => switch (value) {
      int() => 0,
      bool() => false,
      String() => '',
      _ => null,
    };
    final next = <String, Object?>{
      for (final entry in defaultSettings.entries) entry.key: zero(entry.value),
    };
    for (final entry in sets.entries) {
      for (final key in defaultSettings.keys) {
        if (key.toLowerCase() == entry.key.toLowerCase()) {
          next[key] = entry.value;
        }
      }
    }
    if (next['CacheSize'] == 0) next['CacheSize'] = 64 << 20;
    if (next['ConnectionsLimit'] == 0) next['ConnectionsLimit'] = 25;
    if (next['TorrentDisconnectTimeout'] == 0) {
      next['TorrentDisconnectTimeout'] = 30;
    }
    next['ReaderReadAHead'] = (next['ReaderReadAHead']! as int).clamp(5, 100);
    settings
      ..clear()
      ..addAll(next);
  }
}
