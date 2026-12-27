/// Whether the device has no connection at all, asked once a page has nothing
/// to show (plan 3I, decision 22): [OfflineProbe]; a page's asks, [OfflineAsk];
/// and what a failure's reason comes to then, [reasonOnceAsked].
///
/// An extension that couldn't connect fails as any script error does, or hides
/// it and answers nothing, so its own failure never says "You're offline".
library;

import 'dart:async' show FutureOr, unawaited;
import 'dart:io' show Platform;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/net/windows_way_out.dart';

part 'offline_probe.g.dart';

/// How long [OfflineProbe.isOffline] waits for the platform's answer: a page
/// that asks shows what it showed until then.
const Duration kOfflineProbeMost = Duration(seconds: 1);

/// What the app's tests answer for the platform, set for every test in
/// `test/flutter_test_config.dart`. Null asks the platform.
@visibleForTesting
Future<List<ConnectivityResult>> Function()? debugConnectivity;

/// What the platform says the device is connected by, or what a test answers for
/// it ([debugConnectivity]).
Future<List<ConnectivityResult>> connectionTypes() =>
    (debugConnectivity ?? Connectivity().checkConnectivity)();

/// Asks the platform whether the device has no connection at all.
///
/// It listens to nothing: connectivity_plus' stream reports a missing plugin
/// past the app (`ConnectivityCostProbe`), and a page asks only once it has
/// nothing to show.
final class OfflineProbe {
  /// A probe that asks [check], a test's own; else the platform. Its "none" is
  /// taken back by [hasAddress], a test's own; else, on Windows alone, by an
  /// address with a way out ([windowsKnowsWayOut]).
  OfflineProbe({
    Future<List<ConnectivityResult>> Function()? check,
    Future<bool> Function()? hasAddress,
  }) : _check = check,
       _hasAddress =
           hasAddress ??
           (Platform.isWindows ? () async => windowsKnowsWayOut() : null);

  final Future<List<ConnectivityResult>> Function()? _check;

  final Future<bool> Function()? _hasAddress;

  /// Whether a "none" of the platform's is judged by the device's address: such
  /// a one may stay while the connection comes and goes, and nothing is said.
  bool get asksForAddress => _hasAddress != null;

  /// The ask that runs, which whoever asks meanwhile shares.
  Future<bool>? _asking;

  /// Whether the device has no connection at all. True only when the platform
  /// says so: any connection, an answer that names none, an error, and no
  /// answer within [kOfflineProbeMost] are all false. A connection with no
  /// internet behind it is one: Windows' "none" is its guess that no connection
  /// reaches the internet, which a VPN, a firewall or a DNS filter spoils, so
  /// there the device must have no address that leads out either. It never
  /// fails.
  Future<bool> isOffline() =>
      _asking ??= _ask().whenComplete(() => _asking = null);

  Future<bool> _ask() async {
    try {
      return await _none().timeout(kOfflineProbeMost);
    } on Object {
      return false;
    }
  }

  Future<bool> _none() async =>
      await isNone(await (_check ?? connectionTypes)());

  /// Whether [types], an answer of the platform's that the caller already has,
  /// means no connection at all, as [isOffline] judges it: told at once, but
  /// for a "none" that an address may take back. That one takes up to
  /// [kOfflineProbeMost], and is no "none" when nobody can say. It never fails.
  FutureOr<bool> isNone(List<ConnectivityResult> types) {
    if (types.isEmpty || types.any((type) => type != ConnectivityResult.none)) {
      return false;
    }
    final hasAddress = _hasAddress;
    return hasAddress == null ? true : _lacksAddress(hasAddress);
  }

  static Future<bool> _lacksAddress(Future<bool> Function() hasAddress) async {
    try {
      return !await hasAddress().timeout(kOfflineProbeMost);
    } on Object {
      return false;
    }
  }
}

/// The app's [OfflineProbe], over connectivity_plus.
@Riverpod(keepAlive: true)
OfflineProbe offlineProbe(Ref ref) => OfflineProbe();

/// One page's asks of the device: whether it is offline, for as long as what
/// the page has to say stays the same.
///
/// It is for a page whose state is made anew at each change, as a function of
/// what it holds: that may ask at each making, and the device is asked once.
final class OfflineAsk {
  /// Asks [probe], read at each ask, and says [onAnswer] when one is here.
  OfflineAsk(this._probe, {required this._onAnswer});

  final OfflineProbe Function() _probe;

  final void Function() _onAnswer;

  /// What the device was last asked about, or null.
  Object? _about;

  /// The last ask, for its answer to be told from an older one's.
  Object? _ask;

  bool? _offline;

  /// Whether the device has no connection, for a page with nothing to show but
  /// [about]; null until the answer is here, and with nothing to ask about.
  ///
  /// [about] is equal while the page has the same to say. Another one asks
  /// anew, and so does the same one after a null, which a page gives while it
  /// loads or shows something. An answer to an older ask is nobody's.
  bool? of(Object? about) {
    if (about == _about) return _offline;
    _about = about;
    _offline = null;
    final ask = _ask = Object();
    if (about != null) {
      unawaited(
        _probe().isOffline().then((offline) {
          if (!identical(_ask, ask)) return;
          _offline = offline;
          _onAnswer();
        }),
      );
    }
    return null;
  }
}

/// What [reason], why a page's calls failed, comes to once the device was
/// asked: with no connection ([offline]), [FailureReason.offline], whatever the
/// calls said; with one, an `offline` that came of a single server is any other
/// failure, and the rest stays.
FailureReason reasonOnceAsked(FailureReason reason, {required bool offline}) =>
    switch (reason) {
      _ when offline => FailureReason.offline,
      FailureReason.offline => FailureReason.other,
      _ => reason,
    };
