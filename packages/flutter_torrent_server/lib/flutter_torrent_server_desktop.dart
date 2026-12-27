import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'flutter_torrent_server_platform_interface.dart';
import 'torrserver_binary.dart';
import 'torrserver_process.dart';

/// The desktops' TorrServer: a process of its own ([TorrServerProcess]),
/// started and stopped on the app's request.
class FlutterTorrentServerDesktop extends FlutterTorrentServerPlatform {
  /// [process] is for tests; production runs the plugin's own binary.
  FlutterTorrentServerDesktop({TorrServerProcess? process})
    : _process = process ?? TorrServerProcess(TorrServerBinary());

  /// Registers this class as the default instance of [FlutterTorrentServerPlatform].
  static void registerWith() {
    FlutterTorrentServerPlatform.instance = FlutterTorrentServerDesktop();
  }

  final TorrServerProcess _process;

  /// Injection point for tests. Production always uses a real client.
  @visibleForTesting
  http.Client httpClient = http.Client();

  @override
  String? get authToken => _process.endpoint?.token;

  /// Headers every privileged request to the embedded server must carry.
  Map<String, String> _authHeaders([Map<String, String>? extra]) => {
    FlutterTorrentServerPlatform.authTokenHeader: ?authToken,
    ...?extra,
  };

  /// TorrServer's torrents. Nothing answers on port 0, while none runs.
  Uri get _torrentsUri =>
      Uri.parse('http://127.0.0.1:${_process.endpoint?.port ?? 0}/torrents');

  /// Starts TorrServer unless it runs. A start during a stop waits for it.
  @override
  Future<int> start() async {
    _process.binary.refuseOnceShutDown();
    try {
      final endpoint = await _process.start();
      // Shut down meanwhile: what answers there is on its way out.
      _process.binary.refuseOnceShutDown();
      return endpoint.port;
    } catch (e) {
      debugPrint("Failed to start TorrServer: $e");
      // An old one that could not be ended may be why.
      if (_process.binary.notListed case final why?) {
        throw Exception('$e. The old ones could not be listed: $why');
      }
      rethrow;
    }
  }

  /// Ends TorrServer's process. A stop during a start waits for it.
  @override
  Future<void> stop() => _process.stop();

  @override
  bool get isShutDown => _process.binary.isShutDown;

  /// See [TorrServerBinary.shutDown].
  @override
  Future<void> shutDown() => _process.binary.shutDown();

  @override
  Future<String?> addTorrent(String link) async {
    try {
      final response = await httpClient.post(
        _torrentsUri,
        headers: _authHeaders({'Content-Type': 'application/json'}),
        body: jsonEncode({
          'action': 'add',
          'link': link,
          // 'save_path': ... let it use default
        }),
      );

      if (response.statusCode != 200) {
        throw Exception("Failed to add torrent: ${response.body}");
      }

      // TorrServer usually returns the array of requested torrents or just the one added?
      // Or simply the status object.
      // Assuming it returns a JSON where we can find the hash.
      // If the response is a list, take the first.
      // If it's an object, check for 'hash'.
      // Based on common TorrServer Add behavior (MatriX), it often returns the TorrentStatus list.
      // Use dynamic decoding to be safe.
      final decoded = jsonDecode(response.body);
      if (decoded is List && decoded.isNotEmpty) {
        return decoded[0]['hash'] as String?;
      } else if (decoded is Map) {
        return decoded['hash'] as String?;
      }
      return null;
    } catch (e) {
      throw Exception("Add torrent error: $e");
    }
  }

  @override
  Future<Map<String, dynamic>> getTorrentStatus(String hash) async {
    try {
      final response = await httpClient.post(
        _torrentsUri,
        headers: _authHeaders({'Content-Type': 'application/json'}),
        body: jsonEncode({'action': 'get', 'hash': hash}),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw Exception("Failed to get status: ${response.statusCode}");
      }
    } catch (e) {
      throw Exception("Get status error: $e");
    }
  }
}
