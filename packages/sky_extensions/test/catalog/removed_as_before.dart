import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show AppDatabase;

/// Removes the repository of [system] at [url] as builds before plan 6C's
/// 6C-R20 did: its row keeps its address and its list. It goes past the stores,
/// whose removal leaves neither.
Future<void> removedAsBefore(
  AppDatabase db,
  ExtensionSystem system,
  String url,
) => db.customStatement(
  "UPDATE extension_repositories SET state = 'removed' "
  'WHERE system = ?1 AND url = ?2',
  [system.name, url],
);
