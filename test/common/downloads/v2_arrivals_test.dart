// Plan 5A (task 5A-3b; 5A-R4): how the look at v2's unfinished downloads is
// run. What it finds is in `saved_rows_test.dart` and in sky_data's own tests.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show DownloadLink, V2Arrival, V2DownloadFolders, V2Waiting;
import 'package:skystream/common/downloads/v2_arrivals.dart';

void main() {
  final waiting = <V2Waiting>[
    (
      taskId: 'a',
      link: DownloadLink(const {
        'v2': {
          'task': {'taskId': 'a'},
        },
      }),
      hasFailed: false,
    ),
  ];
  final folders = V2DownloadFolders(support: '/nowhere');

  test('a look that hangs is given up, and nothing new is started until it '
      'ends', () async {
    final hanging = Completer<List<V2Arrival>>();
    var runs = 0;
    final arrivals = V2Arrivals(
      folders: () async => folders,
      limit: const Duration(milliseconds: 100),
      runInWorker: <R>(computation) async {
        runs++;
        return await hanging.future as R;
      },
    );
    expect(await arrivals.among(waiting, finished: const []), isEmpty);
    final clock = Stopwatch()..start();
    expect(await arrivals.among(waiting, finished: const []), isEmpty);
    expect(clock.elapsedMilliseconds, lessThan(90), reason: 'at once');
    expect(runs, 1);

    hanging.complete(const []);
    await pumpEventQueue();
    await arrivals.among(waiting, finished: const []);
    expect(runs, 2);
  });

  test(
    'an error in a look is no arrival, and the next one looks again',
    () async {
      var runs = 0;
      final arrivals = V2Arrivals(
        folders: () async => folders,
        runInWorker: <R>(computation) {
          runs++;
          throw StateError('made up');
        },
      );
      expect(await arrivals.among(waiting, finished: const []), isEmpty);
      expect(await arrivals.among(waiting, finished: const []), isEmpty);
      expect(runs, 2);
    },
  );
}
