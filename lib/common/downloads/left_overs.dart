/// What a kill has left of a removal (plan 5A, R12), finished in the app's next
/// run.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'left_overs.g.dart';

/// Finishes the removals that a kill has cut off, once in a run of the app, and
/// says how many downloads had to stay all the same and are listed again, until
/// the person is [told].
///
/// Start-up reads it once the app has been idle for a while, and Library when
/// its first list shows: whoever comes first. A drive that hangs can hold it
/// up, so nothing on the screen waits for it.
@Riverpod(keepAlive: true)
class RemovalsLeftOver extends _$RemovalsLeftOver {
  @override
  Future<int> build() async {
    try {
      // Nearly always there is nothing, and then nothing is made for it.
      if ((await ref.read(downloadRecordStoreProvider).removing()).isEmpty) {
        return 0;
      }
      return (await ref.read(downloadManagerProvider).finishLeftOvers()).length;
    } on Object catch (error, stackTrace) {
      // They keep their mark, and the next start tries again.
      talker.handle(error, stackTrace, 'Downloads: removals left over');
      return 0;
    }
  }

  /// The person knows of those that stayed.
  void told() => state = const AsyncData(0);
}
