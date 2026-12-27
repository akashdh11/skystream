import 'dart:async';
import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:path/path.dart' as p;

import '../prefs/preferences.dart';
import 'copies_file.dart';
import 'patiently.dart';
import 'secure_store.dart' show SecureKeys;

/// Where the plain copies lie that `AppSecrets` and the v2 importer make of a
/// secret the platform's store refuses (plan 6E, ruling 6E-R5).
///
/// **On Android they have a file of their own** ([CopiesFile]) in the app's
/// `no_backup` folder, which is what the name says: the system's backup never
/// takes anything from there. The settings go into it, to Google's servers and
/// to the next phone, and a password has no business in either. **On every
/// other system** they are raw entries of the settings, under the secret's own name, where v2 had them.
///
/// The two are never mixed: only this class knows where a copy is. The launch
/// has one, made by start-up, so the opened file outlives a Restart of the app's
/// root, as the settings do. Two of them over one file wouldn't see each other's
/// writes.
///
/// **The file is opened by the first call for a secret** ([open]), once, and so
/// never before the first frame. A file that can't be opened, or gives no answer
/// within [secretsPatience], counts as one without a copy for the rest of the
/// launch, also when it answers later: by then the store may hold something
/// newer. Nothing keeps then what the store refuses, and [put] fails.
///
/// **What the store takes in such a launch overtakes the copy** that may still
/// lie in the file. The next launch would take that copy for the newer one, as
/// a copy always is, and undo a sign-out or bring back a spent token. So
/// [overtaken] notes the name in the settings, which are open, and the next
/// opening drops the copies of those names before anybody can read one.
final class SecretCopies {
  /// Copies among [settings], which are open.
  SecretCopies.among(Preferences settings)
    : _shelf = _Settings(settings),
      _opens = null,
      _settings = null;

  /// Copies on a shelf of their own, which [opens] opens, with [settings] for
  /// what has to be known when it can't.
  SecretCopies.apart(
    Future<CopiesShelf> Function() opens, {
    required Preferences this._settings,
  }) : _opens = opens;

  /// Where this platform has them; [settings] are the app's, and [support] is
  /// its support folder.
  factory SecretCopies.onThisPlatform(
    Preferences settings, {
    required Directory support,
  }) => defaultTargetPlatform == TargetPlatform.android
      ? SecretCopies.apart(
          () => CopiesFile.open(androidFile(support)),
          settings: settings,
        )
      : SecretCopies.among(settings);

  /// Android's file. [support] is the app's `files` folder there
  /// (`Context.getFilesDir`), and `no_backup` lies beside that
  /// (`Context.getNoBackupFilesDir`). A file of another name, or elsewhere,
  /// leaves the copies behind that are there.
  static File androidFile(Directory support) =>
      File(p.join(support.parent.path, 'no_backup', 'skystream_plain_copies'));

  /// The settings' entry with the names of the copies that are overtaken.
  static const String overtakenName = 'secret_copies_overtaken';

  final Future<CopiesShelf> Function()? _opens;
  final Preferences? _settings;

  CopiesShelf? _shelf;
  Future<void>? _opening;

  /// Why the copies can't be reached in this launch, or null while they can, or
  /// while nobody has asked yet.
  Object? get failure => _failure;
  Object? _failure;

  /// Opens the copies: what a call for a secret waits for before it looks for
  /// one. Null when there is nothing to wait for. It never fails; [failure] says
  /// what came of it.
  Future<void>? open() {
    final opens = _opens;
    if (opens == null || _shelf != null || _failure != null) return null;
    return _opening ??= _open(opens);
  }

  Future<void> _open(Future<CopiesShelf> Function() opens) async {
    Never giveUp() => throw TimeoutException('The plain copies did not open');
    try {
      final shelf = await patiently<CopiesShelf>(Future.sync(opens), giveUp);
      await patiently<void>(_dropOvertaken(shelf), giveUp);
      _shelf = shelf;
    } on Object catch (error) {
      _failure = error;
    }
  }

  Future<void> _dropOvertaken(CopiesShelf shelf) async {
    final names = _overtaken;
    if (names.isEmpty) return;
    for (final name in names) {
      await shelf.put(name, null);
    }
    // Not those that were noted meanwhile, by a launch that had given this up.
    final left = [
      for (final name in _overtaken)
        if (!names.contains(name)) name,
    ];
    await _settings!.setRaw(overtakenName, left.isEmpty ? null : left);
  }

  List<String> get _overtaken => switch (_settings?.peekRaw(overtakenName)) {
    final List<String> names => names,
    _ => const [],
  };

  /// Notes that the store has taken a change of [name], for the next launch.
  ///
  /// It does so only when the copies did not open. While they are open, nobody
  /// asks the store before the copy has changed.
  Future<void> overtaken(String name) async {
    if (_failure == null) return;
    await _settings?.setRaw(overtakenName, [
      ...{..._overtaken, name},
    ]);
  }

  /// The plain copy of the secret [name], or null when there is none, or while
  /// the copies aren't open. It is empty for a deletion that the store owes.
  String? operator [](String name) => _shelf?[name];

  /// Whether one of them is a deletion that the store still owes, which it had
  /// better be asked for soon: the secret is in there until then. False while
  /// the copies aren't open.
  bool get owesDeletion => names.any((name) => this[name]?.isEmpty ?? false);

  /// The names of the copies that there are, those of every profile. None while
  /// the copies aren't open.
  List<String> get names => [
    for (final name in _shelf?.names ?? const <String>{})
      if (SecureKeys.isOne(name) && this[name] != null) name,
  ];

  /// Makes [text] the plain copy of [name], or takes the copy away for null.
  /// It fails as the shelf does, and with [failure] when the copies aren't open:
  /// nothing keeps [text] then.
  Future<void> put(String name, String? text) async {
    final shelf = _shelf;
    if (shelf == null) {
      throw _failure ?? StateError('The plain copies have not been opened');
    }
    await shelf.put(name, text);
  }
}

/// The copies among the settings: raw entries under the secrets' own names.
final class _Settings implements CopiesShelf {
  const _Settings(this._settings);

  final Preferences _settings;

  @override
  Iterable<String> get names => _settings.names;

  @override
  String? operator [](String name) => switch (_settings.peekRaw(name)) {
    final String text => text,
    _ => null,
  };

  @override
  Future<void> put(String name, String? text) => _settings.setRaw(name, text);
}
