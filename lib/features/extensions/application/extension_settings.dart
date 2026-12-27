import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;

part 'extension_settings.g.dart';

/// Whether each SkyStream extension and each Nuvio scraper has anything to set,
/// as far as somebody knows (plan 6D, R2 and R8): true where there is a form for
/// it, false where there is none, and no answer where only its script knows and
/// nobody has asked it. A row has its gear for true alone.
///
/// **A scraper's manifest says it** (6G-R6), so for those there is always an
/// answer, and it goes with their repository.
///
/// **It runs no script by itself.** It asks the runtime what that knows already,
/// at each change of its registry, and once more when a form has closed
/// ([look]): the script may have answered there. A page that shows one extension
/// can have that one's script asked ([ask]).
///
/// **An answer stays until there is another one.** While an extension is being
/// updated, switched off, or was saved a moment ago, nobody can say, and a gear
/// that went and came back would only be in the way. When the new version has
/// nothing to set after all, its form says so, and the gear goes with that. That
/// one had nothing to set says nothing of its next version: then nobody knows
/// again, and its form can be opened.
@Riverpod(keepAlive: true)
class ExtensionSettings extends _$ExtensionSettings {
  @override
  Map<ExtensionId, bool> build() {
    // This launch leaves extensions out: no runtime is made for it.
    if (ref.watch(safeStartDecisionProvider).skipExtensions) return const {};
    for (final changed in [
      ref.watch(skyStreamRuntimeProvider).registryChanged,
      ref.watch(nuvioRuntimeProvider).registryChanged,
    ]) {
      final changes = changed.listen((_) => look());
      ref.onDispose(() => unawaited(changes.cancel()));
    }
    return _known(const {});
  }

  /// Asks again what is known.
  void look() {
    if (!ref.mounted || ref.read(safeStartDecisionProvider).skipExtensions) {
      return;
    }
    final now = _known(state);
    if (!mapEquals(now, state)) state = now;
  }

  /// Has the script of [id] tell whether there is anything to set: for a page
  /// that shows this one extension, and never for a list. It ends with the
  /// answer, when [scope] is cancelled, and at once for one that isn't loaded, or
  /// hung twice.
  Future<void> ask(ExtensionId id, {required CallScope scope}) async {
    final runtime = ref.read(skyStreamRuntimeProvider);
    if (!runtime.canLoadAgain(id.id)) return;
    await runtime.formOf(id.id, scope: scope).drain<void>();
    look();
  }

  Map<ExtensionId, bool> _known(Map<ExtensionId, bool> before) {
    final runtime = ref.read(skyStreamRuntimeProvider);
    final known = {
      for (final MapEntry(key: id, value: has) in before.entries)
        if (id.system != ExtensionSystem.nuvio) id: has,
      ...ref.read(nuvioRuntimeProvider).haveSettings,
    };
    for (final one in runtime.registered) {
      if (runtime.hasForm(one.plugin.id) case final has?) {
        known[one.plugin] = has;
      } else if (known[one.plugin] == false) {
        known.remove(one.plugin);
      }
    }
    return Map.unmodifiable(known);
  }
}
