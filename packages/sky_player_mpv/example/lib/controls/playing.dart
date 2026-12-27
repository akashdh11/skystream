import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../parts.dart';
import '../session.dart';
import '../words.dart';
import 'ask.dart';

/// From `stop` to `frameStep`.
class PlayingControls extends StatefulWidget {
  const PlayingControls(this.session, {super.key});
  final PlayerSession session;

  @override
  State<PlayingControls> createState() => _PlayingControlsState();
}

class _PlayingControlsState extends State<PlayingControls> {
  var _mode = SeekMode.exact;

  /// The seeks since the drag began, and whether one is still on its way.
  int _seeks = 0;
  bool _isSeeking = false;

  Uint8List? _preview;
  bool _isAskingPreview = false;

  PlayerSession get _session => widget.session;
  EngineCapabilities get _can => _session.engine.capabilities;

  void _seekTo(Duration position, {String after = ''}) => _session.call(
    'seekTo(${time(position)}, ${_mode.name})$after',
    (engine) => engine.seekTo(position, mode: _mode),
  );

  void _seekBy(Duration step) {
    final position = _session.engine.current.clock.now + step;
    _seekTo(position.isNegative ? Duration.zero : position);
  }

  void _scrub(bool active) {
    if (!_session.can(_can.scrubbing)) return;
    _session.call(
      'setScrubbing($active)',
      (engine) => engine.setScrubbing(active),
    );
  }

  void _startDrag() {
    _seeks = 0;
    _scrub(true);
  }

  /// Shows what is at [position], fast. One seek at a time, as a seek bar does
  /// it, and only the last one of a drag is in the log.
  Future<void> _drag(Duration position) async {
    if (_session.can(_can.seekPreviews)) {
      unawaited(_askPreview(position, quiet: true));
    }
    if (_isSeeking) return;
    _isSeeking = true;
    _seeks++;
    await _session.call(
      'seekTo',
      (engine) => engine.seekTo(position, mode: SeekMode.keyframe),
      quiet: true,
    );
    _isSeeking = false;
  }

  void _endDrag(Duration position) {
    _seekTo(position, after: ', after $_seeks on the way');
    _scrub(false);
  }

  Future<void> _askPreview(Duration position, {bool quiet = false}) async {
    if (_isAskingPreview) return;
    _isAskingPreview = true;
    final picture = await _session.call(
      'seekPreview(${time(position)}, 240 wide)',
      (engine) => engine.seekPreview(position, maxWidth: 240),
      answer: (picture) =>
          picture == null ? 'none, or none yet' : '${picture.length} bytes',
      quiet: quiet,
    );
    _isAskingPreview = false;
    if (mounted) setState(() => _preview = picture);
  }

  @override
  Widget build(BuildContext context) {
    final now = _session.engine.current;
    final from = now.seekableStart ?? Duration.zero;
    final to = now.seekableEnd ?? now.duration;
    final hasRange = to > from;
    final on = _session.can(true);
    Duration at(double milliseconds) =>
        Duration(milliseconds: milliseconds.round());
    return Group('playing', [
      Controls([
        Ask(_session, 'stop()', (engine) => engine.stop()),
        Ask(_session, 'play()', (engine) => engine.play()),
        Ask(_session, 'pause()', (engine) => engine.pause()),
        for (final (label, step) in const [('−10 s', -10), ('+10 s', 10)])
          Press(
            'seekTo',
            label: 'seekTo $label',
            onPressed: on ? () => _seekBy(Duration(seconds: step)) : null,
          ),
        Ask(
          _session,
          'seekToLiveEdge()',
          (engine) => engine.seekToLiveEdge(),
          can: _can.liveEdgeSeek,
        ),
        Ask(
          _session,
          'frameStep(backward)',
          (engine) => engine.frameStep(backward: true),
          can: _can.frameStep,
        ),
        Ask(
          _session,
          'frameStep()',
          (engine) => engine.frameStep(),
          can: _can.frameStep,
        ),
      ]),
      Dial(
        'setScrubbing',
        value: now.clock.now.inMilliseconds.toDouble(),
        min: from.inMilliseconds.toDouble(),
        max: hasRange
            ? to.inMilliseconds.toDouble()
            : from.inMilliseconds.toDouble() + 1,
        words: (it) => time(at(it)).split('.').first,
        onStart: _startDrag,
        onDrag: (it) => _drag(at(it)),
        onDone: on && hasRange ? (it) => _endDrag(at(it)) : null,
      ),
      Choice(
        null,
        label: 'mode of seekTo',
        value: _mode,
        of: SeekMode.values.asNameMap(),
        onChanged: (it) => setState(() => _mode = it),
      ),
      Press(
        'seekPreview',
        label: 'seekPreview, of here',
        onPressed: _session.can(_can.seekPreviews)
            ? () => _askPreview(now.clock.now)
            : null,
      ),
      if (_preview case final picture?)
        Image.memory(picture, width: 240, gaplessPlayback: true),
    ]);
  }
}
