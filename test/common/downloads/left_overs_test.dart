// Plan 5A (R12): what a kill has left of a removal is finished once in a run.
// That start-up does it is in test/app/bootstrap/app_startup_test.dart, and what
// is left after each step of a removal in removal_test.dart.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/download_manager.dart';
import 'package:skystream/common/downloads/left_overs.dart';

import 'support/download_bench.dart';

class _Manager extends Fake implements DownloadManager {
  _Manager(this._answer);

  final Future<Set<String>> Function() _answer;
  int runs = 0;

  @override
  Future<Set<String>> finishLeftOvers() {
    runs++;
    return _answer();
  }
}

void main() {
  Future<(ProviderContainer, _Manager)> started(
    Future<Set<String>> Function() answer, {
    bool isLeft = true,
  }) async {
    final bench = DownloadBench();
    await bench.row('v3-a');
    if (isLeft) await bench.store.markRemoving(['v3-a']);
    final manager = _Manager(answer);
    return (
      ProviderContainer.test(
        overrides: [
          downloadRecordStoreProvider.overrideWithValue(bench.store),
          downloadManagerProvider.overrideWithValue(manager),
        ],
      ),
      manager,
    );
  }

  test('one run for everybody who asks, and who comes later hears of those '
      'that stayed until the person has been told', () async {
    final (container, manager) = await started(() async => {'a', 'b'});
    expect(await container.read(removalsLeftOverProvider.future), 2);
    expect(await container.read(removalsLeftOverProvider.future), 2);
    container.read(removalsLeftOverProvider.notifier).told();
    expect(await container.read(removalsLeftOverProvider.future), 0);
    expect(manager.runs, 1);
  });

  test('without any, nothing is made for it', () async {
    final (container, manager) = await started(
      () async => {'a'},
      isLeft: false,
    );
    expect(await container.read(removalsLeftOverProvider.future), 0);
    expect(manager.runs, 0);
    expect(container.read(downloadManagerProvider.exists), isFalse);
  });

  test('a store that fails leaves them for the next start', () async {
    final (container, manager) = await started(
      () async => throw StateError('no'),
    );
    expect(await container.read(removalsLeftOverProvider.future), 0);
    expect(manager.runs, 1);
  });
}
