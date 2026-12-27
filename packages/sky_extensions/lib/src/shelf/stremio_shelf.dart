/// Stremio's shelf (plan 6G-3b).
library;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'stored_shelf.dart';
import 'stremio_shelf_list.dart';

/// Stremio's page, read from the stores. An add-on is a repository with itself
/// as the one item, so [ShelfView.repositories] are the person's add-ons, in the
/// order they are asked in, those that are off among them.
final class StremioShelf extends StoredShelf {
  StremioShelf({
    required super.repositories,
    required super.plugins,
    required super.failures,
  }) : super(const _StremioFormat());

  /// The switch is the add-on's own: one that is off is still told whole.
  @override
  bool get readsSwitchedOff => true;
}

final class _StremioFormat implements ShelfFormat {
  const _StremioFormat();

  @override
  ExtensionSystem get system => ExtensionSystem.stremio;

  @override
  bool get hasInstalls => false;

  @override
  Future<ShelfList?> readList(String listing, {required String url}) =>
      readStremioShelfList(listing, url: url);

  /// No add-on leaves any, for none is installed.
  @override
  Future<Map<String, ShelfItem>> readDetails(
    List<(ExtensionId id, String details)> details,
  ) async => const {};

  /// A check applies what it fetched, so no newer version waits.
  @override
  bool isNewer(String? listed, String installed) => false;

  /// Its id is its address, which can hold the person's key.
  @override
  String ownNameOf(ExtensionId id) => id.label;

  @override
  String labelOf(String address) => ExtensionId(system, address).label;
}
