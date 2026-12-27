import 'package:sky_data/sky_data.dart' show Profile;
import 'package:skystream/common/data/data_providers.dart'
    show openProfileIdProvider;

/// The first profile is open, for a container that has no settings to say who was
/// there last (`preferencesProvider`).
final firstProfileOpen = openProfileIdProvider.overrideWithValue(
  Profile.firstId,
);
