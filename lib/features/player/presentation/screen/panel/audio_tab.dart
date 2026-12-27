import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;

import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/track_list_model.dart';
import '../../../domain/track_memory.dart' show withTrackLanguage;
import '../../view_models/player_audio.dart';
import '../../view_models/player_delay.dart' show delayAfter;
import '../../view_models/player_panel_model.dart';
import '../../select.dart';
import 'panel_host.dart';
import 'panel_rows.dart';

/// The Audio tab: the sound there is to choose from, and its delay.
///
/// It stays open after a pick, so that people hear what they chose.
Widget audioTab(BuildContext context, PanelHost panel, PanelData data) =>
    _AudioTab(panel);

class _AudioTab extends StatefulWidget {
  const _AudioTab(this.panel);

  final PanelHost panel;

  @override
  State<_AudioTab> createState() => _AudioTabState();
}

class _AudioTabState extends State<_AudioTab> {
  late final TrackListModel _tracks = TrackListModel(
    widget.panel.parts.playback,
  );
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _tracks.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    var failed = false;
    try {
      await _tracks.reload();
    } on Object {
      // The rows there are stay: they were right a moment ago.
      failed = _tracks.value == null;
    }
    if (mounted && failed != _failed) setState(() => _failed = failed);
  }

  Future<void> _pick(PickAudio pick) async {
    try {
      await widget.panel.parts.actions.selectAudio(
        withTrackLanguage(pick.track),
      );
    } on Object {
      // The list was out of date, or the engine wouldn't have offered it.
      if (mounted) await _read();
    }
  }

  void _press(AudioAsk ask) {
    switch (ask) {
      case final PickAudio pick:
        unawaited(_pick(pick));
      case ReadAudioAgain():
        unawaited(_read());
      case OpenAudioDelay():
        widget.panel.openPage(
          PanelPage(
            title: AppLocalizations.of(context)!.audioDelay,
            builder: (context, panel) => _DelayPage(panel),
          ),
        );
      case ResetAudioDelay():
        _setDelay(widget.panel, Duration.zero);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _tracks,
    builder: (context, _) => Select(
      to: widget.panel.parts.playback,
      select: () => (
        active: widget.panel.parts.playback.value.activeAudioId,
        delay: widget.panel.parts.playback.capabilities.audioDelay
            ? widget.panel.parts.playback.value.audioDelay
            : null,
        // Another route inside the engine can go less far.
        delayMost: widget.panel.parts.playback.capabilities.audioDelayMost,
      ),
      builder: (context, now) => PanelRows<AudioAsk>(
        panel: widget.panel,
        id: 'audio',
        content: audioContent(
          AudioFacts(
            tracks: _tracks.value?.audio,
            // Those that come later by themselves are as good.
            failed: _failed && _tracks.value == null,
            active: now.active,
            delay: now.delay,
            delayMost: now.delayMost,
          ),
          television: widget.panel.device == DeviceClass.tv,
          l10n: AppLocalizations.of(context)!,
        ),
        onPress: _press,
        onStep: (_, step, {required held}) =>
            _stepDelay(widget.panel, step, held: held),
      ),
    ),
  );
}

/// The delay on its own, on a TV, with the way back to none.
class _DelayPage extends StatelessWidget {
  const _DelayPage(this.panel);

  final PanelHost panel;

  @override
  Widget build(BuildContext context) => Select(
    to: panel.parts.playback,
    select: () => (
      delay: panel.parts.playback.value.audioDelay,
      most: panel.parts.playback.capabilities.audioDelayMost,
    ),
    builder: (context, now) => PanelRows<AudioAsk>(
      panel: panel,
      id: 'audioDelay',
      content: audioDelayContent(
        now.delay,
        AppLocalizations.of(context)!,
        most: now.most,
      ),
      onPress: (_) => _setDelay(panel, Duration.zero),
      onStep: (_, step, {required held}) => _stepDelay(panel, step, held: held),
    ),
  );
}

void _stepDelay(PanelHost panel, PanelStep step, {required bool held}) =>
    _setDelay(
      panel,
      delayAfter(
        panel.parts.playback.value.audioDelay,
        step,
        held: held,
        most: panel.parts.playback.capabilities.audioDelayMost,
      ),
    );

void _setDelay(PanelHost panel, Duration delay) => unawaited(
  // Refused only by an engine that has just lost it, and then the row goes.
  panel.parts.actions.setAudioDelay(delay).onError((_, _) {}),
);
