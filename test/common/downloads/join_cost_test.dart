// Plan 5C, R10: half a minute after the app's start its downloads are taken up
// again. A person may be on their way through Home then, so however many there
// are, none of it may hold the app up for a frame.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart' show AppDatabase;
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;

import 'support/download_bench.dart';
import 'support/saved_device.dart';

void main() {
  test('50 unfinished downloads are taken up without a task that is as long as '
      'a frame', () async {
    const count = 50, attempts = 6;
    final folder = Directory.systemTemp.createTempSync('join_cost_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final benches = <DownloadBench>[];
    for (var n = 0; n < attempts; n++) {
      // On its own isolate, as in the app: one in memory would be measured too.
      final bench = DownloadBench(
        device: SavedDevice(
          open: () => AppDatabase.open(File(p.join(folder.path, '$n.db'))),
        ),
      );
      for (var i = 1; i <= count; i++) {
        await bench.row('v3-$i', item: filmOf(i));
      }
      benches.add(bench);
    }

    final hold = await lowestMaxHold(() async {
      final bench = benches.removeLast();
      await bench.open().manager.attend();
      // Each of them has been handed to the engine.
      await until(() => bench.world.toldTo('add').length >= count);
    }, attempts: attempts);
    printOnFailure('the longest task took ${hold.inMicroseconds} µs');
    expect(hold, lessThan(kFrameBudget));
  });
}
