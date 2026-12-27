// The stand-ins the tests of the plain host share (plan 2F-10): the engine's
// side of a CloudStream screen, which records what a session sends, and the
// windows the tests show, as the engine's `ui` events carry them.
//
// A session made with `CloudStreamUiSession.test` runs with no engine: the
// tests drive it with `receive`, as the runtime routes the engine's `ui` and
// `uiClosed` events to it.
import 'dart:async' show Completer;

import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfIconButton;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamUiApi, CloudStreamUiWindow;

/// The engine's side of a screen. It records each request a session sends, as
/// `<node> <action> <value>` for an action and `closeUi <force>` for a close,
/// and answers at once, unless [failing] says what an action fails with,
/// [holdActions] holds every action until [releaseActions], or [holdCloses]
/// every close until [releaseCloses].
final class FakeUiApi implements CloudStreamUiApi {
  final sent = <String>[];

  /// What the next actions fail with, or null for none.
  Object? failing;

  /// Whether an action waits for [releaseActions], as one that the plugin never
  /// comes back from.
  bool holdActions = false;

  final _heldActions = <Completer<void>>[];

  /// Answers every action [holdActions] held.
  void releaseActions() {
    for (final action in _heldActions) {
      action.complete();
    }
    _heldActions.clear();
  }

  /// Whether a close waits for [releaseCloses], as an engine whose plugin
  /// blocks its main thread never answers.
  bool holdCloses = false;

  final _held = <Completer<void>>[];

  /// Answers every close [holdCloses] held.
  void releaseCloses() {
    for (final close in _held) {
      close.complete();
    }
    _held.clear();
  }

  @override
  Future<void> uiAction(
    int session,
    int node,
    String action,
    Object? value,
  ) async {
    sent.add('$node $action $value');
    final error = failing;
    if (error != null) throw error;
    if (!holdActions) return;
    final held = Completer<void>();
    _heldActions.add(held);
    await held.future;
  }

  @override
  Future<void> closeUi(int session, {required bool force}) async {
    sent.add('closeUi $force');
    if (!holdCloses) return;
    final held = Completer<void>();
    _held.add(held);
    await held.future;
  }
}

/// A window's JSON as the engine sends it: [id], its [root] node, and
/// [fullScreen], [cancelable], [keepScreenOn] and [orientation] (Android's
/// `SCREEN_ORIENTATION_*`) when they say something.
Map<String, Object?> windowJson(
  String id,
  Map<String, Object?> root, {
  bool fullScreen = false,
  bool cancelable = true,
  bool keepScreenOn = false,
  int? orientation,
}) => {
  'id': id,
  'kind': 'dialog',
  'cancelable': cancelable,
  if (fullScreen) 'fullScreen': true,
  if (keepScreenOn) 'keepScreenOn': true,
  'orientation': ?orientation,
  'root': root,
};

/// The window [windowJson] describes.
CloudStreamUiWindow window(
  String id,
  Map<String, Object?> root, {
  bool fullScreen = false,
  bool cancelable = true,
}) => CloudStreamUiWindow.fromJson(
  windowJson(id, root, fullScreen: fullScreen, cancelable: cancelable),
);

/// A text node: [id], saying [text].
Map<String, Object?> textNode(
  int id,
  String text, {
  bool heading = false,
  bool tappable = false,
}) => {
  'id': id,
  'kind': 'text',
  'text': text,
  if (heading) 'heading': true,
  if (tappable) 'tappable': true,
};

/// A column node: [id], holding [children].
Map<String, Object?> column(int id, List<Map<String, Object?>> children) => {
  'id': id,
  'kind': 'column',
  'children': children,
};

/// The engine's `ui` event for screen [session]: its [windows], bottom to top.
Map<String, dynamic> uiEvent(int session, List<Map<String, Object?>> windows) =>
    {'event': 'ui', 'session': session, 'windows': windows};

/// The engine's `uiClosed` event for screen [session].
Map<String, dynamic> uiClosed(int session, {String reason = 'closed'}) => {
  'event': 'uiClosed',
  'session': session,
  'reason': reason,
};

/// The icon button named [name]: a kit button keeps its tooltip out of
/// semantics, and a TV draws none, so it is found by its name.
Finder iconButtonNamed(String name) => find.byWidgetPredicate(
  (Widget widget) => widget is NfIconButton && widget.tooltip == name,
  description: 'icon button "$name"',
);
