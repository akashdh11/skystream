/// What a second OK does, when the button that the first one was on has gone
/// (plan 4B, final review B).
library;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/features/title/application/title_page_key.dart';

part 'second_press.g.dart';

/// The one of [page], which its screen holds: the focus goes from the bar of
/// the selected episodes to the list, and from a season's Retry to its tools.
@riverpod
SecondPress titleSecondPress(Ref ref, TitlePageKey page) => SecondPress();

/// Keeps the second of two quick presses of OK from doing what nobody asked for.
///
/// On a TV many press twice, and a worn remote does it by itself. Where the
/// first press takes its own button away, as Remove from History, Undo and a
/// Retry do, the focus goes on to the next one, and the second press would press
/// that: change the bookmark, turn the order of every title's episodes, or start
/// to play. So what can get the focus that way does nothing for [rest] after
/// [begin].
final class SecondPress {
  /// Longer than between two presses that are meant as one, and shorter than it
  /// takes to see where the focus went and press on purpose.
  static const Duration rest = Duration(milliseconds: 500);

  DateTime? _began;

  /// The focus goes on from a button that goes when it is pressed.
  void begin() => _began = clock.now();

  /// Whether a press now is the second one.
  bool get isResting {
    final began = _began;
    return began != null && clock.now().difference(began).abs() < rest;
  }

  /// [press], but for the time after [begin].
  VoidCallback guard(VoidCallback press) => () {
    if (!isResting) press();
  };
}
