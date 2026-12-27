import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/connection_doubt.dart';

void main() {
  DateTime at(num seconds) =>
      DateTime(2026).add(Duration(milliseconds: (seconds * 1000).round()));

  group('a film that goes on', () {
    test('after more than a minute has doubtful connections', () {
      final doubt = ConnectionDoubt();
      expect(doubt.look(isPaused: false, now: at(0)), isFalse);
      expect(doubt.look(isPaused: true, now: at(1)), isFalse);
      expect(doubt.look(isPaused: true, now: at(40)), isFalse);
      expect(doubt.look(isPaused: false, now: at(62)), isTrue);
      // Once.
      expect(doubt.look(isPaused: false, now: at(62.25)), isFalse);
    });

    test('after a minute or less has not', () {
      final doubt = ConnectionDoubt()..look(isPaused: true, now: at(0));
      expect(doubt.look(isPaused: false, now: at(60)), isFalse);
      doubt.look(isPaused: true, now: at(61));
      expect(doubt.look(isPaused: false, now: at(119)), isFalse);
    });

    test('has them when the computer has slept while it played', () {
      final doubt = ConnectionDoubt()..look(isPaused: false, now: at(0));
      expect(doubt.look(isPaused: false, now: at(0.25)), isFalse);
      expect(doubt.look(isPaused: false, now: at(600)), isTrue);
    });
  });

  group('the network', () {
    test('that it has left takes the connections along', () {
      final doubt = ConnectionDoubt();
      expect(doubt.see({'cable'}), isFalse);
      expect(doubt.see({'cable', 'wireless'}), isFalse);
      expect(doubt.see({'cable', 'wireless'}), isFalse);
      expect(doubt.see({'wireless'}), isTrue);
      expect(doubt.see({'wireless'}), isFalse);
      expect(doubt.see({'elsewhere'}), isTrue);
    });

    test('that is back is worth asking at once', () {
      final doubt = ConnectionDoubt()..see({'wireless'});
      expect(doubt.see({}), isTrue);
      expect(doubt.see({}), isFalse);
      expect(doubt.see({'wireless'}), isTrue);
    });
  });
}
