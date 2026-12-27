/// Has what earlier runs of the app have left unfinished go on, though nobody
/// opens Library (plan 5C, R10).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show DownloadRecordStore;
import 'package:skystream/common/background/background_updates_provider.dart'
    show backgroundUpdatesWantedProvider;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider, v2ImporterProvider;
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/common/downloads/v2_on_ios.dart' show cleanUpV2OnIos;
import 'package:skystream/common/downloads/v2_tasks.dart'
    show V2Tasks, v2TasksProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/startup/background_updates.dart'
    show kNoBackgroundUpdates;

part 'taken_up.g.dart';

/// Does once in a run what Library does when it opens: what is to go on goes on,
/// and what v2's downloader has left is brought over and cleaned up. Start-up
/// reads it once the app has been idle for a while.
///
/// A run that measures the app starts nothing by itself, so there it isn't even
/// asked.
@Riverpod(keepAlive: true)
Future<void> downloadsTakenUp(Ref ref) async {
  if (kNoBackgroundUpdates || !ref.read(backgroundUpdatesWantedProvider)) {
    return;
  }
  try {
    final store = ref.read(downloadRecordStoreProvider);
    final tasks = ref.read(v2TasksProvider);
    final isAllRead = ref.read(v2ImporterProvider).hasReadDownloads;
    // Nearly always there is nothing, and then nothing is made for it.
    if (await store.isAnyToGoOn() ||
        await _isAnyOfV2(tasks, store, isAllRead)) {
      await ref.read(downloadManagerProvider).attend();
    }
    await cleanUpV2OnIos(tasks: tasks, store: store, isAllRead: isAllRead);
  } on Object catch (error, stackTrace) {
    // The next start looks again, and so does Library.
    talker.handle(error, stackTrace, 'Downloads: what is to go on');
  }
}

/// Whether what v2 has left is still to be made ours. What the import couldn't
/// read stays as it is, so that is no reason to look at every start.
Future<bool> _isAnyOfV2(
  V2Tasks tasks,
  DownloadRecordStore store,
  Future<bool> Function() isAllRead,
) async => tasks.isOnIos
    ? (await store.waitingForV2()).isNotEmpty
    : await tasks.isCleanUpDue() && await isAllRead();
