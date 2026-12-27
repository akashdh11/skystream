import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:permission_handler/permission_handler.dart';
import 'package:skystream/common/downloads/download_executor.dart'
    show runsWithoutScreen;
import 'package:skystream/common/downloads/package_downloader.dart'
    show askForNoticesOnIos;

/// Asks the person whether the system may tell them of their downloads (plan 5C,
/// R9): right after one that they have started has begun, when it is plain what
/// it is for.
///
/// A TV shows no notifications, so nobody is asked there, and a desktop has none
/// of ours. After a "no" nobody is asked again: each system knows that by itself,
/// so nothing is written down here. Whatever the answer is, the film comes.
final class NoticePermission {
  NoticePermission({
    required this._isTv,
    @visibleForTesting String? system,
    @visibleForTesting this._areShown = runsWithoutScreen,
    @visibleForTesting this._askIos = askForNoticesOnIos,
    @visibleForTesting this._isAllowed = _allowed,
    @visibleForTesting this._wasRefused = _refused,
    @visibleForTesting this._request = _ask,
  }) : _system = system ?? Platform.operatingSystem;

  final bool Function() _isTv;
  final String _system;

  /// Whether Android shows anything of our downloads.
  final bool _areShown;
  final Future<void> Function() _askIos;
  final Future<bool> Function() _isAllowed;
  final Future<bool> Function() _wasRefused;
  final Future<void> Function() _request;
  bool _hasAsked = false;

  /// Asks, at most once in a run of the app: whoever puts the question away
  /// without an answer isn't asked again with each episode. It never throws.
  Future<void> ask() async {
    if (_hasAsked) return;
    _hasAsked = true;
    try {
      if (_system == 'ios') return await _askIos();
      if (_system != 'android' || !_areShown || _isTv()) return;
      if (await _isAllowed() || await _wasRefused()) return;
      await _request();
    } on Object {
      // It downloads without them.
    }
  }

  static Future<bool> _allowed() => Permission.notification.isGranted;

  /// Android says so after one "no". After the second it shows no question any
  /// more, whoever asks.
  static Future<bool> _refused() =>
      Permission.notification.shouldShowRequestRationale;

  static Future<void> _ask() => Permission.notification.request();
}
