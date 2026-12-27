import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/event_decoder.dart';
import 'package:sky_player_mpv/src/ffi/event_isolate.dart';
import 'package:sky_player_mpv/src/ffi/libmpv.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';
import 'package:sky_player_mpv/src/ffi/structs.dart';

import 'scripted_mpv.dart';

// The helper's work, done in the test's own isolate on a libmpv in Dart. What a
// real one does with it is in real_mpv_test.dart.
void main() {
  late ScriptedMpv mpv;
  setUp(() => mpv = ScriptedMpv());
  tearDown(() => mpv.free());

  /// Runs the helper from its start to its end, and gives back all it told the
  /// app. When it asks whether it may free mpv, `mpv.calls` gets an `ended`.
  Future<List<Object?>> run({
    List<String> candidates = const ['/libmpv'],
    Map<String, String> options = const {},
    LibMpv Function(String library)? open,
  }) async {
    final app = ReceivePort();
    final launch = MpvLaunch(
      app: app.sendPort,
      plan: MpvLibraryPlan(
        candidates: candidates,
        platformOptions: const {},
        lcNumeric: null,
        missingText: 'None there.',
        tooOldText: 'Too old.',
      ),
      options: options,
      logLevel: 'warn',
    );
    unawaited(
      runMpv(
        launch,
        open: open ?? (_) => mpv,
        giveBack: () => mpv.calls.add('give back'),
      ).whenComplete(() => app.sendPort.send('over')),
    );
    final told = <Object?>[];
    await for (final message in app) {
      if (message == 'over') break;
      told.add(message);
      if (message case MpvEnded(:final mayFree)) {
        mpv.calls.add('ended');
        mayFree.send(null);
      }
    }
    return told;
  }

  String brief(Object? message) => switch (message) {
    MpvPropertyChange(:final name, :final value) => '$name=$value',
    MpvReply(:final id, :final error, :final value) =>
      'answer $id: ${error < 0 ? mpvErrorName(error) : value}',
    MpvStartException(:final message) => message,
    _ => '${message.runtimeType}',
  };

  /// The same without the start.
  Future<List<String>> events() async =>
      (await run()).skip(1).map(brief).toList();

  group('the start', () {
    test('mpv gets its options before it runs, and its log after', () async {
      mpv.codes['option'] = [0, -5, 0];
      final told = await run(
        options: {'vo': 'null', 'nonsense': 'yes', 'idle': 'yes'},
      );
      final started = told.first! as MpvStarted;
      expect(started.library, '/libmpv');
      expect(started.handle, ScriptedMpv.handle);
      expect(started.clientName, 'main');
      expect(started.refusedOptions, {'nonsense': MpvError.optionNotFound});
      expect(mpv.calls, [
        'create',
        'option vo=null',
        'option nonsense=yes',
        'option idle=yes',
        'initialize',
        'log warn',
        'ended',
        'free',
        'give back',
      ]);
    });

    test('the first library that loads is taken', () async {
      final opened = <String>[];
      final told = await run(
        candidates: ['/missing', '/not/mpv', '/libmpv', '/another'],
        open: (library) {
          opened.add(library);
          if (library != '/libmpv') throw ArgumentError('No libmpv.');
          return mpv;
        },
      );
      expect((told.first! as MpvStarted).library, '/libmpv');
      expect(opened, ['/missing', '/not/mpv', '/libmpv']);
    });

    test('without a library the start fails with its text', () async {
      final told = await run(open: (_) => throw ArgumentError('No libmpv.'));
      expect(told.map(brief), ['None there.']);
      expect(mpv.calls, isEmpty);
    });

    test('a system library that ours lacks is named', () async {
      // The app's libmpv is there and needs it, the system has no libmpv.
      final told = await run(
        candidates: const ['/app/lib/libmpv.so.2', 'libmpv.so.2'],
        open: (path) => throw ArgumentError(
          "Failed to load dynamic library '$path': "
          '${path.startsWith('/') ? 'libXpresent.so.1' : path}: '
          'cannot open shared object file: No such file or directory',
        ),
      );
      expect(told.map(brief), [
        'The player needs the system library libXpresent.so.1, and it is not '
            'installed.',
      ]);
    });

    test('a library of the wrong version fails it, and is not run', () async {
      for (final version in [
        2 << 16 | 5,
        1 << 16 | 109,
        3 << 16,
        3 << 16 | 9,
      ]) {
        mpv.version = version;
        final reason = '${version >> 16}.${version & 0xffff}';
        expect((await run()).map(brief), ['Too old.'], reason: reason);
        expect(mpv.calls, isEmpty, reason: reason);
      }
      mpv.version = 2 << 16 | 7;
      expect((await run()).first, isA<MpvStarted>());
    });

    test('an mpv that cannot be made fails it', () async {
      mpv.canBeMade = false;
      expect((await run()).map(brief), ['The player could not start.']);
      expect(mpv.calls, ['create']);
    });

    test('an mpv that does not run is freed', () async {
      mpv.codes['initialize'] = [MpvError.invalidParameter];
      expect((await run()).map(brief), [
        'The player could not start: invalid parameter.',
      ]);
      expect(mpv.calls, ['create', 'initialize', 'free']);
    });
  });

  group('the events', () {
    test('each is a message of its own, and the last closes them', () async {
      mpv
        ..change('pause', true)
        ..readAnswer(3, 'volume', 80.0)
        ..nothing()
        ..change('pause', false)
        ..nothing();
      expect(await events(), [
        'pause=true',
        'answer 3: 80.0',
        'MpvSettled',
        'pause=false',
        'MpvSettled',
        'MpvEnded',
      ]);
      // It waits only once nothing more comes, and never so long that a closing
      // app would have to wait for it.
      expect(mpv.waits, [0, 0, 0, 0.5, 0, 0.5]);
    });

    test('the question behind an event stays between mpv and us', () async {
      mpv
        ..change('paused-for-cache', true)
        ..event(MpvEventId.seek)
        ..nothing()
        ..change('seeking', true)
        ..change('paused-for-cache', false, observer: -1)
        ..change('cache-buffering-state', 100, observer: -2)
        ..nothing()
        ..change('core-idle', true)
        ..change('paused-for-cache', false, observer: -1)
        ..change('cache-buffering-state', 100, observer: -2)
        ..nothing();
      expect(await events(), [
        'paused-for-cache=true',
        'MpvSeek',
        'seeking=true',
        'paused-for-cache=false',
        'core-idle=true',
        'MpvSettled',
        'MpvEnded',
      ]);
      expect(mpv.calls, [
        'create',
        'initialize',
        'log warn',
        for (var round = 0; round < 2; round++) ...[
          'observe -1 paused-for-cache',
          'observe -2 cache-buffering-state',
          'unobserve -1',
          'unobserve -2',
        ],
        'ended',
        'free',
        'give back',
      ]);
    });

    test('a question mpv refuses is not waited for', () async {
      mpv
        ..codes['observe'] = [MpvError.noMem]
        ..event(MpvEventId.seek)
        ..nothing();
      expect(await events(), ['MpvSeek', 'MpvSettled', 'MpvEnded']);
    });

    test(
      'nothing follows the shutdown, and mpv stays until the app lets it go',
      () async {
        // At its end the script has mpv quit.
        mpv.event(MpvEventId.playbackRestart);
        expect(await events(), ['MpvPlaybackRestart', 'MpvEnded']);
        expect(mpv.calls.skip(3), ['ended', 'free', 'give back']);
      },
    );

    test('behind the end of a film its memory goes back, once', () async {
      mpv
        ..codes['observe'] = [for (var i = 0; i < 9; i++) MpvError.noMem]
        ..event(MpvEventId.playbackRestart)
        ..nothing()
        ..filmOver()
        ..change('idle-active', true)
        ..nothing()
        ..change('pause', true)
        ..nothing()
        ..filmOver()
        ..nothing();
      await events();
      // Not for the start, nor for what comes later; the last is mpv's own end.
      expect(mpv.calls.where((call) => !call.startsWith('observe')).skip(3), [
        'give back',
        'give back',
        'ended',
        'free',
        'give back',
      ]);
    });

    test(
      'one that cannot be read is dropped, and the log says only that',
      () async {
        final lines = <String?>[];
        final print = debugPrint;
        debugPrint = (line, {wrapWidth}) => lines.add(line);
        addTearDown(() => debugPrint = print);

        mpv
          ..unreadable(MpvEventId.propertyChange, 'made-up-key')
          ..unreadable(MpvEventId.getPropertyReply, 'made-up-key', request: 4)
          // The answers to the questions, the first time.
          ..event(MpvEventId.seek)
          ..nothing()
          ..unreadable(MpvEventId.propertyChange, 'made-up-key', request: -1)
          ..unreadable(MpvEventId.propertyChange, 'made-up-key', request: -2)
          ..nothing()
          ..change('paused-for-cache', false, observer: -1)
          ..change('cache-buffering-state', 100, observer: -2)
          ..change('pause', false)
          ..nothing();
        expect(await events(), [
          // Its request can't wait for ever.
          'answer 4: something happened',
          'MpvSeek',
          'pause=false',
          'MpvSettled',
          'MpvEnded',
        ]);
        expect(lines, hasLength(4));
        // The kind of event and of error, and nothing more.
        final line = RegExp(r'^mpv: an event of kind \d+ is lost: \w+$');
        expect(lines, everyElement(matches(line)));
      },
    );
  });

  test('an mpv without its helper is asked until it quits, then freed', () {
    mpv
      ..codes['command'] = [MpvError.eventQueueFull, MpvError.eventQueueFull, 0]
      ..answer(1)
      ..nothing()
      ..answer(2)
      ..nothing();
    quitAndFree(mpv, Pointer.fromAddress(ScriptedMpv.handle));
    expect(mpv.calls, [
      'command 0 [quit]',
      'command 0 [quit]',
      'command 0 [quit]',
      'free',
    ]);
    // An app that closes meanwhile waits half a second at most.
    expect(mpv.waits, everyElement(lessThanOrEqualTo(0.5)));
  });
}
