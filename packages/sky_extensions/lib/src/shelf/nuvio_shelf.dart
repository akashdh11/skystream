/// Nuvio's shelf (plan 6G-1b).
library;

import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, publicHostOf;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import 'extension_shelf.dart';
import 'nuvio_shelf_list.dart';
import 'shelf_list.dart';
import 'stored_shelf.dart';

/// Nuvio's hub, read from the stores, for a device of [platform]: the name the
/// scrapers' lists know it by, as the runtime and the catalog get it.
///
/// Nuvio has no installs: [ShelfView.installed] are the scrapers that are on.
final class NuvioShelf extends StoredShelf {
  NuvioShelf({
    required String platform,
    required super.repositories,
    required super.plugins,
    required super.failures,
  }) : super(_NuvioFormat(platform));
}

final class _NuvioFormat implements ShelfFormat {
  const _NuvioFormat(this._platform);

  final String _platform;

  @override
  ExtensionSystem get system => ExtensionSystem.nuvio;

  @override
  bool get hasInstalls => false;

  @override
  Future<ShelfList?> readList(String listing, {required String url}) =>
      readNuvioShelfList(listing, url: url, platform: _platform);

  /// No scraper leaves any, for none is installed.
  @override
  Future<Map<String, ShelfItem>> readDetails(
    List<(ExtensionId id, String details)> details,
  ) async => const {};

  /// A check applies what it fetched, so no newer version waits.
  @override
  bool isNewer(String? listed, String installed) => false;

  @override
  String ownNameOf(ExtensionId id) => ExtensionIds.nuvioParts(id).scraperId;

  @override
  String labelOf(String address) {
    final host = Uri.tryParse(address.trim())?.host ?? '';
    return host.isEmpty ? system.name : '${system.name}:${publicHostOf(host)}';
  }
}
