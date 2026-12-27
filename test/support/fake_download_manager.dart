// A download manager that runs nothing and keeps what it was asked for, for the
// screens' tests.
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:skystream/common/downloads/download_manager.dart';
import 'package:skystream/common/downloads/removal.dart';

/// Notes each order, and hands a removal to the [SavedRemoval] of the case.
class FakeDownloadManager extends Fake implements DownloadManager {
  FakeDownloadManager({this._removal});

  final SavedRemoval Function()? _removal;

  /// The orders so far: `pause a`, `resume a`, `retry a`, `pause all`,
  /// `resume all`.
  final List<String> asked = [];

  /// How often it was told that Library shows.
  int attended = 0;

  /// Whether what is told to go on does.
  bool goesOn = true;

  bool _goOn(String order) {
    asked.add(order);
    return goesOn;
  }

  @override
  Future<void> attend() async => attended++;

  @override
  Future<Set<String>> finishLeftOvers() => _removal!().finishLeftOvers();

  @override
  Future<void> pauseTask(String taskId) async => asked.add('pause $taskId');

  @override
  Future<bool> resumeTask(String taskId) async => _goOn('resume $taskId');

  @override
  Future<bool> retryTask(String taskId) async => _goOn('retry $taskId');

  @override
  Future<void> pauseAll() async => asked.add('pause all');

  @override
  Future<int> resumeAll() async => _goOn('resume all') ? 0 : 2;

  @override
  Future<Removal> remove(Iterable<String> taskIds, {bool entryOnly = false}) {
    final removal = _removal!();
    return entryOnly
        ? removal.removeRowsOnly(taskIds)
        : removal.remove(taskIds);
  }
}
