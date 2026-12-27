// An address on its way from an Add form to a page (plan 6C-10): for one taker,
// once, and not for ever.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/features/extensions/application/address_in_hand.dart';

void main() {
  const system = ExtensionSystem.nuvio;

  test('is taken once, by the system it was left for', () {
    final hand = AddressInHand()..leave(system, 'https://k3y.test/repo.json');
    expect(hand.take(ExtensionSystem.stremio), isNull);
    expect('$hand', isNot(contains('k3y')));
    expect(hand.take(system), 'https://k3y.test/repo.json');
    expect(hand.take(system), isNull);
  });

  test('is gone after a while, when nobody came for it', () {
    final noon = DateTime.utc(2026, 12, 24, 12);
    for (final (minutes, isThere) in [(9, true), (11, false)]) {
      final hand = AddressInHand();
      withClock(Clock.fixed(noon), () => hand.leave(system, 'x'));
      withClock(
        Clock.fixed(noon.add(Duration(minutes: minutes))),
        () => expect(hand.take(system) != null, isThere, reason: '$minutes'),
      );
    }
  });
}
