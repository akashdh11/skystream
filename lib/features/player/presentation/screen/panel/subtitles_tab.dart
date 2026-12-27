import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Consumer;
import 'package:nightfall/nightfall.dart'
    show DeviceClass, FocusEngine, InputModality, afterFrameFocus;

import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/track_list_model.dart';
import '../../../domain/side_car_subtitles.dart';
import '../../../../settings/settings.dart' show settingsScopeOf;
import '../../view_models/player_delay.dart' show delayAfter;
import '../../view_models/player_panel_model.dart';
import '../../view_models/player_subtitle_style.dart';
import '../../view_models/player_subtitles.dart';
import '../../select.dart';
import 'panel_host.dart';
import 'panel_rows.dart';
import 'subtitle_search_page.dart';
import 'subtitle_style_page.dart';

/// The Subtitles tab: none, the film's own and the files, and what can be done
/// with them.
///
/// It stays open after a pick, so that people see what they chose.
Widget subtitlesTab(BuildContext context, PanelHost panel, PanelData data) =>
    _SubtitlesTab(panel);

class _SubtitlesTab extends StatefulWidget {
  const _SubtitlesTab(this.panel);

  final PanelHost panel;

  @override
  State<_SubtitlesTab> createState() => _SubtitlesTabState();
}

class _SubtitlesTabState extends State<_SubtitlesTab> {
  static const String _list = 'player.panel.subtitles';

  late final TrackListModel _tracks = TrackListModel(_parts.playback);
  late final Listenable _changes = Listenable.merge([
    _tracks,
    _parts.sideCars,
    _parts.secondSubtitle,
  ]);
  bool _failed = false;
  bool _noPicker = false;

  /// Has the focus while a row has it.
  final FocusNode _around = FocusNode(debugLabel: _list);

  /// How often the list has opened anew, on a file that was added.
  int _opened = 0;

  /// The row that was on as a file was about to be added, until the file is.
  String? _before;

  PanelParts get _parts => widget.panel.parts;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _tracks.dispose();
    _around.dispose();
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

  /// Does what a row asks of the engine. A refusal says that the list was out of
  /// date.
  Future<void> _ask(Future<void> Function() call) async {
    try {
      await call();
    } on Object {
      if (mounted) await _read();
    }
  }

  void _press(SubtitleAsk ask) {
    // Whoever picks a row doesn't wait for a file any more.
    _before = null;
    final actions = _parts.actions;
    switch (ask) {
      case PickSubtitle(track: null):
        unawaited(_ask(actions.disableSubtitles));
      case PickSubtitle(:final track?):
        unawaited(_ask(() => actions.selectSubtitle(track)));
      case PickSubtitleFile(:final file):
        unawaited(_ask(() => actions.selectSideCar(file)));
      case SubtitleStep.readAgain:
        unawaited(_read());
      case SubtitleStep.loadFile:
        unawaited(_load());
      case SubtitleStep.search:
        _openPage(
          AppLocalizations.of(context)!.searchSubtitlesOnline,
          (panel) => SubtitleSearchPage(panel, onFound: _add),
        );
      case SubtitleStep.second:
        _openPage(
          AppLocalizations.of(context)!.playerPanelSubtitleSecond,
          (panel) => _SecondPage(panel, _tracks),
        );
      case SubtitleStep.delay:
        _openPage(AppLocalizations.of(context)!.subtitleDelay, _DelayPage.new);
      // Only the pages have these.
      case PickSecondSubtitle() || SubtitleStep.resetDelay:
        break;
      case SubtitleStep.style:
        _openPage(
          AppLocalizations.of(context)!.subtitleStyle,
          SubtitleStylePage.new,
        );
    }
  }

  void _openPage(String title, Widget Function(PanelHost panel) build) => widget
      .panel
      .openPage(PanelPage(title: title, builder: (_, panel) => build(panel)));

  Future<void> _load() async {
    // Asked before the system's window takes the focus away.
    final steered = InputModality.of(context).focusVisible;
    var noPicker = false;
    try {
      final file = await _parts.pickSubtitleFile(
        subtitleFileKinds(defaultTargetPlatform),
        title: AppLocalizations.of(context)!.loadSubtitleFile,
      );
      if (file != null && mounted) {
        final taken = await _add(file.uri, label: file.name, steered: steered);
        // No list has a row for one that the engine didn't take.
        if (!taken) _parts.actions.subtitleFileLost();
      }
    } on Object {
      noPicker = true;
    }
    if (mounted && noPicker != _noPicker) setState(() => _noPicker = noPicker);
  }

  /// Adds a file and puts it on, and has the list open on it once it is there.
  Future<bool> _add(
    Uri file, {
    String? label,
    String? language,
    bool steered = false,
  }) async {
    _before = _on ?? '';
    _bring = steered;
    var taken = false;
    try {
      taken = await _parts.actions.addSubtitleFile(
        file,
        label: label,
        language: language,
      );
    } on Object {
      // The engine refuses it: the same as one that can't be read.
    }
    if (!taken) _before = null;
    return taken;
  }

  /// The row that is on.
  String? _on;

  /// Whether the focus is to come to the file that is added.
  bool _bring = false;

  /// Opens the list anew if the file that was added is in [content] and on.
  void _note(PanelContent<SubtitleAsk> content) {
    _on = content.entryRow?.id;
    if (_before == null || _before == _on) return;
    _before = null;
    // With the next frame: this one is being built.
    afterFrameFocus(_openAnew);
  }

  void _openAnew() {
    if (!mounted) return;
    final focused = _around.hasFocus;
    if ((focused || _bring) && (ModalRoute.isCurrentOf(context) ?? true)) {
      // Let go first: the row that has it goes with its list, and the other list
      // has one of the same name, which the focus engine would take for it.
      if (focused) FocusManager.instance.primaryFocus?.unfocus();
      afterFrameFocus(() {
        if (mounted) FocusEngine.of(context).requestEntry(_list);
      }, requestFrame: true);
    }
    setState(() => _opened++);
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _around,
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    child: ListenableBuilder(
      listenable: _changes,
      builder: (context, _) => Select(
        to: _parts.playback,
        select: () => (
          active: _parts.playback.value.activeTextId,
          delay: _parts.playback.value.subtitleDelay,
          can: _parts.playback.capabilities,
        ),
        builder: (context, now) => Consumer(
          builder: (context, ref, _) {
            final l10n = AppLocalizations.of(context)!;
            final content = subtitlesContent(
              _facts(
                now.active,
                now.delay,
                style: subtitleStyleLine(
                  subtitleStyleRows(
                    now.can,
                    fileIsOn: _parts.sideCars?.active != null,
                  ),
                  settingsScopeOf(context, ref.watch),
                  l10n,
                ),
              ),
              television: widget.panel.device == DeviceClass.tv,
              l10n: l10n,
            );
            _note(content);
            return PanelRows<SubtitleAsk>(
              key: ValueKey(_opened),
              panel: widget.panel,
              id: 'subtitles',
              content: content,
              onPress: _press,
              onStep: (_, step, {required held}) =>
                  _stepDelay(widget.panel, step, held: held),
            );
          },
        ),
      ),
    ),
  );

  SubtitleFacts _facts(String? active, Duration delay, {String? style}) {
    final PanelParts(:playback, :sideCars, :secondSubtitle) = _parts;
    final tracks = _tracks.value?.subtitle;
    final files = sideCars?.tracks ?? const [];
    return SubtitleFacts(
      tracks: tracks,
      // Those that come later by themselves are as good.
      failed: _failed && tracks == null,
      active: active,
      files: [for (final file in files) (file, sideCars!.statusOf(file))],
      activeFile: sideCars?.active,
      delay:
          movesSubtitles(
            playback.capabilities,
            tracks: tracks ?? const [],
            active: active,
            fileIsOn: sideCars?.active != null,
          )
          ? delay
          : null,
      style: style,
      hasSecond: secondSubtitle?.isOffered ?? false,
      second: secondSubtitle?.value,
      noPicker: _noPicker,
    );
  }
}

/// The delay on its own, on a TV, with the way back to none.
class _DelayPage extends StatelessWidget {
  const _DelayPage(this.panel);

  final PanelHost panel;

  @override
  Widget build(BuildContext context) => Select(
    to: panel.parts.playback,
    select: () => panel.parts.playback.value.subtitleDelay,
    builder: (context, delay) => PanelRows<SubtitleAsk>(
      panel: panel,
      id: 'subtitleDelay',
      content: subtitleDelayContent(delay, AppLocalizations.of(context)!),
      onPress: (_) => _setDelay(panel, Duration.zero),
      onStep: (_, step, {required held}) => _stepDelay(panel, step, held: held),
    ),
  );
}

/// Which subtitle shows beside the one that is on.
class _SecondPage extends StatelessWidget {
  const _SecondPage(this.panel, this.tracks);

  final PanelHost panel;

  /// The tab's, which stays under the page.
  final TrackListModel tracks;

  @override
  Widget build(BuildContext context) {
    final second = panel.parts.secondSubtitle!;
    return ListenableBuilder(
      listenable: Listenable.merge([tracks, second]),
      builder: (context, _) => Select(
        to: panel.parts.playback,
        select: () => panel.parts.playback.value.activeTextId,
        builder: (context, active) => PanelRows<SubtitleAsk>(
          panel: panel,
          id: 'secondSubtitle',
          content: secondSubtitleContent(
            SubtitleFacts(
              tracks: tracks.value?.subtitle,
              active: active,
              second: second.value,
            ),
            AppLocalizations.of(context)!,
          ),
          onPress: (ask) {
            if (ask case PickSecondSubtitle(:final track)) {
              // The tick shows what came of it.
              unawaited(second.pick(track).onError((_, _) {}));
            }
          },
        ),
      ),
    );
  }
}

void _stepDelay(PanelHost panel, PanelStep step, {required bool held}) =>
    _setDelay(
      panel,
      delayAfter(panel.parts.playback.value.subtitleDelay, step, held: held),
    );

void _setDelay(PanelHost panel, Duration delay) => unawaited(
  // Refused only by an engine that has just lost it, and then the row goes.
  panel.parts.actions.setSubtitleDelay(delay).onError((_, _) {}),
);
