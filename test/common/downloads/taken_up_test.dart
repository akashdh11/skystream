// Plan 5C (R10): what earlier runs have left unfinished goes on once in a run,
// though nobody opens Library. That start-up asks, and when, is in
// test/app/bootstrap/app_startup_test.dart.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase;
import 'package:sky_data/sky_data.dart'
    show DownloadLink, DownloadRecordStore, V2Importer;
import 'package:skystream/common/background/background_updates_provider.dart';
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider, v2ImporterProvider;
import 'package:skystream/common/downloads/download_manager.dart';
import 'package:skystream/common/downloads/taken_up.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';

import '../../support/fake_download_manager.dart';
import 'support/download_bench.dart';

/// What v2's downloader has left.
class _V2 extends Fake implements V2Tasks {
  _V2({required this.isDue, this.isOnIos = false});

  final bool isDue;

  @override
  final bool isOnIos;

  /// What was asked to stay, each time that it was cleaned up.
  final List<Set<String>> cleaned = [];

  @override
  Future<bool> isCleanUpDue() async => !isOnIos && isDue;

  @override
  Future<bool> hasLeftAnything() async => isDue;

  @override
  Future<bool> cleanUp({required Set<String> finished}) async {
    cleaned.add(finished);
    return true;
  }
}

/// Whether the import could read all that v2 had written down.
class _Importer extends Fake implements V2Importer {
  _Importer({required this.isAllRead});

  final bool isAllRead;

  @override
  Future<bool> hasReadDownloads() async => isAllRead;
}

/// The question, counted.
class _Store extends Fake implements DownloadRecordStore {
  _Store(this._answer);

  final Future<bool> Function() _answer;
  int asked = 0;

  @override
  Future<bool> isAnyToGoOn() {
    asked++;
    return _answer();
  }
}

void main() {
  (ProviderContainer, FakeDownloadManager) started(
    DownloadRecordStore store, {
    bool isDue = false,
    bool isWanted = true,
    bool isAllRead = true,
    _V2? v2,
  }) {
    final manager = FakeDownloadManager();
    return (
      ProviderContainer.test(
        overrides: [
          downloadRecordStoreProvider.overrideWithValue(store),
          v2TasksProvider.overrideWithValue(v2 ?? _V2(isDue: isDue)),
          v2ImporterProvider.overrideWithValue(_Importer(isAllRead: isAllRead)),
          downloadManagerProvider.overrideWith((ref) => manager),
          backgroundUpdatesWantedProvider.overrideWithValue(isWanted),
        ],
      ),
      manager,
    );
  }

  test('one that is to go on is looked after, once in a run', () async {
    final bench = DownloadBench();
    await bench.row('v3-a', phase: DownloadPhase.running);
    final (container, manager) = started(bench.store);
    await container.read(downloadsTakenUpProvider.future);
    await container.read(downloadsTakenUpProvider.future);
    expect(manager.attended, 1);
  });

  test('with nothing unfinished there is the one question, and nothing is '
      'made', () async {
    final bench = DownloadBench();
    await bench.row('v3-a', phase: DownloadPhase.done);
    await bench.row('v3-b', phase: DownloadPhase.paused);
    final (container, manager) = started(bench.store);
    await container.read(downloadsTakenUpProvider.future);
    expect(container.read(downloadManagerProvider.exists), isFalse);
    expect(manager.attended, 0);
  });

  test("what v2's downloader has left is cleaned up, also with nothing "
      'unfinished', () async {
    final store = _Store(() async => false);
    final (container, manager) = started(store, isDue: true);
    await container.read(downloadsTakenUpProvider.future);
    expect(manager.attended, 1);
  });

  test('but what the import could not read is no reason to look at every '
      'start', () async {
    final store = _Store(() async => false);
    final (container, manager) = started(store, isDue: true, isAllRead: false);
    await container.read(downloadsTakenUpProvider.future);
    expect(manager.attended, 0);
  });

  test("on iOS one of v2's that waits is made ours, though nobody opens "
      'Library, and the links go after the last', () async {
    final bench = DownloadBench();
    await bench.row(
      '71',
      phase: DownloadPhase.paused,
      link: DownloadLink(const {
        'v2': {
          'task': {'taskId': '71'},
        },
      }),
    );
    await bench.row('72', phase: DownloadPhase.done);
    final v2 = _V2(isDue: true, isOnIos: true);
    final (container, manager) = started(bench.store, v2: v2);
    await container.read(downloadsTakenUpProvider.future);
    expect(manager.attended, 1);
    expect(v2.cleaned, isEmpty, reason: 'this manager has taken none');

    // The next start.
    await bench.store.remove('71');
    final (next, idle) = started(bench.store, v2: v2);
    await next.read(downloadsTakenUpProvider.future);
    expect(idle.attended, 0);
    expect(v2.cleaned, [
      {'72'},
    ]);
  });

  test('a run that measures the app asks nothing', () async {
    final store = _Store(() async => true);
    final (container, manager) = started(store, isDue: true, isWanted: false);
    await container.read(downloadsTakenUpProvider.future);
    expect(store.asked, 0);
    expect(container.read(downloadManagerProvider.exists), isFalse);
    expect(manager.attended, 0);
  });

  test('a store that fails leaves it for the next start', () async {
    final store = _Store(() async => throw StateError('no'));
    final (container, manager) = started(store);
    await container.read(downloadsTakenUpProvider.future);
    expect(manager.attended, 0);
  });
}
