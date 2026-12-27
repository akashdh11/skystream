import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/playback/player_line.dart';

void main() {
  test('it is needed from the first question until it is given back', () {
    fakeAsync((async) {
      final line = PlayerLine();
      final heard = <bool>[];
      line.needed.addListener(() => heard.add(line.needed.value));
      expect(line.needed.value, isFalse);
      line
        ..ask()
        ..ask();
      expect(line.needed.value, isTrue);
      line
        ..giveBack()
        ..giveBack();
      expect(line.needed.value, isFalse);
      expect(heard, [true, false], reason: 'told once each');
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('it ends by itself a minute after the last question', () {
    fakeAsync((async) {
      final line = PlayerLine()..ask();
      async.elapse(const Duration(seconds: 50));
      line.ask();
      async.elapse(const Duration(seconds: 59));
      expect(line.needed.value, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(line.needed.value, isFalse);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('the app has one, which ends with it', () {
    fakeAsync((async) {
      final container = ProviderContainer();
      final line = container.read(playerLineProvider);
      expect(container.read(playerLineProvider), same(line));
      expect(line.downloadRests.value, isFalse);
      line.ask();
      container.dispose();
      expect(async.pendingTimers, isEmpty);
    });
  });
}
