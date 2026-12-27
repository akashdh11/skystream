import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Where a run of the app takes place: in which boot of the device, on a desktop
/// in which login, and on Android in which installation of the app (plan 6F,
/// R17).
///
/// The marker of an unclean end keeps it. When the power goes, when a computer
/// shuts down, a person logs out or Android puts a newer version in the app's
/// place, the app never gets to say goodbye, and that is no crash: the next run
/// is in another boot, login or installation then.
@immutable
final class RunSession {
  /// A run in [boot], or in the one that began at [bootedAt], in [login], and of
  /// [installation].
  const RunSession({this.boot, this.bootedAt, this.login, this.installation});

  /// The name the system has for this boot, or null when it has none.
  final String? boot;

  /// When the device started, by its clock: for a system without a name for the
  /// boot.
  final DateTime? bootedAt;

  /// The login the app was started in, on Linux and Windows.
  final String? login;

  /// Which installation of the app runs, on Android: an update makes a new one,
  /// and ends the app for it, also while it is in front.
  final String? installation;

  /// How far two looks at the same start may lie apart, because the clock was
  /// set right in between.
  static const Duration _drift = Duration(minutes: 1);

  /// Whether [other] can be the same boot, login and installation: whatever both
  /// of them know is the same.
  bool canBe(RunSession other) {
    if (_differ(login, other.login)) return false;
    if (_differ(installation, other.installation)) return false;
    if (boot != null && other.boot != null) return boot == other.boot;
    final (mine, theirs) = (bootedAt, other.bootedAt);
    if (mine == null || theirs == null) return true;
    return mine.difference(theirs).abs() <= _drift;
  }

  static bool _differ(String? a, String? b) => a != null && b != null && a != b;

  /// It as one line of text, which [parse] reads.
  String encode() => jsonEncode({
    'boot': ?boot,
    'bootedAt': ?bootedAt?.toUtc().toIso8601String(),
    'login': ?login,
    'installation': ?installation,
  });

  /// The session that [line] says, or null when it says none.
  static RunSession? parse(String line) {
    try {
      final said = jsonDecode(line);
      if (said is! Map<String, Object?>) return null;
      String? text(String name) =>
          said[name] is String ? said[name]! as String : null;
      return RunSession(
        boot: text('boot'),
        bootedAt: DateTime.tryParse(text('bootedAt') ?? ''),
        login: text('login'),
        installation: text('installation'),
      );
    } on FormatException {
      return null;
    }
  }
}
