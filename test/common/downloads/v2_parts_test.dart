// Plan 5B, R19: the calls that touch v2's parts, over a Restart inside the app.
// What they do is in left_parts_test.dart (sky_downloads) and
// left_films_test.dart.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/v2_parts.dart';

void main() {
  late Directory root;
  late DownloadsAtWork atWork;
  late List<String> begun;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('v2_parts_');
    atWork = DownloadsAtWork();
    begun = [];
  });
  tearDown(() => root.delete(recursive: true));

  /// The parts as the root [name] sees them. Each of its calls [holds] first.
  V2Parts of(String name, {Future<void>? holds}) => V2Parts(
    folder: p.join(root.path, 'no_backup', 'v2_parts'),
    atWork: atWork,
    runInWorker: <R>(work) async {
      begun.add(name);
      await holds;
      return work();
    },
  );

  test('the next root of the app writes nothing before the last one has '
      'ended', () async {
    final gate = Completer<void>();
    final old = of('old', holds: gate.future);
    final last = old.give('v3-a');
    await pumpEventQueue();
    old.close();
    await expectLater(old.give('v3-b'), throwsStateError);

    final next = of('next').give('v3-c');
    await pumpEventQueue();
    expect(begun, ['old']);
    gate.complete();
    await [last, next].wait;
    expect(begun, containsAllInOrder(['old', 'next']));
    expect(await of('third').has('v3-a'), isTrue);
    expect(await of('third').has('v3-c'), isTrue);
  });

  test('one that has nothing under way holds nobody up', () async {
    final old = of('old');
    await old.give('v3-a');
    old.close();
    await atWork.othersAreGone.timeout(const Duration(seconds: 5));
  });
}
