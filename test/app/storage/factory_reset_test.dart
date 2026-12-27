/// What comes before the end of the app in a Factory Reset (plan 6F, Tasks 6F-9a
/// and 6F-9b): the unfinished downloads, the store of the sign-ins with every
/// answer it can give, the note, and Android's own way.
library;

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride, debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server_platform_interface.dart';
import 'package:sky_data/sky_data.dart'
    show ProfileNames, SecureKeys, SecureStore;
import 'package:skystream/app/diagnostics/exit_reason_reader.dart'
    show diagnosticsChannel;
import 'package:skystream/app/storage/factory_reset.dart';
import 'package:skystream/app/storage/reset_note.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// A store whose answers the test gives.
final class _Store implements SecureStore {
  /// What reading does, and what deleting a name does.
  Future<String?> Function() onRead = () async => null;
  Future<void> Function(String name) onDelete = (_) async {};

  final read_ = <String>[];
  final deleted = <String>[];

  @override
  Future<String?> read(String key) {
    read_.add(key);
    return onRead();
  }

  @override
  Future<void> write(String key, String value) => throw StateError('written');

  @override
  Future<void> delete(String key) {
    deleted.add(key);
    return onDelete(key);
  }
}

/// TorrServer, which counts how often it is ended.
final class _TorrServer extends FlutterTorrentServerPlatform {
  int ended = 0;

  @override
  Future<void> shutDown() async => ended++;
}

/// The end of the app, which the test sees and which never comes back.
final class _Ended implements Exception {}

Future<Never> _never() => Completer<Never>().future;

/// What the plugin says on Linux when the key ring is locked, and on a Mac.
final _locked = PlatformException(code: 'KeyringLocked');
final _lockedOnMac = PlatformException(
  code: 'Unexpected security result code',
  message: 'Code: -25308, Message: User interaction is not allowed.',
);
final _notOurs = PlatformException(
  code: 'Unexpected security result code',
  message: "Code: -34018, Message: A required entitlement isn't present.",
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late _Store store;
  late ResetNoteFile note;
  late List<Locale> ends;
  late Future<bool> Function() erase;
  late Future<void> Function() files;
  late List<String> settings;

  setUp(() {
    support = Directory.systemTemp.createTempSync('sky_factory_reset_');
    store = _Store();
    note = ResetNoteFile(support);
    ends = [];
    erase = () async => true;
    files = () async {};
    settings = [];
    final print = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() {
      debugPrint = print;
      talker.cleanHistory();
      if (support.existsSync()) support.deleteSync(recursive: true);
    });
  });

  test('TorrServer is ended for good unless told otherwise', () async {
    final before = FlutterTorrentServerPlatform.instance;
    addTearDown(() => FlutterTorrentServerPlatform.instance = before);
    final server = _TorrServer();
    FlutterTorrentServerPlatform.instance = server;
    await const FactoryResetParts().stopTorrents();
    expect(server.ended, 1);
  });

  for (final platform in TargetPlatform.values) {
    final has = switch (platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS => true,
      _ => false,
    };
    test("the player's films are ${has ? '' : 'not '}asked for on "
        '${platform.name} unless told otherwise', () async {
      const player = MethodChannel('dev.akash.skyplayer/disk_cache');
      final asked = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(player, (call) async {
              asked.add(call.method);
              return null;
            });
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(player, null);
      });
      await const FactoryResetParts().clearFilms();
      expect(asked, has ? ['clear'] : isEmpty);
    });
  }

  OwnReset own() => OwnReset(
    erase: () => erase(),
    store: store,
    note: note,
    files: () => files(),
    settings: () => settings,
    end: (locale) async {
      ends.add(locale);
      throw _Ended();
    },
    patience: const Duration(milliseconds: 50),
  );

  /// Runs the whole reset, and says what the note owes when the app ends.
  Future<Set<String>> owedAtTheEnd(
    OwnReset reset, {
    Set<ResetObstacle> passed = const {},
  }) async {
    await expectLater(
      reset.finish(const Locale('hi'), passed: passed),
      throwsA(isA<_Ended>()),
    );
    expect(ends, [const Locale('hi')]);
    final left = (await note.read())!;
    expect(left.isDone, isFalse);
    return left.owed;
  }

  test('finding out whether it can work changes nothing', () async {
    var erased = 0;
    erase = () async => ++erased > 0;
    for (final reset in [own(), SystemReset(erase: () => erase())]) {
      expect(await reset.prepare({}), isNull);
    }
    expect(erased, 0);
    expect(store.deleted, isEmpty);
    expect(support.listSync(), isEmpty);
  });

  test("a folder that takes no note, or isn't the app's own, is refused before "
      'anything goes', () async {
    files = () async => throw StateError("isn't the app's own");
    expect(await own().prepare({}), ResetObstacle.storage);
    expect(support.listSync(), isEmpty);
    files = () async {};
    support.deleteSync(recursive: true);
    File(support.path).writeAsStringSync('in the way');
    addTearDown(() => File(support.path).deleteSync());
    expect(await own().prepare({}), ResetObstacle.storage);
  });

  group('the unfinished downloads come first', () {
    for (final (what, answer) in <(String, Future<bool> Function())>[
      ('a no', () async => false),
      ('a failure', () async => throw StateError('no')),
    ]) {
      test('$what is asked about, and nothing else has happened', () async {
        erase = answer;
        final android = SystemReset(erase: () => erase());
        for (final reset in [own(), android]) {
          expect(
            await reset.finish(const Locale('en')),
            ResetObstacle.downloads,
          );
          expect(store.deleted, isEmpty);
          expect(support.listSync(), isEmpty);
        }
        const passed = {ResetObstacle.downloads};
        expect(await owedAtTheEnd(own(), passed: passed), SecureKeys.all);
        expect(
          await android.finish(const Locale('en'), passed: passed),
          ResetObstacle.system,
        );
      });
    }

    test('a silence counts as a no', () async {
      expect(
        await eraseDownloads(_never, limit: const Duration(milliseconds: 10)),
        isFalse,
      );
    });

    test('they are asked for once more at "Retry"', () async {
      var asked = 0;
      erase = () async => ++asked == 2;
      final reset = own();
      expect(await reset.finish(const Locale('en')), ResetObstacle.downloads);
      await owedAtTheEnd(reset);
    });
  });

  group('the store of the sign-ins', () {
    test('is asked for one name, and nothing is deleted yet', () async {
      expect(await own().prepare({}), isNull);
      expect(store.read_, hasLength(1));
      expect(store.deleted, isEmpty);
      expect(support.listSync(), isEmpty);
    });

    for (final (what, answer) in <(String, Future<String?> Function())>[
      ('locked on Linux', () async => throw _locked),
      ('locked on a Mac', () async => throw _lockedOnMac),
      ('silent', _never),
    ]) {
      test('$what: the person decides', () async {
        store.onRead = answer;
        final reset = own();
        expect(await reset.prepare({}), ResetObstacle.signIns);
        expect(support.listSync(), isEmpty);
        // Without them: not one more question to it, and all stay owed.
        expect(await reset.prepare({ResetObstacle.signIns}), isNull);
        expect(await owedAtTheEnd(reset), SecureKeys.all);
        expect(store.deleted, isEmpty);
      });
    }

    test('unlocked meanwhile, it is asked to delete', () async {
      store.onRead = () async => throw _locked;
      final reset = own();
      expect(await reset.prepare({}), ResetObstacle.signIns);
      store.onRead = () async => null;
      expect(await reset.prepare({}), isNull);
      await owedAtTheEnd(reset);
      expect(store.deleted.toSet(), SecureKeys.all);
    });

    test(
      'deletes every name, and still owes them all: one may be written while '
      'the app goes down',
      () async {
        final reset = own();
        await reset.prepare({});
        expect(await owedAtTheEnd(reset), SecureKeys.all);
        expect(store.deleted.toSet(), SecureKeys.all);
      },
    );

    test(
      'that holds nothing of ours, on a Mac whose build may not use it, owes '
      'nothing',
      () async {
        store
          ..onRead = (() async => throw _notOurs)
          ..onDelete = ((_) async => throw _notOurs);
        final reset = own();
        expect(await reset.prepare({}), isNull);
        expect(await owedAtTheEnd(reset), isEmpty);
      },
    );

    test('that refuses one name is asked for the others', () async {
      final refused = SecureKeys.all.elementAt(3);
      store.onDelete = (name) async {
        if (name == refused) throw PlatformException(code: 'Libsecret error');
      };
      final reset = own();
      await reset.prepare({});
      expect(await owedAtTheEnd(reset), SecureKeys.all);
      expect(store.deleted.toSet(), SecureKeys.all);
    });

    test(
      "is asked for another profile's too, also when only a deletion is left "
      'of it',
      () async {
        final name = ProfileNames.own('1' * 32, SecureKeys.traktAccessToken);
        settings = [name];
        final reset = own();
        await reset.prepare({});
        expect(await owedAtTheEnd(reset), contains(name));
        expect(store.deleted, contains(name));
      },
    );

    test('that falls silent is asked no more', () async {
      final last = SecureKeys.all.elementAt(2);
      store.onDelete = (name) => name == last ? _never() : Future.value();
      final reset = own();
      await reset.prepare({});
      expect(await owedAtTheEnd(reset), SecureKeys.all);
      expect(store.deleted, SecureKeys.all.take(3));
    });
  });

  group('the note', () {
    test('owes everything before the first name is deleted', () async {
      final owed = <Set<String>?>[];
      store.onDelete = (_) async => owed.add((await note.read())?.owed);
      final reset = own();
      await reset.prepare({});
      await owedAtTheEnd(reset);
      expect(owed, everyElement(SecureKeys.all));
    });

    test("that can't be written keeps everything", () async {
      final reset = own();
      await reset.prepare({});
      support.deleteSync(recursive: true);
      File(support.path).writeAsStringSync('in the way');
      addTearDown(() => File(support.path).deleteSync());
      expect(await reset.finish(const Locale('en')), ResetObstacle.storage);
      expect(store.deleted, isEmpty);
      expect(ends, isEmpty);
    });

    test("that can't be written again owes them all", () async {
      store.onDelete = (_) async {
        Process.runSync('chmod', ['555', support.path]);
      };
      final reset = own();
      await reset.prepare({});
      expect(await owedAtTheEnd(reset), SecureKeys.all);
      Process.runSync('chmod', ['755', support.path]);
    }, skip: Platform.isWindows ? 'it locks the folder by chmod' : null);
  });

  group('on Android', () {
    void answer(Future<Object?> Function(MethodCall call) handler) {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(diagnosticsChannel, handler);
      addTearDown(
        () => messenger.setMockMethodCallHandler(diagnosticsChannel, null),
      );
    }

    SystemReset reset() => SystemReset(
      erase: () => erase(),
      patience: const Duration(milliseconds: 20),
    );

    test('the system is asked, once the downloads are gone', () async {
      final calls = <String>[];
      erase = () async {
        calls.add('downloads');
        return true;
      };
      answer((call) async {
        calls.add(call.method);
        return true;
      });
      final it = reset();
      expect(await it.prepare({}), isNull);
      expect(calls, isEmpty);
      // The system ends the app. One that is still there has been refused.
      expect(await it.finish(const Locale('en')), ResetObstacle.system);
      expect(calls, ['downloads', 'clearAppData']);
    });

    for (final (what, handler)
        in <(String, Future<Object?> Function(MethodCall))>[
          ('a no', (_) async => false),
          ('a failure', (_) async => throw PlatformException(code: 'x')),
          ('a silence', (_) => _never()),
        ]) {
      test('$what is said', () async {
        answer(handler);
        expect(await reset().finish(const Locale('en')), ResetObstacle.system);
      });
    }

    test('the engine that downloads without the app has its time to end', () {
      answer((_) async => true);
      fakeAsync((async) {
        erase = () => Future.delayed(const Duration(seconds: 30), () => true);
        ResetObstacle? obstacle;
        unawaited(
          reset().finish(const Locale('en')).then((it) => obstacle = it),
        );
        async.elapse(const Duration(seconds: 29));
        expect(obstacle, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(obstacle, ResetObstacle.system);

        // But not for good.
        erase = _never;
        obstacle = null;
        unawaited(
          reset().finish(const Locale('en')).then((it) => obstacle = it),
        );
        async.elapse(const Duration(minutes: 1));
        expect(obstacle, ResetObstacle.downloads);
      });
    });

    test("the system's page that doesn't open is no crash", () async {
      await reset().openAppSettings();
    });
  });
}
