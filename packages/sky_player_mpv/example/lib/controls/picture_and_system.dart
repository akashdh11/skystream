import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../parts.dart';
import '../session.dart';
import '../typed.dart';
import 'ask.dart';

/// `setVideoFit` and `setVideoTransform`.
class PictureControls extends StatefulWidget {
  const PictureControls(this.session, {super.key});
  final PlayerSession session;

  @override
  State<PictureControls> createState() => _PictureControlsState();
}

class _PictureControlsState extends State<PictureControls> {
  var _fit = VideoFit.fit;
  double _scale = 1;
  double _panX = 0;
  double _panY = 0;

  void _setFit(VideoFit fit) {
    setState(() => _fit = fit);
    widget.session.call(
      'setVideoFit(${fit.name})',
      (engine) => engine.setVideoFit(fit),
    );
  }

  void _transform(VoidCallback change) {
    setState(change);
    String words(double it) => it.toStringAsFixed(2);
    widget.session.call(
      'setVideoTransform(scale ${words(_scale)}, '
      'pan ${words(_panX)} ${words(_panY)})',
      (engine) =>
          engine.setVideoTransform(scale: _scale, panX: _panX, panY: _panY),
    );
  }

  @override
  Widget build(BuildContext context) {
    final can = widget.session.engine.capabilities;
    final canTransform = widget.session.can(can.videoTransform);
    Widget dial(
      String label,
      double value,
      double min,
      double max,
      void Function(double value) change,
    ) => Dial(
      'setVideoTransform',
      label: label,
      value: value,
      min: min,
      max: max,
      words: (it) => it.toStringAsFixed(2),
      onDone: canTransform ? (it) => _transform(() => change(it)) : null,
    );
    return Group('picture', [
      Choice(
        'setVideoFit',
        value: _fit,
        of: VideoFit.values.asNameMap(),
        can: (it) => widget.session.can(can.videoFits.contains(it)),
        onChanged: widget.session.can(true) ? _setFit : null,
      ),
      dial('scale', _scale, 0.5, 3, (it) => _scale = it),
      dial('panX', _panX, -0.5, 0.5, (it) => _panX = it),
      dial('panY', _panY, -0.5, 0.5, (it) => _panY = it),
      Press(
        'setVideoTransform',
        label: 'setVideoTransform()',
        onPressed: canTransform
            ? () => _transform(() {
                _scale = 1;
                _panX = _panY = 0;
              })
            : null,
      ),
    ]);
  }
}

/// From `enterPictureInPicture` to `setMediaMetadata`.
class SystemControls extends StatefulWidget {
  const SystemControls(this.session, {super.key});
  final PlayerSession session;

  @override
  State<SystemControls> createState() => _SystemControlsState();
}

class _SystemControlsState extends State<SystemControls> {
  bool _autoPip = false;
  bool _background = false;
  final _title = TextEditingController(text: 'A film');
  final _subtitle = TextEditingController();
  final _artwork = TextEditingController();
  bool _hasNext = false;
  bool _hasPrevious = false;

  PlayerSession get _session => widget.session;

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    _artwork.dispose();
    super.dispose();
  }

  void _setMetadata() => _session.orNote(() {
    final artwork = textOf(_artwork.text);
    final duration = _session.engine.current.duration;
    final metadata = MediaMetadata(
      title: _title.text,
      subtitle: textOf(_subtitle.text),
      artwork: artwork == null ? null : addressOf(artwork),
      duration: duration == Duration.zero ? null : duration,
      hasNext: _hasNext,
      hasPrevious: _hasPrevious,
    );
    final what = [
      metadata.title,
      ?metadata.subtitle,
      if (artwork != null) 'with a picture',
      if (_hasNext) 'next',
      if (_hasPrevious) 'previous',
    ];
    _session.call(
      'setMediaMetadata(${what.join(', ')})',
      (engine) => engine.setMediaMetadata(metadata),
    );
  });

  @override
  Widget build(BuildContext context) {
    final can = _session.engine.capabilities;
    return Group('system', [
      Controls([
        Ask(
          _session,
          'enterPictureInPicture()',
          (engine) => engine.enterPictureInPicture(),
          can: can.pip,
          answer: (hasStarted) => hasStarted ? 'started' : 'not started',
        ),
        Toggle(
          'setAutoPip',
          value: _autoPip,
          onChanged: _session.can(can.pip)
              ? (it) {
                  setState(() => _autoPip = it);
                  _session.call(
                    'setAutoPip($it)',
                    (engine) => engine.setAutoPip(it),
                  );
                }
              : null,
        ),
        Toggle(
          'setBackgroundPlayback',
          value: _background,
          onChanged: _session.can(can.backgroundAudio)
              ? (it) {
                  setState(() => _background = it);
                  _session.call(
                    'setBackgroundPlayback($it)',
                    (engine) => engine.setBackgroundPlayback(it),
                  );
                }
              : null,
        ),
      ]),
      Field('title', _title),
      Field('subtitle of the title', _subtitle),
      Field('artwork', _artwork, hint: 'https://…'),
      Controls([
        Toggle(
          null,
          label: 'hasNext',
          value: _hasNext,
          onChanged: (it) => setState(() => _hasNext = it),
        ),
        Toggle(
          null,
          label: 'hasPrevious',
          value: _hasPrevious,
          onChanged: (it) => setState(() => _hasPrevious = it),
        ),
        Press(
          'setMediaMetadata',
          onPressed: _session.can(can.mediaSession) ? _setMetadata : null,
        ),
        Ask(
          _session,
          'setMediaMetadata(null)',
          (engine) => engine.setMediaMetadata(null),
          can: can.mediaSession,
        ),
      ]),
    ]);
  }
}

/// `stats`, `dispose`, and the next engine.
class EngineControls extends StatelessWidget {
  const EngineControls(this.session, {super.key});
  final PlayerSession session;

  @override
  Widget build(BuildContext context) => Group('engine', [
    Controls([
      Toggle(
        'stats',
        label: 'stats, once a second',
        value: session.readsStats,
        onChanged: session.can(session.engine.capabilities.stats)
            ? session.readStats
            : null,
      ),
      Press(
        'dispose',
        onPressed: session.can(true) ? () => session.disposeEngine() : null,
      ),
      Press(null, label: 'a new engine', onPressed: () => session.startAnew()),
    ]),
  ]);
}
