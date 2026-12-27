/// CloudStream's shelf (plan 6D-5).
library;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../catalog/cloudstream_listing.dart' show cloudStreamLabelOf;
import 'cloudstream_shelf_list.dart';
import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'stored_shelf.dart';

/// CloudStream's hub, read from the stores.
final class CloudStreamShelf extends StoredShelf {
  CloudStreamShelf({
    required super.repositories,
    required super.plugins,
    required super.failures,
  }) : super(const _CloudStreamFormat());
}

final class _CloudStreamFormat implements ShelfFormat {
  const _CloudStreamFormat();

  @override
  ExtensionSystem get system => ExtensionSystem.cloudstream;

  @override
  bool get hasInstalls => true;

  @override
  Future<ShelfList?> readList(String listing, {required String url}) =>
      readCloudStreamShelfList(listing, url: url);

  @override
  Future<Map<String, ShelfItem>> readDetails(
    List<(ExtensionId id, String details)> details,
  ) => readCloudStreamShelfDetails(details);

  /// Both are whole numbers (Ruling 2H-4).
  @override
  bool isNewer(String? listed, String installed) {
    final offered = int.tryParse(listed ?? '');
    final has = int.tryParse(installed);
    return offered != null && has != null && offered > has;
  }

  @override
  String ownNameOf(ExtensionId id) => cloudStreamNameIn(id);

  @override
  String labelOf(String address) => cloudStreamLabelOf(address);
}
