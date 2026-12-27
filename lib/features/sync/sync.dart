/// Settings' part of the sync between a person's devices: its rows, the code
/// that lets another device in, and the question before one joins.
///
/// What runs is `lib/common/sync/`.
library;

export 'application/sync_key_place.dart' show syncKeyInTheOpenProvider;
export 'domain/sync_link.dart' show SyncLink;
export 'presentation/join_form.dart' show joinByLink;
export 'presentation/sync_rows.dart' show syncGroups;
