import 'package:drift/drift.dart';

/// One row per episode the user marked by hand, watched or not watched: an
/// entry of v2's `episode_watch_overrides_v1` map in `settings_box`
/// (`episode_watch_repository.dart:41-82` at f5523ae0, now
/// `StorageService._readEpisodeWatchOverrides`).
///
/// The primary key is v2's sha256 hex of the title's URL and the episode's
/// identity (`episode_watch_repository.dart:45-51` at f5523ae0), kept as it is
/// because it cannot be turned back into the URLs it came from. v2 stored a
/// bool per key, which [watched] holds, but no time: [updatedAtMs] is new, and
/// orders the marks for pruning.
@DataClassName('EpisodeWatchOverrideRow')
@TableIndex(
  name: 'episode_watch_overrides_updated_at_ms',
  columns: {#updatedAtMs},
)
class EpisodeWatchOverrides extends Table {
  TextColumn get key => text()();
  BoolColumn get watched => boolean()();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
