import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/application/player_qoe.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';

void main() {
  for (final written in [true, false]) {
    testWidgets('memory is ${written ? '' : 'not '}sampled while the log is '
        '${written ? '' : 'not '}written', (tester) async {
      QoeLog.writeToAppLog = written;
      addTearDown(() => QoeLog.writeToAppLog = false);
      final qoe = PlayerQoe(QoeLog())..startMemoryTimer();
      await tester.pump(const Duration(seconds: 35));
      expect(
        qoe.log.events.where((e) => e.kind == QoeEventKind.memory),
        hasLength(written ? 3 : 0),
      );

      qoe.dispose();
      await tester.pump(const Duration(minutes: 1));
      expect(qoe.log.events, hasLength(written ? 3 : 0));
    });
  }
}
