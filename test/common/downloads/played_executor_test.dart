// Plan 5B (Task 5B-8): the downloader that tests play by hand keeps the same
// contract as the real ones. Else a test of the manager proves something about a
// downloader that there isn't.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_downloads/testing.dart';

import 'support/played_stage.dart';

void main() {
  late PlayedStage stage;
  setUp(() async => stage = await PlayedStage.open());
  tearDown(() => stage.close());

  // It has no queue, and its ticks are what a test says.
  for (final each in executorCases) {
    if (each.isOfTheQueue || each.name.startsWith('ticks')) continue;
    test(each.name, () => each.run(stage));
  }
}
