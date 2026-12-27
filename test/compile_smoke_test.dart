// A compile-only smoke test.
//
// `flutter analyze` runs out of memory on this project in CI-sized sandboxes,
// and `flutter test` only compiles what the tests import — so a UI file with a
// missing import (a type that lives in a sibling file, say) compiled fine
// locally and only failed 15 minutes later in the Android build. Importing the
// screens here makes the test runner compile them, turning that class of
// mistake into an instant local failure.
import 'package:flutter_test/flutter_test.dart';

// Entry point: pulls in routing, shell, settings and everything they touch.
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/main.dart' as app;

// The player screen, which the player work keeps changing.

void main() {
  test('the entry point and the player screen still compile', () {
    // Referencing the symbols keeps the imports (and therefore the
    // compilation) from being tree-shaken away by an over-eager analyzer.
    expect(app.main, isNotNull);
    expect(PlayerScreen, isNotNull);
  });
}
