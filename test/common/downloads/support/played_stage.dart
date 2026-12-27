import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';

import '../../../support/fake_download_executor.dart';

/// The downloader that tests play by hand, as the shared cases want one: here a
/// hand plays it that fetches what was ordered in the plainest way there is.
///
/// What the cases hold against the contract is the played downloader's own part:
/// what it says to an order, what it keeps, and what it forgets.
final class PlayedStage implements ExecutorStage {
  PlayedStage._(this.server, this.root) {
    world
      ..onAdd = _onAdd
      ..onAttach = _goOn
      ..meanwhile = _onOrder;
  }

  static Future<PlayedStage> open() async {
    final stage = PlayedStage._(
      await FilmServer.start(),
      await Directory.systemTemp.createTemp('played_'),
    );
    await Directory(stage.films).create(recursive: true);
    return stage;
  }

  final FakeExecutorWorld world = FakeExecutorWorld();
  final Directory root;
  KillSwitch _kill = KillSwitch();

  /// The line of each that is being fetched. Another order cuts it, and then it
  /// has nothing more to say, and the site sends nothing more into it.
  final Map<String, HttpClient> _lines = {};

  @override
  final FilmServer server;

  @override
  late final String films = p.join(root.path, 'Downloads', 'Skystream');

  @override
  Future<DownloadExecutor> start(ExecutorSettings settings) async =>
      world.handle(kill: _kill = KillSwitch()).make();

  @override
  Future<void> kill() async {
    _kill.isDead = true;
    _lines.keys.toList().forEach(_cut);
  }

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
    await kill();
    await server.close();
    await root.delete(recursive: true);
  }

  ExecutorState _onAdd(DownloadOrder order, ExecutorState? before) {
    unawaited(_fetch(order));
    return StateQueued(bytes: before?.bytes, total: before?.total);
  }

  void _goOn() {
    for (final MapEntry(key: id, value: order) in world.orders.entries) {
      if (world.isAtWork(id) && !_lines.containsKey(id)) {
        unawaited(_fetch(order));
      }
    }
  }

  void _cut(String id) => _lines.remove(id)?.close(force: true);

  Future<void> _onOrder(String order, String id) async {
    if (order == 'add') return;
    _cut(id);
    final part = world.orders[id]?.recipe.part;
    if (order == 'remove' && part != null && File(part).existsSync()) {
      File(part).deleteSync();
    }
  }

  Future<void> _fetch(DownloadOrder order) async {
    final DownloadOrder(:id, :recipe) = order;
    _cut(id);
    final line = _lines[id] = HttpClient();
    bool isOn() => _lines[id] == line;
    void say(ExecutorState state) {
      if (isOn()) world.say(id, state);
    }

    // The answer to the order comes first.
    await Future<void>.delayed(Duration.zero);
    say(const StateStarting());
    final part = File(recipe.part);
    while (isOn()) {
      final at = part.existsSync() ? part.lengthSync() : 0;
      try {
        final request = await line.getUrl(Uri.parse(recipe.address));
        if (at > 0) request.headers.set('range', 'bytes=$at-');
        final answer = await request.close();
        // 416: nothing comes behind what is there, so that is all.
        if (answer.statusCode >= 400 && answer.statusCode != 416) {
          return say(StateStopped(StopReason.refused, bytes: at));
        }
        final total = switch (answer.contentLength) {
          _ when answer.statusCode == 416 => at,
          < 0 => null,
          final length => at + length,
        };
        await for (final piece in answer) {
          if (!isOn()) return;
          part
            ..createSync(recursive: true)
            ..writeAsBytesSync(piece, mode: FileMode.append);
          final state = StateRunning(bytes: part.lengthSync(), total: total);
          world.states[id] is StateRunning
              ? world.states[id] = state
              : say(state);
        }
        if (!isOn()) return;
        // An answer without a size that just ends may have been cut.
        if (total == null) continue;
        final film = '${recipe.target}.mp4';
        Directory(p.dirname(film)).createSync();
        part.renameSync(film);
        return say(StateDone(film, size: total));
      } on IOException {
        // The line was cut. It is asked again.
      }
    }
  }
}
