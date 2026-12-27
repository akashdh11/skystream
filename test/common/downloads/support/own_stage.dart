import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:skystream/common/downloads/android_downloads.dart';
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/headless/android_door.dart'
    show HeadlessDoor;
import 'package:skystream/common/downloads/own_engine.dart';

/// A computer with our own engine as the app makes it, and a site.
final class OwnStage implements ExecutorStage {
  OwnStage._(this.server, this.root, {String? usual})
    : usual = usual ?? p.join(root.path, 'Downloads');

  /// [usual] is the usual folder, one of the stage's own unless given.
  static Future<OwnStage> open({String? usual}) async {
    final stage = OwnStage._(
      await FilmServer.start(),
      // As the system calls it: a Mac's temporary folder lies behind a link.
      Directory(
        (await Directory.systemTemp.createTemp('own_engine_'))
            .resolveSymbolicLinksSync(),
      ),
      usual: usual,
    );
    await stage.support.create(recursive: true);
    await Directory(stage.films).create(recursive: true);
    return stage;
  }

  @override
  final FilmServer server;
  final Directory root;
  final atWork = DownloadsAtWork();
  final changes = StreamController<void>.broadcast();
  final network = StreamController<bool>.broadcast();
  int filmsAtOnce = 3;

  final List<Valve> _held = [];
  final List<DownloadExecutor> _made = [];

  late final Directory support = Directory(
    p.join(root.path, 'com.example.app'),
  );

  /// The usual folder, and the one with the films in it.
  final String usual;
  @override
  late final String films = p.join(usual, 'Skystream');

  OwnEngine engine() => OwnEngine(
    support: support,
    settings: () => caseSettings(filmsAtOnce: filmsAtOnce),
    changes: changes.stream,
    network: () => network.stream,
    films: () async => {films: true},
    atWork: atWork,
  );

  /// Android's, whose engine is somewhere behind [door].
  AndroidDownloads android(
    HeadlessDoor door, {
    Locale Function() language = _english,
    Duration within = const Duration(seconds: 40),
  }) => AndroidDownloads(
    support: support,
    settings: () => caseSettings(filmsAtOnce: filmsAtOnce),
    changes: changes.stream,
    films: () async => {films: true},
    language: language,
    door: door,
    within: within,
    atWork: atWork,
  );

  static Locale _english() => const Locale('en');

  /// Sends a little of [film], and nothing more for now.
  void hold(CaseFilm film) {
    final gate = Valve()..let(5);
    _held.add(gate);
    server.at(film.path, [
      SendFilm(film.film, stretch: 4000, valve: gate.next),
    ]);
  }

  @override
  Future<DownloadExecutor> start(ExecutorSettings settings) async {
    final executor = engine().make();
    _made.add(executor);
    return executor;
  }

  @override
  Future<void> kill() async {}

  @override
  Future<Uint8List?> read(String path) async {
    final file = File(path);
    return file.existsSync() ? file.readAsBytes() : null;
  }

  @override
  Future<List<String>> list() async => [
    for (final entity in Directory(films).listSync(recursive: true))
      if (entity is File) entity.path,
  ];

  Future<void> close() async {
    for (final gate in _held) {
      gate.open();
    }
    for (final executor in _made) {
      await executor.close();
    }
    await server.close();
    await root.delete(recursive: true);
  }
}
