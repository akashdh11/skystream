// The CloudStream runtime's calls (plan 2F-5, Ruling 2F-4): loads on first
// need that wait outside the lane, the backstop timeouts, the cancel that
// reaches the engine, the typed failures, an engine's death, and the signals
// 2F-7's port reads. Each test runs the client's real worker isolate, with
// the engine played by the rig (cloudstream_rig.dart).
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:cs3_engine/cs3_engine.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'cloudstream_rig.dart';

/// A parser that fails on any answer, quoting it, in the client's worker.
Object? _unreadable(Map<String, dynamic> result) =>
    throw FormatException('not readable: ${result['token']}');

void main() {
  group('loads on first need', () {
    test('nothing loads at register, and the first call loads once, even '
        'with four concurrent first calls', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.settle();
        expect(rig.starts, 0, reason: 'register starts no engine');
        expect(rig.requests, isEmpty);
        final calls = [for (var i = 0; i < 4; i++) rig.search(a, query: 'q$i')];
        for (var i = 0; i < 4; i++) {
          final search = await rig.next('search');
          search.answer({'query': search.params['query']});
        }
        expect(await Future.wait(calls), [
          for (var i = 0; i < 4; i++) {'query': 'q$i'},
        ]);
        expect(rig.starts, 1);
        expect(rig.requestsOf('loadPlugin'), hasLength(1));
        expect(rig.requestsOf('loadPlugin').single.params, {
          'path': rig.pathOf(a),
          'url': 'https://repo.test/A.cs3',
        });
        for (final search in rig.requestsOf('search')) {
          expect(search.params['plugin'], rig.pathOf(a));
          expect(search.params['provider'], 'A');
        }
        expect(
          rig.scheduler.calls,
          hasLength(4),
          reason: 'the load is no call',
        );
        for (final call in rig.scheduler.calls) {
          expect(call.lane, ExtensionLane.cloudstream);
          expect(call.extension, a);
          expect(call.priority, CallPriority.onScreen);
        }
      });
    });

    test('loads wait outside the lane: a lane of 1 runs a call for a loaded '
        'plugin while another plugin loads', () async {
      final rig = cloudStreamRig(lane: 1);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        await rig.loadThroughCall(a);
        rig.heldLoads.add(rig.pathOf(b));
        final waiting = rig.search(b);
        final loadB = await rig.next('loadPlugin', path: rig.pathOf(b));
        final second = rig.search(a);
        final searchA = await rig.next('search', path: rig.pathOf(a));
        expect(rig.scheduler.stats.running(ExtensionLane.cloudstream), 1);
        searchA.answer({'from': 'A'});
        expect(await second, {'from': 'A'});
        expect(
          rig.requestsOf('search').where((r) => r.path == rig.pathOf(b)),
          isEmpty,
        );
        rig.answerLoad(loadB);
        (await rig.next('search', path: rig.pathOf(b))).answer({'from': 'B'});
        expect(await waiting, {'from': 'B'});
      });
    });

    test('a start that fails fails the call, is not remembered, and is no '
        'failed load: the next call starts the engine again', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.startFailure = Cs3EngineException(
          'JavaNotFound',
          'no Java 17 here',
        );
        expect(
          await failureOf(rig.search(a)),
          isA<ExtensionFailed>().having(
            (f) => f.message,
            'message',
            'no Java 17 here',
          ),
        );
        rig.startFailure = null;
        await rig.loadThroughCall(a);
        expect(rig.starts, 2);
        expect(rig.failures.rows, isEmpty);
      });
    });
  });

  group('the backstop (Ruling 2F-4)', () {
    test("a call's timeout is its engine's bound, the 5-minute hold and the "
        "30 s margin; a background call's, its bound and the margin; a person "
        "call's (load, loadLinks), the 1-hour ceiling, its backstop being the "
        "runtime's own (Ruling 2F-94)", () async {
      expect(kCloudStreamHold, const Duration(minutes: 5));
      expect(kCloudStreamMargin, const Duration(seconds: 30));
      final rig = cloudStreamRig(lane: 3);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final calls = [
          rig.search(a, engineBound: const Duration(seconds: 60)),
          rig.search(
            a,
            method: 'loadLinks',
            priority: CallPriority.sources,
            engineBound: const Duration(seconds: 30),
          ),
          rig.search(
            a,
            priority: CallPriority.background,
            engineBound: const Duration(seconds: 60),
          ),
        ];
        for (final method in ['search', 'loadLinks', 'search']) {
          (await rig.next(method)).answer(<String, Object?>{});
        }
        await Future.wait(calls);
        final made = rig.scheduler.calls.skip(1).toList();
        expect(kCloudStreamPersonCeiling, const Duration(hours: 1));
        expect(
          [for (final call in made) call.timeout],
          const [
            Duration(seconds: 390),
            kCloudStreamPersonCeiling,
            Duration(seconds: 90),
          ],
        );
        expect(
          [for (final call in made) call.priority],
          [
            CallPriority.onScreen,
            CallPriority.sources,
            CallPriority.background,
          ],
        );
      });
    });

    test('a call whose engine answers after 4 minutes of a paused clock is '
        'not timed out', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final call = rig.search(a);
        final search = await rig.next('search');
        expect(
          rig.time.pending,
          contains(const Duration(seconds: 390)),
          reason: "the backstop is on the rig's clock",
        );
        await rig.time.advance(const Duration(minutes: 4));
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        search.answer({
          'items': ['late, but in time'],
        });
        expect(await call, {
          'items': ['late, but in time'],
        });
      });
    });

    test('at its backstop a call fails ExtensionTimedOut, and its request is '
        'cancelled in the engine, which frees the slot', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final ends = failureOf(
          rig.search(
            a,
            priority: CallPriority.background,
            engineBound: const Duration(seconds: 60),
          ),
        );
        final search = await rig.next('search');
        await rig.time.advance(const Duration(seconds: 89));
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        await rig.time.advance(const Duration(seconds: 1));
        expect(
          await ends,
          isA<ExtensionTimedOut>().having(
            (f) => f.after,
            'after',
            const Duration(seconds: 90),
          ),
        );
        expect((await rig.next('cancel')).params, {'id': search.id});
        expect(search.answered, isTrue, reason: 'the engine ended it');
        final next = rig.search(a);
        (await rig.next('search')).answer({'next': true});
        expect(await next, {'next': true});
      });
    });

    test("a person call's backstop stands still while its plugin's waiting "
        'screen shows a full-screen window, as the engine\'s clock does: held '
        '30 minutes, it neither times out nor closes; once the window goes '
        'it counts again, and ends the call at its bound, while a sibling '
        'under the same scope lives on (Ruling 2F-94)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        await rig.loadThroughCall(b);
        final screens = <CloudStreamUiSession>[];
        final listening = rig.runtime.waitingScreens.listen(screens.add);
        addTearDown(listening.cancel);
        final scope = CallScope();
        final links = failureOf(
          rig.search(
            a,
            method: 'loadLinks',
            priority: CallPriority.sources,
            engineBound: const Duration(seconds: 30),
            scope: scope,
          ),
        );
        final request = await rig.next('loadLinks');
        // Queued behind it on the one slot, under the same scope.
        final sibling = rig
            .search(b, scope: scope)
            .then<Object?>((value) => value, onError: (Object error) => error);
        final path = rig.pathOf(a);
        // A game: the plugin's full-screen window, which the person plays.
        rig.engine
          ..emit({
            'event': 'uiOpened',
            'session': 1,
            'plugin': path,
            'why': 'waiting',
          })
          ..emit({
            'event': 'ui',
            'session': 1,
            'plugin': path,
            'windows': [
              {...uiWindow('Game', kind: 'dialog'), 'fullScreen': true},
            ],
          });
        await rig.eventually(
          () => screens.isNotEmpty && screens.single.windows.isNotEmpty,
        );
        await rig.time.advance(const Duration(minutes: 30));
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        expect(rig.requestsOf('closeUi'), isEmpty);
        expect(screens.single.closed, isFalse);
        expect(request.answered, isFalse);
        // The game ends: its window goes, and the backstop counts again.
        rig.engine.emit({
          'event': 'ui',
          'session': 1,
          'plugin': path,
          'windows': [uiWindow('Pick a server')],
        });
        await rig.eventually(() => !screens.single.windows.single.fullScreen);
        await rig.time.advance(const Duration(seconds: 359));
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        await rig.time.advance(const Duration(seconds: 1));
        expect(
          await links,
          isA<ExtensionTimedOut>().having(
            (f) => f.after,
            'after',
            const Duration(seconds: 360),
          ),
        );
        expect((await rig.next('cancel')).params, {'id': request.id});
        expect((await rig.next('closeUi')).params, {
          'session': 1,
          'force': true,
        });
        (await rig.next('search', path: rig.pathOf(b))).answer({'b': true});
        expect(await sibling, {'b': true});
      });
    });

    test("a full-screen window of an app-opened screen holds a person call's "
        "backstop too, as the engine's clock is held for any of its plugin's "
        'screens: a settings screen held 30 minutes holds a running load, '
        'which then counts again to its bound (Ruling 2F-99)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final settings = await rig.runtime.openSettings(a);
        final details = failureOf(rig.search(a, method: 'load'));
        final request = await rig.next('load');
        rig.engine.emit({
          'event': 'ui',
          'session': settings.id,
          'plugin': path,
          'windows': [
            {...uiWindow('Sign in', kind: 'dialog'), 'fullScreen': true},
          ],
        });
        await rig.eventually(() => settings.windows.single.fullScreen);
        await rig.time.advance(const Duration(minutes: 30));
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        expect(request.answered, isFalse);
        rig.engine.emit({
          'event': 'ui',
          'session': settings.id,
          'plugin': path,
          'windows': [uiWindow('Settings')],
        });
        await rig.eventually(() => !settings.windows.single.fullScreen);
        await rig.time.advance(const Duration(seconds: 389));
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        await rig.time.advance(const Duration(seconds: 1));
        expect(
          await details,
          isA<ExtensionTimedOut>().having(
            (f) => f.after,
            'after',
            const Duration(seconds: 390),
          ),
        );
        expect((await rig.next('cancel')).params, {'id': request.id});
        await rig.settle();
        expect(
          rig.requestsOf('closeUi'),
          isEmpty,
          reason: "the app's screen is no waiting screen (Ruling 2F-96)",
        );
        expect(settings.closed, isFalse);
      });
    });

    for (final (jump, how) in [
      (const Duration(hours: 1), 'forward ends it no sooner'),
      (const Duration(hours: -1), 'back ends it no later'),
    ]) {
      test("a person call's backstop counts monotonic time: a jump of the wall "
          'clock $how, as on a TV box with no real-time clock, which jumps '
          'at its network sync (Ruling 2F-99)', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          final path = rig.pathOf(a);
          final screens = <CloudStreamUiSession>[];
          final listening = rig.runtime.waitingScreens.listen(screens.add);
          addTearDown(listening.cancel);
          // The engine's bound of 60 s: 390 s with the hold and the margin.
          final details = failureOf(rig.search(a, method: 'load'));
          final request = await rig.next('load');
          await rig.time.advance(const Duration(seconds: 100));
          rig.time.jumpWall(jump);
          // A full-screen window holds it a minute; 290 s are left after.
          rig.engine
            ..emit({
              'event': 'uiOpened',
              'session': 1,
              'plugin': path,
              'why': 'waiting',
            })
            ..emit({
              'event': 'ui',
              'session': 1,
              'plugin': path,
              'windows': [
                {...uiWindow('Game', kind: 'dialog'), 'fullScreen': true},
              ],
            });
          await rig.eventually(
            () => screens.isNotEmpty && screens.single.windows.isNotEmpty,
          );
          await rig.time.advance(const Duration(minutes: 1));
          rig.engine.emit({
            'event': 'ui',
            'session': 1,
            'plugin': path,
            'windows': [uiWindow('Pick a server')],
          });
          await rig.eventually(() => !screens.single.windows.single.fullScreen);
          await rig.settle();
          expect(rig.requestsOf('cancel'), isEmpty, reason: 'not early');
          await rig.time.advance(const Duration(seconds: 289));
          await rig.settle();
          expect(rig.requestsOf('cancel'), isEmpty);
          await rig.time.advance(const Duration(seconds: 1));
          expect((await rig.next('cancel')).params, {'id': request.id});
          expect(
            await details,
            isA<ExtensionTimedOut>().having(
              (f) => f.after,
              'after',
              const Duration(seconds: 390),
            ),
          );
        });
      });
    }

    test('a waiting screen that shows no full-screen window leaves the clock '
        'of a load or a loadLinks running: the bound, the hold and the margin '
        'end it, and its screen (Ruling 2F-94)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        final screens = <CloudStreamUiSession>[];
        final listening = rig.runtime.waitingScreens.listen(screens.add);
        addTearDown(listening.cancel);
        final links = failureOf(
          rig.search(
            a,
            method: 'loadLinks',
            priority: CallPriority.sources,
            engineBound: const Duration(seconds: 30),
          ),
        );
        final request = await rig.next('loadLinks');
        rig.engine.emit({
          'event': 'uiOpened',
          'session': 1,
          'plugin': rig.pathOf(a),
          'why': 'waiting',
        });
        await rig.eventually(() => screens.isNotEmpty);
        await rig.time.advance(const Duration(seconds: 359));
        await rig.settle();
        expect(
          rig.requestsOf('cancel'),
          isEmpty,
          reason: "not a background call's 60 s",
        );
        expect(screens.single.closed, isFalse);
        await rig.time.advance(const Duration(seconds: 1));
        expect(
          await links,
          isA<ExtensionTimedOut>().having(
            (f) => f.after,
            'after',
            const Duration(seconds: 360),
          ),
        );
        expect((await rig.next('cancel')).params, {'id': request.id});
        expect((await rig.next('closeUi')).params, {
          'session': 1,
          'force': true,
        });
        expect(rig.scheduler.calls.single.timeout, kCloudStreamPersonCeiling);
      });
    });
  });

  // Task 4B-10: the player asks for the next episode's links while this one
  // still plays, and nothing may come up over the picture for it.
  group(
    'a load or a loadLinks in the background is nobody\'s to wait for:',
    () {
      for (final method in ['load', 'loadLinks']) {
        test(
          '$method tells the engine so, and has the bound and the margin of a '
          'background call; the same one asked for by a person does '
          'not',
          () async {
            final rig = cloudStreamRig(lane: 2);
            await rig.run(() async {
              final a = rig.register('A');
              final ahead = rig.search(
                a,
                method: method,
                priority: CallPriority.background,
              );
              final quiet = await rig.next(method);
              expect(quiet.params['ahead'], isTrue);
              expect(
                rig.scheduler.calls.single.timeout,
                const Duration(seconds: 60) + kCloudStreamMargin,
              );
              expect(rig.runtime.personWaiting, isFalse);

              final asked = rig.search(
                a,
                method: method,
                priority: CallPriority.sources,
              );
              final own = await rig.next(method);
              expect(own.params, isNot(contains('ahead')));
              expect(
                rig.scheduler.calls.last.timeout,
                kCloudStreamPersonCeiling,
              );
              expect(rig.runtime.personWaiting, isTrue);
              own.answer(<String, Object?>{});
              await asked;
              expect(
                rig.runtime.personWaiting,
                isFalse,
                reason: 'only the quiet',
              );
              quiet.answer(<String, Object?>{});
              await ahead;
            });
          },
        );
      }

      test(
        'one that ran out of time, or found nothing, is nothing to remember: '
        'a person who gets there is asked for anew, and no failure is '
        'kept',
        () async {
          final rig = cloudStreamRig();
          await rig.run(() async {
            final a = rig.register('A');
            Future<Object?> links(CallPriority priority) =>
                rig.search(a, method: 'loadLinks', priority: priority);
            final late = failureOf(links(CallPriority.background));
            (await rig.next(
              'loadLinks',
            )).fail('java.util.concurrent.TimeoutException', 'links timed out');
            expect(await late, isA<ExtensionTimedOut>());
            final none = links(CallPriority.background);
            (await rig.next('loadLinks')).answer(<String, Object?>{});
            expect(await none, isEmpty);

            final asked = links(CallPriority.sources);
            final own = await rig.next('loadLinks');
            expect(own.params, isNot(contains('ahead')));
            own.answer(<String, Object?>{'a': 1});
            expect(await asked, {'a': 1});
            expect(rig.failures.rows, isEmpty);
            expect(rig.loads, hasLength(1), reason: 'and it stays loaded');
          });
        },
      );

      test('a search is no person\'s anyway, and says nothing', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          final search = rig.search(a, priority: CallPriority.background);
          final request = await rig.next('search');
          expect(request.params, isNot(contains('ahead')));
          request.answer(<String, Object?>{});
          await search;
        });
      });

      test(
        'one that is given up closes the screen that an engine which '
        'doesn\'t know the word has opened for it, but not a person\'s',
        () async {
          final rig = cloudStreamRig(lane: 2);
          await rig.run(() async {
            final a = rig.register('A');
            Future<void> opened(int session) async {
              rig.engine.emit({
                'event': 'uiOpened',
                'session': session,
                'plugin': rig.pathOf(a),
                'why': 'waiting',
              });
              await rig.heardEvents();
            }

            Future<void> aheadGivenUp({required int session}) async {
              final scope = CallScope();
              final left = failureOf(
                rig.search(
                  a,
                  method: 'loadLinks',
                  priority: CallPriority.background,
                  scope: scope,
                ),
              );
              await rig.next('loadLinks');
              await opened(session);
              scope.cancel();
              expect(await left, isA<ExtensionCancelled>());
            }

            await aheadGivenUp(session: 7);
            expect((await rig.next('closeUi')).params, {
              'session': 7,
              'force': true,
            });

            final asked = rig.search(
              a,
              method: 'load',
              priority: CallPriority.sources,
            );
            final own = await rig.next('load');
            await aheadGivenUp(session: 8);
            own.answer(<String, Object?>{});
            await asked;
            expect(rig.requestsOf('closeUi'), hasLength(1));
          });
        },
      );

      test('the screen of a person\'s call closes as they give up, whatever is '
          'asked for ahead of time in its plugin', () async {
        final rig = cloudStreamRig(lane: 2);
        await rig.run(() async {
          final a = rig.register('A');
          final ahead = rig.search(
            a,
            method: 'loadLinks',
            priority: CallPriority.background,
          );
          final quiet = await rig.next('loadLinks');
          final scope = CallScope();
          final left = failureOf(rig.search(a, method: 'load', scope: scope));
          await rig.next('load');
          rig.engine.emit({
            'event': 'uiOpened',
            'session': 7,
            'plugin': rig.pathOf(a),
            'why': 'waiting',
          });
          await rig.heardEvents();
          scope.cancel();
          expect(await left, isA<ExtensionCancelled>());
          expect((await rig.next('closeUi')).params, {
            'session': 7,
            'force': true,
          });
          quiet.answer(<String, Object?>{});
          await ahead;
        });
      });
    },
  );

  group('cancel', () {
    test(
      "a person call's cancel sends cancel{id} and force-closes its plugin's "
      "waiting screen, and the lane's slot is free within the cancel grace",
      () async {
        final rig = cloudStreamRig(lane: 1);
        await rig.run(() async {
          final a = rig.register('A');
          final b = rig.register('B');
          await rig.loadThroughCall(b);
          final scope = CallScope();
          final ends = failureOf(rig.search(a, method: 'load', scope: scope));
          final search = await rig.next('load', path: rig.pathOf(a));
          rig.engine
            ..emit({
              'event': 'uiOpened',
              'session': 7,
              'plugin': rig.pathOf(a),
              'why': 'waiting',
            })
            ..emit({
              'event': 'uiOpened',
              'session': 8,
              'plugin': rig.pathOf(b),
              'why': 'waiting',
            });
          await rig.heardEvents();
          final watch = Stopwatch()..start();
          scope.cancel();
          expect(await ends, isA<ExtensionCancelled>());
          expect((await rig.next('cancel')).params, {'id': search.id});
          expect((await rig.next('closeUi')).params, {
            'session': 7,
            'force': true,
          });
          final next = rig.search(b);
          (await rig.next('search', path: rig.pathOf(b))).answer({'ok': true});
          expect(await next, {'ok': true});
          expect(
            watch.elapsed,
            lessThan(const Duration(seconds: 2)),
            reason: 'well within the 10 s grace',
          );
          await rig.settle();
          expect(rig.requestsOf('closeUi'), hasLength(1), reason: "B's stays");
        });
      },
    );

    test('a cancel the engine answers false, as one that overtook its '
        'request does, goes once more after 100 ms', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.cancelsOvertaken = 1;
        final scope = CallScope();
        final ends = failureOf(rig.search(a, scope: scope));
        final search = await rig.next('search');
        scope.cancel();
        expect(await ends, isA<ExtensionCancelled>());
        final first = await rig.next('cancel');
        final again = await rig.next('cancel');
        expect(
          again.at - first.at,
          greaterThan(const Duration(milliseconds: 80)),
        );
        expect(again.params, {'id': search.id});
        expect(search.answered, isTrue, reason: 'the second one ended it');
        await rig.settle();
        expect(rig.requestsOf('cancel'), hasLength(2));
      });
    });

    test(
      "a cancel overtaken twice is let be: its slot frees at the scheduler's "
      "grace for another plugin's call, while its request runs on and keeps "
      'its plugin in use until it ends',
      () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          final b = rig.register('B');
          await rig.loadThroughCall(b);
          rig.cancelsOvertaken = 2;
          final scope = CallScope();
          final ends = failureOf(rig.search(a, scope: scope));
          final search = await rig.next('search', path: rig.pathOf(a));
          scope.cancel();
          expect(await ends, isA<ExtensionCancelled>());
          await rig.next('cancel');
          await rig.next('cancel');
          final queued = rig.search(b);
          bool queuedWaits() =>
              rig
                  .requestsOf('search')
                  .where((r) => r.path == rig.pathOf(b))
                  .length ==
              1;
          await Future<void>.delayed(const Duration(milliseconds: 300));
          expect(rig.requestsOf('cancel'), hasLength(2), reason: 'no third');
          expect(queuedWaits(), isTrue, reason: "A's run holds the one slot");
          await rig.time.advance(const Duration(seconds: 9));
          await rig.settle();
          expect(queuedWaits(), isTrue, reason: 'still within the grace');
          await rig.time.advance(const Duration(seconds: 1));
          (await rig.next(
            'search',
            path: rig.pathOf(b),
          )).answer({'next': true});
          expect(await queued, {'next': true});
          expect(search.answered, isFalse, reason: "A's request runs on");
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.eventually(() => rig.requestsOf('gc').isNotEmpty);
          expect(rig.unloads, [rig.pathOf(b)], reason: 'A is still in use');
          await rig.time.advance(const Duration(minutes: 11));
          await rig.settle();
          expect(rig.unloads, [rig.pathOf(b)], reason: 'the idle tick keeps A');
          search.answer({'late': true});
          await rig.settle();
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.eventually(() => rig.unloads.length == 2);
          expect(rig.unloads, [
            rig.pathOf(b),
            rig.pathOf(a),
          ], reason: 'A is free once its request ended');
        });
      },
    );

    test("a cancel while a call waits for its plugin's load ends the call at "
        'once, outside the lane, and the load goes on', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.heldLoads.add(rig.pathOf(a));
        final scope = CallScope();
        final ends = failureOf(rig.search(a, scope: scope));
        final load = await rig.next('loadPlugin');
        scope.cancel();
        expect(await ends, isA<ExtensionCancelled>());
        expect(
          rig.scheduler.calls,
          isEmpty,
          reason: 'it never reached the lane',
        );
        await rig.settle();
        expect(load.answered, isFalse, reason: 'the load goes on');
        expect(rig.requestsOf('cancel'), isEmpty);
        rig.answerLoad(load);
        await rig.loadThroughCall(a);
        expect(rig.loads, [rig.pathOf(a)], reason: 'it served the next call');
      });
    });

    test(
      'a call cancelled while it waits in the queue ends there, and its '
      'plugin is in use no longer: critical pressure then unloads it',
      () async {
        final rig = cloudStreamRig(lane: 1);
        await rig.run(() async {
          final a = rig.register('A');
          final b = rig.register('B');
          await rig.loadThroughCall(a);
          await rig.loadThroughCall(b);
          final running = rig.search(b);
          final held = await rig.next('search', path: rig.pathOf(b));
          final scope = CallScope();
          final queued = failureOf(rig.search(a, scope: scope));
          await rig.eventually(
            () => rig.scheduler.stats.queued(ExtensionLane.cloudstream) == 1,
          );
          scope.cancel();
          expect(await queued, isA<ExtensionCancelled>());
          expect(rig.scheduler.stats.queued(ExtensionLane.cloudstream), 0);
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.eventually(() => rig.requestsOf('gc').isNotEmpty);
          expect(rig.unloads, [rig.pathOf(a)], reason: 'A is free; B runs');
          held.answer(<String, Object?>{});
          await running;
        });
      },
    );
  });

  group('failures', () {
    test('each engine error maps to its typed failure', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        Future<ExtensionFailure> failing(
          String type,
          String message, {
          Duration bound = const Duration(seconds: 60),
        }) async {
          final ends = failureOf(rig.search(a, engineBound: bound));
          (await rig.next('search')).fail(type, message);
          return ends;
        }

        expect(
          await failing(
            'java.util.concurrent.TimeoutException',
            'search timed out',
            bound: const Duration(seconds: 45),
          ),
          isA<ExtensionTimedOut>()
              .having((f) => f.after, 'after', const Duration(seconds: 45))
              .having((f) => f.extension, 'extension', a),
        );
        expect(
          await failing('Cancelled', 'the app cancelled it'),
          isA<ExtensionCancelled>(),
        );
        final failed = await failing(
          'java.io.IOException',
          'GET https://a.test/watch?token=s3cret failed',
        );
        expect(failed, isA<ExtensionFailed>());
        expect(failed.message, 'GET https://a.test/… failed');
        expect('$failed', isNot(contains('s3cret')));
        final unreadable = failureOf(rig.search(a, parse: _unreadable));
        (await rig.next('search')).answer({'token': 'hunter2'});
        final parse = await unreadable;
        expect(
          parse,
          isA<ExtensionFailed>().having(
            (f) => f.message,
            'message',
            "the engine's answer could not be read (FormatException)",
          ),
        );
        expect('$parse', isNot(contains('hunter2')));
        expect(rig.failures.rows, isEmpty, reason: 'calls write no rows');
        expect(rig.unloads, isEmpty);
      });
    });

    test('an out-of-memory error is ExtensionOutOfMemory at its limit, and '
        'writes one load row with the app version and unloads its plugin once '
        'its call ends, though the engine tells it as an event too', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final ends = failureOf(rig.search(a));
        final search = await rig.next('search');
        rig.engine.emit({
          'event': 'outOfMemory',
          'plugin': rig.pathOf(a),
          'where': 'call',
          'maxMemoryMb': 512,
          'usedMemoryMb': 510,
        });
        await rig.heardEvents();
        await rig.eventually(() => rig.failures.rows.isNotEmpty);
        await rig.settle();
        expect(rig.unloads, isEmpty, reason: 'its call still runs');
        search.fail(
          'java.lang.OutOfMemoryError',
          'Java heap space',
          outOfMemory: true,
          maxMemoryMb: 512,
        );
        final failure = await ends;
        expect(
          failure,
          isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limit', 512),
        );
        await rig.eventually(() => rig.unloads.isNotEmpty);
        await rig.heardEvents();
        await rig.settle();
        expect(rig.unloads, [rig.pathOf(a)]);
        expect(rig.failures.rows, hasLength(1));
        final row = rig.failures.rows.single;
        expect(row.id, a);
        expect(row.kind, ExtensionFailureKinds.load);
        expect(row.app, kRigAppVersion);
        expect(
          row.message,
          'unexpected: [memory] The extension ran out of memory '
          '(limit 512 MB).',
        );
        // Remembered (Ruling 2F-30): the next call fails at once, with it.
        final again = failureOf(rig.search(a));
        await rig.settle();
        expect(rig.loads, [rig.pathOf(a)], reason: 'not loaded again');
        expect(await again, same(failure));
        await rig.runtime.reloadAfresh(a);
        await rig.loadThroughCall(a);
        expect(rig.requestsOf('reloadPlugin'), hasLength(1));
      });
    });

    test("an OutOfMemoryError the engine didn't mark takes the heap's last "
        'known limit, from hello or memory(), else 0', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        rig.helloMaxMemoryMb = null;
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        Future<ExtensionFailure> outOfMemory() async {
          final ends = failureOf(rig.search(a));
          (await rig.next('search'))
              .fail('java.lang.OutOfMemoryError', 'Java heap space');
          return ends;
        }

        expect(
          await outOfMemory(),
          isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limit', 0),
        );
        expect(await rig.runtime.memory(), isNotNull);
        await rig.eventually(() => rig.unloads.isNotEmpty);
        // Remembered until a reload (Ruling 2F-30).
        await rig.runtime.reloadAfresh(a);
        expect(
          await outOfMemory(),
          isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limit', 512),
        );
      });
      // Closed before the next rig opens its database, so that drift never
      // sees two alive at once. Its tear-down's close then does nothing: a
      // second close gives the first's, so drift's count of open databases
      // is lowered once (re-review N1).
      final closing = rig.close();
      expect(identical(rig.close(), closing), isTrue);
      await closing;
      final hello = cloudStreamRig();
      await hello.run(() async {
        final a = hello.register('A');
        await hello.loadThroughCall(a);
        final ends = failureOf(hello.search(a));
        (await hello.next('search'))
            .fail('java.lang.OutOfMemoryError', 'Java heap space');
        expect(
          await ends,
          isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limit', 2048),
        );
      });
    });

    test(
      'the outOfMemory event does the same for its plugin, found by its '
      'path whatever its slashes; one naming no plugin is only logged',
      () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register(
            'A',
            path: r'C:\Users\me\cloudstream\plugins\a1b2c3d4e5\A.cs3',
          );
          final b = rig.register('B');
          await rig.loadThroughCall(a);
          await rig.loadThroughCall(b);
          rig.engine
            ..emit({
              'event': 'outOfMemory',
              'plugin': 'C:/Users/me/cloudstream/plugins/a1b2c3d4e5/A.cs3',
              'where': 'thread',
              'maxMemoryMb': 300,
              'usedMemoryMb': 299,
            })
            ..emit({
              'event': 'outOfMemory',
              'plugin': null,
              'where': 'main',
              'maxMemoryMb': 300,
              'usedMemoryMb': 299,
            })
            ..emit({
              'event': 'outOfMemory',
              'plugin': '/elsewhere/Gone.cs3',
              'where': 'thread',
              'maxMemoryMb': 300,
              'usedMemoryMb': 299,
            });
          await rig.eventually(() => rig.unloads.isNotEmpty);
          await rig.heardEvents();
          await rig.settle();
          expect(rig.unloads, [rig.pathOf(a)]);
          final row = rig.failures.rows.single;
          expect(row.id, a);
          expect(row.kind, ExtensionFailureKinds.load);
          expect(row.app, kRigAppVersion);
          expect(
            row.message,
            'unexpected: [memory] The extension ran out of memory '
            '(limit 300 MB).',
          );
          expect(
            rig.logs.where((line) => line.contains('out of memory')),
            hasLength(3),
          );
          final again = failureOf(rig.search(a));
          await rig.settle();
          expect(rig.loads, [
            rig.pathOf(a),
            rig.pathOf(b),
          ], reason: 'not again');
          expect(
            await again,
            isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limit', 300),
            reason: 'remembered, as a call that ran out of memory is',
          );
          await rig.loadThroughCall(b);
          expect(rig.loads, [rig.pathOf(a), rig.pathOf(b)], reason: 'B stays');
        });
      },
    );

    test("an engine's death ends its pending calls ExtensionCrashed('engine'), "
        'and the next call starts a second client', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        final first = failureOf(rig.search(a));
        final second = failureOf(rig.search(b));
        await rig.next('search', path: rig.pathOf(a));
        await rig.next('search', path: rig.pathOf(b));
        expect(rig.time.pending, contains(const Duration(minutes: 1)));
        rig.engine.die(
          'engine exited with code 1:\nGET https://a.test/x?token=s3cret',
        );
        for (final failure in [await first, await second]) {
          expect(failure, isA<ExtensionCrashed>());
          expect(failure.message, 'The extension stopped unexpectedly: engine');
        }
        await rig.eventually(() => rig.reports.isNotEmpty);
        expect(rig.reports.single, startsWith('cs3-engine: '));
        expect(rig.time.pending, isEmpty, reason: 'nothing is loaded now');
        expect([...rig.logs, ...rig.reports].join('\n'), contains('code 1'));
        expect(
          [...rig.logs, ...rig.reports].join('\n'),
          isNot(contains('s3cret')),
        );
        final again = rig.search(a);
        final retry = await rig.next('search', path: rig.pathOf(a));
        expect(retry.engine.number, 2);
        retry.answer({'ok': true});
        expect(await again, {'ok': true});
        expect(rig.starts, 2);
        expect(
          [
            for (final request in rig.engines[1].requests)
              if (request.method == 'loadPlugin') request.path,
          ],
          [rig.pathOf(a)],
        );
      });
    });

    test('an engine that dies while idle, or with only a load pending, is '
        'logged and reported with its exit and its last lines, redacted '
        '(Ruling 2F-32)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine.die(
          'engine exited with code 137:\nGET https://a.test/x?token=s3cret',
        );
        await rig.eventually(() => rig.reports.isNotEmpty);
        expect(rig.reports.single, contains('code 137'));
        expect(rig.reports.single, contains('https://a.test/…'));
        final b = rig.register('B');
        rig.heldLoads.add(rig.pathOf(b));
        final loading = failureOf(rig.search(b));
        await rig.next('loadPlugin', path: rig.pathOf(b));
        rig.engine.die('engine exited with code 9:\nkilled by the system');
        expect(await loading, isA<ExtensionCrashed>());
        await rig.eventually(() => rig.reports.length == 2);
        expect(rig.reports.last, contains('code 9'));
        expect(
          rig.logs.where((line) => line.contains('code 137')),
          hasLength(1),
        );
        expect(rig.logs.where((line) => line.contains('code 9')), hasLength(1));
        expect(
          [...rig.logs, ...rig.reports].join('\n'),
          isNot(contains('s3cret')),
        );
      });
    });

    test("the client worker's death, as against the engine's, ends the "
        "pending calls ExtensionCrashed('engine') too, and the next call "
        "starts a second client; it is the client's to report, so it is "
        'logged here and reported once (Ruling 2F-49)', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        final first = failureOf(rig.search(a));
        final second = failureOf(rig.search(b));
        await rig.next('search', path: rig.pathOf(a));
        await rig.next('search', path: rig.pathOf(b));
        rig.engine.crashWorker();
        for (final failure in [await first, await second]) {
          expect(failure, isA<ExtensionCrashed>());
          expect(failure.message, 'The extension stopped unexpectedly: engine');
        }
        await rig.eventually(
          () => rig.logs.any((line) => line.contains('worker failed')),
        );
        expect(rig.workerErrors.single, contains('a bug in the worker'));
        await rig.settle();
        expect(rig.reports, isEmpty, reason: 'the client reported it');
        await rig.loadThroughCall(a);
        expect(rig.starts, 2);
        expect(rig.engine.number, 2);
      });
    });

    test("the old engine's state and late answers reach nothing of the next "
        "engine's: its waiting screen isn't closed there, and a load given up "
        'on it, answered as it dies, unloads nothing there', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        await rig.loadThroughCall(a);
        rig.engine.emit({
          'event': 'uiOpened',
          'session': 7,
          'plugin': rig.pathOf(a),
          'why': 'waiting',
        });
        await rig.heardEvents();
        rig
          ..heldLoads.add(rig.pathOf(b))
          ..cancelsOvertaken = 2;
        final givenUp = failureOf(rig.search(b));
        final lateLoad = await rig.next('loadPlugin', path: rig.pathOf(b));
        await rig.time.advance(const Duration(minutes: 10));
        expect(await givenUp, isA<ExtensionTimedOut>());
        await rig.next('cancel');
        await rig.next('cancel');
        final old = rig.engine;
        rig.answerLoad(lateLoad);
        old.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        rig.heldLoads.clear();
        // A person call's cancel, which closes its plugin's waiting screens,
        // on its own engine alone (Ruling 2F-96).
        final scope = CallScope();
        final call = failureOf(rig.search(a, method: 'load', scope: scope));
        final search = await rig.next('load', path: rig.pathOf(a));
        expect(search.engine.number, 2);
        scope.cancel();
        expect(await call, isA<ExtensionCancelled>());
        await rig.next('cancel');
        await rig.loadThroughCall(b);
        await rig.loadThroughCall(b);
        await rig.settle();
        final next = rig.engines[1].requests;
        expect(
          [for (final request in next) request.method],
          isNot(anyOf(contains('closeUi'), contains('unloadPlugin'))),
          reason: "session 7 and B's given-up load were the old engine's",
        );
        expect(
          [
            for (final request in next)
              if (request.method == 'loadPlugin') request.path,
          ],
          [rig.pathOf(a), rig.pathOf(b)],
          reason: 'B loaded once there, and stays',
        );
      });
    });

    test('an out-of-memory failure is remembered: a call queued behind it '
        'fails at its slot without reaching the engine, later calls and loads '
        'fail at once, and the unload runs once the running calls end '
        '(Ruling 2F-30)', () async {
      final rig = cloudStreamRig(lane: 1);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final running = failureOf(rig.search(a));
        final search = await rig.next('search');
        final queued = failureOf(rig.search(a, query: 'queued'));
        await rig.eventually(
          () => rig.scheduler.stats.queued(ExtensionLane.cloudstream) == 1,
        );
        search.fail(
          'java.lang.OutOfMemoryError',
          'Java heap space',
          outOfMemory: true,
          maxMemoryMb: 512,
        );
        final failure = await running;
        expect(failure, isA<ExtensionOutOfMemory>());
        await rig.settle();
        expect(
          rig.requestsOf('search'),
          hasLength(2),
          reason: 'the queued call never reached the engine',
        );
        expect(await queued, same(failure));
        await rig.eventually(() => rig.unloads.isNotEmpty);
        expect(rig.unloads, [rig.pathOf(a)]);
        expect(await failureOf(rig.search(a)), same(failure));
        expect(await failureOf(rig.runtime.load(a)), same(failure));
        await rig.settle();
        expect(rig.loads, [rig.pathOf(a)]);
        expect(rig.failures.rows, hasLength(1));
      });
    });

    test('an out-of-memory error that comes before its event, as Android can '
        'order them, still writes one row and sends one unload', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final ends = failureOf(rig.search(a));
        (await rig.next('search')).fail(
          'java.lang.OutOfMemoryError',
          'Java heap space',
          outOfMemory: true,
          maxMemoryMb: 512,
        );
        expect(await ends, isA<ExtensionOutOfMemory>());
        rig.engine.emit({
          'event': 'outOfMemory',
          'plugin': rig.pathOf(a),
          'where': 'call',
          'maxMemoryMb': 512,
          'usedMemoryMb': 500,
        });
        await rig.heardEvents();
        await rig.settle();
        expect(rig.failures.rows, hasLength(1));
        expect(rig.unloads, [rig.pathOf(a)]);
      });
    });

    test('a call whose plugin the engine forgot, after the plugin ran out of '
        'memory, fails with that failure and reloads nothing', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final first = failureOf(rig.search(a, query: 'one'));
        final second = failureOf(rig.search(a, query: 'two'));
        final one = await rig.next('search');
        final two = await rig.next('search');
        one.fail(
          'java.lang.OutOfMemoryError',
          'Java heap space',
          outOfMemory: true,
          maxMemoryMb: 512,
        );
        final failure = await first;
        two.fail(
          'java.lang.IllegalArgumentException',
          "no loaded provider named 'A'",
        );
        expect(await second, same(failure));
        await rig.settle();
        expect(rig.loads, [
          rig.pathOf(a),
        ], reason: 'no reload past the failure');
      });
    });

    test('no loaded provider reloads the plugin once and retries the call '
        'once', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final call = rig.search(a, query: 'again');
        (await rig.next('search')).fail(
          'java.lang.IllegalArgumentException',
          "no loaded provider named 'A'",
        );
        final retry = await rig.next('search');
        expect(retry.params['query'], 'again');
        retry.answer({'ok': true});
        expect(await call, {'ok': true});
        expect(rig.loads, [rig.pathOf(a), rig.pathOf(a)], reason: 'reloaded');
      });
    });

    test('a second no loaded provider fails the call: one reload and one '
        'retry only', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final ends = failureOf(rig.search(a));
        for (var i = 0; i < 2; i++) {
          (await rig.next('search')).fail(
            'java.lang.IllegalArgumentException',
            "no loaded provider named 'A'",
          );
        }
        expect(
          await ends,
          isA<ExtensionFailed>().having(
            (f) => f.message,
            'message',
            "no loaded provider named 'A'",
          ),
        );
        await rig.settle();
        expect(rig.loads, hasLength(2));
        expect(rig.requestsOf('search'), hasLength(3));
      });
    });
  });

  group('signals for the web port', () {
    test(
      'personWaiting is true while a load or a loadLinks is in flight, '
      "from its start: its plugin's load included, as v2 counted it",
      () async {
        final rig = cloudStreamRig(lane: 3);
        await rig.run(() async {
          final a = rig.register('A');
          rig.heldLoads.add(rig.pathOf(a));
          final details = rig.search(a, method: 'load');
          final loadA = await rig.next('loadPlugin');
          expect(rig.runtime.personWaiting, isTrue, reason: 'it waits to load');
          rig.answerLoad(loadA);
          (await rig.next('load')).answer(<String, Object?>{});
          await details;
          expect(rig.runtime.personWaiting, isFalse);
          final search = rig.search(a);
          final searching = await rig.next('search');
          expect(rig.runtime.personWaiting, isFalse);
          final links = rig.search(a, method: 'loadLinks');
          final linking = await rig.next('loadLinks');
          expect(rig.runtime.personWaiting, isTrue);
          linking.answer(<String, Object?>{});
          await links;
          expect(rig.runtime.personWaiting, isFalse);
          searching.answer(<String, Object?>{});
          await search;
        });
      },
    );

    test("checkSourceFor names, by its id, as v2 did, the provider in flight "
        'whose site the address is on, else the only one in flight, else '
        'cs3', () async {
      final rig = cloudStreamRig(lane: 3);
      await rig.run(() async {
        final a = rig.register('A', providers: ['Alpha']);
        final b = rig.register('B', providers: ['Beta']);
        final alpha = CloudStreamProviderId.format(a, 'Alpha');
        final beta = CloudStreamProviderId.format(b, 'Beta');
        expect(alpha, 'cs3:a1b2c3d4e5/A/Alpha');
        expect(rig.runtime.checkSourceFor('https://a.test/x'), 'cs3');
        await rig.loadThroughCall(b);
        rig.heldLoads.add(rig.pathOf(a));
        final one = rig.search(a);
        final loadA = await rig.next('loadPlugin', path: rig.pathOf(a));
        expect(
          rig.runtime.checkSourceFor('https://www.a.test/page'),
          alpha,
          reason: 'in flight while its plugin loads',
        );
        expect(
          rig.runtime.checkSourceFor('https://cdn.elsewhere.test/x'),
          alpha,
          reason: 'the only one in flight',
        );
        final two = rig.search(b);
        final second = await rig.next('search', path: rig.pathOf(b));
        expect(rig.runtime.checkSourceFor('https://b.test/check'), beta);
        expect(
          rig.runtime.checkSourceFor('https://cdn.elsewhere.test/x'),
          'cs3',
        );
        rig.answerLoad(loadA);
        (await rig.next(
          'search',
          path: rig.pathOf(a),
        )).answer(<String, Object?>{});
        second.answer(<String, Object?>{});
        await Future.wait([one, two]);
        expect(rig.runtime.checkSourceFor('https://a.test/x'), 'cs3');
      });
    });
  });

  test("a call leaves the signals when its caller's call ends, though the "
      'engine never answers it; its plugin stays in use until the engine '
      'does (Ruling 2F-96)', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      rig.cancelsOvertaken = 2;
      final scope = CallScope();
      final ends = failureOf(rig.search(a, method: 'load', scope: scope));
      final load = await rig.next('load');
      expect(rig.runtime.personWaiting, isTrue);
      expect(
        rig.runtime.checkSourceFor('https://other.test/x'),
        CloudStreamProviderId.format(a, 'A'),
      );
      scope.cancel();
      expect(await ends, isA<ExtensionCancelled>());
      expect(rig.runtime.personWaiting, isFalse);
      expect(rig.runtime.checkSourceFor('https://other.test/x'), 'cs3');
      await rig.next('cancel');
      await rig.next('cancel');
      await rig.time.advance(const Duration(minutes: 30));
      await rig.settle();
      expect(rig.runtime.personWaiting, isFalse);
      expect(rig.runtime.checkSourceFor('https://other.test/x'), 'cs3');
      rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
      await rig.eventually(() => rig.requestsOf('gc').isNotEmpty);
      expect(rig.unloads, isEmpty, reason: 'its request runs in the engine');
      load.answer(<String, Object?>{});
      await rig.settle();
      rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
      await rig.eventually(() => rig.unloads.isNotEmpty);
      expect(rig.unloads, [rig.pathOf(a)]);
    });
  });

  test('close closes the client and refuses later calls as '
      'ExtensionCancelled', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      await rig.loadThroughCall(a);
      final pending = failureOf(rig.search(a));
      await rig.next('search');
      await rig.runtime.close();
      await rig.eventually(() => rig.engine.closed);
      expect(await pending, isA<ExtensionCancelled>());
      expect(await failureOf(rig.search(a)), isA<ExtensionCancelled>());
      expect(await failureOf(rig.runtime.load(a)), isA<ExtensionCancelled>());
      await rig.settle();
      expect(rig.starts, 1);
    });
  });
}
