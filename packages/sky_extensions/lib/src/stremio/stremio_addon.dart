/// A Stremio add-on as the runtime registers it (plan 2G-5): its address, its
/// manifest and its switch, read from the add-on rows (Ruling 2G-9).
///
/// A row's listing is its manifest as the add-on served it, re-encoded, or
/// v2's re-encoding of it (overview §4.6); `StremioManifest.parse` reads both.
/// Listings that come to 16 KiB or more are read off the UI isolate, all in
/// one worker (Ruling 2G-3).
library;

import 'dart:convert';
import 'dart:isolate';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import '../js/ports.dart' show kExtensionHttpHeadBytes;
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../runtime/extension_worker.dart';
import 'stremio_address.dart';
import 'stremio_manifest.dart';

/// The name of the isolate [StremioAddon.readAll] last read its listings on,
/// for tests: `stremio listings` when they went to a worker.
@visibleForTesting
String? debugStremioListingsReadOn;

/// One add-on: an installed one, from its row, or a built-in
/// (`StremioBuiltIns`).
///
/// [manifestUrl] is normalised ([StremioAddress.normalize]) and [id] is
/// `ExtensionIds.stremio(manifestUrl)`, as [readAll] and the built-ins make
/// them. The address can hold the person's key: log [id]'s label, never the
/// address.
@immutable
final class StremioAddon {
  /// An add-on at [manifestUrl], already normalised, named [id]. With no
  /// [manifest] it is registered but asked nothing ([isActive]).
  const StremioAddon({
    required this.id,
    required this.manifestUrl,
    this.manifest,
    this.enabled = true,
    this.builtIn = false,
  });

  /// `ExtensionIds.stremio(manifestUrl)`: what a failure, a log line and a
  /// status name the add-on by.
  final ExtensionId id;

  /// The manifest's address, normalised, its query and any key in its path
  /// kept: every resource address is built from it.
  final String manifestUrl;

  /// The manifest, or null for a row with no listing, or one that would not
  /// read.
  final StremioManifest? manifest;

  /// The person's switch.
  final bool enabled;

  /// Whether the add-on is one of the two the app asks without anyone
  /// installing them. A built-in is never a row, and never registered.
  final bool builtIn;

  /// The manifest's name, else the address's host, else `Add-on`. A blank
  /// name counts as none.
  String get name {
    final named = manifest?.name;
    if (named != null && named.trim().isNotEmpty) return named;
    final host = Uri.tryParse(manifestUrl)?.host;
    if (host != null && host.isNotEmpty) return host;
    return 'Add-on';
  }

  /// Whether the add-on is asked anything: switched on, with a manifest.
  bool get isActive => enabled && manifest != null;

  /// The address before its query, less `/manifest.json`, which every
  /// resource address starts with ([StremioAddress.baseOf]).
  String get baseUrl => StremioAddress.baseOf(manifestUrl);

  /// The add-ons [rows] hold, in their order: each under its normalised
  /// address and its id, with its switch, and its listing parsed into its
  /// manifest.
  ///
  /// - A row with no listing has no manifest.
  /// - A listing that will not read (not JSON, or no manifest) gives no
  ///   manifest, and the warning `<label>: its stored manifest could not be
  ///   read` to [log].
  /// - Listings that come to 16 KiB or more together (`String.length`) are
  ///   read in one `Isolate.run`, `stremio listings`; fewer, in place.
  ///
  /// It fails only when that worker cannot run; a listing that will not read
  /// is never a failure.
  static Future<List<StremioAddon>> readAll(
    List<({String url, bool enabled, String? listing})> rows, {
    ExtensionLog? log,
  }) async {
    final listings = [for (final row in rows) row.listing];
    var length = 0;
    for (final listing in listings) {
      length += listing?.length ?? 0;
    }
    final read = length >= kExtensionHttpHeadBytes
        ? await _readListingsAway(listings)
        : _readListings(listings);
    debugStremioListingsReadOn = read.isolate;

    final addons = <StremioAddon>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final manifestUrl = StremioAddress.normalize(row.url);
      final id = ExtensionIds.stremio(manifestUrl);
      final manifest = read.manifests[i];
      if (row.listing != null && manifest == null) {
        try {
          log?.call(
            '${id.label}: its stored manifest could not be read',
            warning: true,
          );
        } catch (_) {
          // A log that throws does no harm: the rows are read all the same.
        }
      }
      addons.add(
        StremioAddon(
          id: id,
          manifestUrl: manifestUrl,
          manifest: manifest,
          enabled: row.enabled,
        ),
      );
    }
    return addons;
  }
}

/// [addon]'s address for [resource], [type] and [id], with [extra]
/// ([StremioAddress.resourceUrl]): the one helper for Ruling 2G-19's rule,
/// which the runtime's calls and a streams walk both use (the final review's
/// M7).
///
/// An address that will not parse (a stored address whose port is no
/// number, say) fails as the add-on's, typed, before anything is sent:
/// - when [log] is given, it is warned first, by label:
///   `<label>: <resource> failed (its address could not be read)`;
/// - then `ExtensionFailed(addon.id, "the add-on's address could not be
///   read")` is thrown.
///
/// Neither holds the address, which can hold the person's key, nor the
/// parse's own error, which quotes it. A log that throws does no harm.
Uri stremioResourceUrl(
  StremioAddon addon, {
  required String resource,
  required String type,
  required String id,
  Map<String, String> extra = const {},
  ExtensionLog? log,
}) {
  try {
    return StremioAddress.resourceUrl(
      addon.manifestUrl,
      resource: resource,
      type: type,
      id: id,
      extra: extra,
    );
  } on FormatException {
    try {
      log?.call(
        '${addon.id.label}: $resource failed (its address could not be read)',
        warning: true,
      );
    } catch (_) {
      // The failure is thrown all the same.
    }
    throw ExtensionFailed(
      addon.id,
      "the add-on's address could not be read",
      isOurs: true,
    );
  }
}

/// What [_readListings] made of some listings: each one's manifest, null for
/// one that is missing or would not read, and the isolate it ran on.
typedef _Listings = ({List<StremioManifest?> manifests, String? isolate});

/// Reads [listings] in a worker isolate, `stremio listings`. The closure
/// captures only [listings]: one made inside a method can share its context
/// with that method's other closures, and then cannot be sent.
Future<_Listings> _readListingsAway(List<String?> listings) =>
    runExtensionWorker(
      () => _readListings(listings),
      debugName: 'stremio listings',
    );

/// Reads each of [listings]. It never throws.
_Listings _readListings(List<String?> listings) => (
  manifests: [for (final listing in listings) _manifestOf(listing)],
  isolate: Isolate.current.debugName,
);

/// The manifest [listing] holds, or null when it is missing or will not read.
StremioManifest? _manifestOf(String? listing) {
  if (listing == null) return null;
  try {
    return StremioManifest.parse(jsonDecode(listing));
  } on Object {
    return null;
  }
}
