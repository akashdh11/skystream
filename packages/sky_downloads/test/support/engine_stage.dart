import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';

import 'examples.dart' as examples;

/// The numbers of the plan with waits that a test can sit through. What stands
/// for a minute takes 20 ms.
const EngineLimits quickLimits = EngineLimits(
  syncBytes: 20000,
  compareBytes: 2000,
  compareFurther: [20000],
  pieceBytes: 16000,
  severalFromBytes: 100000,
  cutPause: Duration(milliseconds: 10),
  cutPauseMost: Duration(milliseconds: 40),
  companyLingers: Duration(milliseconds: 30),
  noNetworkAgain: Duration(milliseconds: 40),
  noInternetWaits: [Duration(milliseconds: 40)],
  otherNetworkQuiet: Duration(milliseconds: 150),
  comesBackEvery: Duration(milliseconds: 200),
  noInternetMost: Duration(milliseconds: 600),
  busyWaits: [
    Duration(milliseconds: 20),
    Duration(milliseconds: 40),
    Duration(milliseconds: 100),
    Duration(milliseconds: 200),
    Duration(milliseconds: 300),
  ],
  renameWithin: Duration(milliseconds: 40),
);

/// The engine in the test's own isolate, on a disk that forgets what wasn't
/// synced.
final class EngineStage implements ExecutorStage {
  EngineStage._(this.server, {required this.limits});

  static Future<EngineStage> open({EngineLimits limits = quickLimits}) async =>
      EngineStage._(await FilmServer.start(), limits: limits);

  @override
  final FilmServer server;
  final EngineLimits limits;
  final LossyDisk disk = LossyDisk(folders: ['/app', examples.films]);

  /// Whether anybody can be reached, and how often that was asked.
  bool hasInternet = true;
  int looks = 0;

  /// How long such a look takes. At once when it is null.
  Future<void>? lookTakes;

  /// Whether there is nothing to go on with, each time that has changed.
  final List<bool> rests = [];

  /// All that the engine has said it has to do, in order.
  final List<EngineNeed> needs = [];

  /// The errors that nobody has thought of, as they were told.
  final List<String> faults = [];

  EngineExecutor? _engine;
  final List<HttpClient> _clients = [];

  @override
  String get films => examples.films;

  @override
  Future<EngineExecutor> start(
    ExecutorSettings settings, {
    bool hasNetwork = true,
    bool isAppThere = true,
    Set<String> givenUp = const {},
  }) async {
    final client = HttpClient()..autoUncompress = false;
    _clients.add(client);
    return _engine = EngineExecutor(
      EngineFolder(disk, examples.engine),
      asker: Asker(client, limits: limits),
      settings: settings,
      limits: limits,
      hasNetwork: hasNetwork,
      isAppThere: isAppThere,
      givenUp: givenUp,
      isInternetThere: () async {
        looks++;
        await lookTakes;
        return hasInternet;
      },
      onNeed: (need) {
        needs.add(need);
        final isAtRest = need is NothingLeft;
        if (rests.lastOrNull != isAtRest) rests.add(isAtRest);
      },
      onFault: faults.add,
    );
  }

  @override
  Future<void> kill() async {
    // Nothing that it still does reaches the disk, and no line stays.
    disk.powerFailsAfter = 0;
    await _end();
    disk.kill();
  }

  Future<void> close() async {
    await _end();
    await server.close();
  }

  /// Ends what still runs. After a kill it can't write any more.
  Future<void> _end() async {
    for (final client in _clients) {
      client.close(force: true);
    }
    _clients.clear();
    try {
      await _engine?.close();
    } on Exception {
      // Its files are gone.
    }
    _engine = null;
  }

  @override
  Future<Uint8List?> read(String path) async => disk.contentOf(path);

  @override
  Future<List<String>> list() async => [
    for (final path in disk.paths)
      if (p.isWithin(films, path)) path,
  ];
}
