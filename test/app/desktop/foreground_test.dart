// The right to the foreground, handed from a second launch to the app that
// already runs (plan 6F, R19). What Windows and Linux do with it is the
// runners' own code, which no test here can run: the desktop rounds do.
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/foreground.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:yaml/yaml.dart' show loadYaml;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <String>[];

  void answer(Future<Object?> Function() result) =>
      messenger.setMockMethodCallHandler(foregroundChannel, (call) {
        calls.add('${call.method}(${call.arguments ?? ''})');
        return result();
      });

  setUp(() {
    calls.clear();
    talker.history.clear();
  });
  tearDown(() => messenger.setMockMethodCallHandler(foregroundChannel, null));

  test('is passed on by the runner on Windows, and nowhere else', () async {
    answer(() async => true);
    await passForegroundOn(onWindows: false);
    expect(calls, isEmpty);
    await passForegroundOn(onWindows: true);
    expect(calls, ['passOn()']);
  });

  test('that cannot be passed on is a line in the log, not an error', () async {
    // Without a runner that answers, and with one that fails.
    await passForegroundOn(onWindows: true);
    answer(() => throw PlatformException(code: 'failed'));
    await passForegroundOn(onWindows: true);
    expect(talker.history, hasLength(2));
  });

  test(
    'a window is presented with its token, and says when it was not',
    () async {
      answer(() async => null);
      expect(await presentWithToken('token-1'), isTrue);
      expect(calls, ['present(token-1)']);
      messenger.setMockMethodCallHandler(foregroundChannel, null);
      expect(await presentWithToken('token-1'), isFalse);
      expect(
        talker.history.single.message,
        isNot(contains('token-1')),
        reason: 'the token stays out of the log',
      );
    },
  );

  test('the player\'s window gets the app\'s icon by its number', () async {
    answer(() async => null);
    await giveAppIconTo(42);
    expect(calls, ['icon(42)']);
    expect(talker.history, isEmpty);

    answer(() => throw PlatformException(code: 'failed'));
    await giveAppIconTo(42);
    expect(talker.history, hasLength(1));
  });

  test('each runner answers its call by the name the app uses', () {
    for (final (runner, method) in [
      ('windows/runner/flutter_window.cpp', '"passOn"'),
      ('linux/runner/my_application.cc', '"present"'),
      ('linux/runner/my_application.cc', '"icon"'),
    ]) {
      final source = File(runner).readAsStringSync();
      expect(source, contains('"${foregroundChannel.name}"'), reason: runner);
      expect(source, contains(method), reason: runner);
    }
  });

  test('the desktop entries ask for a token at every start', () {
    // GLib gives a started app XDG_ACTIVATION_TOKEN only for this line.
    final entries = Directory('linux/packaging/appimage')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.desktop'));
    expect(entries, hasLength(2));
    for (final entry in entries) {
      expect(
        entry.readAsLinesSync(),
        contains('StartupNotify=true'),
        reason: entry.path,
      );
    }
    // fastforge writes the .deb's, and leaves the line out unless it is told.
    final deb = loadYaml(
      File('linux/packaging/deb/make_config.yaml').readAsStringSync(),
    );
    expect((deb as Map)['startup_notify'], isTrue);
  });
}
