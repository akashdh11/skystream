import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'flutter_torrent_server_platform_interface.dart';

/// An implementation of [FlutterTorrentServerPlatform] that uses method channels.
class MethodChannelFlutterTorrentServer extends FlutterTorrentServerPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('flutter_torrent_server');

  String? _authToken;

  /// How long a [shutDown] takes at most. The native side answers a stop after
  /// as long, done or not.
  @visibleForTesting
  Duration shutDownLimit = const Duration(seconds: 10);

  bool _isShutDown = false;
  Future<void>? _shuttingDown;

  @override
  String? get authToken => _authToken;

  @override
  Future<int> start() async {
    _refuseOnceShutDown();
    // The native side mints the per-launch token and hands it back with the
    // port, because it is the side that passes the token into the Go server.
    final result = await methodChannel.invokeMapMethod<String, dynamic>(
      'start',
    );
    // Natively the shutdown's stop comes after this start.
    _refuseOnceShutDown();
    _authToken = result?['token'] as String?;
    final port = result?['port'] as int?;
    return port ?? -1;
  }

  @override
  Future<void> stop() async {
    try {
      await methodChannel.invokeMethod<void>('stop');
    } finally {
      _authToken = null;
    }
  }

  /// How long Android may take to bring the hold's service up.
  @visibleForTesting
  Duration externalPlayerLimit = const Duration(seconds: 5);

  late final StreamController<void> _externalPlayerEnded = _listenToNative();

  StreamController<void> _listenToNative() {
    final ended = StreamController<void>.broadcast();
    methodChannel.setMethodCallHandler((call) async {
      if (call.method == 'externalPlayerEnded') ended.add(null);
    });
    return ended;
  }

  @override
  Future<bool> externalPlayer({
    required bool holds,
    ExternalPlayerWords? words,
  }) async {
    try {
      final answer = methodChannel.invokeMethod<bool>('externalPlayer', {
        'holds': holds,
        if (words != null) ...{
          'channel': words.channel,
          'title': words.title,
          'text': words.text,
          'stop': words.stop,
        },
      });
      if (!holds) return await answer ?? true;
      // iOS answers nothing, as it needs nothing.
      return await answer.timeout(externalPlayerLimit) ?? true;
    } catch (e) {
      debugPrint('Could not tell of an external player: $e');
      return false;
    }
  }

  @override
  Stream<void> get externalPlayerEnded => _externalPlayerEnded.stream;

  @override
  bool get isShutDown => _isShutDown;

  void _refuseOnceShutDown() {
    if (_isShutDown) throw Exception('TorrServer was shut down');
  }

  @override
  Future<void> shutDown() {
    _isShutDown = true;
    return _shuttingDown ??= _shutDown();
  }

  Future<void> _shutDown() async {
    try {
      await stop().timeout(shutDownLimit);
    } catch (e) {
      debugPrint('Could not stop TorrServer: $e');
    }
  }

  @override
  Future<String?> addTorrent(String link) async {
    final hash = await methodChannel.invokeMethod<String>('addTorrent', {
      'link': link,
    });
    return hash;
  }

  @override
  Future<Map<String, dynamic>?> getTorrentStatus(String hash) async {
    final status = await methodChannel.invokeMapMethod<String, dynamic>(
      'getTorrentStatus',
      {'hash': hash},
    );
    return status;
  }
}
