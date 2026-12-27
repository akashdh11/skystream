import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider;
import 'package:skystream/features/profiles/profiles.dart' show mayChange;

/// Has the PIN typed of every profile that has one here and isn't among the
/// [unlocked], which keeps those that were given. False when somebody goes back.
///
/// A device that comes in takes all profiles along, and what it says of a lock
/// counts here from then on. So nobody lets one in, or goes to another's devices,
/// past a PIN that they don't know.
Future<bool> unlockProfiles(
  BuildContext context,
  WidgetRef ref,
  Set<String> unlocked,
) async {
  final store = ref.read(profileStoreProvider);
  for (final profile in await store.list()) {
    if (!profile.hasPin || unlocked.contains(profile.id)) continue;
    if (!context.mounted || !await mayChange(context, ref, profile)) {
      return false;
    }
    unlocked.add(profile.id);
  }
  return true;
}
