/// The player's settings for a test that has the app's preferences and no
/// database.
library;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;

import 'memory_secure_store.dart';

/// `playerSettingsProvider` over whatever `preferencesProvider` holds, as in the
/// app.
///
/// Only the two passwords that go with them need a stand-in. They are asked of
/// an empty store in memory: the platform's has nobody to answer in a test, and
/// would be waited for.
final List<Override> playerSettingsInPreferences = [
  secureStoreProvider.overrideWith((ref) => MemorySecureStore()),
];
