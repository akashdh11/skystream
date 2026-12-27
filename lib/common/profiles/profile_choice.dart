import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_choice.g.dart';

/// Who uses the app in this launch, as far as somebody has said so (batch 1,
/// part 0).
///
/// There is one for the launch, start-up's: the app's root goes and comes back
/// when another profile is opened, and the new one has to know that nobody needs
/// to be asked again. It lives in memory only, so the next launch asks anew.
final class ProfileChoice {
  String? _id;
  bool _isMade = false;
  bool _isWanted = false;
  final Map<String, Completer<void>> _waiting = {};

  /// Whose pages the app's root shows, or null as long as only the settings know
  /// who was there last.
  String? get openId => _id;

  /// Whether the profile [id] was chosen, or there was nobody to choose from.
  bool isMade(String id) => _isMade && _id == id;

  /// Whether the question is to come also where the start would ask nobody.
  bool get isWanted => _isWanted;

  /// Whether another profile was opened in this launch. The app was at work
  /// before, so what waits for a quiet moment after a start needn't.
  bool isAfterSwitch = false;

  /// It is the profile [id] that is there.
  void make(String id) {
    _id = id;
    _isMade = true;
    _isWanted = false;
    _waiting.remove(id)?.complete();
  }

  /// The app's root is to be that of [id], and whether somebody has to be asked
  /// is to be found out as at a start. With [anyway] they are asked.
  void ask(String id, {bool anyway = false}) {
    _id = id;
    _isMade = false;
    _isWanted = anyway;
  }

  /// Completes once [id] was chosen. For a root that another one takes the place
  /// of it never does: nobody has chosen what stands there.
  Future<void> made(String id) =>
      isMade(id) ? Future.value() : (_waiting[id] ??= Completer<void>()).future;
}

/// The launch's [ProfileChoice]. Start-up overrides it with one that it keeps
/// over the app's roots. Without that each container has its own.
@Riverpod(keepAlive: true)
ProfileChoice profileChoice(Ref ref) => ProfileChoice();
