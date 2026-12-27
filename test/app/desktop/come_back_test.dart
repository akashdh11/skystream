// What an app that starts itself again leaves for the new one (NP-07-52). Real
// files in a folder of each test's own, and a made-up clock.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show WindowFrame;
import 'package:skystream/app/desktop/come_back.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

void main() {
  late Directory support;
  late File file;
  setUp(() {
    support = Directory.systemTemp.createTempSync('come_back_');
    file = File(p.join(support.path, kComeBackFile));
    talker.history.clear();
  });
  tearDown(() => support.deleteSync(recursive: true));

  final all = ComeBack(
    page: Uri.parse('/library'),
    profile: 'second',
    window: (
      stand: (
        frame: const WindowFrame(x: -1900, y: 20, width: 1300, height: 800),
        maximized: true,
        fullscreen: false,
      ),
      isMinimized: false,
    ),
  );

  void expectNothing(ComeBack? left) {
    expect(left, isNotNull);
    expect(left!.page, isNull);
    expect(left.profile, isNull);
    expect(left.window, isNull);
  }

  test('is taken as it was left, once', () async {
    await all.leaveIn(support);
    final taken = await ComeBack.takeFrom(support, isWanted: true);
    expect(taken!.page, all.page);
    expect(taken.profile, all.profile);
    expect(taken.window, all.window);
    expect(support.listSync(), isEmpty, reason: 'it is gone with the reading');

    expectNothing(await ComeBack.takeFrom(support, isWanted: true));
  });

  test('says no more than what was known', () async {
    await const ComeBack().leaveIn(support);
    expect((jsonDecode(file.readAsStringSync()) as Map).keys, ['at']);
    expectNothing(await ComeBack.takeFrom(support, isWanted: true));

    const without = (
      stand: (frame: null, maximized: false, fullscreen: true),
      isMinimized: true,
    );
    await const ComeBack(window: without).leaveIn(support);
    final taken = await ComeBack.takeFrom(support, isWanted: true);
    expect(taken!.window, without);
  });

  test('is nothing to an app that somebody has started', () async {
    await all.leaveIn(support);
    expect(await ComeBack.takeFrom(support, isWanted: false), isNull);
    expect(file.existsSync(), isFalse, reason: 'nor to any later one');
  });

  test('is nothing once it is older than a start takes', () async {
    final then = DateTime.utc(2026, 3, 4, 5, 6, 7);
    Future<ComeBack?> takenAfter(Duration time) async {
      await withClock(Clock.fixed(then), () => all.leaveIn(support));
      return withClock(
        Clock.fixed(then.add(time)),
        () => ComeBack.takeFrom(support, isWanted: true),
      );
    }

    expect((await takenAfter(kComeBackLimit))!.profile, all.profile);
    expectNothing(
      await takenAfter(kComeBackLimit + const Duration(seconds: 1)),
    );
    // As after the clock was set back.
    expectNothing(await takenAfter(const Duration(hours: -1)));
    expect(file.existsSync(), isFalse);
  });

  test(
    'is nothing where it cannot be read, and stands in nobody\'s way',
    () async {
      final now = clock.now().toUtc().toIso8601String();
      for (final broken in [
        '',
        '{"at":',
        '[]',
        '{}',
        jsonEncode({'at': 5}),
        jsonEncode({
          'at': now,
          // Only a place in the app is one, and never a whole address.
          'page': 'https://example.com/',
          'profile': 5,
          'window': {'maximized': 'yes'},
        }),
      ]) {
        file.writeAsStringSync(broken);
        expectNothing(await ComeBack.takeFrom(support, isWanted: true));
        expect(file.existsSync(), isFalse, reason: broken);
      }
      file.writeAsStringSync(
        jsonEncode({
          'at': now,
          'window': {
            'frame': [1, 2, 0, 4],
            'maximized': false,
            'fullscreen': false,
            'minimized': false,
          },
        }),
      );
      final taken = await ComeBack.takeFrom(support, isWanted: true);
      expect(taken!.window!.stand.frame, isNull);
    },
  );

  test('that cannot be taken is a line in the log without a word of it', () async {
    // A folder in its place can neither be read nor deleted as a file.
    Directory(file.path).createSync();
    File(p.join(file.path, 'secret')).createSync();
    expectNothing(await ComeBack.takeFrom(support, isWanted: true));

    // `exists` says no of a folder, so this one is a link to nowhere readable.
    Directory(file.path).deleteSync(recursive: true);
    file.writeAsBytesSync([0xff, 0xfe, 0xfd]);
    expectNothing(await ComeBack.takeFrom(support, isWanted: true));
    expect(
      talker.history.single.message,
      isNot(contains(support.path)),
      reason: 'the path names the person',
    );
  });
}
