/// The viewer's "Play next episode": whether the next episode starts by itself
/// when one ends. Off, the player still offers it and waits for an answer.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/settings/setting_value.dart';

part 'plays_next_provider.g.dart';

/// Whether the next episode starts by itself, as the setting stands now.
@riverpod
bool playsNext(Ref ref) =>
    ref.watch(storedPrefProvider(PrefKeys.playerAutoplayNext));
