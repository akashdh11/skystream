import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../common/data/data_providers.dart' show preferencesProvider;
import '../../../common/data/known_channels.dart';

/// The channels that nobody but the engine calls one, for [KnownChannels.holds].
final knownChannelsProvider = Provider<KnownChannels>(
  (ref) => KnownChannels(ref.watch(preferencesProvider)),
);
