/// Whether the Wi-Fi wants a sign-in, one answer for the whole app
/// ([wifiSignInProvider]).
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/net/sign_in_probe.dart';

part 'wifi_sign_in.g.dart';

/// How long a "no" of the system's stands: several sources that fail one after
/// the other ask once.
const Duration kNoSignInStands = Duration(seconds: 5);

/// The same where each ask is a request ([SignInProbe.asksTheNetwork]).
const Duration kNoSignInStandsAsked = Duration(minutes: 1);

/// When the system is asked again after the person has come back to the app and
/// the Wi-Fi still wants a sign-in, each counted from the answer before: a system
/// can take some seconds to see that it is done. Not where each ask is a request:
/// those follow only what the person does, or what fails.
const List<Duration> kSignInAsksAfterReturn = [
  Duration(seconds: 2),
  Duration(seconds: 6),
];

/// True while the Wi-Fi wants a sign-in, as a hotel's does: connected, and
/// nothing loads until the person has signed in on its page.
///
/// It is false until somebody asks. Who has nothing to show because something
/// failed, although the device has a connection (`OfflineProbe`), calls [ask]
/// once, and shows the answer from here: a page through `WifiSignInOr`. While it
/// is true the system is asked again each time the person comes back to the app,
/// as they do from the sign-in, and a few times more right after that
/// ([kSignInAsksAfterReturn]); never on a timer else. Whoever says it tries again
/// once it turns false.
@Riverpod(keepAlive: true)
class WifiSignIn extends _$WifiSignIn {
  /// The ask that runs, which whoever asks meanwhile shares.
  Future<void>? _asking;

  /// The last ask, for its answer to be told from an older one's.
  Object? _ask;

  /// What is left of [kSignInAsksAfterReturn], and the next of them.
  List<Duration> _later = const [];
  Timer? _again;

  /// Runs since the last "no", or null after a "yes", a return to the app, and
  /// before the first answer.
  Stopwatch? _sinceNo;

  AppLifecycleListener? _returns;

  @override
  bool build() {
    ref.onDispose(() {
      _returns?.dispose();
      _again?.cancel();
    });
    return false;
  }

  /// Asks the system, unless it has said "no" just now ([kNoSignInStands]).
  /// [again] is for whoever has asked before about the same trouble, which goes
  /// on: a system can notice late that a sign-in is wanted, or done. It isn't
  /// asked for that where each ask is a request.
  ///
  /// It never fails.
  Future<void> ask({bool again = false}) async {
    final isRequest = ref.read(signInProbeProvider).asksTheNetwork;
    if (again && isRequest) return;
    final sinceNo = _sinceNo;
    final stands = isRequest ? kNoSignInStandsAsked : kNoSignInStands;
    if (sinceNo != null && sinceNo.elapsed < stands) return;
    await (_asking ?? _askAnew());
  }

  /// Asks the system, whatever it was asked before. An answer that is still on
  /// its way is nobody's then: who waits for it gets this one.
  Future<void> _askAnew() => _asking = _answered(_ask = Object());

  Future<void> _answered(Object ask) async {
    // From the first ask on: a "no" ends as the person comes back, who may have
    // picked another Wi-Fi meanwhile.
    _returns ??= AppLifecycleListener(
      onResume: _onReturn,
      onInactive: _stopAsking,
    );
    final wanted = await _orNo(ref.read(signInProbeProvider).isWanted);
    if (!ref.mounted) return;
    if (!identical(ask, _ask)) return await _asking;
    _asking = null;
    _sinceNo = wanted ? null : (clock.stopwatch()..start());
    if (!wanted) {
      _stopAsking();
    } else if (_later case [final next, ...final rest]) {
      _later = rest;
      _again = Timer(next, () => unawaited(_askAnew()));
    }
    state = wanted;
  }

  void _onReturn() {
    _sinceNo = null;
    if (!state && _asking == null) return;
    _stopAsking();
    if (!ref.read(signInProbeProvider).asksTheNetwork) {
      _later = kSignInAsksAfterReturn;
    }
    // What was asked before the person came back may tell of before the sign-in.
    unawaited(_askAnew());
  }

  void _stopAsking() {
    _again?.cancel();
    _later = const [];
  }

  /// Opens the sign-in: its page, or the system's Wi-Fi settings. False when
  /// neither could be opened. It never fails.
  Future<bool> open() => _orNo(ref.read(signInProbeProvider).open);

  static Future<bool> _orNo(Future<bool> Function() ask) async {
    try {
      return await ask();
    } on Object {
      return false;
    }
  }
}
