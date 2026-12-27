/// What Android's notifications say of the downloads (plan 5C, R9): of what goes
/// on, of what has finished, and of what has stopped. Kotlin only shows it.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/download_reasons.dart';
import 'package:skystream/common/downloads/download_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a [DownloadNotice] is about. Kotlin knows them by their names.
enum NoticeKind {
  /// Something loads, or is about to.
  loading,

  /// All that is to go on waits, or the app looks for a link.
  waiting,

  /// The person has paused all, with the button of this very notification. It
  /// says so, or a slip of the thumb would look as if the download had vanished.
  paused,

  /// Films that are there.
  finished,

  /// Downloads that don't go on by themselves.
  stopped,
}

/// One notification.
@immutable
final class DownloadNotice {
  const DownloadNotice({
    required this.title,
    required this.text,
    this.share,
    this.button,
    required this.kind,
  });

  final String title;
  final String text;

  /// How much is there, in whole percent, for the bar. Null for no bar.
  final int? share;

  /// The word on the button that pauses all there is. Null for no button.
  final String? button;

  final NoticeKind kind;

  Map<String, Object?> toPlain() => {
    'kind': kind.name,
    'title': title,
    'text': text,
    'share': ?share,
    'button': ?button,
  };

  @override
  bool operator ==(Object other) =>
      other is DownloadNotice &&
      other.kind == kind &&
      other.title == title &&
      other.text == text &&
      other.share == share &&
      other.button == button;

  @override
  int get hashCode => Object.hash(kind, title, text, share, button);

  /// Nothing of the names in it.
  @override
  String toString() => 'DownloadNotice(${kind.name})';
}

/// All that is to stand there at one moment.
///
/// Without a [now] what stood there goes away. **Without a [finished] or a
/// [stopped] nothing changes there:** an engine knows only what it has seen
/// itself, and one before it may have told more. Kotlin takes both away when
/// SkyStream comes on the screen, and shows none while it is there.
@immutable
final class DownloadNotices {
  const DownloadNotices({this.now, this.finished, this.stopped});

  /// Of what is to go on. It is the one that whoever keeps the engine running
  /// has to show, except for [NoticeKind.paused].
  final DownloadNotice? now;

  /// One for all that have finished.
  final DownloadNotice? finished;

  /// One for all that have stopped.
  final DownloadNotice? stopped;

  Map<String, Object?> toPlain() => {
    'now': ?now?.toPlain(),
    'finished': ?finished?.toPlain(),
    'stopped': ?stopped?.toPlain(),
  };

  @override
  bool operator ==(Object other) =>
      other is DownloadNotices &&
      other.now == now &&
      other.finished == finished &&
      other.stopped == stopped;

  @override
  int get hashCode => Object.hash(now, finished, stopped);

  @override
  String toString() => 'DownloadNotices($now, $finished, $stopped)';
}

/// The notices for downloads that stand as [states] say, by their ids.
///
/// - [names]: what the films are called, as far as anybody has said.
/// - [paused]: those that the button has paused while this engine ran, [finished]
///   those that are done and [stopped] those that have stopped meanwhile.
///   Whatever was so before, an earlier engine has told. The [finished] needn't
///   be among the [states]: an app in the background has taken them.
/// - [withoutLink]: how many more the app has to find a link for, when nobody
///   waits for the app any longer.
/// - [isMoreComing]: the app may hand something over in a moment. Then nobody
///   hears that something has stopped: it may go on.
/// - [isSearching]: for that it looks for a link, or earns a site's cookies.
///   Else it only sees what becomes of a film that has just ended, and what stood
///   there ([standing]) stays until it is known.
/// - [isAppInFront]: the app is on the screen, and says itself what has ended.
DownloadNotices noticesOf(
  AppLocalizations l10n, {
  required Map<String, ExecutorState> states,
  required Map<String, String> names,
  Set<String> paused = const {},
  Set<String> finished = const {},
  Set<String> stopped = const {},
  int withoutLink = 0,
  bool isMoreComing = false,
  bool isSearching = false,
  DownloadNotice? standing,
  bool isAppInFront = false,
}) {
  final going = <String>[], still = <String>[], ended = <String>[];
  for (final MapEntry(key: id, value: state) in states.entries) {
    switch (state) {
      case StateWaiting(reason: WaitReason.app):
        ended.add(id);
      case StateQueued() || StateStarting() || StateRunning() || StateWaiting():
        going.add(id);
      case StatePaused():
        if (paused.contains(id)) still.add(id);
      case StateStopped():
        if (stopped.contains(id)) ended.add(id);
      case StateDone() || StateCancelled():
        break;
    }
  }
  final words = _Words(l10n, states, names);
  // Whoever has just paused all wants none of them to go on.
  final needsLink = withoutLink > 0 && going.isEmpty && still.isEmpty;
  return DownloadNotices(
    now: going.isNotEmpty
        ? words.going(going)
        : isMoreComing
        ? isSearching
              ? words.searching
              : standing
        : still.isNotEmpty
        ? words.paused(still)
        : null,
    finished: isAppInFront || finished.isEmpty
        ? null
        : words.finished([...finished]),
    stopped: isAppInFront || isMoreComing
        ? null
        : ended.isNotEmpty
        ? words.stopped(ended, needsLink: needsLink)
        : needsLink
        ? words.withoutLink(withoutLink)
        : null,
  );
}

final class _Words {
  const _Words(this._l10n, this._states, this._names);

  final AppLocalizations _l10n;
  final Map<String, ExecutorState> _states;
  final Map<String, String> _names;

  /// How many letters of a title there are, and of all the names under it. The
  /// system cuts too, but at any place, and a name can be a whole page.
  static const int _titleLetters = 100, _namesLetters = 200;

  static const String _dot = ' · ';

  DownloadNotice going(List<String> ids) {
    final button = ids.length == 1 ? _l10n.pause : _l10n.libraryPauseAll;
    if (_waitOf(ids) case final reason?) {
      return DownloadNotice(
        title: _title(ids, _l10n.libraryNoticeCount),
        text: downloadWaitText(_l10n, problemOfWait(reason)),
        button: button,
        kind: NoticeKind.waiting,
      );
    }
    final one = ids.length == 1 ? _states[ids.single] : null;
    return DownloadNotice(
      title: _title(ids, _l10n.libraryNoticeCount),
      // Those that arrive now come first.
      text: one == null
          ? _namesOf([
              for (final isNow in [true, false])
                for (final id in ids)
                  if ((_states[id] is StateRunning) == isNow) id,
            ])
          : _progress(one),
      share: one == null ? null : _shareOf(one),
      button: button,
      kind: NoticeKind.loading,
    );
  }

  /// What all of [ids] wait for: some of them do, and the others only for these.
  /// Null when one of them runs or starts. It is what the most wait for, and of
  /// two that are as many the network: without it the others can't go on either.
  WaitReason? _waitOf(List<String> ids) {
    var noNetwork = 0, busy = 0;
    for (final id in ids) {
      switch (_states[id]) {
        case StateStarting() || StateRunning():
          return null;
        case StateWaiting(reason: WaitReason.noNetwork):
          noNetwork++;
        case StateWaiting():
          busy++;
        case _:
      }
    }
    if (noNetwork + busy == 0) return null;
    return noNetwork >= busy ? WaitReason.noNetwork : WaitReason.busy;
  }

  /// Nothing goes on, but the app looks for what is next.
  DownloadNotice get searching => DownloadNotice(
    title: _l10n.libraryNoticeRunning,
    text: _l10n.libraryFindsLink,
    kind: NoticeKind.waiting,
  );

  DownloadNotice paused(List<String> ids) => DownloadNotice(
    title: _title(ids, _l10n.libraryNoticeCount),
    text: _l10n.statusPaused,
    kind: NoticeKind.paused,
  );

  DownloadNotice finished(List<String> ids) => DownloadNotice(
    title: _title(ids, _l10n.libraryNoticeFinishedMany),
    text: ids.length == 1 ? _l10n.statusFinished : _namesOf(ids),
    kind: NoticeKind.finished,
  );

  /// [count] films have no link yet, and nobody finds one without the app. It
  /// doesn't know their names.
  DownloadNotice withoutLink(int count) => DownloadNotice(
    title: _l10n.libraryNoticeCount(count),
    text: _l10n.libraryNoticeOpen,
    kind: NoticeKind.stopped,
  );

  /// [ids] have stopped. With [needsLink] others wait for the app as well.
  DownloadNotice stopped(List<String> ids, {required bool needsLink}) {
    final needsApp = needsLink || ids.any((id) => _needsApp(_states[id]));
    return DownloadNotice(
      title: _title(ids, _l10n.libraryNoticeStoppedMany),
      text: switch (_states[ids.first]) {
        _ when ids.length > 1 =>
          needsApp ? _l10n.libraryNoticeOpen : _namesOf(ids),
        StateStopped(:final reason) when !needsApp => downloadProblemText(
          _l10n,
          problemOfStop(reason) ?? DownloadProblem.other,
        ),
        _ => _l10n.libraryNoticeStopped,
      },
      kind: NoticeKind.stopped,
    );
  }

  /// Whether only the app can let it go on: it finds another link, or gets past
  /// a bot check. Or the film has ended the process again and again, and nobody
  /// begins it without the app.
  static bool _needsApp(ExecutorState? state) => switch (state) {
    StateStopped(reason: StopReason.refused || StopReason.botCheck) ||
    StateWaiting() => true,
    _ => false,
  };

  /// The name of the only one, or how many there are.
  String _title(List<String> ids, String Function(int count) many) {
    final name = ids.length == 1
        ? cutName(_nameOf(ids.single), _titleLetters)
        : '';
    return name.isEmpty ? many(ids.length) : name;
  }

  String _nameOf(String id) => _names[id]?.trim() ?? '';

  /// The names of [ids], each once: three episodes of a show have one name.
  String _namesOf(List<String> ids) {
    final said = <String>[];
    var room = _namesLetters;
    for (final name in {for (final id in ids) _nameOf(id)}) {
      if (name.isEmpty) continue;
      if (room <= 0) {
        said.add('…');
        break;
      }
      said.add(_l10n.downloadNameInText(name, most: room));
      room -= name.characters.length + _dot.length;
    }
    return said.join(_dot);
  }

  static int? _shareOf(ExecutorState state) => switch (state) {
    ExecutorState(:final bytes?, :final total?) when total > 0 =>
      (bytes * 100 ~/ total).clamp(0, 100),
    _ => null,
  };

  String _progress(ExecutorState state) => [
    if (_shareOf(state) != null)
      _l10n.downloadPercent(state.bytes!, state.total!),
    ...switch (state) {
      StateRunning(:final speed, :final timeLeft) => [
        if (_shareOf(state) == null) _l10n.downloadArrived(state.bytes, null),
        if (speed != null) _l10n.downloadSpeed(speed),
        if (timeLeft != null)
          _l10n.libraryTimeLeft(_l10n.downloadTimeLeft(timeLeft)),
      ],
      StateStarting() => [_l10n.libraryStatusStarting],
      _ => [_l10n.libraryStatusQueued],
    },
  ].join(_dot);
}

/// Has the notices shown, and no more often than anybody can read them: at most
/// once a second, none that is the same as the one before, and none while the
/// screen is off. Then the newest comes as soon as it is on again.
///
/// **What has ended is told once.** A person swipes it away, and it would be back
/// with the next percent of another film.
final class NoticeBoard {
  NoticeBoard({
    required this._make,
    required this._show,
    this._every = const Duration(seconds: 1),
    this._settles = const Duration(milliseconds: 200),
  });

  /// Makes them as they are to be now.
  final Future<DownloadNotices> Function() _make;
  final void Function(DownloadNotices notices) _show;
  final Duration _every;

  /// How long it waits after something has changed. What comes in one go is one
  /// change: thirty films that are paused, or one that has stopped and that the
  /// app goes on with.
  final Duration _settles;

  bool _isOn = true;
  bool _isOver = false;

  /// Whether something has changed since they were made.
  bool _isDue = false;
  Timer? _next;

  /// Runs for a while after some were shown.
  Timer? _rest;
  Future<void>? _making;

  /// What stands there, as far as this engine has told it.
  DownloadNotices _shown = const DownloadNotices();

  /// What it says of what goes on.
  DownloadNotice? get now => _shown.now;

  /// Whether the screen is on.
  set isOn(bool isOn) {
    if (_isOn == isOn) return;
    _isOn = isOn;
    _next?.cancel();
    _next = null;
    if (isOn) _plan(Duration.zero);
  }

  /// SkyStream has taken away what was told of the ended ones. The same is news
  /// from now on.
  void forgetEnded() => _shown = DownloadNotices(now: _shown.now);

  /// One of those that had stopped goes on. The next that stops is news, though
  /// it may have the same words: the episodes of a show have one name.
  void forgetStopped() =>
      _shown = DownloadNotices(now: _shown.now, finished: _shown.finished);

  /// Something is different now.
  void changed() {
    if (_isOver) return;
    _isDue = true;
    _plan(_settles);
  }

  /// Shows now what isn't shown yet, whether the screen is on or not.
  Future<void> atOnce() async {
    while (_making != null) {
      await _making;
    }
    _next?.cancel();
    _next = null;
    if (_isDue && !_isOver) await _begin(anyway: true);
  }

  /// Shows what isn't shown yet, whether the screen is on or not, and nothing
  /// after that. The engine leaves: nobody else would say in the morning that a
  /// film was done in the night.
  Future<void> last() async {
    if (_isOver) return;
    _isOver = true;
    _next?.cancel();
    _rest?.cancel();
    await _making;
    if (_isDue) await _put();
  }

  void _plan(Duration after) {
    if (!_isDue || !_isOn || _isOver) return;
    if (_next != null || _rest != null || _making != null) return;
    _next = Timer(after, () {
      _next = null;
      unawaited(_begin());
    });
  }

  Future<void> _begin({bool anyway = false}) =>
      _making = _put(anyway: anyway).whenComplete(() {
        _making = null;
        _plan(_settles);
      });

  Future<void> _put({bool anyway = false}) async {
    _isDue = false;
    final made = await _make();
    // It went off meanwhile. Or it is the end, and there are newer ones.
    if (_isOver ? _isDue : !_isOn && !anyway) {
      _isDue = true;
      return;
    }
    final (finished, stopped) = (_shown.finished, _shown.stopped);
    final news = DownloadNotices(
      now: made.now,
      finished: made.finished == finished ? null : made.finished,
      stopped: made.stopped == stopped ? null : made.stopped,
    );
    if (news == DownloadNotices(now: _shown.now)) return;
    _shown = DownloadNotices(
      now: made.now,
      finished: made.finished ?? finished,
      stopped: made.stopped ?? stopped,
    );
    _show(news);
    if (_isOver) return;
    // [atOnce] doesn't wait for the one before.
    _rest?.cancel();
    _rest = Timer(_every, () {
      _rest = null;
      _plan(Duration.zero);
    });
  }
}
