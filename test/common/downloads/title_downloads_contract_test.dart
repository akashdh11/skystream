// Plan 5B (Task 5B-8; contract 2): the cases of the contract, against the stand-in
// that the title pages are built over and against the real downloads.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:sky_data/sky_data.dart' show DownloadFile;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/download_check.dart' show LinkAnswer;
import 'package:skystream/common/downloads/title_downloads.dart';

import '../../support/fake_title_downloads.dart';
import '../../support/title_downloads_cases.dart';
import 'support/download_bench.dart';

class _FakeDriver implements DownloadsDriver {
  @override
  final FakeTitleDownloads downloads = FakeTitleDownloads();

  @override
  Future<void> put(MultimediaItem item, Episode episode, DownloadState state) =>
      Future.sync(
        () => downloads
          ..keep(item)
          ..put(DownloadId.of(item, episode), state),
      );

  @override
  Future<String?> save(
    MultimediaItem item,
    Episode episode, {
    bool isStuck = false,
  }) async {
    downloads
      ..keep(item)
      ..save(
        DownloadId.of(item, episode),
        const DownloadedCopy(path: '/downloads/1.mp4'),
      );
    return null;
  }

  @override
  Future<void> loseFile(MultimediaItem item, Episode episode) =>
      Future.sync(() => downloads.put(DownloadId.of(item, episode), null));

  @override
  void fill() => downloads.refusal = DownloadStart.noSpace;

  @override
  set onCheck(Future<DownloadCheck> Function() answer) =>
      downloads.onCheck = (_) => answer();

  @override
  String? get lastAddress => downloads.requests.lastOrNull?.link?.url;
}

class _RealDriver implements DownloadsDriver {
  _RealDriver() {
    // One that was paused goes on at once, one that runs is left alone, and any
    // other waits for its turn.
    bench.world.onAdd = (order, before) =>
        before is StatePaused || before is StateRunning
        ? StateRunning(bytes: before?.bytes ?? 0, total: before?.total)
        : StateQueued(bytes: before?.bytes, total: before?.total);
  }

  final bench = DownloadBench();
  late final AppRun run = bench.open();
  var _made = 0;

  @override
  TitleDownloads get downloads => run.manager;

  /// The row of the download, or a new id for one that has none.
  Future<String> _idOf(MultimediaItem item, Episode episode) async {
    final id = DownloadId.of(item, episode);
    final rows = await bench.store.rowsOf(id.title);
    return rows
            .where((row) => row.key?.episode == id.episode)
            .firstOrNull
            ?.taskId ??
        'v3-put-${_made++}';
  }

  @override
  Future<void> put(
    MultimediaItem item,
    Episode episode,
    DownloadState state,
  ) async {
    final taskId = await _idOf(item, episode);
    final bytes = state.receivedBytes;
    final total = state.totalBytes;
    final isDone = state.phase == DownloadPhase.done;
    final there = switch (state.phase) {
      DownloadPhase.running => StateRunning(bytes: bytes!, total: total),
      DownloadPhase.waiting => StateWaiting(
        WaitReason.noNetwork,
        bytes: bytes,
        total: total,
      ),
      DownloadPhase.paused => StatePaused(
        PausedBy.order,
        bytes: bytes,
        total: total,
      ),
      DownloadPhase.failed => StateStopped(
        StopReason.refused,
        bytes: bytes,
        total: total,
      ),
      _ => null,
    };
    // The row and the downloader in one go, as if it had come to this by itself.
    if (there == null) {
      bench.world.states.remove(taskId);
    } else {
      bench.world.states[taskId] = there;
    }
    await bench.row(
      taskId,
      item: item,
      episode: episode,
      phase: state.phase,
      problem: state.problem,
      bytes: bytes,
      total: total,
      file: isDone
          ? DownloadFile(p.join(bench.device.card, 'Skystream', 'a', '1.mkv'))
          : null,
    );
    if (there != null) bench.world.say(taskId, there);
  }

  @override
  Future<String?> save(
    MultimediaItem item,
    Episode episode, {
    bool isStuck = false,
  }) async {
    final taskId = await _idOf(item, episode);
    final path = bench.film(taskId);
    bench.world.states.remove(taskId);
    await bench.row(
      taskId,
      item: item,
      episode: episode,
      phase: DownloadPhase.done,
      file: DownloadFile(path),
    );
    if (isStuck) {
      final folder = p.dirname(path);
      Process.runSync('chmod', ['555', folder]);
      addTearDown(() => Process.runSync('chmod', ['755', folder]));
    }
    return path;
  }

  @override
  Future<void> loseFile(MultimediaItem item, Episode episode) async {
    final record = await bench.store.record(await _idOf(item, episode));
    File(record!.file!.path).deleteSync();
  }

  @override
  void fill() => bench.space.free = 0;

  @override
  set onCheck(Future<DownloadCheck> Function() answer) =>
      bench.check.onAsk = (_, {required inCompany}) async {
        final DownloadCheck(:problem, :bytes) = await answer();
        return LinkAnswer(problem: problem, bytes: bytes);
      };

  @override
  String? get lastAddress =>
      bench.world.orders.values.lastOrNull?.recipe.address;
}

void main() {
  group('the stand-in', () => titleDownloadsCases(_FakeDriver.new));
  group('the real ones', () => titleDownloadsCases(_RealDriver.new));
}
