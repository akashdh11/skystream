import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show skyMonotonicMicros;

import '../../../l10n/generated/app_localizations.dart';
import '../application/playback_notifier.dart';
import 'view_models/player_stats.dart';

/// The numbers of the film that plays: the engine is asked for them once a
/// second from [start] until [stop].
///
/// What it said last stays, also once it has nothing more to say.
final class FilmFigures extends ChangeNotifier
    implements ValueListenable<PlayerStatsModel> {
  FilmFigures(this.playback, {required this._l10n});

  final PlaybackNotifier playback;
  final AppLocalizations Function() _l10n;

  static const every = Duration(seconds: 1);

  @override
  PlayerStatsModel get value => _value;
  PlayerStatsModel _value = const PlayerStatsModel([]);

  final _rate = FrameRate();
  Timer? _timer;
  bool _isAsking = false;
  bool _isDisposed = false;

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(every, (_) => unawaited(_ask()));
    unawaited(_ask());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _ask() async {
    // One that takes its time isn't asked again meanwhile.
    if (_isAsking || !playback.capabilities.stats) return;
    _isAsking = true;
    try {
      final stats = await playback.engine.stats();
      if (_isDisposed) return;
      final now = playback.value;
      final rate = _rate.add(
        stats.renderedFrames,
        micros: skyMonotonicMicros(),
        moving: now.moving,
      );
      final value = PlayerStatsModel.of(
        stats,
        now,
        _l10n(),
        framesPerSecond: rate,
      );
      if (value == _value) return;
      _value = value;
      notifyListeners();
    } catch (e) {
      // The engine is closing.
      if (kDebugMode) debugPrint('The stats could not be read: $e');
    } finally {
      _isAsking = false;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    stop();
    super.dispose();
  }
}
