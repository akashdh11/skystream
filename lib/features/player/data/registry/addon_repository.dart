/// v2's `AddonsState` and `AddonRepository` (plan 2I, Task 2I-5; Rulings
/// 2I-3, 2I-6, 2I-10, 2I-19 and 2I-22 (5)): the add-ons the Stremio runtime
/// holds, as the player reads them, where v2 read its saved
/// `stremio_addons_v2` list.
library;

import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioRuntime;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import 'addon_manifest.dart';

part 'addon_repository.g.dart';

/// The add-ons registered on the Stremio runtime, in their order, which is
/// their priority.
///
/// It has no `isLoading` (Ruling 2I-22 (5)): no player code read it. It has
/// no `==` either, so each hand-over tells the repository's listeners, one
/// of the same add-ons included, as v2's did.
class AddonsState {
  const AddonsState({this.addons = const []});

  /// Every add-on registered, in order: the runtime's `addons`.
  final List<ManagedAddon> addons;

  /// The active ones, switched on and with a manifest, in order: v2's rule,
  /// and the runtime's `enabledAddons`.
  List<ManagedAddon> get enabled =>
      addons.where((addon) => addon.isActive).toList(growable: false);
}

/// The add-ons the Stremio runtime holds, as the player reads them
/// (Ruling 2I-6).
///
/// - **Its build watches the runtime,** so a runtime built again builds the
///   repository again. A runtime that throws as it builds gives no add-ons
///   (Ruling 2I-19): Riverpod gives every such failure as a
///   `ProviderException`. Anything else, such as a misuse of Riverpod,
///   surfaces, as it does in the registry's own reads (Ruling 2I-29).
/// - **It follows the runtime's `registryChanged`** through a subscription
///   its build makes, cancelled when it is disposed, and sets its state at
///   each hand-over. Riverpod pauses a stream provider nothing listens to,
///   but never a subscription a build makes itself, so the player, which
///   reads the repository and never listens to it, sees the last
///   `setAddons`.
/// - **It has no readiness** (Rulings 2I-10 and 2I-22 (5)), and reads no
///   providers view: an add-on the join hasn't handed over yet isn't there,
///   and an item that names it finds no add-on.
@Riverpod(keepAlive: true)
class AddonRepository extends _$AddonRepository {
  @override
  AddonsState build() {
    final StremioRuntime runtime;
    try {
      runtime = ref.watch(stremioRuntimeProvider);
    } on ProviderException {
      return const AddonsState();
    }
    final changes = runtime.registryChanged.listen(
      (_) => state = AddonsState(addons: runtime.addons),
    );
    ref.onDispose(() => unawaited(changes.cancel()));
    return AddonsState(addons: runtime.addons);
  }
}
