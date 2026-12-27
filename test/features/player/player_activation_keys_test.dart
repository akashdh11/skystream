import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/player_shortcuts.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

/// Guards a rule: **a control of the player that is pressed with a remote's OK is
/// pressed with a game controller's A too.**
///
/// OK is not one key. A television's remote sends `LogicalKeyboardKey.select`, a
/// keyboard Enter or Space, and a Shield remote, an Xbox or PlayStation pad and
/// every Android TV box that takes DPAD_CENTER for BUTTON_A send
/// `LogicalKeyboardKey.gameButtonA`. A control that forgets the last one is dead
/// on those, and nothing says so.
///
/// The source is read line by line. For each `LogicalKeyboardKey.select` it looks
/// as far as the end of the condition or the entry, at most eight lines, and
/// wants `LogicalKeyboardKey.gameButtonA` in there too. The way to have it right
/// is not to name the keys but to ask [PlayerKey], so what that says is held below
/// too.
void main() {
  test('every player control that takes Select also takes a controller A', () {
    final Directory root = Directory('lib/features/player');
    expect(
      root.existsSync(),
      isTrue,
      reason: 'run this from the package root so lib/ resolves',
    );

    final offenders = <String>[];
    for (final entity in root.listSync(recursive: true).whereType<File>()) {
      if (!entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('LogicalKeyboardKey.select')) continue;
        final buffer = StringBuffer();
        for (var j = i; j < lines.length && j < i + 8; j++) {
          buffer.writeln(lines[j]);
          if (lines[j].contains('{')) break;
        }
        if (buffer.toString().contains('LogicalKeyboardKey.gameButtonA')) {
          continue;
        }
        offenders.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'these answer a remote but not a game controller. Ask '
          'PlayerKey.flutter(key) instead of naming the keys:\n'
          '${offenders.join('\n')}',
    );
  });

  /// What [key] does on a button of the player that has the focus.
  KeyDoes? on(LogicalKeyboardKey key) {
    final known = PlayerKey.flutter(key);
    if (known == null) return null;
    return PlayerShortcuts.of(
      known,
      KeyPhase.down,
      const KeyScene(remote: true, focus: PlayerStop.options),
    ).does;
  }

  group('a button of the player that has the focus', () {
    test('is pressed by all four keys', () {
      for (final key in [
        LogicalKeyboardKey.select,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.gameButtonA,
      ]) {
        expect(on(key), KeyDoes.press, reason: key.debugName);
      }
    });

    test('is not pressed by what moves, nor by what goes back', () {
      for (final key in [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.goBack,
        LogicalKeyboardKey.escape,
        // B is Cancel on a controller.
        LogicalKeyboardKey.gameButtonB,
      ]) {
        expect(on(key), isNot(KeyDoes.press), reason: key.debugName);
      }
    });
  });
}
