import 'dart:async';

/// Carries the port's calls out one after the other, each in a [Turn] of its
/// own.
final class CallQueue {
  CallQueue({required this.onError});

  /// Gets what a turn failed with. The caller never does: a call that goes wrong
  /// has no effect.
  final void Function(Object error, StackTrace stack) onError;

  Turn? _current;
  Future<void> _last = Future.value();

  /// Has [work] take its turn when all calls before it have ended. Answers
  /// whether it went through to its end.
  ///
  /// The turn is for something that can go, such as a film: once [counts] says
  /// no, it doesn't begin, or does nothing more behind its next wait.
  Future<bool> run(
    Future<void> Function(Turn turn) work, {
    bool Function() counts = _always,
  }) {
    final done = _take(_last, Turn._(counts), work);
    _last = done;
    return done;
  }

  /// Ends the turn under way, whatever it waits for. Those behind it stay.
  void cut() => _current?._cut();

  Future<bool> _take(
    Future<void> before,
    Turn turn,
    Future<void> Function(Turn turn) work,
  ) async {
    await before;
    if (!turn.counts) return false;
    _current = turn;
    try {
      await work(turn);
      return true;
    } on TurnEnded {
      return false;
    } catch (error, stack) {
      onError(error, stack);
      return false;
    } finally {
      _current = null;
    }
  }

  static bool _always() => true;
}

/// The turn of one call.
///
/// While it waits the world can become another: a newer film, none, no mpv. So a
/// turn waits for everything through itself, as in `await turn(answer)`. What
/// stands behind that runs only while the turn still counts.
///
/// So what the viewer wants is noted before mpv is asked for it: a turn that is
/// cut in between leaves the wish behind, and the next one can carry it out.
final class Turn {
  Turn._(this._isWanted);

  final bool Function() _isWanted;
  bool _isCut = false;

  /// What it waits for now.
  final Set<Completer<void>> _waits = {};

  /// Whether what it is for is still wanted.
  bool get counts => !_isCut && _isWanted();

  /// Waits for [answer], and fails with [TurnEnded] as soon as the turn is cut,
  /// or if it doesn't count by the time the answer comes.
  Future<T> call<T>(Future<T> answer) {
    if (!counts) {
      answer.ignore();
      return Future.error(const TurnEnded());
    }
    final wait = Completer<T>();
    _waits.add(wait);
    // Whether anybody still waits.
    bool isOver() {
      if (!_waits.remove(wait)) return true;
      if (!counts) wait.completeError(const TurnEnded());
      return wait.isCompleted;
    }

    answer.then(
      (value) => isOver() ? null : wait.complete(value),
      onError: (Object error, StackTrace stack) =>
          isOver() ? null : wait.completeError(error, stack),
    );
    return wait.future;
  }

  void _cut() {
    _isCut = true;
    for (final wait in _waits) {
      wait.completeError(const TurnEnded());
    }
    _waits.clear();
  }
}

/// What a [Turn] fails with when it no longer counts. Nothing in a turn needs to
/// catch it: [CallQueue.run] does. It is no [Exception], so that a turn that
/// catches those lets it pass.
final class TurnEnded {
  const TurnEnded();
}
