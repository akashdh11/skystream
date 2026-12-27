/// SkyStream's shelf (plan 6C-4).
library;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../catalog/skystream_listing.dart' show skyStreamHostLabelOf;
import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'skystream_shelf_list.dart';
import 'stored_shelf.dart';

/// SkyStream's hub, read from the stores.
final class SkyStreamShelf extends StoredShelf {
  SkyStreamShelf({
    required super.repositories,
    required super.plugins,
    required super.failures,
  }) : super(const _SkyStreamFormat());
}

final class _SkyStreamFormat implements ShelfFormat {
  const _SkyStreamFormat();

  @override
  ExtensionSystem get system => ExtensionSystem.skystream;

  @override
  bool get hasInstalls => true;

  @override
  Future<ShelfList?> readList(String listing, {required String url}) =>
      readSkyStreamShelfList(listing, url: url);

  @override
  Future<Map<String, ShelfItem>> readDetails(
    List<(ExtensionId id, String details)> details,
  ) => readSkyStreamShelfDetails([
    for (final (id, text) in details) (id.id, text),
  ]);

  /// Both are whole numbers (Ruling 2H-4).
  @override
  bool isNewer(String? listed, String installed) {
    final offered = int.tryParse(listed ?? '');
    final has = int.tryParse(installed);
    return offered != null && has != null && offered > has;
  }

  @override
  String ownNameOf(ExtensionId id) => id.id;

  @override
  String labelOf(String address) => skyStreamHostLabelOf(address);
}
