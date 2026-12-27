/// The look at v2's unfinished downloads (plan 5A, R4): which of them have
/// arrived since v3 took them over.
library;

import 'dart:async' show TimeoutException;
import 'dart:isolate' show Isolate;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show
        RunInWorker,
        V2Arrival,
        V2DownloadFiles,
        V2DownloadFolders,
        V2Finished,
        V2Waiting,
        v2ArrivalsAmong;
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider, preferencesProvider;
import 'package:skystream/common/data/v2_download_folders.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'v2_arrivals.g.dart';

/// Asks the disk whether v2's unfinished downloads have arrived.
///
/// Nobody listens to v2's downloader, which goes on by itself after the update:
/// without this look a film that is there would wait in the queue for ever.
///
/// One look at a time, on an isolate of its own, as a folder that is gone can
/// hold its thread for minutes. While one runs, whoever asks gets its answer.
/// One that takes longer than [limit] is left behind, and until the system lets
/// go of it nothing new is started. No answer means that nothing has arrived:
/// the next look asks again.
class V2Arrivals {
  V2Arrivals({
    required this.folders,
    this.limit = const Duration(seconds: 3),
    this._runInWorker = Isolate.run,
  });

  /// Where v2's downloader keeps its files, as it is now.
  final Future<V2DownloadFolders> Function() folders;

  /// How long an answer is waited for.
  final Duration limit;

  final RunInWorker _runInWorker;

  /// The look that runs, and for how long it has.
  ({Stopwatch clock, Future<List<V2Arrival>> answer})? _running;

  /// Which of [waiting] are there and whole, beside the downloads that are
  /// [finished]. It never throws for what is wrong with a file.
  Future<List<V2Arrival>> among(
    List<V2Waiting> waiting, {
    required List<V2Finished> finished,
  }) async {
    if (waiting.isEmpty) return const [];
    final running = _running ??= (
      clock: Stopwatch()..start(),
      answer: _look(waiting, finished).whenComplete(() => _running = null),
    );
    final left = limit - running.clock.elapsed;
    if (left <= Duration.zero) return const [];
    try {
      return await running.answer.timeout(left);
    } on TimeoutException {
      return const [];
    }
  }

  Future<List<V2Arrival>> _look(
    List<V2Waiting> waiting,
    List<V2Finished> finished,
  ) async {
    try {
      return await _arrivalsIn(
        await folders(),
        waiting,
        finished,
        _runInWorker,
      );
    } on Object catch (error) {
      // Its type alone: the text could hold a part of a link.
      talker.warning(
        "Downloads: v2's unfinished ones couldn't be looked at "
        '(${error.runtimeType})',
      );
      return const [];
    }
  }
}

/// A function of its own, so that what is sent to the worker holds nothing but
/// what is given here.
Future<List<V2Arrival>> _arrivalsIn(
  V2DownloadFolders folders,
  List<V2Waiting> waiting,
  List<V2Finished> finished,
  RunInWorker run,
) => run(
  () => v2ArrivalsAmong(
    waiting,
    files: V2DownloadFiles(folders),
    finished: finished,
  ),
);

/// The app's one [V2Arrivals]: it knows whether a look hangs.
@Riverpod(keepAlive: true)
V2Arrivals v2Arrivals(Ref ref) => V2Arrivals(
  folders: () => v2DownloadFolders(
    support: ref.read(appSupportDirectoryProvider),
    prefs: ref.read(preferencesProvider),
  ),
);
