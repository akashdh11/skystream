import 'dart:async';
import 'dart:convert';
import 'dart:io'
    show Directory, File, FileSystemException, HttpHeaders, HttpStatus;
import 'dart:typed_data' show BytesBuilder;

import 'package:clock/clock.dart';
import 'package:collection/collection.dart' show maxBy, minBy;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_torrent_server/flutter_torrent_server.dart';

import '../logger/app_logger.dart';
import '../storage/app_temp_directory.dart' show appTempDirectory;
import '../utils/torrent_file_parser.dart';
import '../utils/app_utils.dart';
import '../models/torrent_status.dart';

/// What a server start did to TorrServer's buffer settings (spec 5).
enum TorrentSettingsOutcome {
  /// The server held the sizes handed over already: nothing was written.
  unchanged,

  /// Written, and the read-back shows both values.
  applied,

  /// A read, the write or the read-back failed, or the server didn't take
  /// the values: it keeps what it has, and the torrent plays on that.
  failed,

  /// No sizes were handed over: the settings were left alone.
  notAsked,
}

/// One server start's settings work, as the QoE log records it.
@immutable
class TorrentSettings {
  const TorrentSettings(
    this.outcome, {
    this.wantMb,
    this.wantAhead,
    this.hadMb,
    this.hadAhead,
    this.setMs,
    this.readBackOk,
    this.error,
  });

  final TorrentSettingsOutcome outcome;

  /// The cache handed over, in MB, and the share of it held ahead.
  final int? wantMb;
  final int? wantAhead;

  /// What the server held when the start read it.
  final int? hadMb;
  final int? hadAhead;

  /// How long the write took to answer, when there was one.
  final int? setMs;

  /// Whether the read after the write shows both values.
  final bool? readBackOk;

  /// What went wrong, for a failure.
  final String? error;

  Map<String, Object?> toJson() => <String, Object?>{
    'settings': outcome.name,
    'wantMb': ?wantMb,
    'wantAhead': ?wantAhead,
    'hadMb': ?hadMb,
    'hadAhead': ?hadAhead,
    'setMs': ?setMs,
    'readBackOk': ?readBackOk,
    'error': ?error,
  };
}

/// The infohash a magnet names, as the lowercase hex TorrServer's
/// `/torrents` wants: 40 hex characters, or 32 of base32. Null when [link]
/// names none (an `https` `.torrent` has none until it is added).
String? infoHashOf(String link) {
  final match = RegExp(r'[?&]xt=urn:btih:([0-9A-Za-z]+)(?=&|$)')
      .firstMatch(link);
  final id = match?.group(1);
  if (id == null) return null;
  if (id.length == 40 && RegExp(r'^[0-9A-Fa-f]+$').hasMatch(id)) {
    return id.toLowerCase();
  }
  if (id.length != 32) return null;
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final hex = StringBuffer();
  var bits = 0;
  var value = 0;
  for (final char in id.toUpperCase().split('')) {
    final digit = alphabet.indexOf(char);
    if (digit < 0) return null;
    value = (value << 5) | digit;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      hex.write(((value >> bits) & 0xff).toRadixString(16).padLeft(2, '0'));
      value &= (1 << bits) - 1;
    }
  }
  return hex.toString();
}

/// The file a magnet selects with BEP 53's `so=` (select only): its first
/// index. Stremio's `fileIdx` rides here, so a season pack plays the episode
/// that was picked. Null when the link selects none.
int? selectedFileOf(String link) {
  final match = RegExp(r'[?&]so=(\d+)').firstMatch(link);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Says which of a torrent's [videos] is to play, by its [TorrentEntry.index].
/// Null when nobody waits for it any more.
typedef ChooseTorrentVideo = Future<int?> Function(List<TorrentEntry> videos);

const int _mib = 1 << 20;

/// TorrServer answers a read at once; three seconds is the probe's figure.
const Duration _readTimeout = Duration(seconds: 3);

/// A write of the cache's size and read-ahead alone answers at once: the
/// server applies it to the running engine (`hotOnly`, `torr/apihelper.go`).
/// Any other change drops every torrent and builds the client again, with
/// two one-second sleeps and a public-IP lookup of no deadline of its own:
/// this bounds that.
const Duration _writeTimeout = Duration(seconds: 20);

/// A server that doesn't answer its `/echo` in this long is taken for dead.
const Duration _echoTimeout = Duration(seconds: 1);

/// A desktop server that misses its `/echo` is asked once more this much
/// later before it is taken for dead: a second's jank is not a death.
const Duration _echoAgainAfter = Duration(milliseconds: 500);

/// After a settings write that didn't answer, TorrServer may still be
/// dropping its torrents and building its client again, turning adds away
/// meanwhile ("BT client not connected"): a failed add is tried again this
/// often, until this long after the write gave up.
const Duration _addAgainEvery = Duration(seconds: 2);
const Duration _addAgainFor = Duration(seconds: 60);

/// How long the app's server stays up after its last torrent: going back, or on
/// to the next episode, doesn't start it again.
const Duration _keptAfterLast = Duration(seconds: 60);

/// How many statuses in a row may fail before a torrent is given up: on phones
/// and TVs one that takes 5 s does.
const int _failedStatuses = 3;

/// A claim on the torrent server: [TorrentService.hold] makes one, and the
/// server stops a minute after the last one is let go
/// ([TorrentService.release]).
class TorrentHold {
  TorrentHold._(this.holder);

  /// A hold made by a stand-in service in a test.
  @visibleForTesting
  TorrentHold.forTesting(this.holder);

  /// Who holds it, for the logs: `player`, `external`.
  final String holder;
  bool _released = false;
}

class TorrentService {
  static final TorrentService _instance = TorrentService._internal();
  factory TorrentService() => _instance;
  TorrentService._internal()
    : _server = FlutterTorrentServer(),
      _keepFor = _keptAfterLast;

  /// A service over [server], for tests; its HTTP goes through the zone's
  /// client (`http.runWithClient`). The server stops with its last hold, or
  /// [keepFor] after it.
  @visibleForTesting
  TorrentService.forTesting(this._server, {Duration keepFor = Duration.zero})
    : _keepFor = keepFor;

  final FlutterTorrentServer _server;

  /// How long the server stays up once nobody holds it.
  final Duration _keepFor;

  String? _serverUrl;
  bool _isStarted = false;
  String? _activeTorrentHash;

  /// Who holds the server now: it stops [_keepFor] after the last lets go.
  final Set<TorrentHold> _holds = <TorrentHold>{};

  /// Runs while the server is up and nobody holds it; stops it at its end.
  Timer? _ending;

  /// Whether the running server was kept from a torrent before, and no start
  /// has found the next one's sizes yet: the first that does writes them.
  bool _kept = false;

  /// An external player's hold: kept until the next player open
  /// ([releaseExternal]), or until Android ends it.
  TorrentHold? _external;

  /// Android's word that it has ended the external player's hold.
  StreamSubscription<void>? _externalEnds;

  /// What Android's notification says while an external player holds the
  /// server, in the language of that moment.
  ExternalPlayerWords Function()? externalWords;

  /// The sizes the next start writes; see [bufferForNextStart].
  ({int cacheMb, int readAheadPercent})? _nextBuffer;

  /// The start under way, which every caller waits on.
  Future<void>? _starting;

  /// A start a [stop] cut short: the next start waits for it. The server takes
  /// starts and stops in turn, so it would come after that stop in any case. But
  /// an open that is left while it waits here starts no server for nothing, and
  /// what the cut-short start still asks its server for is over by then.
  Future<void>? _cutShort;

  /// Until when a failed add is tried again: set by a settings write that
  /// didn't answer, as the server may still be building its client. It ends
  /// with the server: a new one isn't rebuilding.
  DateTime? _rebuildingUntil;

  /// Moved on by every [stop]: whatever waited for the server before it
  /// commits nothing, and asks nothing of the next.
  int _life = 0;

  /// Counts the opens, so only the newest names the torrent that plays: one
  /// given up on can still be waiting for its metadata minutes later.
  int _opens = 0;

  /// What the last start did to the settings, until an open takes it.
  TorrentSettings? _startSettings;

  /// Hands over the cache, in MB, and the share of it held ahead of the read
  /// point, for the next start to write (spec 5).
  ///
  /// Never posts: the write happens in [start], before the first torrent of
  /// a server's life is added, or the first since it was kept ([release]). The
  /// server applies it to the running engine, the torrents it holds kept
  /// (`hotOnly`, `torr/apihelper.go`).
  void bufferForNextStart({
    required int cacheMb,
    required int readAheadPercent,
  }) => _nextBuffer = (cacheMb: cacheMb, readAheadPercent: readAheadPercent);

  /// What the last start did to the server's settings, once: the first open
  /// after a start takes it, and a later open in the same server's life gets
  /// null - the server was already up. The first open on a server that was
  /// kept, and that brought sizes, gets what became of them.
  TorrentSettings? takeStartSettings() {
    final settings = _startSettings;
    _startSettings = null;
    return settings;
  }

  /// The running server's address: the port its start returned (8090 when it
  /// is free on Android and iOS; one the system hands out on the desktops).
  /// Null while no server is up. The player sends its media there straight,
  /// and the device suite reads the server itself.
  String? get serverUrl => _serverUrl;

  Future<TorrentStatus?> getCurrentStatus() async {
    if (_activeTorrentHash == null || !_isStarted) {
      return null;
    }
    try {
      final statusMap = await _server.getTorrentStatus(_activeTorrentHash!);
      if (statusMap != null) {
        return TorrentStatus.fromMap(statusMap);
      }
    } catch (e) {
      if (kDebugMode) debugPrint("Error fetching status: $e");
    }
    return null;
  }

  /// Holds the server for [holder], starting it when it isn't running. The
  /// server runs until every hold is let go ([release]) or [stop].
  Future<TorrentHold> hold(String holder) async {
    final claim = _claim(holder);
    await start();
    return claim;
  }

  TorrentHold _claim(String holder) {
    final claim = TorrentHold._(holder);
    _holds.add(claim);
    _ending?.cancel();
    _ending = null;
    return claim;
  }

  /// Lets [claim] go, once. The last one leaves the server up for [_keepFor],
  /// for whoever holds it next; then it stops.
  Future<void> release(TorrentHold claim) async {
    if (claim._released) return;
    claim._released = true;
    _holds.remove(claim);
    if (identical(claim, _external)) _dropExternal();
    if (_holds.isNotEmpty) return;
    final up = _isStarted || _starting != null;
    if (!up || _keepFor == Duration.zero) return stop();
    _kept = true;
    // The torrent that was let go: its sizes, what a start did with them, and
    // its name, which an open of it that still waits may not give back.
    _nextBuffer = null;
    _startSettings = null;
    _activeTorrentHash = null;
    _opens += 1;
    _endLater();
  }

  /// Stops the server [_keepFor] from now, unless someone holds it by then.
  void _endLater() {
    _ending?.cancel();
    _ending = Timer(_keepFor, () => unawaited(stop()));
  }

  /// Holds the server for an external player, in place of the last one's
  /// hold: the built-in player's dispose no longer stops what the other app
  /// plays.
  ///
  /// Answers whether it stands. False when Android won't let the app run on
  /// behind the other one: nothing is held then, and the torrent can only play
  /// in our own player. So ask while the app is in front.
  Future<bool> holdExternal() async {
    final words = externalWords?.call();
    _externalEnds ??= _server.externalPlayerEnded.listen((_) {
      final held = _external;
      if (held != null) unawaited(release(held));
    });
    // Claimed first, so that a server that is up stays up over the question.
    final previous = _external;
    final claim = _external = _claim('external');
    if (previous != null) await release(previous);
    // Before the server's start, which takes a while: the app is in front now.
    final stands = await _server.externalPlayer(holds: true, words: words);
    if (!stands) {
      await release(claim);
      return false;
    }
    if (!claim._released) await start();
    // Let go meanwhile, unless another hold took its place.
    return holdsExternal;
  }

  /// Whether an external player's hold stands: Android ends one by itself, and
  /// so does its notification's button.
  bool get holdsExternal => _external != null;

  /// Forgets the external player's hold and tells the platform.
  void _dropExternal() {
    _external = null;
    unawaited(_server.externalPlayer(holds: false));
  }

  /// Lets the external player's hold go: the next player open does.
  ///
  /// The platform hears of it without a hold here too: an app that was left
  /// with Back and opened again doesn't know of the one from before.
  Future<void> releaseExternal() async {
    final claim = _external;
    if (claim != null) return release(claim);
    _dropExternal();
  }

  /// Starts the server, once for every caller, and lets torrents in only
  /// once the sizes handed over are written (spec 5): every add in a
  /// server's life comes after its one write.
  ///
  /// A server that was kept from a torrent before gets the next one's sizes
  /// too, from the first start that finds some.
  Future<void> start() {
    // Held by nobody, as a start alone is: a whole minute again.
    if (_ending != null) _endLater();
    final running = _starting;
    if (running != null) {
      // It may have begun before these sizes were handed over.
      return running.then((_) => _isStarted ? start() : null);
    }
    final Future<void> work;
    if (!_isStarted) {
      final life = _life;
      work = _afterCutShort().then((_) => _start(life));
    } else if (_kept && _nextBuffer != null) {
      work = _writeSizes(_serverUrl!, _life);
    } else {
      return Future<void>.value();
    }
    late final Future<void> starting;
    starting = work.whenComplete(() {
      if (identical(_starting, starting)) _starting = null;
    });
    return _starting = starting;
  }

  /// Waits for a start the last [stop] cut short, as long as its write and
  /// its reads may take.
  Future<void> _afterCutShort() async {
    final cutShort = _cutShort;
    _cutShort = null;
    if (cutShort == null) return;
    await cutShort.timeout(_writeTimeout + _readTimeout * 2, onTimeout: () {});
  }

  Future<void> _start(int life) async {
    // A stop while this start waited: there is nothing to start.
    if (life != _life) return;
    try {
      final port = await _server.start();
      if (life != _life) return;
      if (port <= 0) throw Exception("no port");
      final url = "http://127.0.0.1:$port";
      await _writeSizes(url, life);
      if (life != _life) return;
      _serverUrl = url;
      _isStarted = true;
      if (kDebugMode) debugPrint("Torrent Server started at $_serverUrl");
    } catch (e) {
      // The player only says that it couldn't: why is for the log a person sends.
      if (life == _life) talker.warning('[Torrent] no server: $e');
      // The open that asked records a failure, not a server already up.
      if (life == _life && !_kept) {
        _startSettings = TorrentSettings(
          TorrentSettingsOutcome.failed,
          wantMb: _nextBuffer?.cacheMb,
          wantAhead: _nextBuffer?.readAheadPercent,
          error: 'no server',
        );
      }
    }
  }

  /// Gives the server at [url] the sizes handed over, and keeps what became of
  /// them for the open that asks; nobody does once the last holder has left.
  Future<void> _writeSizes(String url, int life) async {
    final settings = await _syncSettings(url, life);
    if (life == _life && !_kept) _startSettings = settings;
  }

  /// Writes the sizes handed over to the server at [url] when they differ
  /// from what it holds: read the settings, put the two values into what was
  /// read, write the whole of it back - TorrServer's set replaces every field
  /// and zeroes what it isn't sent - and read again. Never throws, and asks
  /// nothing more once a stop has ended the server's [life].
  Future<TorrentSettings> _syncSettings(String url, int life) async {
    final want = _nextBuffer;
    if (want == null) {
      return const TorrentSettings(TorrentSettingsOutcome.notAsked);
    }
    _kept = false;
    TorrentSettings failed(String error) => TorrentSettings(
      TorrentSettingsOutcome.failed,
      wantMb: want.cacheMb,
      wantAhead: want.readAheadPercent,
      error: error,
    );
    final token = _server.authToken;
    if (token == null) return failed('no token');
    final current = await _readSettings(url, token);
    if (life != _life) return failed('stopped');
    if (current == null) return failed('read');
    final hadBytes = current['CacheSize'];
    final hadAhead = current['ReaderReadAHead'];
    // A body that isn't TorrServer's is never written over: a set built from
    // it would zero every field it lacks.
    if (hadBytes is! int || hadAhead is! int) return failed('unknown answer');
    final wantBytes = want.cacheMb * _mib;
    final hadMb = hadBytes ~/ _mib;
    if (hadBytes == wantBytes && hadAhead == want.readAheadPercent) {
      return TorrentSettings(
        TorrentSettingsOutcome.unchanged,
        wantMb: want.cacheMb,
        wantAhead: want.readAheadPercent,
        hadMb: hadMb,
        hadAhead: hadAhead,
      );
    }
    final watch = clock.stopwatch()..start();
    String? error;
    try {
      final response = await http
          .post(
            Uri.parse("$url/settings"),
            headers: _headers(token),
            body: jsonEncode(<String, Object?>{
              'action': 'set',
              'sets': <String, Object?>{
                ...current,
                'CacheSize': wantBytes,
                'ReaderReadAHead': want.readAheadPercent,
              },
            }),
          )
          .timeout(_writeTimeout);
      if (response.statusCode != 200) error = 'set ${response.statusCode}';
    } catch (e) {
      error = 'set ${e.runtimeType}';
      if (e is TimeoutException && life == _life) {
        _rebuildingUntil = clock.now().add(_addAgainFor);
      }
    }
    if (life != _life) return failed('stopped');
    final setMs = watch.elapsedMilliseconds;
    // What the server holds now, whatever the write answered.
    final after = await _readSettings(url, token);
    final readBackOk =
        after != null &&
        after['CacheSize'] == wantBytes &&
        after['ReaderReadAHead'] == want.readAheadPercent;
    return TorrentSettings(
      readBackOk
          ? TorrentSettingsOutcome.applied
          : TorrentSettingsOutcome.failed,
      wantMb: want.cacheMb,
      wantAhead: want.readAheadPercent,
      hadMb: hadMb,
      hadAhead: hadAhead,
      setMs: setMs,
      readBackOk: readBackOk,
      error: error ?? (readBackOk ? null : 'not taken'),
    );
  }

  /// The server's settings, TorrServer's whole struct; null on any failure.
  Future<Map<String, Object?>?> _readSettings(String url, String token) async {
    try {
      final response = await http
          .post(
            Uri.parse("$url/settings"),
            headers: _headers(token),
            body: jsonEncode(const <String, Object?>{'action': 'get'}),
          )
          .timeout(_readTimeout);
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      return body is Map<String, Object?> ? body : null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, String> _headers(String token) => <String, String>{
    'Content-Type': 'application/json',
    FlutterTorrentServer.authTokenHeader: token,
  };

  /// Stops the server at once, for teardown: every hold goes with it.
  Future<void> stop() {
    for (final claim in _holds) {
      claim._released = true;
    }
    _holds.clear();
    if (_external != null) _dropExternal();
    _ending?.cancel();
    _ending = null;
    _kept = false;
    // Handed over for this server's life: the next open hands its own, and
    // one that hands none (an external player's) writes nothing.
    _nextBuffer = null;
    return _end();
  }

  /// Ends the server's life. Who holds it, or the minute it had left, and the
  /// sizes handed over are for the one started in its place.
  Future<void> _end() async {
    // First, so a start still under way finds it has outlived its server.
    _life += 1;
    _cutShort = _starting ?? _cutShort;
    _starting = null;
    _rebuildingUntil = null;
    _isStarted = false;
    _serverUrl = null;
    _activeTorrentHash = null;
    _startSettings = null;
    try {
      await _server.stop();
    } catch (e) {
      if (kDebugMode) debugPrint("Error stopping torrent server: $e");
    }
  }

  /// The address that a video of the torrent at [magnetLink] plays from, or null
  /// when there is none.
  ///
  /// It is the file that the link selects ([selectedFileOf]), else the only video.
  /// Of several [choose] is asked for one, once, while the torrent stays open.
  /// Without it, it is the first by name.
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) async {
    // A server can die under a running app, and the flag alone would send
    // every later torrent to a dead port: a desktop's, a process of its own,
    // can end, and Android's and iOS's, inside the app, can stop on its own too
    // (a /shutdown, a listener it lost). The next start there asks the Go side
    // again, which starts it anew, for whoever holds the server.
    final life = _life;
    if (_isStarted && !await _alive(_serverUrl) && life == _life) {
      await _end();
    }
    final opened = _life;
    await start();
    // An open given up on still finishes its add, but no longer names the
    // torrent the status poll and the Files tab follow.
    final open = ++_opens;
    bool newest() => open == _opens && opened == _life;
    final serverUrl = _serverUrl;
    if (serverUrl == null) {
      return null;
    }

    try {
      final String linkToAdd = await _prepareMagnetLink(magnetLink);
      // Known before the add returns, which waits for the torrent's
      // metadata, so the status poll can show its peers through that wait.
      if (newest()) _activeTorrentHash = infoHashOf(linkToAdd);

      // Add Torrent
      var isUnread = false;
      var hash = await _add(linkToAdd, opened, onUnread: () => isUnread = true);
      if (isUnread) hash ??= await _addFetched(linkToAdd, opened);
      if (hash == null) {
        throw Exception("Failed to add torrent");
      }
      if (newest()) _activeTorrentHash = hash;

      // Poll for Status to get Filename and File Index
      final files = await _pollForMetadata(hash, life: opened);
      if (files == null) {
        throw Exception("Timed out waiting for torrent metadata");
      }

      final fileIndex = await _fileToPlay(
        files,
        selected: selectedFileOf(magnetLink),
        choose: choose,
      );
      // Nobody waits for it, or the server has ended over the question.
      if (fileIndex == null || opened != _life) return null;

      return "$serverUrl/stream?link=$hash&index=$fileIndex&play";
    } catch (e) {
      if (kDebugMode) debugPrint("Error generating stream URL: $e");
      return null;
    }
  }

  /// Whether the server at [url] is alive: its `/echo` answers, at once or
  /// half a second later.
  Future<bool> _alive(String? url) async {
    if (await _answers(url)) return true;
    await Future<void>.delayed(_echoAgainAfter);
    return _answers(url);
  }

  /// Adds [link]; null when the server won't take it. While a settings write
  /// that didn't answer may still be rebuilding the client
  /// ([_rebuildingUntil]), a failed add is tried again every 2 s, until a
  /// stop ends this open's server life. [onUnread] hears that the server got no
  /// torrent from the link at all.
  Future<String?> _add(
    String link,
    int life, {
    void Function()? onUnread,
  }) async {
    while (life == _life) {
      try {
        final hash = await _server.addTorrent(link);
        if (hash != null) {
          if (life == _life) _rebuildingUntil = null;
          return hash;
        }
      } catch (e) {
        if (kDebugMode) debugPrint("Error adding torrent: $e");
        // The plugin's words. A magnet that nobody answers for is a 504, after
        // five minutes.
        if ('$e'.contains('Server returned 400')) onUnread?.call();
      }
      final until = _rebuildingUntil;
      if (until == null || !clock.now().isBefore(until)) break;
      await Future<void>.delayed(_addAgainEvery);
    }
    return null;
  }

  /// Adds what the app itself finds at [link], a `.torrent` on a site, after the
  /// server got none from there; null when there is none, and on other systems than
  /// Android.
  ///
  /// The server in the app trusts Android's certificates alone, and those of
  /// Android 7.0 lack Let's Encrypt's, which the app brings along
  /// (`trustNewerRoots`). It takes a file as well as a link.
  Future<String?> _addFetched(String link, int life) async {
    if (defaultTargetPlatform != TargetPlatform.android ||
        !link.startsWith('http') ||
        life != _life) {
      return null;
    }
    Directory? folder;
    final client = http.Client();
    try {
      final found = await _torrentAt(link, client).timeout(_fetchLimit);
      if (found is String) return await _add(found, life);
      if (found is! List<int>) return null;
      folder = await (await appTempDirectory()).createTemp('torrent-link-');
      final file = File('${folder.path}/link.torrent');
      await file.writeAsBytes(found);
      return await _add('${file.uri}', life);
    } catch (e) {
      if (kDebugMode) debugPrint('No torrent file came: ${e.runtimeType}');
      return null;
    } finally {
      client.close();
      try {
        await folder?.delete(recursive: true);
      } on FileSystemException {
        // It lies among what the next start clears away.
      }
    }
  }

  /// The bytes of the `.torrent` at [link], or the magnet that it leads to; null
  /// for anything else.
  static Future<Object?> _torrentAt(String link, http.Client client) async {
    var at = Uri.parse(link);
    for (var hops = 0; hops <= 5; hops++) {
      final answer = await client.send(
        http.Request('GET', at)
          ..followRedirects = false
          ..headers[HttpHeaders.userAgentHeader] = _serversName,
      );
      final to = answer.headers[HttpHeaders.locationHeader];
      if (answer.statusCode ~/ 100 == 3 && to != null) {
        unawaited(answer.stream.listen(null).cancel());
        if (to.startsWith('magnet:')) return to;
        at = at.resolve(to);
        continue;
      }
      if (answer.statusCode != HttpStatus.ok) return null;
      final bytes = BytesBuilder(copy: false);
      await for (final some in answer.stream) {
        if (some.isEmpty) continue;
        // Each begins a dictionary: a page in its place doesn't.
        if (bytes.isEmpty && some.first != 0x64) return null;
        bytes.add(some);
        if (bytes.length > _mostOfTorrent) return null;
      }
      return bytes.isEmpty ? null : bytes.takeBytes();
    }
    return null;
  }

  /// What the server calls itself where it fetches a torrent. A site hears the
  /// same name twice.
  static const String _serversName = 'DWL/1.1.1 (Torrent)';

  /// How long a `.torrent` may take to come: the server's own limit.
  static const Duration _fetchLimit = Duration(seconds: 60);

  /// The most that a `.torrent` may hold: that of a torrent of 100,000 pieces
  /// has 2 MB.
  static const int _mostOfTorrent = 10 << 20;

  /// Whether the server at [url] answers its `/echo`.
  Future<bool> _answers(String? url) async {
    if (url == null) return false;
    try {
      final response = await http
          .get(Uri.parse("$url/echo"))
          .timeout(_echoTimeout);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<String> _prepareMagnetLink(String link) async {
    if (!link.startsWith("magnet:") &&
        !link.startsWith("http") &&
        (AppUtils.isLocalFile(link) || link.contains(RegExp(r'\.torrent$')))) {
      try {
        return await TorrentFileParser.getMagnetLink(link);
      } catch (e) {
        throw Exception("Failed to parse torrent file: $e");
      }
    }
    return link;
  }

  /// Asks for [hash]'s files once a second; null when they don't come in two
  /// minutes, or the server's [life] ends.
  Future<List<TorrentEntry>?> _pollForMetadata(
    String hash, {
    required int life,
  }) async {
    int attempts = 0;
    var failures = 0;
    while (attempts < 120) {
      // The add itself waited for the metadata, so the first look is at once.
      if (attempts > 0) await Future<void>.delayed(const Duration(seconds: 1));
      if (life != _life) return null;
      Map<String, dynamic>? status;
      try {
        status = await _server.getTorrentStatus(hash);
        failures = 0;
      } catch (_) {
        failures++;
        if (failures == _failedStatuses) rethrow;
      }

      final files = torrentEntriesOf(status?['file_stats']);
      if (files.isNotEmpty) return files;
      attempts++;
    }
    return null;
  }

  /// The number of the file to play. Null when [choose] says that nobody waits
  /// for it any more.
  static Future<int?> _fileToPlay(
    List<TorrentEntry> files, {
    required int? selected,
    required ChooseTorrentVideo? choose,
  }) async {
    if (files.any((file) => file.index == selected)) return selected;
    final videos = [
      for (final file in files)
        if (file.isVideo) file,
    ];
    if (videos.length > 1 && choose != null) return choose(videos);
    // The first by name, as S01E01 is.
    if (videos.isNotEmpty) return minBy(videos, (file) => file.path)!.index;
    // A video whose name doesn't say so.
    return maxBy(files, (file) => file.sizeBytes ?? 0)?.index ?? 0;
  }

  Future<String?> getStreamUrlForFileIndex(int index) async {
    if (_serverUrl == null || _activeTorrentHash == null) {
      return null;
    }

    // Use "Simplified" format for maximum compatibility
    final streamUrl =
        "$_serverUrl/stream?link=$_activeTorrentHash&index=$index&play";
    if (kDebugMode) {
      debugPrint("Generated Stream URL for Index $index: $streamUrl");
    }
    return streamUrl;
  }
}
