import 'dart:async' show Timer, scheduleMicrotask, unawaited;
import 'dart:ui' show FlutterView;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent;
import 'package:flutter/widgets.dart';

/// Words that a screen reader says once, for what happens and leaves no text
/// behind.
///
/// Text that stands on the screen needs none of this. It carries the live mark
/// (`Semantics.liveRegion`), and a page's name the mark `namesRoute`: Android
/// and iOS read both by themselves, and on a desktop the app's `SpokenMarks`
/// does.
abstract final class NfLive {
  /// Has a screen reader say [words] once, on every system.
  ///
  /// It always speaks, for a page that is covered too: who calls it knows
  /// whether anything happened. For [holds] and [atOnce] see [sayIn].
  static void say(
    BuildContext context,
    String words, {
    bool Function()? holds,
    bool atOnce = false,
  }) {
    final view = View.maybeOf(context);
    if (view == null) return;
    sayIn(
      view,
      words,
      Directionality.maybeOf(context) ?? TextDirection.ltr,
      holds: holds,
      atOnce: atOnce,
    );
  }

  /// [say] where the window is known, and no context.
  ///
  /// Marks of direction are left out, as they are for the eye alone. A phone or
  /// a tablet is told at once: Android reports no support for announcements, yet
  /// speaks them. A desktop is told when the frame, or the callback, that said
  /// it is over, with all that was said in it as one message, a line each:
  /// Windows has room for one, and the next writes over it.
  ///
  /// **On Windows and Linux a message waits for the one before**, in a window
  /// that has [takeTurnsIn]. Of two that come close together Narrator reads only
  /// the second and Orca only the first. So what comes while one is read is said
  /// once that should be through, as one message again. A Mac needs none of this.
  ///
  /// A key ends the reading: what comes after it is said at once, with what has
  /// waited. Orca was heard to stop at one. Of Narrator it is taken for granted;
  /// where it reads on, the answer to a key cuts it off, as without the wait.
  ///
  /// [holds] is asked once, as [words] are due on a desktop: is it still so? Yes
  /// has them said, no drops them. Without it they tell of what has happened,
  /// and that stays so.
  ///
  /// [atOnce] is for who paces its words itself, and may cut off what is read.
  /// That is the player with the film in a window of its own: its keys never
  /// reach the app's window, so nobody here knows of them.
  static void sayIn(
    FlutterView view,
    String words,
    TextDirection direction, {
    bool Function()? holds,
    bool atOnce = false,
  }) {
    final said = words.replaceAll(_directionMarks, '');
    if (said.trim().isEmpty) return;
    if (!_isDesktop) {
      _send(view, said, direction);
      return;
    }
    (_lines[view] ??= _Line(
      view,
      takesTurns: false,
    )).add((words: said, direction: direction, holds: holds), atOnce: atOnce);
  }

  /// Has the messages of [view] wait for each other where [sayIn] says so, until
  /// the callback that this gives is called.
  ///
  /// Whoever stands over the app in that window asks for it, and ends it as it
  /// goes (`SpokenMarks`). So a wait has an owner that takes it along: with the
  /// window, and with each widget test, goes what waits, its timer, and the time
  /// of the last message.
  static VoidCallback takeTurnsIn(FlutterView view) {
    final line = _Line(view, takesTurns: true)..open();
    _lines[view] = line;
    return line.close;
  }

  static bool get _isDesktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => false,
  };

  /// What the desktop's windows are told. One without [takeTurnsIn] has a line
  /// for as long as something is about to be said.
  static final Map<FlutterView, _Line> _lines = {};

  /// The marks that set, isolate or override a direction: ALM, LRM, RLM, LRE to
  /// RLO, and LRI to PDI. The joiners of Indic and Arabic letters stay.
  static final RegExp _directionMarks = RegExp(
    r'[\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]',
  );

  static void _send(FlutterView view, String said, TextDirection direction) =>
      unawaited(SemanticsService.sendAnnouncement(view, said, direction));
}

typedef _Words = ({
  String words,
  TextDirection direction,
  bool Function()? holds,
});

/// The messages of one window, one after the other.
final class _Line {
  _Line(this._view, {required this._takesTurns});

  final FlutterView _view;
  final bool _takesTurns;

  final _waiting = <_Words>[];

  /// Whether what waits is said as this turn of the event loop ends.
  bool _isDue = false;

  /// Runs while something waits for the end of what is read, and never else.
  Timer? _turn;

  /// The message that a reader has got last. Null once a key has ended it.
  ({DateTime at, Duration takes})? _read;

  void add(_Words words, {required bool atOnce}) {
    _waiting.add(words);
    if (_isDue) return;
    final left = atOnce ? Duration.zero : _left();
    if (left > Duration.zero) {
      _turn ??= Timer(left, _sayAll);
      return;
    }
    _isDue = true;
    scheduleMicrotask(_sayAll);
  }

  /// How long the last message is still read.
  Duration _left() {
    final read = _read;
    if (read == null || !_takesTurns || !_readsOneOfTwo) return Duration.zero;
    final gone = clock.now().difference(read.at);
    // Somebody has set the clock back.
    if (gone.isNegative) return Duration.zero;
    return read.takes - gone;
  }

  static bool get _readsOneOfTwo =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  void _sayAll() {
    _turn?.cancel();
    _turn = null;
    _isDue = false;
    final all = [..._waiting];
    _waiting.clear();
    if (!_takesTurns) _leave();
    final due = [
      for (final one in all)
        if (one.holds?.call() ?? true) one,
    ];
    if (due.isEmpty) return;
    final said = {for (final one in due) one.words}.join('\n');
    _read = (at: clock.now(), takes: _timeOf(said));
    NfLive._send(_view, said, due.first.direction);
  }

  /// How long a reader should take for [said]. This is reckoned and not
  /// measured, for no system says when a reader is through: as the player
  /// reckons it (`OsdSpeech`), which the kit can't ask.
  static Duration _timeOf(String said) {
    final time =
        const Duration(milliseconds: 500) +
        const Duration(milliseconds: 400) * _word.allMatches(said).length;
    return time < _most ? time : _most;
  }

  /// Nothing waits longer, which is about 24 words. What is reckoned is further
  /// off the longer a text is, and one that a person has stopped by a key of the
  /// reader's own is not read any more, which the app never hears of. By then
  /// the news is worth more than the end of such a text.
  static const Duration _most = Duration(seconds: 10);

  /// Japanese puts nothing between its words: up to three letters are one here.
  static final RegExp _word = RegExp(
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]{1,3}|'
    r'[^\s\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]+',
    unicode: true,
  );

  void open() => HardwareKeyboard.instance.addHandler(_onKey);

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent && !event.synthesized) _read = null;
    return false;
  }

  void close() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _turn?.cancel();
    _turn = null;
    // What was said in this very turn is still said, as without a line.
    if (!_isDue) _waiting.clear();
    _leave();
  }

  /// The next one of the window may be there already.
  void _leave() {
    if (identical(NfLive._lines[_view], this)) NfLive._lines.remove(_view);
  }
}
