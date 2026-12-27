/// The links that the add-on which described a Stremio title has for it itself
/// (plan 4D, 4D-R9): what gives such a title a Play of its own.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show StremioTitle;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionFailure,
        HeightOrder,
        StremioAddon,
        StremioRuntime,
        StremioStream,
        StremioStreamRequest,
        rankStremioStreams;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderProvider;

part 'own_links.g.dart';

/// What a Stremio title's page asks about the add-ons that have its links.
///
/// Whether the runtime knows yet what is installed, and when that changes, says
/// `SourcesCalls` (`untilReady`, `registriesChanged`).
abstract interface class OwnLinks {
  /// The add-on that describes [title], when it says that it has its links too;
  /// else null. Nobody is asked.
  ///
  /// It is the one that has [describedBy] it, as long as that is on. Before the
  /// title has loaded it is the one that listed it, by the ref the title names it
  /// by: that one is asked for the details first.
  ///
  /// [type] is what its links are asked by, where that isn't the title's own.
  StremioAddon? addonOf(
    StremioTitle title, {
    StremioAddon? describedBy,
    String? type,
  });

  /// How many of the add-ons that are on say that they have links for such a
  /// title as [request] asks for. Nobody is asked.
  int countFor(StremioStreamRequest request);

  /// What [addon] itself has for [request] and plays here, best first: direct
  /// links and torrents (`StremioRuntime.ownLinks`). Null when it fails, which
  /// doesn't say that it has none, and when [scope] is cancelled.
  ///
  /// In the background nobody waits for it, and nothing comes up over the page for
  /// it: no site's check.
  Future<List<StremioStream>?> find(
    StremioAddon addon,
    StremioStreamRequest request, {
    required CallScope scope,
    required CallPriority priority,
  });
}

/// [OwnLinks] over the app's runtime, read at each call: one that is built again
/// is the one that is asked. One that can't be built has no add-ons.
final class AppOwnLinks implements OwnLinks {
  AppOwnLinks(this._runtime, {required this._heights});

  final StremioRuntime Function() _runtime;
  final Future<HeightOrder?> Function() _heights;

  @override
  StremioAddon? addonOf(
    StremioTitle title, {
    StremioAddon? describedBy,
    String? type,
  }) {
    try {
      final runtime = _runtime();
      final StremioAddon? describing;
      if (describedBy != null) {
        final said = describedBy.manifest?.id ?? '';
        describing = runtime.describingAddon(
          addonId: said.isEmpty ? describedBy.manifestUrl : said,
          addonUrl: describedBy.manifestUrl,
        );
      } else {
        describing = runtime.enabledAddons
            .where(
              (it) =>
                  stremioAddonRef(it.id) == title.addonRef &&
                  (it.manifest?.hasResource('meta') ?? false) &&
                  it.manifest!.supportsId('meta', title.id),
            )
            .firstOrNull;
      }
      return runtime.ownStreamAddon(
        describing,
        type: type ?? title.type,
        id: title.id,
      );
    } on Object {
      return null;
    }
  }

  @override
  int countFor(StremioStreamRequest request) {
    try {
      final ids = request.idCandidates;
      return _runtime().enabledAddons.where((addon) {
        final manifest = addon.manifest;
        return manifest != null &&
            manifest.hasResource('stream') &&
            manifest.requestTypesFor('stream', request.type).isNotEmpty &&
            ids.any((id) => manifest.supportsId('stream', id));
      }).length;
    } on Object {
      return 0;
    }
  }

  @override
  Future<List<StremioStream>?> find(
    StremioAddon addon,
    StremioStreamRequest request, {
    required CallScope scope,
    required CallPriority priority,
  }) async {
    var hasFailed = false;
    // Asked for at once, so that the links don't wait for it.
    final heights = _heights();
    try {
      final links = await _runtime().ownLinks(
        addon,
        request,
        scope: scope,
        priority: priority,
        onFailed: () => hasFailed = true,
      );
      final order = await heights;
      if (hasFailed || scope.isCancelled) return null;
      return rankStremioStreams(
        links,
        title: request.title,
        year: request.year,
        heights: order,
      );
    } on ExtensionFailure {
      return null;
    }
  }
}

/// The app's [OwnLinks]. A test gives its own.
@Riverpod(keepAlive: true)
OwnLinks ownLinks(Ref ref) => AppOwnLinks(
  () => ref.read(stremioRuntimeProvider),
  heights: ref.read(heightOrderProvider),
);
