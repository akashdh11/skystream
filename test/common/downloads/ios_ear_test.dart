// The ear for iOS's downloads at the start of the app (plan 5B, R3 and R21).
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/ios_ear.dart';

void main() {
  late Directory support;
  setUp(() async => support = await Directory.systemTemp.createTemp('ear_'));
  tearDown(() => support.delete(recursive: true));

  test('hears once its folders are kept out of backups', () async {
    final steps = <String>[];
    await IosEar(
      support: support,
      keepFromBackup: (folder) async {
        expect(Directory(folder).existsSync(), isTrue);
        steps.add(p.basename(folder));
      },
      hear: (at) => steps.add('hears below ${p.basename(at.path)}'),
    ).listen();
    expect(steps, [
      'backgroundDownloaderResumeData',
      'backgroundDownloaderPausedTasks',
      'hears below ${p.basename(support.path)}',
    ]);
  });

  test('hears also when iOS gives no answer to that', () async {
    final heard = Completer<void>();
    await IosEar(
      support: support,
      keepFromBackup: (_) => Completer<void>().future,
      hear: (_) => heard.complete(),
      marksWithin: const Duration(milliseconds: 20),
    ).listen();
    expect(heard.isCompleted, isTrue);
  });

  test('an error stops nothing', () async {
    await IosEar(
      support: support,
      keepFromBackup: (_) async {},
      hear: (_) => throw StateError('made up'),
    ).listen();
  });
}
