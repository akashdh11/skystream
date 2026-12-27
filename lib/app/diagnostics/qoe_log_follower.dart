import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/player/player.dart' show QoeLog;

part 'qoe_log_follower.g.dart';

/// Lets the developer option "QoE log" count from the next event of the player
/// on, whoever changes it (plan 6F, R6). The launch is start-up's
/// (`StartupPreferences.applyToProcess`), and this gives the value that is there
/// once more, then each change. The app's root listens to it for as long as it
/// stands.
@Riverpod(keepAlive: true)
void qoeLogFollower(Ref ref) {
  final changes = ref
      .watch(preferencesProvider)
      .watch(PrefKeys.devQoeLog)
      .listen((on) => QoeLog.writeToAppLog = on);
  ref.onDispose(changes.cancel);
}
