import 'package:sky_data/sky_data.dart' show AppDatabase;

/// Makes the repositories in [db] those that were there before the app noted
/// who shares the settings that v2 left (plan 6G, 6G-2s), as the first start
/// after the update finds them: whoever asks or writes next notes them, and what
/// is added after that isn't among them.
///
/// A test needs it once it has seeded its rows, since an add notes, too.
Future<void> wereThereBefore(AppDatabase db) =>
    db.customStatement("DELETE FROM extension_data WHERE owner = '/shared/'");
