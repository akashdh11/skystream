import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';
import 'package:talker/talker.dart' as talker_api show LogLevel;

import '../../app/support/lifecycle_walk.dart';
import '../../support/test_logging.dart';

class _Pausable implements Pausable {
  final calls = <String>[];
  @override
  void pause() => calls.add('pause');
  @override
  void resume() => calls.add('resume');
}

/// A pausable that runs what a test gives it.
class _Hooked implements Pausable {
  _Hooked({this.onPause, this.onResume});
  final void Function()? onPause;
  final void Function()? onResume;
  @override
  void pause() => onPause?.call();
  @override
  void resume() => onResume?.call();
}

/// Leaves the foreground, as the platform reports it.
const _leave = [AppLifecycleState.inactive, AppLifecycleState.hidden];

/// Comes back from `hidden`, as the platform reports it.
const _back = [AppLifecycleState.inactive, AppLifecycleState.resumed];

void main() {
  testWidgets(
    'with no lifecycle state yet, the app counts as in the foreground',
    (tester) async {
      expect(tester.binding.lifecycleState, isNull);
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      expect(c.foreground.value, isTrue);
    },
  );
  testWidgets(
    'the background pauses every pausable once and the foreground resumes them',
    (tester) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final p = _Pausable();
      c.addPausable(p);
      walk(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      expect(
        [p.calls, c.foreground.value],
        [
          ['pause'],
          false,
        ],
      );
      walk(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      expect(
        [p.calls, c.foreground.value],
        [
          ['pause', 'resume'],
          true,
        ],
      );
    },
  );
  testWidgets('losing focus keeps the app in the foreground', (tester) async {
    final c = AppLifecycleController();
    addTearDown(c.dispose);
    final p = _Pausable();
    c.addPausable(p);
    walk(tester, [AppLifecycleState.inactive]);
    expect([p.calls, c.foreground.value], [<String>[], true]);
    walk(tester, [AppLifecycleState.resumed]);
  });
  testWidgets('an exit request runs the exit hooks, then lets the app exit', (
    tester,
  ) async {
    final c = AppLifecycleController();
    addTearDown(c.dispose);
    var ran = false;
    c.addExitHook(() async => ran = true);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(ran, isTrue);
  });
  testWidgets(
    'a hook that never finishes holds the exit no longer than 500 ms',
    (tester) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      c.addExitHook(() => Completer<void>().future);
      final response = tester.binding.handleRequestAppExit();
      await tester.pump(const Duration(milliseconds: 500));
      expect(await response, AppExitResponse.exit);
    },
  );

  // Beyond the five above. Each test pins a clause they leave unchecked: a
  // clause of the brief, or a choice made where the brief is silent.
  group('the foreground', () {
    testWidgets(
      'is true in resumed and inactive and false in the other three',
      (tester) async {
        final started = {
          for (final state in AppLifecycleState.values)
            state: AppLifecycleController(initialState: state),
        };
        addTearDown(() {
          for (final c in started.values) {
            c.dispose();
          }
        });
        expect(
          {for (final e in started.entries) e.key: e.value.foreground.value},
          {
            AppLifecycleState.resumed: true,
            AppLifecycleState.inactive: true,
            AppLifecycleState.hidden: false,
            AppLifecycleState.paused: false,
            AppLifecycleState.detached: false,
          },
        );
      },
    );
    testWidgets(
      'starts from the binding unless told otherwise, and then follows it',
      (tester) async {
        walk(tester, _leave);
        final fromBinding = AppLifecycleController();
        addTearDown(fromBinding.dispose);
        final told = AppLifecycleController(
          initialState: AppLifecycleState.resumed,
        );
        addTearDown(told.dispose);
        expect(
          [fromBinding.foreground.value, told.foreground.value],
          [false, true],
        );
        walk(tester, _back);
        expect(
          [fromBinding.foreground.value, told.foreground.value],
          [true, true],
        );
      },
    );
    testWidgets('tells its listeners once for each way, with the new value', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final heard = <bool>[];
      c.foreground.addListener(() => heard.add(c.foreground.value));
      walk(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      expect(heard, [false, true]);
    });
  });

  group('the pausables', () {
    testWidgets('are not paused again on the way from hidden to detached', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final p = _Pausable();
      c.addPausable(p);
      walk(tester, [..._leave, AppLifecycleState.paused]);
      walk(tester, [AppLifecycleState.detached]);
      expect(p.calls, ['pause']);
      // A detached app comes back to resumed: AppLifecycleListener takes
      // detached to resumed, and not to paused.
      walk(tester, [AppLifecycleState.resumed]);
      expect(p.calls, ['pause', 'resume']);
    });
    testWidgets('are told with the foreground already at its new value', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final seen = <bool>[];
      c.addPausable(
        _Hooked(
          onPause: () => seen.add(c.foreground.value),
          onResume: () => seen.add(c.foreground.value),
        ),
      );
      walk(tester, _leave);
      walk(tester, _back);
      expect(seen, [false, true]);
    });
    testWidgets('are told in the order they were added, each once', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final told = <String>[];
      _Hooked named(String name) => _Hooked(
        onPause: () => told.add('$name pause'),
        onResume: () => told.add('$name resume'),
      );
      final a = named('a');
      final b = named('b');
      c
        ..addPausable(a)
        ..addPausable(b)
        ..addPausable(a);
      walk(tester, _leave);
      walk(tester, _back);
      expect(told, ['a pause', 'b pause', 'a resume', 'b resume']);
    });
    testWidgets('that were removed are told nothing, and left as they are', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final neverPaused = _Pausable();
      final paused = _Pausable();
      c
        ..addPausable(neverPaused)
        ..addPausable(paused)
        ..removePausable(neverPaused);
      walk(tester, _leave);
      c.removePausable(paused);
      walk(tester, _back);
      expect(
        [neverPaused.calls, paused.calls],
        [
          <String>[],
          ['pause'],
        ],
      );
    });
    testWidgets('that an earlier one removes meanwhile are not told', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final later = _Pausable();
      c
        ..addPausable(_Hooked(onPause: () => c.removePausable(later)))
        ..addPausable(later);
      walk(tester, _leave);
      expect(later.calls, isEmpty);
    });
    testWidgets('that are added in the background are paused at once, once', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      walk(tester, _leave);
      final p = _Pausable();
      c
        ..addPausable(p)
        ..addPausable(p);
      expect(p.calls, ['pause']);
      walk(tester, _back);
      expect(p.calls, ['pause', 'resume']);
    });
    testWidgets('that are added in the foreground are not told anything', (
      tester,
    ) async {
      final c = AppLifecycleController(initialState: AppLifecycleState.resumed);
      addTearDown(c.dispose);
      final p = _Pausable();
      c.addPausable(p);
      expect(p.calls, isEmpty);
    });
    testLogging('that throw are logged, and the others are still told', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      final after = _Pausable();
      c
        ..addPausable(
          _Hooked(
            onPause: () => throw StateError('pause'),
            onResume: () => throw StateError('resume'),
          ),
        )
        ..addPausable(after);
      walk(tester, _leave);
      walk(tester, _back);
      expect(after.calls, ['pause', 'resume']);
      expect(loggedMessages(talker_api.LogLevel.error), [
        '_Hooked failed to pause',
        '_Hooked failed to resume',
      ]);
    });
    // Backlog g1: each pass is idempotent, through the set that is paused now.
    testWidgets(
      'that are removed and added again in the background are paused once',
      (tester) async {
        final c = AppLifecycleController();
        addTearDown(c.dispose);
        final p = _Pausable();
        c.addPausable(p);
        walk(tester, _leave);
        c
          ..removePausable(p)
          ..addPausable(p);
        expect(p.calls, ['pause'], reason: 'it stayed paused while removed');
        walk(tester, _back);
        expect(p.calls, ['pause', 'resume']);
      },
    );
    testWidgets(
      'that an earlier one removes and adds again inside its pause are paused once',
      (tester) async {
        final c = AppLifecycleController();
        addTearDown(c.dispose);
        final later = _Pausable();
        c
          ..addPausable(
            _Hooked(
              onPause: () => c
                ..removePausable(later)
                ..addPausable(later),
            ),
          )
          ..addPausable(later);
        walk(tester, _leave);
        expect(later.calls, ['pause']);
        walk(tester, _back);
        expect(later.calls, ['pause', 'resume']);
      },
    );
    testWidgets(
      'a return to the foreground inside a pause leaves each one as the app '
      'now is: none ends paused in front, and none is resumed unpaused',
      (tester) async {
        final c = AppLifecycleController();
        addTearDown(c.dispose);
        final first = <String>[];
        final later = _Pausable();
        var returned = false;
        c
          ..addPausable(
            _Hooked(
              onPause: () {
                first.add('pause');
                if (returned) return;
                returned = true;
                // The platform comes back while the pass is under way.
                walk(tester, _back);
              },
              onResume: () => first.add('resume'),
            ),
          )
          ..addPausable(later);
        walk(tester, _leave);
        expect(c.foreground.value, isTrue);
        expect(
          [first, later.calls],
          [
            ['pause', 'resume'],
            <String>[],
          ],
        );
      },
    );
    testWidgets(
      'that are added by a listener of the foreground are told once',
      (tester) async {
        final c = AppLifecycleController();
        addTearDown(c.dispose);
        final early = _Pausable();
        final late = _Pausable();
        c.addPausable(early);
        // The foreground already reads false when its listeners are told, so
        // this one is paused as it is added, and not again by the pass that
        // was under way.
        c.foreground.addListener(() {
          if (!c.foreground.value) c.addPausable(late);
        });
        walk(tester, _leave);
        walk(tester, _back);
        expect(
          [early.calls, late.calls],
          [
            ['pause', 'resume'],
            ['pause', 'resume'],
          ],
        );
      },
    );
  });

  group('the exit', () {
    testWidgets('waits for a hook that takes a while, not for the cap', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      var done = false;
      c.addExitHook(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        done = true;
      });
      var answered = false;
      final response = tester.binding.handleRequestAppExit().then((r) {
        answered = true;
        return r;
      });
      await tester.pump(const Duration(milliseconds: 299));
      expect([done, answered], [false, false]);
      await tester.pump(const Duration(milliseconds: 1));
      expect([done, answered], [true, true]);
      expect(await response, AppExitResponse.exit);
    });
    testWidgets('is held for 500 ms by default', (tester) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      c.addExitHook(() => Completer<void>().future);
      var answered = false;
      final response = tester.binding.handleRequestAppExit().then((r) {
        answered = true;
        return r;
      });
      await tester.pump(const Duration(milliseconds: 499));
      expect(answered, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      expect(answered, isTrue);
      expect(await response, AppExitResponse.exit);
    });
    testWidgets('is held for exitHookTimeout when it is given', (tester) async {
      final c = AppLifecycleController(
        exitHookTimeout: const Duration(milliseconds: 100),
      );
      addTearDown(c.dispose);
      c.addExitHook(() => Completer<void>().future);
      var answered = false;
      final response = tester.binding.handleRequestAppExit().then((r) {
        answered = true;
        return r;
      });
      await tester.pump(const Duration(milliseconds: 99));
      expect(answered, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      expect(answered, isTrue);
      expect(await response, AppExitResponse.exit);
    });
    testWidgets(
      'starts every hook in the order added, so one that never finishes holds none back',
      (tester) async {
        final c = AppLifecycleController();
        addTearDown(c.dispose);
        final started = <String>[];
        c
          ..addExitHook(() {
            started.add('stalls');
            return Completer<void>().future;
          })
          ..addExitHook(() async => started.add('runs'));
        final response = tester.binding.handleRequestAppExit();
        await tester.pump();
        expect(started, ['stalls', 'runs']);
        await tester.pump(const Duration(milliseconds: 500));
        expect(await response, AppExitResponse.exit);
      },
    );
    testWidgets('is as long and as sure for whoever runs the hooks itself', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      var ran = false;
      c
        ..addExitHook(() => Completer<void>().future)
        ..addExitHook(() async => ran = true);
      var ended = false;
      unawaited(c.runExitHooks().then((_) => ended = true));
      await tester.pump(const Duration(milliseconds: 499));
      expect([ran, ended], [true, false]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(ended, isTrue);
    });
    testWidgets('runs the hooks again for each request', (tester) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      var runs = 0;
      c.addExitHook(() async => runs++);
      await tester.binding.handleRequestAppExit();
      await tester.binding.handleRequestAppExit();
      expect(runs, 2);
    });
    testLogging('is not held back by a hook that throws, which is logged', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      var ran = false;
      c
        ..addExitHook(() async => throw StateError('later'))
        ..addExitHook(() => throw StateError('at once'))
        ..addExitHook(() async => ran = true);
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      expect(ran, isTrue);
      expect(loggedMessages(talker_api.LogLevel.error), [
        'An exit hook failed',
        'An exit hook failed',
      ]);
    });
  });

  group('detached', () {
    testWidgets('runs the exit hooks, and does not wait for them', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      var runs = 0;
      c.addExitHook(() {
        runs++;
        return Completer<void>().future; // never finishes
      });
      walk(tester, [..._leave, AppLifecycleState.paused]);
      expect(runs, 0);
      // It returns with the hook still running, and leaves no timer behind:
      // flutter_test fails a test that ends with one.
      walk(tester, [AppLifecycleState.detached]);
      expect(runs, 1);
      walk(tester, [AppLifecycleState.resumed]);
    });
    testLogging('logs a hook that fails, and leaves no error unhandled', (
      tester,
    ) async {
      final c = AppLifecycleController();
      addTearDown(c.dispose);
      c.addExitHook(() async => throw StateError('detached'));
      walk(tester, [
        ..._leave,
        AppLifecycleState.paused,
        AppLifecycleState.detached,
      ]);
      await tester.pump();
      expect(loggedMessages(talker_api.LogLevel.error), [
        'An exit hook failed',
      ]);
      walk(tester, [AppLifecycleState.resumed]);
    });
  });

  testWidgets(
    'the provider gives one controller, and its container disposes it',
    (tester) async {
      final container = ProviderContainer();
      final c = container.read(appLifecycleControllerProvider);
      // Nobody listens: a provider that is not kept alive would be disposed
      // at the end of this turn, and the next read would make another
      // controller (backlog g2).
      await tester.pump(Duration.zero);
      final same = identical(container.read(appLifecycleControllerProvider), c);
      final p = _Pausable();
      c.addPausable(p);
      walk(tester, _leave);
      final whileAlive = [...p.calls];
      container.dispose();
      // The container is gone, and so is the listening: no resume comes.
      walk(tester, _back);
      expect(
        [same, whileAlive, p.calls],
        [
          true,
          ['pause'],
          ['pause'],
        ],
      );
      // And the foreground's notifier went with it (backlog g2).
      expect(() => c.foreground.addListener(() {}), throwsFlutterError);
    },
  );
}
