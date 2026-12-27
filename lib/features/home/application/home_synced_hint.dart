/// Home's synced-row hint (plan 3H, Ruling 3H-10): whether Home last showed
/// the synced row, kept in the preferences, so the row's slot is reserved
/// from the first showing of a launch.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'home_synced_hint.g.dart';

/// Whether Home last showed the synced row, "Synced from Trakt"
/// (`PrefKeys.homeSyncedRowShown`; plan 3H, Ruling 3H-10).
///
/// It is Home's own layout memory, never a token or the list: it reserves the
/// row's place from the first showing for the person who had a row at the
/// last launch, with no secure read on Home's critical path. Home's
/// controller reads its state as each view is made, never watching it, and
/// notes it as the row settles (M17).
///
/// - **Its build** reads the key from the preferences, which start-up opens
///   before the first frame: false, a fresh install's, unless written.
/// - **[note]** holds a change at once and then writes it; the value it holds
///   already writes nothing.
/// - It reads nothing else: not the synced feed, whose one listener is Home's
///   controller (Ruling 3H-6), and no secure store.
///
/// Kept alive, so a note made under one Home's controller holds for the
/// next, which is made anew at each Home.
@Riverpod(keepAlive: true)
class HomeSyncedRowHint extends _$HomeSyncedRowHint {
  /// Whether the last write failed: a failure is logged as writes begin to
  /// fail, once, until one lands.
  bool _failing = false;

  @override
  bool build() =>
      ref.read(preferencesProvider).peek(PrefKeys.homeSyncedRowShown);

  /// Notes whether Home shows the synced row, [shown]: a change is held at
  /// once, then written; the value already held writes nothing.
  ///
  /// A write the platform refuses changes nothing more: the note completes,
  /// no error reaches Home, and the hint holds [shown] for this launch, as
  /// the preferences' cache does, while the disk keeps the value it had,
  /// which the next launch reads. The failure is logged by its type alone,
  /// since its text may hold a path: once as writes begin to fail, until one
  /// lands.
  Future<void> note(bool shown) async {
    if (shown == state) return;
    state = shown;
    try {
      await ref
          .read(preferencesProvider)
          .set(PrefKeys.homeSyncedRowShown, shown);
      _failing = false;
    } on Object catch (error) {
      if (!_failing) {
        talker.warning(
          "Home: the synced row's hint could not be written "
          '(${error.runtimeType}); Home goes on with it',
        );
      }
      _failing = true;
    }
  }
}
