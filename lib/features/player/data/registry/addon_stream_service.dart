/// v2's `AddonStreamService` and `AddonStreamRequest` (plan 2I, Task 2I-5;
/// Rulings 2I-3, 2I-6 and 2I-22 (8)): one add-on's own links, asked of the
/// Stremio runtime. The player asks one add-on and never a fan-out, so the
/// service sits over the runtime's `ownLinks` alone.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope, StremioRuntime, StremioStreamRequest;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import 'addon_manifest.dart';
import 'addon_stream_source.dart';

part 'addon_stream_service.g.dart';

/// What an add-on is asked a title's links by: the runtime's
/// [StremioStreamRequest], which has v2's nine fields.
typedef AddonStreamRequest = StremioStreamRequest;

/// One add-on's own links, through the Stremio runtime as it stands at each
/// ask.
class AddonStreamService {
  /// A service that takes the runtime from [_runtime] at each ask, so a
  /// runtime built again is the one asked.
  AddonStreamService(this._runtime);

  final StremioRuntime Function() _runtime;

  /// [addon]'s own playable links for [request], best first: the runtime's
  /// `ownLinks`, at `sources` priority while [personWaiting], else in the
  /// background, under [scope]. [again] asks the add-on itself, whatever it
  /// said a moment ago.
  ///
  /// The runtime's failures pass as they are, a closed runtime's cancel and
  /// one that can't be built among them: `ownPlayableLinks` gives none for
  /// any.
  Future<List<AddonStreamSource>> ownLinks(
    ManagedAddon addon,
    AddonStreamRequest request, {
    required CallScope scope,
    bool personWaiting = false,
    bool again = false,
  }) async => _runtime().ownLinks(
    addon,
    request,
    scope: scope,
    priority: personWaiting ? CallPriority.sources : CallPriority.background,
    forceRefresh: again,
  );
}

/// The app's [AddonStreamService], over [stremioRuntimeProvider] read at
/// each ask, never watched: a runtime built again builds no service again.
@Riverpod(keepAlive: true)
AddonStreamService addonStreamService(Ref ref) =>
    AddonStreamService(() => ref.read(stremioRuntimeProvider));
