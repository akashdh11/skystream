import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../parts.dart';
import '../session.dart';
import '../words.dart';
import 'ask.dart';

/// `setRate` and `setVolume`.
class SoundControls extends StatelessWidget {
  const SoundControls(this.session, {super.key});
  final PlayerSession session;

  @override
  Widget build(BuildContext context) {
    final can = session.engine.capabilities;
    final now = session.engine.current;
    return Group('speed and volume', [
      Controls([
        for (final rate in const [0.25, 0.5, 1.0, 1.25, 1.5, 2.0, 4.0])
          Ask(
            session,
            'setRate($rate)',
            (engine) => engine.setRate(rate),
            can: rate == 1 || rate >= can.minRate && rate <= can.maxRate,
            isOn: rate == now.clock.rate,
          ),
      ]),
      Dial(
        'setVolume',
        value: now.volume,
        min: 0,
        max: session.asksAnyway ? 2 : can.maxVolume,
        words: percent,
        // Only at the end of a drag: every step would be a line of the log.
        onDone: session.can(true)
            ? (it) => session.call(
                'setVolume(${percent(it)})',
                (engine) => engine.setVolume(it),
              )
            : null,
      ),
    ]);
  }
}

/// `selectTrack` and `selectSecondarySubtitle`.
class TrackControls extends StatelessWidget {
  const TrackControls(this.session, {super.key});
  final PlayerSession session;

  @override
  Widget build(BuildContext context) {
    final can = session.engine.capabilities;
    return Group('tracks', [
      for (final type in TrackType.values) ...[
        // Subtitles can be off. Of the others there is always one.
        _select(
          type == TrackType.text ? TrackRef.off(type) : TrackRef.auto(type),
        ),
        for (final track in session.engine.tracks)
          if (track.ref.type == type)
            Row(
              spacing: 6,
              children: [
                Flexible(child: _select(track.ref, track)),
                if (type == TrackType.text) _selectSecond(can, track.ref),
              ],
            ),
      ],
      _selectSecond(can, null),
    ]);
  }

  Widget _select(TrackRef ref, [TrackInfo? track]) => Ask(
    session,
    'selectTrack(${_name(ref)})',
    (engine) => engine.selectTrack(ref),
    label: track == null ? null : describeTrack(track),
    isOn: track?.selected ?? false,
  );

  Widget _selectSecond(EngineCapabilities can, TrackRef? ref) => Ask(
    session,
    'selectSecondarySubtitle(${ref == null ? null : _name(ref)})',
    (engine) => engine.selectSecondarySubtitle(ref),
    label: ref == null ? null : 'as second',
    can: can.secondarySubtitles,
  );

  static String _name(TrackRef ref) =>
      '${ref.type.name} ${withoutAddresses(ref.id)}';
}
