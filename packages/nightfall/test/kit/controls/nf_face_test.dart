import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfFace, NfFaceLook;

void main() {
  test('a look is found by the name it is stored with', () {
    for (final look in NfFaceLook.values) {
      expect(NfFaceLook.named(look.name), look);
    }
    // None, and one that a newer app has.
    expect(NfFaceLook.named(null), NfFaceLook.smile);
    expect(NfFaceLook.named('robot'), NfFaceLook.smile);
  });

  test('the names that are stored stay, and there is one for each profile', () {
    expect(
      [for (final look in NfFaceLook.values) look.name],
      [
        'smile',
        'laugh',
        'shades',
        'surprise',
        'squint',
        'wink',
        'sleep',
        'tongue',
      ],
    );
  });

  testWidgets('each is drawn as large as it is asked for', (tester) async {
    for (final look in NfFaceLook.values) {
      await tester.pumpWidget(Center(child: NfFace(look, size: 40)));
      expect(tester.getSize(find.byType(NfFace)), const Size.square(40));
      expect(tester.takeException(), isNull);
    }
  });
}
