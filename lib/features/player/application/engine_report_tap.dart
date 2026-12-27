import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../domain/playback_value.dart';

/// One report of the engine that plays, as it came: its state, by the name a
/// [PlaybackPhase] has, and the position it gave.
typedef EngineReport = ({String state, int positionMs});

/// Hears every report of the engine, whichever it is, before the app orders,
/// throttles or reads it: for a test that measures what the engine said, not
/// what the player made of it.
///
/// Null outside tests, and nothing is built or called while it is. Set it
/// before the player opens.
void Function(EngineReport report)? debugEngineReportTap;

/// What [snapshot] says. Waiting is `buffering` here also after the first
/// picture, where the app's value goes on saying that it plays.
EngineReport engineReportOf(PlayerSnapshot snapshot) => (
  state: switch (snapshot.state) {
    PlaybackState.idle => PlaybackPhase.idle,
    PlaybackState.opening => PlaybackPhase.opening,
    PlaybackState.buffering ||
    PlaybackState.ready when snapshot.paused => PlaybackPhase.paused,
    PlaybackState.buffering => PlaybackPhase.buffering,
    PlaybackState.ready => PlaybackPhase.playing,
    PlaybackState.ended => PlaybackPhase.ended,
    PlaybackState.failed => PlaybackPhase.error,
  }.name,
  positionMs: snapshot.clock.anchor.inMilliseconds,
);
