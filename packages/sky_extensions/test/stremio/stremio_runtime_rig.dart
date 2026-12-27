// What the runtime tests share (plan 2G-5), over 2G-4's rig: a runtime built
// over the rig's fakes, add-ons made from the rig's synthetic ones, and
// synthetic add-ons of the shapes the runtime's rules tell apart.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'stremio_rig.dart';

/// A runtime over a fresh [StremioRig]'s scheduler, fake port, clearance,
/// log and clock, with a cache for [ramClass]. [laneLimit] and [clock] are
/// the rig's ([stremioRig]).
///
/// Teardown closes the rig first, which stops the report of any failure of a
/// future handed to [StremioRig.handleAtClose] ([RuntimeRig.pending]) and
/// closes the scheduler, then the runtime, whose close fails what is still
/// pending, unheard. A fake_async test closes both inside its zone, with
/// [RuntimeRig.closeIn].
RuntimeRig runtimeRig({
  int laneLimit = 1,
  RamClass ramClass = RamClass.high,
  Clock? clock,
}) {
  StremioRuntime? made;
  // Registered before the rig's own teardown, so it runs after it.
  addTearDown(() => made?.close());
  final rig = stremioRig(laneLimit: laneLimit, clock: clock);
  final runtime = made = StremioRuntime(
    scheduler: rig.scheduler,
    http: rig.http,
    clearance: rig.clearance,
    ramClass: ramClass,
    log: rig.log.call,
    clock: clock,
  );
  return RuntimeRig._(rig, runtime);
}

/// A runtime and the rig of fakes it runs over.
final class RuntimeRig {
  RuntimeRig._(this.rig, this.runtime);

  /// The fakes: the scheduler, the port, the clearance and the log.
  final StremioRig rig;

  /// The runtime under test.
  final StremioRuntime runtime;

  /// The rig's fake port.
  FakeStremioHttp get http => rig.http;

  /// Hands [future], a runtime call's, to [StremioRig.handleAtClose].
  Future<T> pending<T>(Future<T> future) => rig.handleAtClose(future);

  /// Closes the rig, then the runtime, inside [async]'s fake time, and lets
  /// what the closes set off run there.
  void closeIn(FakeAsync async) {
    rig.closeIn(async);
    unawaited(runtime.close());
    async.flushMicrotasks();
  }
}

/// [rig] as a registered add-on: its address, its parsed manifest, and
/// [enabled].
StremioAddon addonOf(RigAddon rig, {bool enabled = true}) => StremioAddon(
  id: rig.id,
  manifestUrl: rig.manifestUrl,
  manifest: StremioManifest.parse(rig.manifest),
  enabled: enabled,
);

/// [rig] registered with no manifest: a row whose listing is missing.
StremioAddon bareAddonOf(RigAddon rig, {bool enabled = true}) =>
    StremioAddon(id: rig.id, manifestUrl: rig.manifestUrl, enabled: enabled);

/// A synthetic add-on at `https://<host>/manifest.json`, named [name], that
/// serves [resources] for [types], taking ids that start with [idPrefixes]
/// (every id when empty), with [catalogs].
RigAddon rigAddonAt(
  String host, {
  String? name,
  List<Object?> resources = const ['catalog', 'meta', 'stream'],
  List<String> types = const ['movie', 'series'],
  List<String> idPrefixes = const ['tt'],
  List<Map<String, Object?>> catalogs = const [],
  String version = '1.0.0',
}) => RigAddon('https://$host/manifest.json', {
  'id': 'invalid.rig.${host.split('.').first}',
  'name': name ?? host,
  'version': version,
  'resources': resources,
  'types': types,
  'idPrefixes': idPrefixes,
  'catalogs': catalogs,
});

/// A catalog entry for a manifest: `type/id`, named [name], taking [extra].
Map<String, Object?> catalogEntry(
  String type,
  String id, {
  String? name,
  List<Map<String, Object?>> extra = const [],
}) => {'type': type, 'id': id, 'name': name ?? id, 'extra': extra};

/// The `search` extra, optional unless [required].
Map<String, Object?> searchExtra({bool required = false}) => {
  'name': 'search',
  'isRequired': required,
};

/// A meta answer for [id], named [name].
Map<String, Object?> metaBody(String id, {String name = 'A Title'}) => {
  'meta': {'id': id, 'type': 'movie', 'name': name},
};

/// The address of Cinemeta's [resource] for [type] and [id], with [extra].
Uri cinemetaResource(
  String resource,
  String type,
  String id, {
  Map<String, String> extra = const {},
}) => StremioAddress.resourceUrl(
  StremioBuiltIns.cinemetaUrl,
  resource: resource,
  type: type,
  id: id,
  extra: extra,
);

/// The address of the IMDb lookup's Cinemeta search for [title] by [type].
Uri imdbSearch(String type, String title) =>
    cinemetaResource('catalog', type, 'top', extra: {'search': title});

/// Stremio's add-on directory.
final directoryUrl = Uri.parse('https://api.strem.io/addonscollection.json');

/// The paths [http] was asked, decoded, in order.
List<String> pathsAsked(FakeStremioHttp http) => [
  for (final request in http.requests) Uri.decodeComponent(request.url.path),
];
