import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

/// Nuvio's scrapers whose saved password can't be read on this device any more,
/// as on a new phone set up from a backup, so that they don't run until it is
/// typed again (6G-R1).
///
/// It is what a run or a form has found out: the hub asks no secure store for
/// it.
final nuvioPasswordsMissingProvider = Provider<Set<ExtensionId>>(
  (ref) => ref.watch(nuvioPasswordsFoundProvider),
);

/// What Nuvio's runtime has found out of [nuvioPasswordsMissingProvider], which
/// it says here: whoever wants to know makes no runtime, and none is asked.
final nuvioPasswordsFoundProvider =
    NotifierProvider<NuvioPasswordsFound, Set<ExtensionId>>(
      NuvioPasswordsFound.new,
    );

class NuvioPasswordsFound extends Notifier<Set<ExtensionId>> {
  @override
  Set<ExtensionId> build() => const {};

  /// Takes what the runtime knows by now.
  void take(Set<ExtensionId> found) {
    if (ref.mounted && !setEquals(found, state)) state = found;
  }
}
