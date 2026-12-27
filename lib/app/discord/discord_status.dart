import 'dart:async';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart' show IterableComparableExtension;
import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:skystream/app/discord/discord_activity.dart';
import 'package:skystream/app/discord/discord_line.dart';
import 'package:skystream/app/discord/discord_titles.dart'
    show DiscordTitleCheck;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// Tells Discord's app what the player shows, from [start] to [stop].
///
/// It looks for Discord when a film or an episode begins that may be shown, and not
/// again until the next one does: where Discord doesn't run, or goes, nothing
/// happens. Without a line to it nothing of the film is followed either.
final class DiscordStatus {
  DiscordStatus({
    required this._films,
    required this._mayShow,
    required this._open,
    required this._l10n,
    required this._log,
  });

  final ValueListenable<RunningFilm?> _films;
  final DiscordTitleCheck _mayShow;

  /// A line to Discord, or null where none answers or it is wanted no more.
  final Future<DiscordLine?> Function(bool Function() isWanted) _open;
  final AppLocalizations Function() _l10n;
  final void Function(String message) _log;

  /// Discord takes five changes in 20 seconds.
  static const Duration gap = Duration(seconds: 5);

  /// A film that stands for less, for a jump or a short wait, stands for nobody.
  static const Duration shortest = Duration(seconds: 3);

  /// A film that has stood for this long isn't being watched any more.
  static const Duration longestPause = Duration(minutes: 5);

  RunningFilm? _film;
  MultimediaItem? _item;
  Episode? _episode;

  /// Whether this film has shown a picture. Its next episodes are shown at once.
  bool _hasBegun = false;

  /// Since when it stands.
  DateTime? _stillSince;
  Timer? _tooLong;

  DiscordLine? _line;

  /// What Discord shows, and when it was told last.
  DiscordActivity? _told;
  DateTime? _toldAt;
  Timer? _later;

  /// Grows with each film and title, so that a late answer about the one before
  /// changes nothing.
  var _turn = 0;
  bool _isAsking = false;

  /// Whether an episode began while it was being looked for.
  bool _looksAgain = false;

  void start() {
    _films.addListener(_filmChanged);
    _filmChanged();
  }

  /// Nothing is shown from here on, at once.
  void stop() {
    _films.removeListener(_filmChanged);
    _leaveFilm();
  }

  void _filmChanged() {
    final film = _films.value;
    if (identical(film, _film)) return;
    _leaveFilm();
    if (film == null) return;
    _film = film;
    film.now.addListener(_nowChanged);
    _nowChanged();
  }

  void _leaveFilm() {
    _film?.now.removeListener(_nowChanged);
    _leaveTitle();
    _film = null;
  }

  /// Also takes what is shown away, and ends the line.
  void _leaveTitle() {
    _turn++;
    _isAsking = false;
    _looksAgain = false;
    _item = null;
    _episode = null;
    _hasBegun = false;
    _stillSince = null;
    _tooLong?.cancel();
    _tooLong = null;
    _clear();
    _letGo()?.close();
  }

  void _nowChanged() {
    final film = _film;
    if (film == null) return;
    final now = film.now.value;
    final isNewTitle = now.item != _item || now.item.isAdult != _item!.isAdult;
    if (isNewTitle) _leaveTitle();
    final begins = isNewTitle || now.episode != _episode;
    _item = now.item;
    _episode = now.episode;
    if (_line == null) {
      if (begins) unawaited(_look());
    } else {
      _tell();
    }
  }

  /// Whether this title may be shown, and then where Discord is.
  Future<void> _look() async {
    if (_isAsking) {
      _looksAgain = true;
      return;
    }
    _isAsking = true;
    _looksAgain = false;
    final turn = _turn;
    DiscordLine? line;
    try {
      if (await _mayShow(_item!) && turn == _turn) {
        line = await _open(() => turn == _turn);
      }
    } on Object catch (error) {
      _log('Discord: nothing is shown (${error.runtimeType})');
    }
    if (turn != _turn) return line?.close();
    _isAsking = false;
    if (line == null) {
      if (_looksAgain) unawaited(_look());
      return;
    }
    _line = line;
    unawaited(line.over.then((_) => _lost(line!)));
    _film!.pace.addListener(_tell);
    _tell();
  }

  void _lost(DiscordLine line) {
    if (!identical(line, _line)) return;
    if (line.refusal case final code?) _log('Discord: refused ($code)');
    _letGo();
  }

  DiscordLine? _letGo() {
    final line = _line;
    if (line == null) return null;
    _line = null;
    _film?.pace.removeListener(_tell);
    _later?.cancel();
    _later = null;
    _told = null;
    return line;
  }

  /// Has Discord show the film as it is now.
  void _tell() {
    final line = _line;
    final film = _film;
    if (line == null || film == null) return;
    final at = clock.now();
    final activity = _activityOf(film, at);
    if (activity == null) return _clear();
    _later?.cancel();
    _later = null;
    if (_told?.looksLike(activity) ?? false) return;
    final due = [
      ?_toldAt?.add(gap),
      if (_told != null && film.pace.value.plays) ?_stillSince?.add(shortest),
    ];
    if (due.where((it) => it.isAfter(at)).maxOrNull case final then?) {
      // Whatever it is by then.
      _later = Timer(then.difference(at), _tell);
      return;
    }
    line.show(activity.toJson());
    _told = activity;
    _toldAt = at;
  }

  DiscordActivity? _activityOf(RunningFilm film, DateTime at) {
    final pace = film.pace.value;
    switch (pace.stage) {
      case FilmStage.ready:
        _hasBegun = true;
      case FilmStage.loading:
        break;
      case FilmStage.ended || FilmStage.failed:
        return null;
    }
    if (!_hasBegun) return null;
    if (pace.isMoving) {
      _stillSince = null;
      _tooLong?.cancel();
      _tooLong = null;
    } else {
      final still = at.difference(_stillSince ??= at);
      if (still >= longestPause) return null;
      _tooLong ??= Timer(longestPause - still, () {
        _tooLong = null;
        _tell();
      });
    }
    return DiscordActivity.of(film.now.value, pace, at: at, l10n: _l10n());
  }

  void _clear() {
    _later?.cancel();
    _later = null;
    if (_told == null) return;
    _line?.show(null);
    _told = null;
    _toldAt = clock.now();
  }
}
