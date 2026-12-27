import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/app/diagnostics/error_capture.dart';

import '../../support/stack_without_names.dart';

class _MemoryStore implements CrashStore {
  final records = <CrashRecord>[];
  @override
  Future<void> record(CrashRecord r) async => records.add(r);
  @override
  Future<List<CrashRecord>> recent({int limit = 20}) async =>
      records.reversed.take(limit).toList();
  @override
  Future<bool> clear() async => true;
}

class _Hostile {
  @override
  String toString() => throw StateError('toString failed');
}

/// Details that cannot be read: a report of them cannot be built at all. A
/// hostile `toString` no longer does that ([_Hostile]): the text falls back
/// to the type.
class _HostileDetails extends FlutterErrorDetails {
  _HostileDetails() : super(exception: 'unreadable');

  @override
  bool get silent => throw StateError('details failed');
}

/// A context that counts how often it is described.
class _CountingContext extends ErrorDescription {
  _CountingContext() : super('while counting');

  int described = 0;

  @override
  String toDescription({TextTreeConfiguration? parentConfiguration}) {
    described++;
    return super.toDescription(parentConfiguration: parentConfiguration);
  }
}

/// A context whose description throws, as a widget's `toString` can.
class _UndescribableContext extends ErrorDescription {
  _UndescribableContext() : super('never shown');

  @override
  String toDescription({TextTreeConfiguration? parentConfiguration}) =>
      throw StateError('toDescription failed');
}

/// A store whose future fails. A real one never does.
class _FailingStore extends _MemoryStore {
  @override
  Future<void> record(CrashRecord r) {
    records.add(r);
    return Future<void>.error(StateError('disk full'));
  }
}

/// A store that throws at once. A real one never does.
class _ThrowingStore extends _MemoryStore {
  @override
  Future<void> record(CrashRecord r) => throw StateError('no disk');
}

/// The entry of an isolate that installs the capture and takes it down again.
void _installThenReset(Object? _) {
  installErrorCapture(ring: LogRing(), store: _MemoryStore());
  debugResetErrorCapture();
}

void main() {
  late LogRing ring;
  late _MemoryStore store;
  late VoidCallback restore;
  late List<String> printed;
  setUp(() {
    ring = LogRing();
    store = _MemoryStore();
    // What the hooks print outside a release build, which every test is: kept
    // here for the tests that read it, and out of the test run's output.
    printed = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) =>
        printed.add(message ?? '');
    addTearDown(() => debugPrint = originalDebugPrint);
    final onError = FlutterError.onError;
    final platformOnError = PlatformDispatcher.instance.onError;
    FlutterError.onError = (_) {}; // the handler capture chains to in debug
    restore = () {
      FlutterError.onError = onError;
      PlatformDispatcher.instance.onError = platformOnError;
      debugResetErrorCapture();
    };
    debugResetErrorCapture();
  });
  FlutterErrorDetails details(String text) => FlutterErrorDetails(
    exception: StateError(text),
    stack: StackTrace.fromString('#0 build (a.dart:1)'),
    library: 'widgets library',
  );
  test('a framework error is logged and stored as a flutter crash, without its secrets', () {
    installErrorCapture(ring: ring, store: store);
    FlutterError.onError!(
      details('boom-in-build GET /3/movie/1?api_key=supersecret123'),
    );
    restore();
    final record = store.records.single;
    expect(
      [record.kind, record.context],
      [CrashKind.flutter, contains('widgets library')],
    );
    expect(
      record.message,
      allOf(contains('boom-in-build'), isNot(contains('supersecret123'))),
    );
    expect(ring.snapshot().last.level, LogLevel.error);
  });
  test(
    'an uncaught async error and an isolate error are stored under their kinds',
    () {
      installErrorCapture(ring: ring, store: store);
      final handled = PlatformDispatcher.instance.onError!(
        StateError('async-boom'),
        StackTrace.current,
      );
      handleIsolateErrorMessage(<Object?>[
        'Bad state: worker',
        '#0 run (w.dart:3)',
      ]);
      restore();
      expect(handled, isTrue);
      expect(store.records.map((x) => x.kind), [
        CrashKind.platform,
        CrashKind.isolate,
      ]);
      expect(store.records.last.stack, contains('w.dart:3'));
    },
  );
  test('an error repeated every frame is stored once per 10 s', () {
    fakeAsync((async) {
      installErrorCapture(ring: ring, store: store);
      for (var i = 0; i < 600; i++) {
        FlutterError.onError!(details('same'));
        async.elapse(const Duration(milliseconds: 16));
      }
      expect(store.records, hasLength(1));
      async.elapse(const Duration(seconds: 1));
      FlutterError.onError!(details('same'));
      restore();
      expect(store.records, hasLength(2));
      expect(
        ring.snapshot().where(
          (x) => x.message.startsWith('Repeated 599 times'),
        ),
        hasLength(1),
      );
    });
  });
  test('no more than 20 records are stored in one run; the ring still gets every error', () {
    installErrorCapture(ring: ring, store: store);
    for (var i = 0; i < 25; i++) {
      FlutterError.onError!(
        details('distinct ${String.fromCharCode(0x61 + i)}'),
      );
    }
    restore();
    expect(store.records, hasLength(20));
    expect(
      ring.snapshot().where((x) => x.level == LogLevel.error),
      hasLength(25),
    );
  });
  test('installing twice records each error once', () {
    installErrorCapture(ring: ring, store: store);
    installErrorCapture(ring: ring, store: store);
    PlatformDispatcher.instance.onError!(
      StateError('once-only'),
      StackTrace.current,
    );
    restore();
    expect(store.records, hasLength(1));
  });
  test('a silent error is logged as a warning and never stored', () {
    installErrorCapture(ring: ring, store: store);
    FlutterError.onError!(
      FlutterErrorDetails(exception: StateError('poster failed'), silent: true),
    );
    restore();
    expect(store.records, isEmpty);
    expect(ring.snapshot().last.level, LogLevel.warning);
  });
  test(
    'errors that differ only in their numbers share one throttle window',
    () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store);
        for (var i = 0; i < 600; i++) {
          FlutterError.onError!(details('RangeError: index $i out of range'));
          async.elapse(const Duration(milliseconds: 16));
        }
        restore();
        expect(store.records, hasLength(1));
      });
    },
  );
  test('reaching the record limit leaves one note in the ring', () {
    installErrorCapture(ring: ring, store: store);
    for (var i = 0; i < 25; i++) {
      FlutterError.onError!(
        details('distinct ${String.fromCharCode(0x61 + i)}'),
      );
    }
    restore();
    expect(
      ring.snapshot().where(
        (x) => x.message.startsWith('Crash records: the limit of 20'),
      ),
      hasLength(1),
    );
  });
  test('a counted repeat is not redacted again', () {
    installErrorCapture(ring: ring, store: store);
    final long = 'GlobalKey ${'x' * 3000}';
    FlutterError.onError!(details(long));
    debugRedactionPasses = 0;
    for (var i = 0; i < 599; i++) {
      FlutterError.onError!(details(long));
    }
    restore();
    expect(debugRedactionPasses, 0);
  });
  test('more than 50 errors repeating at once cannot switch the throttle off', () {
    String item(int s) =>
        'broken item ${String.fromCharCode(0x41 + s ~/ 26)}${String.fromCharCode(0x61 + s % 26)}';
    fakeAsync((async) {
      installErrorCapture(ring: ring, store: store);
      for (var frame = 0; frame < 600; frame++) {
        for (var s = 0; s < 51; s++) {
          FlutterError.onError!(details(item(s)));
        }
        async.elapse(const Duration(milliseconds: 16));
      }
      final admitted = ring
          .snapshot()
          .where((x) => x.level == LogLevel.error)
          .length;
      async.elapse(const Duration(seconds: 1));
      FlutterError.onError!(details(item(50)));
      restore();
      expect(admitted, 50);
      expect(
        ring.snapshot().where((x) => x.message.startsWith('Throttled ')),
        hasLength(1),
      );
    });
  });
  test('a burst of silent errors never holds a real error out of the store', () {
    installErrorCapture(ring: ring, store: store);
    for (var s = 0; s < 60; s++) {
      final name =
          '${String.fromCharCode(0x41 + s ~/ 26)}${String.fromCharCode(0x61 + s % 26)}';
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('poster $name failed'),
          silent: true,
        ),
      );
    }
    FlutterError.onError!(details('real failure'));
    restore();
    expect(store.records.single.message, contains('real failure'));
  });
  test('a report that cannot be built never escapes the hook', () {
    installErrorCapture(ring: ring, store: store);
    Object? escaped;
    try {
      FlutterError.onError!(_HostileDetails());
    } catch (error) {
      escaped = error;
    }
    restore();
    expect(escaped, isNull);
    expect(ring.snapshot().last.message, startsWith('Error report failed'));
  });

  // The phase fix wave: an error's text is read through a guard, so an error
  // whose toString throws is still kept, named by its type.
  test('an error whose toString throws still leaves a crash record, named by '
      'its type, whichever hook reports it', () {
    installErrorCapture(ring: ring, store: store);
    FlutterError.onError!(
      FlutterErrorDetails(
        exception: _Hostile(),
        stack: StackTrace.fromString('#0 build (a.dart:1)'),
      ),
    );
    PlatformDispatcher.instance.onError!(
      _Hostile(),
      StackTrace.fromString('#0 later (b.dart:2)'),
    );
    handleIsolateErrorMessage([_Hostile(), _Hostile()]);
    restore();
    expect(store.records.map((r) => (r.kind, r.message, r.stack)), [
      (
        CrashKind.flutter,
        '_Hostile (its toString threw)',
        '#0 build (a.dart:1)',
      ),
      (
        CrashKind.platform,
        '_Hostile (its toString threw)',
        '#0 later (b.dart:2)',
      ),
      (
        CrashKind.isolate,
        '_Hostile (its toString threw)',
        '_Hostile (its toString threw)',
      ),
    ]);
    expect(
      ring.snapshot().where((e) => e.message.startsWith('Error report failed')),
      isEmpty,
    );
  });

  // Behaviour the twelve tests above leave open.

  /// A framework error with the text, and optionally a stack, as a string.
  void flutterError(Object exception, {String? stack}) => FlutterError.onError!(
    FlutterErrorDetails(
      exception: exception,
      stack: stack == null ? null : StackTrace.fromString(stack),
    ),
  );

  /// The same, with the framework's mark for an error that is no crash.
  void silentError(Object exception, {String? stack}) => FlutterError.onError!(
    FlutterErrorDetails(
      exception: exception,
      stack: stack == null ? null : StackTrace.fromString(stack),
      silent: true,
    ),
  );

  /// A text of letters for each [i] below 156, so that no two of them are the
  /// same once the numbers are taken out of a signature.
  String word(int i) =>
      '${String.fromCharCode(0x61 + i ~/ 26)}${String.fromCharCode(0x61 + i % 26)}';

  /// Whether [entry] is the note that the record limit is reached.
  bool isLimitNote(LogEntry entry) =>
      entry.message.startsWith('Crash records: the limit of ');

  /// Whether [entry] is the note that reports were counted for want of room.
  bool isThrottledNote(LogEntry entry) =>
      entry.message.startsWith('Throttled ');

  /// A moment that stands still, so no signature leaves its window.
  final frozen = Clock.fixed(DateTime.utc(2026, 10, 22, 8, 30));

  group('what a report holds', () {
    test('an error entry in the ring and a record in the store, both stamped '
        'by the clock', () {
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        FlutterError.onError!(
          FlutterErrorDetails(
            exception: StateError('shape-me'),
            stack: StackTrace.fromString('#0 build (a.dart:1)'),
            library: 'widgets library',
            context: ErrorDescription('while building Foo'),
          ),
        );
        restore();
      });
      final entry = ring.snapshot().single;
      expect(
        [entry.time, entry.level, entry.message, entry.error, entry.stack],
        [
          frozen.now(),
          LogLevel.error,
          '[flutter] Bad state: shape-me',
          null,
          '#0 build (a.dart:1)',
        ],
      );
      final record = store.records.single;
      expect(
        [
          record.time,
          record.kind,
          record.message,
          record.stack,
          record.context,
        ],
        [
          frozen.now(),
          CrashKind.flutter,
          'Bad state: shape-me',
          '#0 build (a.dart:1)',
          'Error in widgets library: while building Foo',
        ],
      );
    });

    test('a framework error names its library, and the other kinds have no '
        'context', () {
      installErrorCapture(ring: ring, store: store);
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('a'),
          library: 'rendering library',
        ),
      );
      // The library the framework gives when a report names none.
      FlutterError.onError!(FlutterErrorDetails(exception: StateError('b')));
      // A library that is null, which the framework's own default is not.
      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('c'), library: null),
      );
      PlatformDispatcher.instance.onError!(StateError('d'), StackTrace.current);
      handleIsolateErrorMessage(<Object?>['e', null]);
      restore();
      expect(store.records.map((x) => x.context), [
        'Error in rendering library',
        'Error in Flutter framework',
        'Error in Flutter',
        null,
        null,
      ]);
      expect(store.records.map((x) => x.stack == null), [
        true,
        true,
        true,
        false,
        true,
      ]);
    });

    test('a context is redacted before it is stored', () {
      // A build error's context prints the widget, key and all, and a row keyed
      // by an address can carry a credential.
      installErrorCapture(ring: ring, store: store);
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('x'),
          library: 'widgets library',
          context: ErrorDescription(
            "building SourceRow-[<'/3/movie/1?api_key=supersecret123'>]",
          ),
        ),
      );
      restore();
      expect(
        store.records.single.context,
        'Error in widgets library: '
        "building SourceRow-[<'/3/movie/1?api_key=<redacted>'>]",
      );
    });

    test('a context that cannot be described is left out, and the record is '
        'still stored', () {
      installErrorCapture(ring: ring, store: store);
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('x'),
          library: 'widgets library',
          context: _UndescribableContext(),
        ),
      );
      restore();
      final record = store.records.single;
      expect([record.message, record.context], ['Bad state: x', null]);
      expect(ring.snapshot().map((x) => x.message), ['[flutter] Bad state: x']);
    });

    test('a message is cut at 4,000 characters and a stack at 8,000, each cut '
        'ending in a mark', () {
      installErrorCapture(ring: ring, store: store);
      flutterError('a' * 4000, stack: 'x' * 8000); // fits to the character
      flutterError('b' * 4001, stack: 'y' * 8001); // one over
      restore();
      expect(store.records.map((x) => x.message), [
        'a' * 4000,
        '${'b' * 4000}... [truncated]',
      ]);
      expect(store.records.map((x) => x.stack), [
        'x' * 8000,
        '${'y' * 8000}... [truncated]',
      ]);
    });

    test('a message is redacted after the cut, whichever hook reports it', () {
      installErrorCapture(ring: ring, store: store);
      flutterError('${'a' * 3000} api_key=supersecret123 ${'b' * 2000}');
      PlatformDispatcher.instance.onError!(
        StateError('GET /x?token=hunter2hunter2'),
        StackTrace.current,
      );
      handleIsolateErrorMessage(<Object?>[
        'Authorization: Bearer abcdefghij0123456789',
        null,
      ]);
      restore();
      final texts = [
        for (final record in store.records) record.message,
        for (final entry in ring.snapshot()) entry.message,
      ];
      expect(texts, hasLength(6));
      for (final text in texts) {
        expect(
          text,
          isNot(
            anyOf(
              contains('supersecret'),
              contains('hunter2'),
              contains('abcdefghij0123'),
            ),
          ),
        );
      }
      expect(store.records.first.message, endsWith('... [truncated]'));
    });

    test('a message is cut before it is redacted, so a secret longer than the '
        'cut is gone and the cut still shows', () {
      installErrorCapture(ring: ring, store: store);
      flutterError('${'a' * 3980} api_key=${'S' * 5000}');
      restore();
      expect(
        store.records.single.message,
        '${'a' * 3980} api_key=<redacted> [truncated]',
      );
    });

    test('an isolate message that is not an error and a stack is reported by '
        'its text, with no stack', () {
      installErrorCapture(ring: ring, store: store);
      handleIsolateErrorMessage(<Object?>['no stack', null]);
      handleIsolateErrorMessage('plain text');
      handleIsolateErrorMessage(42);
      handleIsolateErrorMessage(<Object?>[1, 2, 3]);
      handleIsolateErrorMessage(null);
      restore();
      expect(store.records.map((x) => [x.kind, x.message, x.stack]), [
        [CrashKind.isolate, 'no stack', null],
        [CrashKind.isolate, 'plain text', null],
        [CrashKind.isolate, '42', null],
        [CrashKind.isolate, '[1, 2, 3]', null],
        [CrashKind.isolate, 'null', null],
      ]);
    });
  });

  group('the throttle', () {
    test('tells reports apart by the first 200 characters of the message and '
        'the first line of the stack', () {
      final kept = 'k' * 199; // the letter below is the 200th character
      final beyond = 'b' * 200; // the letter below is the 201st
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        flutterError('${kept}A', stack: '#0 a\n#1 b'); // stored
        flutterError('${kept}B', stack: '#0 a\n#1 b'); // the 200th differs
        flutterError('${beyond}A', stack: '#0 a\n#1 b'); // stored
        flutterError('${beyond}B', stack: '#0 a\n#1 b'); // the 201st: counted
        flutterError('${beyond}C', stack: '#0 a\n#1 c'); // line 2: counted
        flutterError('${beyond}D', stack: '#0 z\n#1 b'); // line 1 differs
        flutterError('${beyond}E'); // no stack
        restore();
      });
      expect(store.records.map((x) => x.message), [
        '${kept}A',
        '${kept}B',
        '${beyond}A',
        '${beyond}D',
        '${beyond}E',
      ]);
    });

    test('tells the stacks of a release apart, which all begin alike', () {
      final here = stackWithoutNames([0xa4c1d8, 0xb00010]);
      final there = stackWithoutNames([0xa4c1dc, 0xb00010]);
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        flutterError('same', stack: here);
        flutterError('same', stack: there); // another place
        flutterError('same', stack: here); // counted
        restore();
      });
      expect(store.records.map((x) => x.stack), [here, there]);
    });

    test('takes the first line of a stack that names no place', () {
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        flutterError('same', stack: 'a.b.E: one\n\tat a.b.C.d(C.kt:12)');
        flutterError('same', stack: 'a.b.E: two\n\tat a.b.C.d(C.kt:12)');
        flutterError('same', stack: 'a.b.E: one\n\tat a.b.C.d(C.kt:13)');
        restore();
      });
      expect(store.records, hasLength(2));
    });

    test('keeps a signature apart for each kind', () {
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        for (var i = 0; i < 2; i++) {
          FlutterError.onError!(
            FlutterErrorDetails(
              exception: StateError('same'),
              stack: StackTrace.fromString('#0 a'),
            ),
          );
          PlatformDispatcher.instance.onError!(
            StateError('same'),
            StackTrace.fromString('#0 a'),
          );
          handleIsolateErrorMessage(<Object?>['Bad state: same', '#0 a']);
        }
        restore();
      });
      expect(store.records.map((x) => x.kind), [
        CrashKind.flutter,
        CrashKind.platform,
        CrashKind.isolate,
      ]);
    });

    test('lets a signature through again once the window is over, and not a '
        'moment before', () {
      fakeAsync((async) {
        installErrorCapture(
          ring: ring,
          store: store,
          repeatWindow: const Duration(seconds: 2),
        );
        flutterError('same'); // stored at 0
        async.elapse(const Duration(milliseconds: 1999));
        flutterError('same'); // 1,999 ms: counted
        async.elapse(const Duration(milliseconds: 1));
        flutterError('same'); // 2,000 ms: the window is over
        restore();
        expect(store.records, hasLength(2));
      });
    });

    test('says how many it counted in a warning before the next stored '
        'report, and only when it counted any', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store);
        final long = 'q' * 300;
        void times(int n) {
          for (var i = 0; i < n; i++) {
            async.elapse(const Duration(seconds: 1));
            flutterError(long);
          }
        }

        flutterError(long); // stored
        times(3); // counted
        async.elapse(const Duration(seconds: 10));
        flutterError(long); // stored, after a warning of 3
        async.elapse(const Duration(seconds: 11));
        flutterError(long); // stored, with nothing counted in between
        times(2); // counted
        async.elapse(const Duration(seconds: 10));
        flutterError(long); // stored, after a warning of 2 and not of 5
        restore();
        final quoted = long.substring(0, 120);
        final entries = ring.snapshot();
        expect(entries.map((x) => x.level), [
          LogLevel.error,
          LogLevel.warning,
          LogLevel.error,
          LogLevel.error,
          LogLevel.warning,
          LogLevel.error,
        ]);
        expect(
          entries
              .where((x) => x.level == LogLevel.warning)
              .map((x) => x.message),
          ['Repeated 3 times: $quoted', 'Repeated 2 times: $quoted'],
        );
        expect(store.records, hasLength(4));
      });
    });

    test('with 50 signatures inside their windows, a new one is only counted '
        'and none of the 50 is forgotten', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1000);
        for (var i = 0; i < 50; i++) {
          flutterError(word(i));
        }
        flutterError(word(50)); // the 51st: only counted
        flutterError(word(0)); // still remembered: only counted
        flutterError(word(49));
        restore();
        expect(store.records, hasLength(50));
        expect(ring.length, 50);
      });
    });

    test('forgets the signature stored longest ago once its window is over, '
        'and not a moment before', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1000);
        for (var i = 0; i < 50; i++) {
          flutterError(word(i));
        }
        async.elapse(const Duration(milliseconds: 9999));
        flutterError(word(50)); // the oldest is still inside its window
        final inside = store.records.length;
        async.elapse(const Duration(milliseconds: 1));
        flutterError(word(50)); // its window is over: room for the new one
        flutterError(word(0)); // forgotten to make room, so stored again
        restore();
        expect(inside, 50);
        expect(store.records.map((x) => x.message).skip(50), [
          word(50),
          word(0),
        ]);
      });
    });

    test('says how many reports of other errors it counted, once, before the '
        'next report it lets through, and counts again from 0', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1000);
        for (var i = 0; i < 50; i++) {
          flutterError(word(i));
        }
        for (var i = 50; i < 53; i++) {
          flutterError(word(i)); // no room: counted
        }
        final before = ring.snapshot().where(isThrottledNote).length;
        async.elapse(const Duration(seconds: 11));
        flutterError(word(60)); // lets through: the note first
        for (var i = 1; i < 50; i++) {
          flutterError(word(i)); // stored again, so inside their windows
        }
        for (var i = 70; i < 72; i++) {
          flutterError(word(i)); // no room: counted
        }
        async.elapse(const Duration(seconds: 11));
        flutterError(word(72)); // lets through: the second note
        restore();
        final messages = ring.snapshot().map((x) => x.message).toList();
        const note = ' reports of other errors while 50 were repeating';
        expect(before, 0);
        expect(ring.snapshot().where(isThrottledNote).map((x) => x.message), [
          'Throttled 3$note',
          'Throttled 2$note',
        ]);
        // The note comes right before the entry of the report it precedes.
        expect(
          messages[messages.indexOf('Throttled 3$note') + 1],
          '[flutter] ${word(60)}',
        );
        expect(
          ring
              .snapshot()
              .where(isThrottledNote)
              .every((x) => x.level == LogLevel.warning),
          isTrue,
        );
      });
    });

    test('puts the note of counted reports first, then the warning of '
        'repeats, then the entry', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1000);
        for (var i = 0; i < 50; i++) {
          flutterError(word(i));
        }
        async.elapse(const Duration(seconds: 1));
        flutterError(word(0)); // a repeat: counted, and not for want of room
        flutterError(word(50)); // no room: counted
        flutterError(word(51));
        async.elapse(const Duration(seconds: 10));
        flutterError(word(0)); // let through
        restore();
        expect(ring.snapshot().skip(50).map((x) => x.message), [
          'Throttled 2 reports of other errors while 50 were repeating',
          'Repeated 1 times: ${word(0)}',
          '[flutter] ${word(0)}',
        ]);
      });
    });

    test('a clock that is set back does not keep a full map shut', () {
      var now = DateTime.utc(2026, 10, 22, 12);
      withClock(Clock(() => now), () {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1000);
        for (var i = 0; i < 50; i++) {
          flutterError(word(i));
        }
        now = DateTime.utc(2026, 10, 22, 11); // an hour back
        flutterError(word(50));
        restore();
      });
      expect(store.records, hasLength(51));
    });

    test('storing a signature again makes it the newest', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1000);
        for (var i = 0; i < 50; i++) {
          flutterError(word(i));
        }
        async.elapse(const Duration(seconds: 11));
        flutterError(word(0)); // stored again: now the newest
        for (var i = 1; i < 50; i++) {
          flutterError(word(50 + i)); // forgets the other 49, one by one
        }
        flutterError(word(0)); // still remembered, so only counted
        restore();
        expect(store.records, hasLength(100));
      });
    });

    test('a counted repeat is not described: its context is built once', () {
      final context = _CountingContext();
      installErrorCapture(ring: ring, store: store);
      for (var i = 0; i < 600; i++) {
        FlutterError.onError!(
          FlutterErrorDetails(exception: StateError('same'), context: context),
        );
      }
      restore();
      expect(context.described, 1);
    });

    test('only a record is described: not a silent error, nor one past the '
        'limit', () {
      final silent = _CountingContext();
      final pastLimit = _CountingContext();
      installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1);
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('poster'),
          context: silent,
          silent: true,
        ),
      );
      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('first')),
      );
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('second'),
          context: pastLimit,
        ),
      );
      restore();
      expect([silent.described, pastLimit.described], [0, 0]);
    });

    test('the warning quotes the report that was stored, redacted, and not '
        'the one that follows it', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store);
        flutterError('item 1 failed: GET /x?api_key=supersecret123'); // stored
        async.elapse(const Duration(seconds: 1));
        flutterError('item 2 failed: GET /x?api_key=supersecret456'); // counted
        async.elapse(const Duration(seconds: 10));
        flutterError('item 3 failed: GET /x?api_key=supersecret789'); // stored
        restore();
        expect(
          ring
              .snapshot()
              .where((x) => x.message.startsWith('Repeated '))
              .map((x) => x.message),
          ['Repeated 1 times: item 1 failed: GET /x?api_key=<redacted>'],
        );
      });
    });

    test('a clock that is set back does not hold a signature back', () {
      var now = DateTime.utc(2026, 10, 22, 12);
      withClock(Clock(() => now), () {
        installErrorCapture(ring: ring, store: store);
        flutterError('same');
        now = DateTime.utc(2026, 10, 22, 11); // an hour back
        flutterError('same');
        restore();
      });
      expect(store.records, hasLength(2));
    });

    test('a failure to build a report is noted once per window, as an error '
        'is', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store);
        for (var i = 0; i < 600; i++) {
          FlutterError.onError!(_HostileDetails());
          async.elapse(const Duration(milliseconds: 16));
        }
        async.elapse(const Duration(seconds: 1));
        FlutterError.onError!(_HostileDetails());
        restore();
        expect(ring.snapshot().map((x) => x.message), [
          'Error report failed: StateError',
          'Repeated 599 times: Error report failed: StateError',
          'Error report failed: StateError',
        ]);
        expect(store.records, isEmpty);
      });
    });
  });

  group('the numbers in a message', () {
    test('do not tell reports apart, however long each run of digits is, and '
        'stay in what is kept', () {
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        flutterError('index 5 of 12');
        flutterError('index 57 of 3');
        flutterError('index 100000 of 999');
        restore();
      });
      expect(store.records.map((x) => x.message), ['index 5 of 12']);
      expect(ring.snapshot().single.message, '[flutter] index 5 of 12');
    });

    test('leave the letters, and the first line of the stack as it is, to '
        'tell reports apart', () {
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        flutterError('index 5 of 12', stack: '#0 a (a.dart:1)');
        flutterError('item 5 of 12', stack: '#0 a (a.dart:1)'); // other letters
        flutterError('index 5 of 12', stack: '#0 a (a.dart:2)'); // other line
        flutterError('index 6 of 13', stack: '#0 a (a.dart:1)'); // counted
        restore();
      });
      expect(store.records.map((x) => [x.message, x.stack]), [
        ['index 5 of 12', '#0 a (a.dart:1)'],
        ['item 5 of 12', '#0 a (a.dart:1)'],
        ['index 5 of 12', '#0 a (a.dart:2)'],
      ]);
    });

    test('are taken out before the first 200 characters are cut, so a number '
        'that changes length is still one error', () {
      // Cut first, the same number of characters would hold more of the tail
      // each time the number gets shorter: nine signatures for one error.
      final tail = 'z' * 300;
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        for (var digits = 1; digits <= 9; digits++) {
          flutterError('index ${'7' * digits} out of range $tail');
        }
        restore();
      });
      expect(store.records, hasLength(1));
    });

    test('are looked for in the first 1,000 characters only', () {
      // The letter that follows the digits is the 1,000th character in the
      // first pair, and the 1,001st in the second.
      final inside = '1' * 998;
      final beyond = '1' * 999;
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        flutterError('Q${inside}A tail');
        flutterError('Q${inside}B tail'); // the 1,000th differs: another error
        flutterError('R${beyond}A tail');
        flutterError('R${beyond}B tail'); // the 1,001st: not read, the same
        restore();
      });
      expect(store.records.map((x) => x.message), [
        'Q${inside}A tail',
        'Q${inside}B tail',
        'R${beyond}A tail',
      ]);
    });
  });

  group('a silent error', () {
    test('is a warning in the ring, shaped like an error entry and redacted, '
        'and is still passed on', () {
      final chained = <FlutterErrorDetails>[];
      FlutterError.onError = chained.add;
      installErrorCapture(ring: ring, store: store);
      silentError(
        'image failed: GET /t/p/w.jpg?api_key=supersecret123',
        stack: '#0 load (a.dart:1)',
      );
      restore();
      final entry = ring.snapshot().single;
      expect(
        [entry.level, entry.message, entry.error, entry.stack],
        [
          LogLevel.warning,
          '[flutter] image failed: GET /t/p/w.jpg?api_key=<redacted>',
          null,
          '#0 load (a.dart:1)',
        ],
      );
      expect(store.records, isEmpty);
      expect(chained, hasLength(1));
    });

    test('is throttled like any other: a repeat inside the window is only '
        'counted, and the next one after it is warned of', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store);
        silentError('poster failed'); // logged at 0
        for (var i = 0; i < 3; i++) {
          async.elapse(const Duration(seconds: 1));
          silentError('poster failed'); // counted
        }
        final inside = ring.length;
        async.elapse(const Duration(seconds: 10));
        silentError('poster failed'); // logged again, after a warning of 3
        restore();
        expect(inside, 1);
        expect(ring.snapshot().map((x) => [x.level, x.message]), [
          [LogLevel.warning, '[flutter] poster failed'],
          [LogLevel.warning, 'Repeated 3 times: poster failed'],
          [LogLevel.warning, '[flutter] poster failed'],
        ]);
        expect(store.records, isEmpty);
      });
    });

    test('does not use up the record budget, and does not leave the limit '
        'note', () {
      installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 2);
      for (var i = 0; i < 5; i++) {
        silentError('poster ${word(i)}');
      }
      final notesAfterSilent = ring.snapshot().where(isLimitNote).length;
      flutterError('real a');
      flutterError('real b');
      restore();
      expect(notesAfterSilent, 0);
      expect(store.records.map((x) => x.message), ['real a', 'real b']);
      expect(ring.snapshot().where(isLimitNote), hasLength(1));
    });

    test('a full map counts a new silent signature, and the next silent report '
        'it lets through is preceded by its own note', () {
      fakeAsync((async) {
        installErrorCapture(
          ring: ring,
          store: store,
          repeatWindow: const Duration(seconds: 2),
        );
        for (var i = 0; i < 50; i++) {
          silentError(word(i));
        }
        for (var i = 50; i < 53; i++) {
          silentError(word(i)); // no room: counted, and not logged
        }
        final logged = ring.length;
        async.elapse(const Duration(seconds: 3));
        silentError(word(60)); // the oldest window (2 s) is over: let through
        restore();
        expect(logged, 50);
        expect(ring.snapshot().skip(50).map((x) => [x.level, x.message]), [
          [
            LogLevel.warning,
            'Throttled 3 silent reports while 50 were repeating',
          ],
          [LogLevel.warning, '[flutter] ${word(60)}'],
        ]);
        expect(store.records, isEmpty);
      });
    });

    test('and the errors each keep their own count and their own note', () {
      fakeAsync((async) {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1000);
        for (var i = 0; i < 50; i++) {
          silentError('poster ${word(i)}');
          flutterError('real ${word(i)}'); // 50 of each: no map is full of both
        }
        for (var i = 50; i < 53; i++) {
          silentError('poster ${word(i)}'); // 3 counted for want of room
        }
        for (var i = 50; i < 52; i++) {
          flutterError('real ${word(i)}'); // 2 counted for want of room
        }
        final stored = store.records.length;
        async.elapse(const Duration(seconds: 11));
        flutterError('real new'); // its note counts the 2 errors only
        silentError('poster new'); // its note counts the 3 silent errors only
        restore();
        expect(stored, 50);
        expect(ring.snapshot().skip(100).map((x) => [x.level, x.message]), [
          [
            LogLevel.warning,
            'Throttled 2 reports of other errors while 50 were repeating',
          ],
          [LogLevel.error, '[flutter] real new'],
          [
            LogLevel.warning,
            'Throttled 3 silent reports while 50 were repeating',
          ],
          [LogLevel.warning, '[flutter] poster new'],
        ]);
        expect(store.records.map((x) => x.message).last, 'real new');
      });
    });

    test('and a report that cannot be built: the note of the failure is not '
        'held out by a burst of silent errors', () {
      installErrorCapture(ring: ring, store: store);
      for (var i = 0; i < 60; i++) {
        silentError('poster ${word(i)}');
      }
      FlutterError.onError!(_HostileDetails());
      restore();
      expect(ring.snapshot().last.message, 'Error report failed: StateError');
    });

    test('and an error with the same text have a throttle each, so the silent '
        'one does not hide the other', () {
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store);
        silentError('same'); // a warning
        flutterError('same'); // not hidden behind the silent one: stored
        silentError('same'); // counted
        flutterError('same'); // counted
        restore();
      });
      expect(store.records.map((x) => x.message), ['same']);
      expect(ring.snapshot().map((x) => x.level), [
        LogLevel.warning,
        LogLevel.error,
      ]);
    });
  });

  group('the limit of records', () {
    const note =
        'Crash records: the limit of 3 for this run is reached; '
        'later errors go to the log only';

    test('is the one it is given', () {
      installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 3);
      for (var i = 0; i < 5; i++) {
        flutterError('distinct ${word(i)}');
      }
      restore();
      expect(store.records.map((x) => x.message), [
        'distinct aa',
        'distinct ab',
        'distinct ac',
      ]);
      expect(
        ring.snapshot().where((x) => x.level == LogLevel.error),
        hasLength(5),
      );
    });

    test('leaves a note once, right after the record that reaches it, and '
        'not before', () {
      installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 3);
      for (var i = 0; i < 2; i++) {
        flutterError('distinct ${word(i)}');
      }
      final before = ring.snapshot().where(isLimitNote).length;
      for (var i = 2; i < 5; i++) {
        flutterError('distinct ${word(i)}');
      }
      restore();
      expect(before, 0);
      expect(ring.snapshot().map((x) => [x.level, x.message]), [
        [LogLevel.error, '[flutter] distinct aa'],
        [LogLevel.error, '[flutter] distinct ab'],
        [LogLevel.error, '[flutter] distinct ac'],
        [LogLevel.warning, note],
        [LogLevel.error, '[flutter] distinct ad'],
        [LogLevel.error, '[flutter] distinct ae'],
      ]);
    });

    test('of 0 stores nothing, and says so at the first error', () {
      installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 0);
      flutterError('first');
      flutterError('second');
      restore();
      expect(store.records, isEmpty);
      expect(ring.snapshot().map((x) => x.message), [
        '[flutter] first',
        'Crash records: the limit of 0 for this run is reached; '
            'later errors go to the log only',
        '[flutter] second',
      ]);
    });
  });

  group('the hooks', () {
    test('call the handler they replaced with the same details, also when '
        'the report cannot be built', () {
      final chained = <FlutterErrorDetails>[];
      FlutterError.onError = chained.add;
      installErrorCapture(ring: ring, store: store);
      final fine = details('fine');
      final hostile = _HostileDetails();
      FlutterError.onError!(fine);
      FlutterError.onError!(hostile);
      restore();
      expect(chained, [same(fine), same(hostile)]);
    });

    test('report before they call the handler they replaced, so one that '
        'throws does not cost the report', () {
      FlutterError.onError = (_) => throw StateError('the old handler failed');
      installErrorCapture(ring: ring, store: store);
      try {
        FlutterError.onError!(details('x'));
      } catch (_) {
        // The old handler's own failure is not ours to hide or to count on.
      }
      restore();
      expect(store.records, hasLength(1));
    });

    test('the platform hook also prints an uncaught async error outside a '
        'release build, as the framework prints its own', () {
      // The first error after a reset is printed in full, library and all.
      FlutterError.resetErrorCount();
      installErrorCapture(ring: ring, store: store);
      final handled = PlatformDispatcher.instance.onError!(
        StateError('async-boom'),
        StackTrace.current,
      );
      restore();
      expect(handled, isTrue);
      final output = printed.join('\n');
      expect(output, contains('Bad state: async-boom'));
      expect(output.toLowerCase(), contains('platform dispatcher'));
      expect(store.records.single.message, 'Bad state: async-boom');
    });

    test('the platform hook prints the error also when its report fails', () {
      final throwing = _ThrowingStore();
      installErrorCapture(ring: ring, store: throwing);
      PlatformDispatcher.instance.onError!(
        StateError('still printed'),
        StackTrace.current,
      );
      restore();
      expect(ring.snapshot().last.message, 'Error report failed: StateError');
      expect(printed.join('\n'), contains('Bad state: still printed'));
    });

    test('the platform hook answers true when the report cannot be built', () {
      final throwing = _ThrowingStore();
      installErrorCapture(ring: ring, store: throwing);
      Object? escaped;
      bool? handled;
      try {
        handled = PlatformDispatcher.instance.onError!(
          StateError('unkept'),
          StackTrace.current,
        );
      } catch (error) {
        escaped = error;
      }
      restore();
      expect([escaped, handled], [null, true]);
      expect(ring.snapshot().last.message, 'Error report failed: StateError');
      expect(throwing.records, isEmpty);
    });

    test('the isolate hook never throws, and does nothing before an '
        'install', () {
      expect(
        () => handleIsolateErrorMessage(<Object?>['a', 'b']),
        returnsNormally,
      );
      installErrorCapture(ring: ring, store: _ThrowingStore());
      Object? escaped;
      try {
        handleIsolateErrorMessage(<Object?>['unkept', null]);
      } catch (error) {
        escaped = error;
      }
      restore();
      expect(escaped, isNull);
      expect(ring.snapshot().last.message, 'Error report failed: StateError');
    });

    test('a store whose future fails costs nothing', () async {
      final failing = _FailingStore();
      installErrorCapture(ring: ring, store: failing);
      flutterError('to a failing store');
      restore();
      // An error nobody handles would fail the test here.
      await pumpEventQueue();
      expect(failing.records, hasLength(1));
      expect(ring.snapshot().single.level, LogLevel.error);
    });

    test('a store that throws costs a note in the ring', () {
      final throwing = _ThrowingStore();
      installErrorCapture(ring: ring, store: throwing);
      Object? escaped;
      try {
        flutterError('to a throwing store');
      } catch (error) {
        escaped = error;
      }
      restore();
      expect(escaped, isNull);
      expect(ring.snapshot().map((x) => x.message), [
        '[flutter] to a throwing store',
        'Error report failed: StateError',
      ]);
    });
  });

  group('installing', () {
    test('again keeps the first ring and store', () {
      final otherRing = LogRing();
      final otherStore = _MemoryStore();
      installErrorCapture(ring: ring, store: store);
      installErrorCapture(ring: otherRing, store: otherStore);
      flutterError('x');
      restore();
      expect(
        [store.records.length, otherStore.records.length, otherRing.length],
        [1, 0, 0],
      );
    });

    test('after a reset starts clean: a new ring and store, no throttle, no '
        'count', () {
      withClock(frozen, () {
        installErrorCapture(ring: ring, store: store, maxRecordsPerRun: 1);
        flutterError('first'); // stored: the run's one record
        flutterError('second'); // over the limit
        restore();

        final newRing = LogRing();
        final newStore = _MemoryStore();
        FlutterError.onError = (_) {};
        installErrorCapture(
          ring: newRing,
          store: newStore,
          maxRecordsPerRun: 1,
        );
        flutterError('first'); // the throttle is empty, and the count is 0
        restore();
        const note =
            'Crash records: the limit of 1 for this run is reached; '
            'later errors go to the log only';
        expect(store.records, hasLength(1));
        expect(newStore.records, hasLength(1));
        // One note a run: the first run said it once, and so does the second.
        expect(ring.snapshot().map((x) => x.message), [
          '[flutter] first',
          note,
          '[flutter] second',
        ]);
        expect(newRing.snapshot().map((x) => x.message), [
          '[flutter] first',
          note,
        ]);
      });
    });

    test('a hook left in place after a reset reports nothing, and still calls '
        'the handler it replaced', () {
      final chained = <FlutterErrorDetails>[];
      FlutterError.onError = chained.add;
      installErrorCapture(ring: ring, store: store);
      final left = FlutterError.onError!;
      debugResetErrorCapture();
      left(details('late'));
      restore();
      expect(chained, hasLength(1));
      expect(store.records, isEmpty);
      expect(ring.snapshot(), isEmpty);
    });

    test('a reset closes the isolate port, so an isolate that installed and '
        'reset can end', () async {
      // An open port keeps its isolate alive: one left open by the reset would
      // keep this isolate from ever reporting its exit.
      final exited = ReceivePort();
      final errors = ReceivePort();
      addTearDown(exited.close);
      addTearDown(errors.close);
      final failures = <Object?>[];
      errors.listen(failures.add);
      final isolate = await Isolate.spawn<Object?>(
        _installThenReset,
        null,
        onExit: exited.sendPort,
        onError: errors.sendPort,
      );
      addTearDown(() => isolate.kill(priority: Isolate.immediate));
      await exited.first.timeout(
        const Duration(seconds: 10),
        onTimeout: () => fail('the isolate is alive: its error port is open'),
      );
      await pumpEventQueue();
      expect(failures, isEmpty);
    });
  });
}
