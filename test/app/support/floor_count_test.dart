// The cap on a recurring idle task that lost its floor (backlog g33): the count
// per floor, and the app harness's records, which stop the idle work and fail
// the test when the artwork trim runs away.
import 'package:fake_async/fake_async.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show IdleTask;
import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show skyImageCacheManagerProvider;

import '../../support/test_logging.dart' show testWidgetsWithoutStartupSummary;
import 'app_test_overrides.dart';
import 'floor_count.dart';

void main() {
  group('FloorCount', () {
    test('never calls a task that runs once a floor a runaway, however long '
        'it runs', () {
      fakeAsync((async) {
        var runaways = 0;
        final count = FloorCount(const Duration(minutes: 30))
          ..onRunaway = () => runaways++;
        for (var i = 0; i < 200; i++) {
          count.note();
          async.elapse(const Duration(minutes: 30));
        }
        expect([count.runs, runaways], [200, 0]);
      });
    });

    test('calls a runaway the run past the cap within one floor', () {
      fakeAsync((async) {
        var runaways = 0;
        final count = FloorCount(const Duration(minutes: 30))
          ..onRunaway = () => runaways++;
        for (var i = 0; i < kRunawayCap; i++) {
          count.note();
        }
        expect(runaways, 0);
        async.elapse(const Duration(minutes: 29));
        count.note();
        expect(runaways, 1);
      });
    });

    test('forgets a run once a floor has passed since it', () {
      fakeAsync((async) {
        var runaways = 0;
        final count = FloorCount(const Duration(minutes: 30))
          ..onRunaway = () => runaways++;
        for (var i = 0; i < kRunawayCap; i++) {
          count.note();
        }
        async.elapse(const Duration(minutes: 30));
        for (var i = 0; i < kRunawayCap; i++) {
          count.note();
        }
        expect(runaways, 0);
      });
    });
  });

  group("the app harness's records", () {
    testWidgets(
      'stop the idle work and report it once, when the artwork trim reads them '
      'past the cap within its floor',
      (tester) async {
        await pumpApp(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        );
        final records = container
            .read(skyImageCacheManagerProvider)
            .config
            .repo;
        for (var i = 0; i <= kRunawayCap; i++) {
          await records.getAllObjects();
        }
        expect(
          tester.takeException(),
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('lost its floor'),
          ),
        );
        await records.getAllObjects();
        expect(tester.takeException(), isNull, reason: 'reported once');

        var ran = false;
        container
            .read(appIdleSchedulerProvider)
            .schedule(IdleTask(id: 'after', run: (_) async => ran = true));
        await tester.pump(const Duration(seconds: 3));
        expect(ran, isFalse, reason: 'the scheduler was disposed');
      },
    );

    testWidgetsWithoutStartupSummary(
      'leave a trim that keeps its floor alone',
      (tester) async {
        await pumpApp(tester);
        await tester.pump(const Duration(hours: 12));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
