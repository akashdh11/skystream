import 'package:material_ui/material_ui.dart';

import 'controls/options.dart';
import 'controls/picture_and_system.dart';
import 'controls/playing.dart';
import 'controls/sound_and_tracks.dart';
import 'controls/subtitles.dart';
import 'controls/window.dart';
import 'parts.dart';
import 'session.dart';

/// A control for every method of the port, in the port's order. What the engine
/// says it can't do is off, unless one asks anyway. Opening is beside the
/// address, in `what_to_play.dart`.
class WhatItCanBeTold extends StatelessWidget {
  const WhatItCanBeTold(this.session, {super.key});
  final PlayerSession session;

  @override
  Widget build(BuildContext context) => ScrollingColumn([
    Controls([
      Toggle(
        null,
        label: 'ask anyway',
        value: session.asksAnyway,
        onChanged: session.askAnyway,
      ),
    ]),
    OptionsControls(session),
    PlayingControls(session),
    SoundControls(session),
    TrackControls(session),
    SubtitleControls(session),
    PictureControls(session),
    SystemControls(session),
    if (session.engine.window case final window?)
      WindowControls(session, window),
    EngineControls(session),
  ]);
}
