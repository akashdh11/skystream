/// What the player's engine keeps of the film that was closed last.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Has the engine let go of it, for nobody is to find it any more. For some
/// minutes it keeps what is loaded of that film, for whoever opens it again. The
/// app's start puts the engine's own answer here.
final forgetLastFilmProvider = Provider<Future<void> Function()>(
  (ref) => () async {},
);
