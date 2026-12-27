import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:nightfall/nightfall.dart' show DeviceClass;

import '../../../application/playback_notifier.dart';
import '../../../application/track_list_model.dart';
import '../../../domain/side_car_subtitles.dart' show subtitleFileKinds;
import '../../screen/panel/panel_host.dart' show PanelParts;
import '../../view_models/player_delay.dart' show delayAfter;
import '../../view_models/player_panel_model.dart';
import '../../view_models/player_subtitle_style.dart' show subtitleStyleLine;
import '../../view_models/player_subtitles.dart';
import '../osd_news.dart' show Selection;
import 'panel_pane.dart';
import 'search_pane.dart';
import 'style_pane.dart';

/// The Subtitles tab: none, the film's own and the files, and what can be done
/// with them.
///
/// It stays open after a pick, so that people see what they chose.
final class SubtitlesPane extends ContentPane<SubtitleAsk> {
  SubtitlesPane(super.desk) {
    follow(_tracks);
    follow(_now);
    followSettings();
    if (_parts.sideCars case final sideCars?) follow(sideCars);
    if (_parts.secondSubtitle case final second?) follow(second);
    unawaited(_read());
  }

  PanelParts get _parts => desk.parts;
  PlaybackNotifier get _playback => _parts.playback;
  late final _tracks = TrackListModel(_playback);
  late final _now = Selection(
    _playback,
    () => (
      active: _playback.value.activeTextId,
      delay: _playback.value.subtitleDelay,
      can: _playback.capabilities,
    ),
  );
  bool _hasFailed = false;
  bool _hasNoPicker = false;

  /// How often the list has opened anew, on a file that was added.
  int _opened = 0;

  @override
  Object get list => _opened;

  /// The row that is on, and the one that was as a file was about to be added,
  /// until the file is.
  String? _on;
  String? _before;

  Future<void> _read() async {
    var hasFailed = false;
    try {
      await _tracks.reload();
    } on Object {
      // The rows there are stay: they were right a moment ago.
      hasFailed = _tracks.value == null;
    }
    if (isDisposed || hasFailed == _hasFailed) return;
    _hasFailed = hasFailed;
    changed();
  }

  /// Does what a row asks of the engine. A refusal says that the list was out of
  /// date.
  Future<void> _ask(Future<void> Function() call) async {
    try {
      await call();
    } on Object {
      if (!isDisposed) await _read();
    }
  }

  @override
  void ask(SubtitleAsk does) {
    // Whoever picks a row doesn't wait for a file any more.
    _before = null;
    final actions = _parts.actions;
    switch (does) {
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
        desk.openPage(SearchPane(desk, onFound: add));
      case SubtitleStep.style:
        desk.openPage(StylePane(desk));
      case SubtitleStep.second:
        desk.openPage(_SecondPane(desk, _tracks));
      case SubtitleStep.delay:
        desk.openPage(_DelayPane(desk));
      // Only the pages have these.
      case PickSecondSubtitle() || SubtitleStep.resetDelay:
        break;
    }
  }

  Future<void> _load() async {
    var hasNoPicker = false;
    try {
      final file = await _parts.pickSubtitleFile(
        subtitleFileKinds(defaultTargetPlatform),
        title: l10n.loadSubtitleFile,
      );
      if (file != null && !isDisposed) await add(file.uri, label: file.name);
    } on Object {
      hasNoPicker = true;
    }
    if (isDisposed || hasNoPicker == _hasNoPicker) return;
    _hasNoPicker = hasNoPicker;
    changed();
  }

  /// Adds a file and puts it on, and has the list open on it once it is there.
  Future<bool> add(Uri file, {String? label, String? language}) async {
    rows;
    _before = _on ?? '';
    var isTaken = false;
    try {
      isTaken = await _parts.actions.addSubtitleFile(
        file,
        label: label,
        language: language,
      );
    } on Object {
      // The engine refuses it: the same as one that can't be read.
    }
    if (!isTaken) _before = null;
    return isTaken;
  }

  @override
  PanelContent<SubtitleAsk> content() {
    final now = subtitlesContent(
      _facts(),
      television: desk.device == DeviceClass.tv,
      l10n: l10n,
    );
    _on = now.entryRow?.id;
    if (_before != null && _before != _on) {
      _before = null;
      _opened++;
    }
    return now;
  }

  SubtitleFacts _facts() {
    final PanelParts(:sideCars, :secondSubtitle) = _parts;
    final (:active, :delay, :can) = _now.value;
    final tracks = _tracks.value?.subtitle;
    final files = sideCars?.tracks ?? const [];
    return SubtitleFacts(
      tracks: tracks,
      // Those that come later by themselves are as good.
      failed: _hasFailed && tracks == null,
      active: active,
      files: [for (final file in files) (file, sideCars!.statusOf(file))],
      activeFile: sideCars?.active,
      delay:
          movesSubtitles(
            can,
            tracks: tracks ?? const [],
            active: active,
            fileIsOn: sideCars?.active != null,
          )
          ? delay
          : null,
      style: subtitleStyleLine(styleRowsNow(desk), settingsNow(desk), l10n),
      hasSecond: secondSubtitle?.isOffered ?? false,
      second: secondSubtitle?.value,
      noPicker: _hasNoPicker,
    );
  }

  @override
  void step(String id, PanelStep step, {required bool held}) =>
      _stepDelay(desk, step, held: held);

  @override
  void dispose() {
    super.dispose();
    _tracks.dispose();
  }
}

/// The delay on its own, on a TV, with the way back to none.
final class _DelayPane extends ContentPane<SubtitleAsk> {
  _DelayPane(super.desk) {
    follow(_delay);
  }

  late final _delay = Selection(
    desk.parts.playback,
    () => desk.parts.playback.value.subtitleDelay,
  );

  @override
  String get title => l10n.subtitleDelay;

  @override
  PanelContent<SubtitleAsk> content() =>
      subtitleDelayContent(_delay.value, l10n);

  @override
  void ask(SubtitleAsk does) => _setDelay(desk, Duration.zero);

  @override
  void step(String id, PanelStep step, {required bool held}) =>
      _stepDelay(desk, step, held: held);
}

/// Which subtitle shows beside the one that is on.
final class _SecondPane extends ContentPane<SubtitleAsk> {
  _SecondPane(super.desk, this._tracks) {
    follow(_tracks);
    follow(desk.parts.secondSubtitle!);
    follow(_active);
  }

  /// The tab's, which stays under the page.
  final TrackListModel _tracks;
  late final _active = Selection(
    desk.parts.playback,
    () => desk.parts.playback.value.activeTextId,
  );

  @override
  String get title => l10n.playerPanelSubtitleSecond;

  @override
  PanelContent<SubtitleAsk> content() => secondSubtitleContent(
    SubtitleFacts(
      tracks: _tracks.value?.subtitle,
      active: _active.value,
      second: desk.parts.secondSubtitle!.value,
    ),
    l10n,
  );

  @override
  void ask(SubtitleAsk does) {
    if (does case PickSecondSubtitle(:final track)) {
      // The tick shows what came of it.
      unawaited(desk.parts.secondSubtitle!.pick(track).onError((_, _) {}));
    }
  }
}

void _stepDelay(PanelDesk desk, PanelStep step, {required bool held}) =>
    _setDelay(
      desk,
      delayAfter(desk.parts.playback.value.subtitleDelay, step, held: held),
    );

void _setDelay(PanelDesk desk, Duration delay) => unawaited(
  // Refused only by an engine that has just lost it, and then the row goes.
  desk.parts.actions.setSubtitleDelay(delay).onError((_, _) {}),
);
