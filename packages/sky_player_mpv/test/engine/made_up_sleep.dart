import 'package:sky_player_mpv/src/media_keys/system_sleep.dart';

/// A computer that goes to sleep when the test says so.
final class MadeUpSleep implements SystemSleep {
  MadeUpSleep(this.onSleep);

  /// Done when the computer may sleep.
  final Future<void> Function() onSleep;

  /// Whether the engine wants to hear of it.
  bool isWatched = false;

  @override
  void begin() => isWatched = true;

  @override
  void end() => isWatched = false;
}
