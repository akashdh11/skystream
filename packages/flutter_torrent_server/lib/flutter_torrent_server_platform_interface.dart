import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'flutter_torrent_server_method_channel.dart';

/// What Android's notification says while an external player plays from
/// TorrServer, in the app's language: the name of its channel in the system's
/// settings, a title, one line, and the button that ends the hold.
typedef ExternalPlayerWords = ({
  String channel,
  String title,
  String text,
  String stop,
});

abstract class FlutterTorrentServerPlatform extends PlatformInterface {
  /// Constructs a FlutterTorrentServerPlatform.
  FlutterTorrentServerPlatform() : super(token: _token);

  static final Object _token = Object();

  static FlutterTorrentServerPlatform _instance =
      MethodChannelFlutterTorrentServer();

  /// The default instance of [FlutterTorrentServerPlatform] to use.
  ///
  /// Defaults to [MethodChannelFlutterTorrentServer].
  static FlutterTorrentServerPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [FlutterTorrentServerPlatform] when
  /// they register themselves.
  static set instance(FlutterTorrentServerPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Header the embedded server accepts the per-launch token on.
  static const String authTokenHeader = 'X-TorrServer-Token';

  /// Query parameter the embedded server accepts the per-launch token on, for
  /// callers that can only be handed a URL (an external media engine).
  static const String authTokenQueryParam = 'token';

  /// The per-launch token for the currently running server, or null when no
  /// server has been started.
  ///
  /// The server binds loopback only and requires this token on every endpoint
  /// that can enumerate or mutate the user's torrent library, so any caller
  /// building its own request against the server must present it. Streaming
  /// endpoints (/stream, /play) do not need it: they are handed to an external
  /// media engine as a bare URL and are protected by the torrent's infohash.
  String? get authToken => null;

  /// Starts the embedded Torrent Server.
  /// Returns the port number it is listening on, or -1 on error.
  Future<int> start() {
    throw UnimplementedError('start() has not been implemented.');
  }

  /// Stops the embedded Torrent Server.
  Future<void> stop() {
    throw UnimplementedError('stop() has not been implemented.');
  }

  /// Tells the platform whether an external player plays from TorrServer now,
  /// and answers whether it can: a hold that is answered with false is none.
  /// Never throws.
  ///
  /// Android freezes the app soon after another one has come to the front, and
  /// its TorrServer stops with the app's activity. A hold keeps both going with
  /// a foreground service, whose notification says [words]. Android refuses
  /// that when the app isn't in front, or has used up its six hours a day.
  /// Elsewhere nothing is needed.
  ///
  /// The end of a hold is told whether this engine knows of one or not: one
  /// before it in the same process may have left it.
  Future<bool> externalPlayer({
    required bool holds,
    ExternalPlayerWords? words,
  }) async => true;

  /// Fires when the platform has ended an external player's hold by itself:
  /// its notification's button, Android's time limit, or nobody read from
  /// TorrServer any more. Only on Android.
  Stream<void> get externalPlayerEnded => const Stream<void>.empty();

  /// Adds a torrent/magnet link to the server.
  /// Returns the hash of the added torrent.
  Future<String?> addTorrent(String link) {
    throw UnimplementedError('addTorrent() has not been implemented.');
  }

  /// Gets the status of a specific torrent by hash.
  Future<Map<String, dynamic>?> getTorrentStatus(String hash) {
    throw UnimplementedError('getTorrentStatus() has not been implemented.');
  }

  /// Whether [shutDown] was asked for: every [start] fails.
  bool get isShutDown => false;

  /// Ends TorrServer for good, for Factory Reset, which deletes the app's
  /// support and cache folders next. For anything else there is [stop].
  ///
  /// - **On the desktops** TorrServer's process has ended when this completes:
  ///   it holds no file any more. One that doesn't end by itself is killed.
  /// - **On Android and iOS** TorrServer has stopped.
  ///
  /// From the call on, every [start] in this run of the app fails as one that
  /// can't start does, and one under way fails too.
  ///
  /// It completes after 10 seconds at the latest, at once when nothing runs,
  /// and never throws. It may be called twice, and during a start or a stop.
  Future<void> shutDown() async {}
}
