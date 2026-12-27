import '../limits.dart';
import '../port.dart' show WaitReason;
import 'answer.dart';

/// What is known of the network when a site could not be asked.
enum NetworkLook {
  /// Somebody else can be reached, so it is the site's fault.
  there,

  /// The system has none.
  none,

  /// The system has one, and nobody can be reached over it.
  withoutInternet,
}

/// How a film goes on that has not come to its end.
sealed class WhatNext {
  const WhatNext();
}

/// At once, or nearly: it keeps its place, and nobody is told.
final class OnceMore extends WhatNext {
  const OnceMore(this.after);

  final Duration after;

  @override
  String toString() => 'OnceMore($after)';
}

/// Later. It gives its place to the next one, and says what it waits for.
final class WaitsFor extends WhatNext {
  const WaitsFor(this.reason, {required this.after, this.isTheSites = false});

  final WaitReason reason;

  /// Null when no time brings it back, only somebody who knows of a network.
  final Duration? after;

  /// Whether the site has said it for all its films.
  final bool isTheSites;

  @override
  String toString() =>
      'WaitsFor(${reason.name}, $after${isTheSites ? ', all of the site' : ''})';
}

/// Not any more: it was tried often enough.
final class GivesUp extends WhatNext {
  const GivesUp();

  @override
  String toString() => 'GivesUp';
}

/// Since when a network has been there that leads nowhere. All films share it:
/// what one of them finds out goes for the others.
final class NoInternet {
  DateTime? _since;
  DateTime? _last;

  /// Null while somebody can be reached, as far as anybody knows.
  DateTime? get since => _since;

  /// When that was found out last.
  DateTime? get last => _last;

  /// Takes up what an engine before this one knew.
  void know({DateTime? since, DateTime? last}) {
    _since = since;
    _last = last ?? since;
  }

  /// Somebody was reached.
  void isOver() => _since = _last = null;

  /// Nobody was reached at the time [now]. How long that has been so.
  ///
  /// When nobody has looked for hours, it counts anew: a film that was paused,
  /// or a device that was off, says nothing of the time in between. Else one bad
  /// evening would let a film fail at the first short hole a week later. So it
  /// does when the clock was set back behind the beginning.
  Duration goneAt(DateTime now) {
    if (_last case final last? when now.difference(last) > _countsFor) isOver();
    if (_since case final since? when since.isAfter(now)) isOver();
    _last = now;
    return now.difference(_since ??= now);
  }

  /// Far more than the longest wait between two looks, since a device that
  /// sleeps can be late.
  static const Duration _countsFor = Duration(hours: 6);
}

/// How long one film is waited for, and how often it is tried (plan 5B, R9).
///
/// It counts and has no clock: it is told the time, and says one. Waiting isn't
/// failing: what counts are tries that brought nothing, not hours.
final class Patience {
  Patience({
    this._limits = const EngineLimits(),
    this._tries = 0,
    NoInternet? noInternet,
  }) : _noInternet = noInternet ?? NoInternet();

  final EngineLimits _limits;
  final NoInternet _noInternet;

  int _tries;

  /// How often its site had no room for it beside another one.
  int _timesBeside = 0;
  Duration? _pause;

  /// How many tries in a row have brought nothing.
  int get tries => _tries;

  /// The person has started it, or its site gives something again.
  void beginAnew() {
    _tries = 0;
    _timesBeside = 0;
    _pause = null;
    _noInternet.isOver();
  }

  /// The site has told another of its films that it is busy, which goes for this
  /// one too. Whether it was tried often enough by that.
  bool siteWasBusy() => ++_tries >= _limits.triesMost;

  /// What follows a run that ended because of [why], [further] bytes further
  /// than it began.
  ///
  /// Without [ranges] each cut is a try, whatever came: it costs the whole way
  /// again.
  ///
  /// When the site is busy because it is giving another film ([isBeside]), that
  /// is no try: a long film in front would use them all up.
  WhatNext after(
    TryAgain why, {
    required int further,
    required bool? ranges,
    required NetworkLook network,
    required DateTime now,
    bool isBeside = false,
  }) {
    final gotFurther = further > 0 && ranges != false;
    if (gotFurther) _tries = 0;
    if (further > 0 || network == NetworkLook.there) _noInternet.isOver();

    if (network == NetworkLook.none) {
      final again = _limits.noNetworkAgain;
      return WaitsFor(
        WaitReason.noNetwork,
        after: again == Duration.zero ? null : again,
      );
    }
    if (gotFurther && why.why == TryAgainReason.cut) {
      final last = _pause;
      final next = last == null || further >= _limits.cutFarBytes
          ? _limits.cutPause
          : last * 2;
      return OnceMore(_pause = _atMost(next, _limits.cutPauseMost));
    }
    if (network == NetworkLook.withoutInternet) {
      final gone = _noInternet.goneAt(now);
      // After a day it counts: the two that were asked can be blocked where the
      // person lives, and then a dead site would be waited for without end.
      if (gone < _limits.noInternetMost) {
        return WaitsFor(WaitReason.noNetwork, after: _waitAfter(gone));
      }
    }

    if (!isBeside && ++_tries >= _limits.triesMost) return const GivesUp();
    final times = isBeside ? ++_timesBeside : _tries;
    final waits = _limits.busyWaits;
    final planned = waits[times <= waits.length ? times - 1 : waits.length - 1];
    final said = why.after;
    return WaitsFor(
      WaitReason.busy,
      after: switch (said) {
        null => planned,
        // A site that wants to be asked soon is, once. Always so, all tries
        // would be over in a minute.
        _ when said < planned =>
          times == 1 ? _atLeast(said, _limits.cutPause) : planned,
        _ => _atMost(said, _limits.siteWaitMost),
      },
      isTheSites: why.isTheSites,
    );
  }

  /// The next wait for an internet that has been [gone] for so long. It goes by
  /// the time, since the film may have waited in another engine before this one.
  Duration _waitAfter(Duration gone) {
    var over = Duration.zero;
    for (final wait in _limits.noInternetWaits) {
      over += wait;
      if (gone < over) return wait;
    }
    return _limits.noInternetWaits.last;
  }

  static Duration _atMost(Duration a, Duration b) => a < b ? a : b;
  static Duration _atLeast(Duration a, Duration b) => a > b ? a : b;
}
