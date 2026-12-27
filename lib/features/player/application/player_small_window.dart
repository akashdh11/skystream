import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app itself is the small window right now: Android's
/// picture-in-picture, where the film is all there is to see of the app. A
/// small window beside the app (iPad, Mac) is not meant.
///
/// The open player's screen says so, and says false as it goes. A value to
/// listen to and not a state of the provider's, for the reason
/// `filmWindowProvider` gives.
final playerSmallWindowProvider = Provider<ValueNotifier<bool>>((ref) {
  final small = ValueNotifier<bool>(false);
  ref.onDispose(small.dispose);
  return small;
});
