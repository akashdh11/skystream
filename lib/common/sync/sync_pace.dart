import 'dart:async';
import 'dart:math' show min;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:sky_data/sky_data.dart' show PortableKind;
import 'package:sky_data/sync.dart' show SyncResult, SyncRound;

/// What a [SyncPace] knows of the device's place among the others.
enum SyncCompany {
  /// It syncs with nobody, and nobody can come: nothing is asked.
  none,

  /// A code was given, and nobody has come yet.
  invited,

  /// There are others.
  others,
}

/// When a device syncs. Each round is one request, or a few when there is much
/// to tell.
///
/// - when it [start]s, when somebody opens its page or presses for it ([askNow]),
///   and each time the app comes to the front;
/// - on a computer, where people switch between windows all day, when its window
///   comes to the front or is the one in use again, and the last round was over a
///   minute ago ([clicked]);
/// - when somebody opens a place that shows what is synced, or is the first in a
///   while to touch this device, and the last round was some time ago ([opened],
///   [touched]);
/// - when the player is left, or what plays has stood still for [pause], and
///   every [film] while it runs;
/// - [soon] after the last of a row of presses that somebody looks for on another
///   device next: a bookmark, a collection, an episode marked watched;
/// - [settle] after anything else was changed, and after the first of such a row;
/// - when the app is left with something untold;
/// - for [codeLasts] after a code was given, often, until a device has come: then
///   that one is being held in somebody's hand.
///
/// So nothing is asked while nobody does anything, and without company nothing
/// at all, but for a look at each start and return once a code was given. Who walks
/// about in the app costs little either: an [opened] that brings nothing puts the
/// next one off ([_fresh]), and no return makes up for it.
///
/// **When the server can't be reached,** it waits longer each time ([_waits]), or
/// as long as the server says, whatever happens meanwhile, and so it does for a
/// device that has to tell first. Only a press ends such a wait, and none that the
/// server has asked for. Nothing else in the app waits for any of it.
final class SyncPace {
  SyncPace({
    required this._round,
    required this._company,
    required this._others,
    required this._foreground,
    required this._playerUp,
    required this._hasWindows,
    required Stream<Set<PortableKind>> changes,
  }) {
    _wasInFront = _foreground.value;
    _wasUp = _playerUp.value;
    if (_wasUp) _film = clock.stopwatch()..start();
    _foreground.addListener(_onForeground);
    _playerUp.addListener(_onPlayer);
    _changes = changes.listen(_onChange);
  }

  static const Duration pause = Duration(minutes: 1);
  static const Duration film = Duration(minutes: 30);
  static const Duration settle = Duration(seconds: 30);
  static const Duration soon = Duration(seconds: 5);
  static const Duration codeLasts = Duration(minutes: 10);

  /// How long whoever presses for a round is kept waiting for its end.
  static const Duration patience = Duration(seconds: 5);

  static const List<Duration> _waits = [
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(hours: 1),
  ];

  /// For how long after a round nobody who opens a place asks anew: longer with
  /// each time in a row that it brought nothing.
  static const List<Duration> _fresh = [
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  /// What somebody sets by one press, and then looks for on another device.
  static const Set<PortableKind> _pressed = {
    PortableKind.bookmark,
    PortableKind.collection,
    PortableKind.collectionTitle,
    PortableKind.watched,
  };

  /// How the time between two looks grows while somebody has two devices in
  /// their hands.
  static Duration _between(Duration since) =>
      Duration(seconds: since < const Duration(minutes: 2) ? 5 : 15);

  /// Asks and tells. It never fails.
  final Future<SyncRound> Function({required bool mayPack}) _round;
  final SyncCompany Function() _company;

  /// The ids of the devices that it knows of.
  final Set<String> Function() _others;
  final ValueListenable<bool> _foreground;
  final ValueListenable<bool> _playerUp;

  /// Whether this is a computer. A Mac says that a window has gone to the back
  /// whenever others cover it.
  final bool _hasWindows;
  late final StreamSubscription<Set<PortableKind>> _changes;

  late bool _wasInFront;
  late bool _wasUp;
  bool _isDisposed = false;

  /// Whether something here wasn't told yet.
  bool _hasNews = false;
  bool _isRunning = false;
  bool _runsAgain = false;

  /// The last round that began, and all that it brings with it.
  Future<void> _running = Future<void>.value();

  /// Since the last round.
  Stopwatch? _asked;

  /// How many times in a row an [opened] has brought nothing.
  int _vain = 0;

  /// Since the player came up, or the last round that went well after it did.
  Stopwatch? _film;

  /// Since a code was given or taken.
  Stopwatch? _code;

  /// Who was there then. It looks until somebody else has said who they are.
  Set<String> _before = const {};

  /// How many rounds in a row the server wasn't reached.
  int _missed = 0;

  Timer? _settling;

  /// Since the first change that [_settling] is to tell.
  Stopwatch? _changed;
  Timer? _paused;
  Timer? _looking;

  /// While it runs nothing is asked: the server wasn't reached.
  Timer? _waiting;

  /// Whether [_waiting] is for as long as the server itself has said.
  bool _isTold = false;

  /// The first round of this launch, and one for whoever wants to see it now.
  void start() {
    _vain = 0;
    _ask(isLook: true);
  }

  /// Somebody opens a place that shows what the others have told, Library or Home.
  void opened() =>
      _askAfter(_fresh[min(_vain, _fresh.length - 1)], isOpening: true);

  /// The first press after a while without any: whoever comes back to a device that
  /// stood there, on Home as likely as not. Over a film there is nothing to see of
  /// it, and that tells of itself.
  void touched() {
    if (!_playerUp.value) opened();
  }

  /// A window is the one in use again, whether it stood in sight or not.
  void clicked() => _askAfter(_fresh.first);

  void _askAfter(Duration time, {bool isOpening = false}) {
    final asked = _asked?.elapsed;
    if (asked == null || asked < time) return;
    if (_company() == SyncCompany.others) _ask(isOpening: isOpening);
  }

  /// Somebody presses for it: it asks and tells at once, whatever else puts a round
  /// off. A server that couldn't be reached is tried again, and one that has said
  /// when to come back is left alone until then.
  ///
  /// Done once the round is through, or the one that ran already, and after
  /// [patience] at the latest: it goes on by itself.
  Future<void> askNow() async {
    if (_isDisposed) return;
    if ((_waiting?.isActive ?? false) && !_isTold) {
      _waiting?.cancel();
      // Or a few presses without a network put off for an hour what it does by
      // itself.
      _missed = 0;
    }
    _ask(isLook: true);
    if (_isRunning) await _running.timeout(patience, onTimeout: () {});
  }

  /// A code was given here, or taken: company comes at any moment.
  void expectCompany() {
    _code = clock.stopwatch()..start();
    _before = _others();
    _missed = 0;
    _waiting?.cancel();
    _waiting = null;
    _look();
  }

  void dispose() {
    _isDisposed = true;
    _foreground.removeListener(_onForeground);
    _playerUp.removeListener(_onPlayer);
    _changes.cancel().ignore();
    for (final timer in [_settling, _paused, _looking, _waiting]) {
      timer?.cancel();
    }
  }

  void _onForeground() {
    final isInFront = _foreground.value;
    if (isInFront == _wasInFront) return;
    _wasInFront = isInFront;
    if (!isInFront) {
      if (_hasNews) _ask();
    } else if (_hasWindows && _company() == SyncCompany.others) {
      clicked();
    } else {
      _ask(isLook: true);
    }
  }

  void _onPlayer() {
    final isUp = _playerUp.value;
    if (isUp == _wasUp) return;
    _wasUp = isUp;
    if (isUp) {
      _film = clock.stopwatch()..start();
      return;
    }
    _film = null;
    _paused?.cancel();
    if (_hasNews) _ask();
  }

  void _onChange(Set<PortableKind> kinds) {
    if (kinds.isEmpty) return;
    _hasNews = true;
    if (_company() != SyncCompany.others) return;
    final isPlace = kinds.every(
      (kind) => kind == PortableKind.title || kind == PortableKind.episode,
    );
    if (!isPlace || !_playerUp.value) {
      // From the first change on: one after another must not put it off.
      final left = settle - (_changed ??= clock.stopwatch()..start()).elapsed;
      // An episode that has ended is marked too, beside a film that tells of itself.
      final isPress = !_playerUp.value && kinds.any(_pressed.contains);
      if (isPress || !(_settling?.isActive ?? false)) {
        _settling?.cancel();
        _settling = Timer(isPress && soon < left ? soon : left, _ask);
      }
      return;
    }
    // What plays tells of itself every few seconds.
    _paused?.cancel();
    _paused = Timer(pause, _ask);
    if ((_film?.elapsed ?? Duration.zero) >= film) _ask();
  }

  void _look() {
    _looking?.cancel();
    final since = _code?.elapsed;
    if (since == null || _isDisposed) return;
    if (since >= codeLasts) {
      _code = null;
      return;
    }
    _looking = Timer(_between(since), () {
      _ask(isLook: true);
      _look();
    });
  }

  void _ask({bool isLook = false, bool isOpening = false}) {
    if (_isDisposed) return;
    switch (_company()) {
      case SyncCompany.none:
        return;
      case SyncCompany.invited when !isLook:
        return;
      case SyncCompany.invited || SyncCompany.others:
        break;
    }
    if (_waiting?.isActive ?? false) return;
    if (_isRunning) {
      _runsAgain = true;
      return;
    }
    unawaited(_running = _run(isOpening: isOpening));
  }

  Future<void> _run({required bool isOpening}) async {
    _isRunning = true;
    _settling?.cancel();
    _changed = null;
    _paused?.cancel();
    final hadNews = _hasNews;
    _hasNews = false;
    final SyncRound round;
    try {
      round = await _round(mayPack: !_playerUp.value);
    } finally {
      _isRunning = false;
    }
    if (_isDisposed) return;
    final SyncRound(:result, :retry, :merged) = round;
    _asked = clock.stopwatch()..start();
    switch (result) {
      case SyncResult.done:
        _missed = 0;
        if (merged.changed + merged.removed > 0 ||
            merged.added.values.any((count) => count > 0)) {
          _vain = 0;
        } else if (isOpening) {
          _vain++;
        }
        if (_wasUp) _film = clock.stopwatch()..start();
        if (!_before.containsAll(_others())) {
          _code = null;
          _looking?.cancel();
        }
      case SyncResult.waiting:
        // The other device has to tell first, which it does by itself.
        _hasNews = hadNews || _hasNews;
        if (_code == null) _wait(_waits[min(_missed++, _waits.length - 2)]);
      case SyncResult.later || SyncResult.stuck:
        _hasNews = hadNews || _hasNews;
        _wait(
          retry ?? _waits[min(_missed++, _waits.length - 1)],
          isTold: retry != null,
        );
      case SyncResult.tooOld:
        _hasNews = hadNews || _hasNews;
        _wait(_waits.last);
      case SyncResult.off || SyncResult.gone:
        break;
    }
    final again = _runsAgain && _hasNews;
    _runsAgain = false;
    if (again) _ask();
  }

  void _wait(Duration time, {bool isTold = false}) {
    _isTold = isTold;
    _waiting?.cancel();
    _waiting = Timer(time, () {
      // In the background it is left to the return.
      if (_foreground.value || _playerUp.value) _ask(isLook: true);
    });
  }
}
