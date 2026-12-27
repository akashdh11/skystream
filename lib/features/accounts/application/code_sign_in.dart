import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, immutable;
import 'package:sky_data/sky_data.dart'
    show
        DeviceCode,
        DeviceCodeAnswer,
        DeviceCodeDeclined,
        DeviceCodeExpired,
        DeviceCodeGranted,
        DeviceCodeReadOnly,
        DeviceCodeWaiting,
        MetadataCancelled,
        TrackerBlocked,
        TrackerFailure,
        TrackerOffline,
        TrackerRateLimited,
        TrackerTokens,
        TrackerUnreadable;
import 'package:skystream/common/tracking/tracker.dart' show TrackerSession;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/domain/sign_in_problem.dart';

/// Where a sign-in by a code stands.
@immutable
sealed class CodeSignInState {
  const CodeSignInState();
}

/// The service is being asked for a code.
final class CodeComing extends CodeSignInState {
  const CodeComing({this.reached = true});

  /// Whether the service answered when it was asked last. While it doesn't, it
  /// is asked again by itself.
  final bool reached;
}

/// The code is there, and the service is asked again and again whether somebody
/// has allowed it.
final class CodeThere extends CodeSignInState {
  const CodeThere(this.code, {this.reached = true, this.mayBeUsed = false});

  final DeviceCode code;

  /// As [CodeComing.reached].
  final bool reached;

  /// Whether the yes may have come already, in an answer that got lost, so that
  /// this code brings nobody in any more. Nobody can tell, and it is asked for all
  /// the same: whoever has said yes begins again ([CodeSignIn.again]).
  final bool mayBeUsed;
}

/// It came to nothing. [CodeSignIn.start] begins again, with a new code.
final class CodeFailed extends CodeSignInState {
  const CodeFailed(this.why);

  final SignInProblem why;
}

/// Somebody is signed in, and the device has it.
final class CodeAllowed extends CodeSignInState {
  const CodeAllowed();
}

/// One sign-in at Trakt or Simkl by a code that somebody allows in a browser, on
/// this device or on another (RFC 8628; plan 6E, Rulings 6E-R6 and 6E-R8).
///
/// - **It asks as often as the service allows,** and never faster, whatever
///   happens. [askNow], for somebody who is back in the app, only ends a wait
///   that went beyond that.
/// - **A service that doesn't answer isn't the end.** It is asked less often then
///   (RFC 8628, 3.5), and as before once it answers.
/// - **[close] wins:** whoever has left is signed in nowhere, even when the yes
///   came in that moment. The question that is out then still gets its answer, and
///   a sign-in in it is given back: the service would keep it otherwise, and nobody
///   would know of it.
///
/// It logs no code, no address and no answer.
final class CodeSignIn {
  /// A sign-in that ends in [_session]. [_askForCode] and [_askForAnswer] are the
  /// client's calls; the second gets the wait that was kept before it, and nobody
  /// stops it.
  CodeSignIn({
    required this._session,
    required this._askForCode,
    required this._askForAnswer,
  });

  final TrackerSession _session;
  final Future<DeviceCode> Function(CancelToken stop) _askForCode;
  final Future<DeviceCodeAnswer> Function(DeviceCode code, Duration interval)
  _askForAnswer;

  /// The first wait after a question that nobody answered, while there is no
  /// code yet.
  static const _firstPause = Duration(seconds: 2);

  /// The longest wait that the app chooses. A service may want a longer one.
  static const _longestPause = Duration(seconds: 30);

  /// The longest quiet that is waited for. Nobody sits before a dialog for an
  /// hour.
  static const _longestQuiet = Duration(minutes: 1);

  /// How many answers in a row may make no sense, or be a web page, before a code
  /// that somebody may be typing is given up.
  static const _mostOdd = 3;

  final ValueNotifier<CodeSignInState> _state = ValueNotifier(
    const CodeComing(),
  );

  /// Where it stands. No more after [close].
  ValueListenable<CodeSignInState> get state => _state;

  /// Ends the round that is on, or null while none is.
  CancelToken? _round;
  bool _closed = false;

  /// Whether the yes is there, and the device writes it down.
  bool _isKeeping = false;

  Completer<void>? _pause;
  Timer? _timer;

  /// When the pause began, and the part of it that has to be kept.
  DateTime _since = DateTime(0);
  Duration _least = Duration.zero;

  /// Whether [askNow] came while a question was out, or its answer.
  bool _isHurried = false;

  /// Begins, or begins again with a new code. While it is at it already it does
  /// nothing.
  void start() {
    if (_closed || _round != null) return;
    final round = _round = CancelToken();
    _isHurried = false;
    _state.value = const CodeComing();
    unawaited(_run(round));
  }

  /// Begins again with a new code, also while the one that is there still waits.
  void again() {
    if (_isKeeping) return;
    _leaveRound();
    start();
  }

  /// Asks now, or as soon as the service allows: somebody may just have said
  /// yes.
  ///
  /// A question that is out may fail for having been out while the system kept
  /// the app still. The wait after it is then as short as it may be.
  void askNow() {
    final pause = _pause;
    if (pause == null || pause.isCompleted) {
      _isHurried = true;
      return;
    }
    final gone = clock.now().difference(_since);
    // Somebody may have put the device's clock back.
    final left = gone.isNegative ? _least : _least - gone;
    _timer?.cancel();
    _timer = Timer(left.isNegative ? Duration.zero : left, pause.complete);
  }

  /// Ends it for good. A yes that comes from now on signs nobody in.
  void close() {
    _closed = true;
    _leaveRound();
  }

  void _leaveRound() {
    final round = _round;
    if (round == null) return;
    _round = null;
    round.cancel();
    _timer?.cancel();
    if (_pause case final pause? when !pause.isCompleted) {
      pause.completeError(const MetadataCancelled());
    }
  }

  void _say(CancelToken round, CodeSignInState state) {
    if (!round.isCancelled) _state.value = state;
  }

  Future<void> _run(CancelToken round) async {
    CodeSignInState end;
    try {
      end = await _signIn(round);
    } on MetadataCancelled {
      return;
    } on TrackerFailure catch (failure) {
      end = CodeFailed(problemOf(failure));
    } on Object catch (error) {
      talker.warning('A sign-in by code failed (${error.runtimeType})');
      end = const CodeFailed(SignInProblem.unreadable);
    }
    if (round.isCancelled) return;
    _round = null;
    _state.value = end;
  }

  Future<CodeSignInState> _signIn(CancelToken round) async {
    final code = await _codeFrom(round);
    _say(round, CodeThere(code));
    return switch (await _answerTo(code, round)) {
      DeviceCodeGranted(:final tokens) => await _keep(tokens, round),
      DeviceCodeReadOnly() => const CodeFailed(SignInProblem.readOnly),
      DeviceCodeDeclined() => const CodeFailed(SignInProblem.declined),
      DeviceCodeExpired() ||
      DeviceCodeWaiting() => const CodeFailed(SignInProblem.expired),
    };
  }

  Future<DeviceCode> _codeFrom(CancelToken round) async {
    for (var missed = 0; ; missed++) {
      try {
        final code = await _askForCode(round);
        _stopIfLeft(round);
        return code;
      } on TrackerOffline {
        _say(round, const CodeComing(reached: false));
        await _wait(round, _doubled(_firstPause, missed), least: _firstPause);
      } on TrackerRateLimited catch (failure) {
        final asked = failure.retryAfter ?? Duration.zero;
        final pause = _doubled(_firstPause, missed);
        final quiet = asked > pause ? asked : pause;
        if (quiet > _longestQuiet) rethrow;
        _say(round, const CodeComing(reached: false));
        await _wait(round, quiet, least: quiet);
      }
    }
  }

  Future<DeviceCodeAnswer> _answerTo(DeviceCode code, CancelToken round) async {
    var interval = code.interval;
    // How many questions in a row went without a use, and how many of those
    // because of what came back.
    var missed = 0;
    var odd = 0;
    var least = interval;
    // Whether an answer got lost, and whether the yes may have been in it.
    var hasLost = false;
    var mayBeUsed = false;
    while (true) {
      await _wait(
        round,
        missed == 0 ? least : _doubled(least, missed),
        least: least,
      );
      least = interval;
      // One question more once its time is over: the yes may have come in the
      // last seconds, and it is this device's clock that says so.
      final isLast = !clock.now().isBefore(code.expiresAt);
      try {
        final answer = await _askForAnswer(code, interval);
        if (round.isCancelled && answer is DeviceCodeGranted) {
          _session.giveBack(answer.tokens);
        }
        _stopIfLeft(round);
        if (answer is! DeviceCodeWaiting || isLast) return answer;
        final once = answer.once;
        if (once != null && once > _longestQuiet) {
          throw TrackerRateLimited(retryAfter: once);
        }
        interval = answer.interval;
        least = once ?? interval;
        mayBeUsed |= hasLost && answer.maybeUsed;
        if (missed > 0) _say(round, CodeThere(code, mayBeUsed: mayBeUsed));
        missed = odd = 0;
        continue;
      } on TrackerOffline {
        hasLost = true;
        odd = 0;
        if (isLast) return const DeviceCodeExpired();
      } on TrackerRateLimited catch (failure) {
        final quiet = failure.retryAfter ?? interval;
        if (quiet > _longestQuiet) rethrow;
        if (isLast) return const DeviceCodeExpired();
        if (quiet > least) least = quiet;
      } on TrackerBlocked {
        if (isLast || ++odd == _mostOdd) rethrow;
      } on TrackerUnreadable {
        hasLost = true;
        if (isLast || ++odd == _mostOdd) rethrow;
      }
      missed++;
      _say(round, CodeThere(code, reached: false, mayBeUsed: mayBeUsed));
    }
  }

  Future<CodeSignInState> _keep(TrackerTokens tokens, CancelToken round) async {
    final int number;
    _isKeeping = true;
    try {
      final kept = _session.connected(tokens);
      // It has its number at once, long before the device has written it down.
      number = _session.signIn;
      await kept;
    } on Object catch (error) {
      talker.warning('A sign-in could not be kept (${error.runtimeType})');
      return const CodeFailed(SignInProblem.notKept);
    } finally {
      _isKeeping = false;
    }
    // They have left while the device was writing it down. A sign-in that has
    // come since then stays: it's only this one that nobody wants.
    if (round.isCancelled) {
      if (_session.signIn == number) {
        unawaited(_session.signOut());
      } else {
        _session.giveBack(tokens);
      }
    }
    return const CodeAllowed();
  }

  static void _stopIfLeft(CancelToken round) {
    if (round.isCancelled) throw const MetadataCancelled();
  }

  /// Waits for [time], of which [least] is kept whatever happens.
  Future<void> _wait(
    CancelToken round,
    Duration time, {
    required Duration least,
  }) {
    _stopIfLeft(round);
    final pause = _pause = Completer<void>();
    _since = clock.now();
    _least = least;
    _timer = Timer(_isHurried ? least : time, pause.complete);
    _isHurried = false;
    return pause.future;
  }

  /// [pause], twice as long for each of [times], up to [_longestPause] or its own
  /// length.
  static Duration _doubled(Duration pause, int times) {
    var longer = pause;
    for (var i = 0; i < times && longer < _longestPause; i++) {
      longer *= 2;
    }
    if (longer <= _longestPause) return longer;
    return pause > _longestPause ? pause : _longestPause;
  }
}
