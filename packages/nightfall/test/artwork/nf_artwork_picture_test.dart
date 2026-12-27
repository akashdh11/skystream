import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

import '../support/artwork_fixtures.dart';

// NfArtwork.onPicture (plan 4B, Task 4B-4): whoever keeps something in the
// artwork's place hears when the picture is there, whole, and when it has gone.

void main() {
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  Widget artwork(String? url, ValueChanged<bool> onPicture) => NfArtwork(
    url: url,
    kind: ArtworkKind.logo,
    width: 200,
    height: 64,
    onPicture: onPicture,
  );

  testWidgets('it is told once the fade is over, once', (tester) async {
    final told = <bool>[];
    final child = artwork(u, told.add);
    await scoped(tester, child);
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 60));
    expect(told, isEmpty, reason: 'the picture still fades in');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(told, [true]);
    await tester.pumpAndSettle();
    expect(told, [true]);
  });

  testWidgets('a picture that fails is never there, nor is none', (
    tester,
  ) async {
    for (final url in [missingUrl, null, '']) {
      final told = <bool>[];
      await scoped(tester, artwork(url, told.add));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(told, isEmpty, reason: '$url');
    }
  });

  testWidgets('it goes when a page has covered it for a second, and is back '
      'after', (tester) async {
    final told = <bool>[];
    await scoped(tester, coverablePage(artwork(u, told.add)));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(told, [true]);
    await tester.tap(find.text('cover'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(told, [true, false]);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await settle(tester);
    await tester.pumpAndSettle();
    expect(told, [true, false, true]);
  });
}
