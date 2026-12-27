// What may run beside what in one system's catalog (plan 6C-3, R6), in each of
// the four systems: a fetch holds no lock, so a person's action never waits for
// a host, and what was fetched is looked at again before it is written. The
// pairs are those of the table in 6C-3's report, by their numbers there.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_pass_run.dart';

import 'catalog_race_rig.dart';

const _a = 'a.test';
const _b = 'b.test';
const _c = 'c.test';
const _d = 'd.test';

void main() {
  for (final MapEntry(key: name, value: make) in raceRigs.entries) {
    group(name, () {
      late RaceRig rig;
      setUp(() => rig = make());

      group(
        'while a host hangs, a person adds, removes, switches and orders',
        () {
          Future<void> everyAction() async {
            rig.serve(_c);
            await rig.add(_c).timeout(raceLimit);
            await rig.catalog.setEnabled(rig.one(_b), false).timeout(raceLimit);
            await rig.catalog
                .reorderRepositories([rig.at(_c), rig.at(_b), rig.at(_a)])
                .timeout(raceLimit);
            expect(await rig.active(), [_c, _b, _a]);
            await rig.remove(_b).timeout(raceLimit);
            expect(await rig.active(), [_c, _a]);
          }

          test('during a check', () async {
            await rig.seed(_a);
            await rig.seed(_b, position: 1);
            final hold = rig.holdList(_a, version: 2);
            rig.serve(_b);
            final checking = rig.catalog.update(racePass());
            await hold.reached;

            await everyAction();

            // What they did stands, and the check's own repository has its list
            // (A4).
            hold.release();
            final report = await checking;
            expect(report.failures, isEmpty);
            expect(await rig.active(), [_c, _a]);
            expect(await rig.listed(_a), 2);
          });

          test('during an add', () async {
            await rig.seed(_a);
            await rig.seed(_b, position: 1);
            final hold = rig.holdList(_d);
            final adding = rig.add(_d);
            await hold.reached;

            await everyAction();

            hold.release();
            expect((await adding).url, rig.at(_d));
            expect(await rig.active(), [_c, _a, _d]);
          });
        },
      );

      group('a check whose repository was, in the meantime,', () {
        for (final (what, version) in [
          ('its list', 2),
          ('its failure', null),
        ]) {
          test('removed: $what is dropped without a word (A1, A3)', () async {
            await rig.seed(_a);
            final hold = rig.holdList(_a, version: version);
            final steps = <CatalogStep>[];
            final checking = rig.catalog.update(racePass(steps: steps));
            await hold.reached;
            await rig.remove(_a);
            final before = await rig.everything();
            hold.release();

            expect(reported(await checking), nothingReported);
            expect(await rig.everything(), before);
            expect(steps.whereType<CatalogItemStep>(), isEmpty);
          });

          test("removed and added again: the add's list stays, and $what is "
              'dropped (A2, A3)', () async {
            rig.clockStands = true;
            await rig.seed(_a);
            final hold = rig.holdList(_a, version: version, then: 3);
            final checking = rig.catalog.update(racePass());
            await hold.reached;
            await rig.remove(_a);
            await rig.add(_a);
            final before = await rig.everything();
            hold.release();

            expect(reported(await checking), nothingReported);
            expect(await rig.everything(), before);
            expect(await rig.listed(_a), 3);
            expect((await rig.row(_a))!.lastError, isNull);
          });
        }
      });

      group('an add whose address is, in the meantime,', () {
        /// [error] says that [_a] is there already, and names it.
        void expectNamed(Object error) => expect(
          error,
          isA<CatalogAlreadyAdded>()
              .having((error) => error.url, 'url', rig.at(_a))
              .having((error) => error.name, 'name', rig.nameOf(_a)),
        );

        // Two adds of one address in Stremio's runtime are one request, so
        // there the second can't be faster, and the order is that at the lock.
        if (name != 'Stremio') {
          test('added by one that was faster: one repository, and one "already '
              'added" that names it (C1)', () async {
            final hold = rig.holdList(_a, version: 2);
            final first = raceError(rig.add(_a));
            await hold.reached;
            final second = await rig.add(_a);
            final before = await rig.everything();
            hold.release();

            expectNamed(await first);
            expect(second.url, rig.at(_a));
            expect(await rig.everything(), before);
            expect(await rig.active(), [_a]);
            expect(await rig.listed(_a), 1);
          });

          test('added and removed: the removal stands (C2)', () async {
            final hold = rig.holdList(_a);
            final first = raceError(rig.add(_a));
            await hold.reached;
            await rig.add(_a);
            await rig.remove(_a);
            final before = await rig.everything();
            hold.release();

            expect(await first, isA<ExtensionCancelled>());
            expect(await rig.everything(), before);
            expect(await rig.active(), isEmpty);
          });
        } else {
          test('added by one that waited to be written before it: the same '
              '(C1)', () async {
            rig.serve(_a);
            final lock = await rig.holdLock();
            final first = rig.add(_a);
            await lockAwaited();
            final second = raceError(rig.add(_a));
            await lockAwaited(2);
            lock.release();

            expect((await first).url, rig.at(_a));
            expectNamed(await second);
            expect(await rig.active(), [_a]);
            expect(await rig.listed(_a), 1);
          });

          test('added and removed by two that waited to be written before it: '
              'the removal stands (C2)', () async {
            rig.serve(_a);
            final lock = await rig.holdLock();
            final first = rig.add(_a);
            await lockAwaited();
            final removing = rig.remove(_a);
            await lockAwaited(2);
            final second = raceError(rig.add(_a));
            await lockAwaited(3);
            lock.release();

            await first;
            await removing;
            expect(await second, isA<ExtensionCancelled>());
            expect(await rig.active(), isEmpty);
          });
        }

        test('there already: it is named, and nobody is asked', () async {
          await rig.seed(_a);
          expectNamed(await raceError(rig.add(_a)));
          expect(rig.asked, isEmpty);
        });
      });

      group('an add that is cancelled writes nothing (C3)', () {
        test('while it fetches', () async {
          final hold = rig.holdList(_a);
          final scope = CallScope();
          final adding = raceError(rig.add(_a, scope: scope));
          await hold.reached;
          scope.cancel();
          expect(await adding, isA<ExtensionCancelled>());
          expect(await rig.everything(), isEmpty);
        });

        test('while its build waits for its turn', () async {
          final gate = await holdGate();
          rig.serve(_a);
          final scope = CallScope();
          final adding = raceError(rig.add(_a, scope: scope));
          await gateAwaited();
          scope.cancel();
          gate.release();
          expect(await adding, isA<ExtensionCancelled>());
          expect(await rig.everything(), isEmpty);
        });

        test('while it waits to be written', () async {
          rig.serve(_a);
          final lock = await rig.holdLock();
          final scope = CallScope();
          final adding = raceError(rig.add(_a, scope: scope));
          await lockAwaited();
          scope.cancel();
          lock.release();
          expect(await adding, isA<ExtensionCancelled>());
          expect(await rig.everything(), isEmpty);
        });
      });

      test(
        'one list is built at a time, of an add and a pass too (H1)',
        () async {
          await rig.seed(_a);
          rig
            ..serve(_a, version: 2)
            ..serve(_b);
          final gate = await holdGate();
          final checking = rig.catalog.update(racePass());
          final adding = rig.add(_b);
          await gateAwaited(2);
          expect(await rig.listed(_a), 1);
          expect(await rig.active(), [_a]);
          gate.release();
          await checking;
          await adding;
          expect(await rig.listed(_a), 2);
          expect(await rig.active(), [_a, _b]);
        },
      );

      group('a pass', () {
        test('writes each check by itself, tells of it once it is written, and '
            'keeps it when it is stopped', () async {
          await rig.seed(_a);
          await rig.seed(_b, position: 1);
          rig.serve(_a, version: 2);
          final hold = rig.holdList(_b, version: 2);
          final scope = CallScope();
          final steps = <CatalogStep>[];
          final written = <int?>[];
          final checking = rig.catalog.update(
            CatalogPass(
              scope: scope,
              priority: CallPriority.background,
              beforeStep: () async => true,
              onStep: (step) {
                steps.add(step);
                unawaited(rig.listed(_a).then(written.add));
              },
            ),
          );
          await hold.reached;
          expect(await rig.listed(_a), 2);
          expect(steps.whereType<CatalogChecked>(), const [
            CatalogChecked(0, 2),
            CatalogChecked(1, 2),
          ]);
          final told = steps.length;
          scope.cancel();

          final report = await checking;
          expect(report.stopped, isTrue);
          expect(report.failures, isEmpty);
          expect(await rig.listed(_a), 2);
          expect(await rig.listed(_b), 1);
          expect((await rig.row(_b))!.lastError, isNull);
          // Nothing is told after a cancel.
          expect(steps, hasLength(told));
          expect(written.first, 1);
          expect(written.last, 2);
        });

        test('that is cancelled while a check waits to be written writes '
            'nothing of it', () async {
          await rig.seed(_a);
          rig.serve(_a, version: 2);
          final lock = await rig.holdLock();
          final scope = CallScope();
          final checking = rig.catalog.update(racePass(scope: scope));
          await lockAwaited();
          final before = await rig.everything();
          scope.cancel();
          lock.release();
          expect((await checking).stopped, isTrue);
          expect(await rig.everything(), before);
        });

        test('that is told to stop between two repositories leaves the rest, '
            'and asks nobody else', () async {
          await rig.seed(_a);
          await rig.seed(_b, position: 1);
          rig
            ..serve(_a, version: 2)
            ..serve(_b, version: 2);
          final report = await rig.catalog.update(
            racePass(beforeStep: () async => rig.sentTo(rig.listAt(_a)) == 0),
          );
          expect(report.stopped, isTrue);
          expect(await rig.listed(_a), 2);
          expect(await rig.listed(_b), 1);
          expect(rig.asked, [_a]);
        });

        test('tells its steps in order, and none once it has ended', () async {
          await rig.seed(_a);
          await rig.seed(_b, position: 1);
          rig
            ..serve(_a)
            ..breakDown(_b);
          final steps = <CatalogStep>[];
          final report = await rig.catalog.update(racePass(steps: steps));
          expect(report.failures, hasLength(1));
          expect(steps, const [
            CatalogChecked(0, 2),
            CatalogChecked(1, 2),
            CatalogChecked(2, 2),
          ]);
          await pumpEventQueue();
          expect(steps, hasLength(3));
        });

        test('goes on when its listener throws', () async {
          await rig.seed(_a);
          rig.serve(_a, version: 2);
          var told = 0;
          final report = await rig.catalog.update(
            CatalogPass(
              scope: CallScope(),
              priority: CallPriority.background,
              beforeStep: () async => true,
              onStep: (_) {
                told++;
                throw StateError('the listener is gone');
              },
            ),
          );
          expect(told, greaterThanOrEqualTo(2));
          expect(report.stopped, isFalse);
          expect(report.failures, isEmpty);
          expect(await rig.listed(_a), 2);
        });

        test('cancelled before it begins asks nobody', () async {
          await rig.seed(_a);
          rig.serve(_a, version: 2);
          final steps = <CatalogStep>[];
          final report = await rig.catalog.update(
            racePass(
              scope: CallScope()..cancel(),
              steps: steps,
              beforeStep: () async => false,
            ),
          );
          expect(report.stopped, isTrue);
          expect(rig.asked, isEmpty);
          expect(steps, isEmpty);
        });
      });

      group('one repository', () {
        test('is checked alone', () async {
          await rig.seed(_a);
          await rig.seed(_b, position: 1);
          rig
            ..serve(_a, version: 2)
            ..serve(_b, version: 2);
          final steps = <CatalogStep>[];
          final report = await rig.catalog.update(
            racePass(reach: CatalogReachOne(rig.at(_b)), steps: steps),
          );
          expect(report.failures, isEmpty);
          expect(rig.asked, [_b]);
          expect(await rig.listed(_a), 1);
          expect(await rig.listed(_b), 2);
          expect(steps.whereType<CatalogChecked>(), const [
            CatalogChecked(0, 1),
            CatalogChecked(1, 1),
          ]);
        });

        test('that is no longer there is not asked', () async {
          await rig.seed(_a);
          await rig.seed(_b, position: 1);
          await rig.remove(_b);
          rig
            ..serve(_a, version: 2)
            ..serve(_b, version: 2);
          final before = [
            for (final one in await rig.everything())
              // Any pass of Stremio's forgets what was removed (6G-R8).
              if (rig is! StremioRace ||
                  one is! ({ExtensionRepository row, String? listingJson}) ||
                  one.row.state == raceActive)
                one,
          ];
          final steps = <CatalogStep>[];
          for (final url in [rig.at(_b), rig.at(_c)]) {
            final report = await rig.catalog.update(
              racePass(reach: CatalogReachOne(url), steps: steps),
            );
            expect(reported(report), nothingReported);
          }
          expect(rig.asked, isEmpty);
          expect(await rig.everything(), before);
          expect(steps, const [CatalogChecked(0, 0), CatalogChecked(0, 0)]);
        });
      });

      test('a host that answers was reached, whatever it says: one is out of '
          'reach when no answer came', () async {
        for (final (index, host) in [_a, _b, _c].indexed) {
          await rig.seed(host, position: index);
          rig.serveTheRest(host);
        }
        rig
          ..breakDown(_a)
          ..route(rig.listAt(_b), () async => '<!doctype html><p>Moved</p>')
          ..route(
            rig.listAt(_c),
            () async => throw const ExtensionHttpException(
              'no route',
              connectionFailed: true,
              reason: ExtensionHttpReason.refused,
            ),
          );
        for (final (reach, counts, nothing) in [
          (const CatalogReachAll(), (3, 3, 1), false),
          (CatalogReachOne(rig.at(_a)), (1, 1, 0), false),
          (CatalogReachOne(rig.at(_b)), (1, 1, 0), false),
          (CatalogReachOne(rig.at(_c)), (1, 1, 1), true),
        ]) {
          final report = await rig.catalog.update(racePass(reach: reach));
          expect((
            report.checked,
            report.failures.length,
            report.unreached,
          ), counts);
          expect(report.reachedNothing, nothing);
        }
      });

      group('the unread lists', () {
        /// One read, three nobody has read.
        Future<void> seedFour() async {
          await rig.seed(_a);
          await rig.seed(_b, version: null, position: 1);
          await rig.seed(_c, version: null, position: 2);
          await rig.seed(_d, version: null, position: 3);
        }

        test(
          'are read in order, one that fails among them, and no other',
          () async {
            await seedFour();
            rig
              ..serve(_a, version: 2)
              ..serve(_b)
              ..breakDown(_c)
              ..serve(_d);
            final steps = <CatalogStep>[];
            final report = await rig.catalog.update(
              racePass(reach: CatalogReachUnread(), steps: steps),
            );
            expect(rig.asked, [_b, _c, _d]);
            expect(await rig.listed(_a), 1);
            expect(await rig.listed(_b), 1);
            expect(await rig.listed(_c), isNull);
            expect((await rig.row(_c))!.lastError, isNotNull);
            expect(await rig.listed(_d), 1);
            expect(report.failures, hasLength(1));
            // It reads: there is no news to tell.
            expect(report.updated, isEmpty);
            expect(report.newPlugins, isEmpty);
            expect(steps, const [
              CatalogChecked(0, 3),
              CatalogChecked(1, 3),
              CatalogChecked(2, 3),
              CatalogChecked(3, 3),
            ]);
          },
        );

        test('the one asked for comes first', () async {
          await seedFour();
          for (final host in [_b, _c, _d]) {
            rig.serve(host);
          }
          await rig.catalog.update(
            racePass(reach: CatalogReachUnread(first: rig.at(_d))),
          );
          expect(rig.asked, [_d, _b, _c]);
        });

        test('one asked for meanwhile comes next', () async {
          await seedFour();
          final hold = rig.holdList(_b);
          rig
            ..serve(_c)
            ..serve(_d);
          final reach = CatalogReachUnread();
          final reading = rig.catalog.update(racePass(reach: reach));
          await hold.reached;
          reach.askFor(rig.at(_d));
          hold.release();
          await reading;
          expect(rig.asked, [_b, _d, _c]);
        });

        test('one removed, or read, meanwhile is not asked', () async {
          rig.clockStands = true;
          await seedFour();
          final hold = rig.holdList(_b);
          rig
            ..serve(_c)
            ..serve(_d);
          final reading = rig.catalog.update(
            racePass(reach: CatalogReachUnread()),
          );
          await hold.reached;
          await rig.remove(_c);
          await rig.remove(_d);
          await rig.add(_d);
          final sent = rig.sentTo(rig.listAt(_d));
          hold.release();
          await reading;
          expect(rig.sentTo(rig.listAt(_c)), 0);
          expect(rig.sentTo(rig.listAt(_d)), sent);
        });

        test('a reading that gave way goes on where it was', () async {
          await seedFour();
          rig.breakDown(_b);
          final hold = rig.holdList(_c);
          rig.serve(_d);
          final reach = CatalogReachUnread();
          final scope = CallScope();
          final reading = rig.catalog.update(
            racePass(reach: reach, scope: scope),
          );
          await hold.reached;
          scope.cancel();
          expect((await reading).stopped, isTrue);

          await rig.catalog.update(racePass(reach: reach));
          // The one that failed isn't tried a second time, the one it was
          // stopped at is.
          expect(rig.sentTo(rig.listAt(_b)), 1);
          expect(rig.sentTo(rig.listAt(_c)), 2);
          expect(await rig.listed(_c), 1);
          expect(await rig.listed(_d), 1);
        });

        test('one that failed is asked again when its row has changed, and not '
            'before, however often a page asks for it', () async {
          await seedFour();
          rig
            ..breakDown(_b)
            ..serve(_c)
            ..serve(_d);
          final reach = CatalogReachUnread(first: rig.at(_b));
          Future<int> sentAfterAsking() async {
            reach.askFor(rig.at(_b));
            await rig.catalog.update(racePass(reach: reach));
            return rig.sentTo(rig.listAt(_b));
          }

          expect(await sentAfterAsking(), 1);
          expect(await sentAfterAsking(), 1);
          // A person's check that fails as well writes when, and nothing else.
          await rig.catalog.update(
            racePass(reach: CatalogReachOne(rig.at(_b))),
          );
          expect(await sentAfterAsking(), 2);
          await rig.stores.repositories.setEnabled(
            rig.system,
            rig.at(_b),
            false,
          );
          expect(await sentAfterAsking(), 3);
          expect(await sentAfterAsking(), 3);
        });

        test('one whose answer cannot be written ends the reading, and is not '
            'asked again by the next', () async {
          await seedFour();
          final reach = CatalogReachUnread();
          final asked = <String>[];
          Future<Object?> ends(Object error) =>
              CatalogPassRun.of(
                racePass(reach: reach),
                rig.system,
                (run) => run.cover(rig.stores.repositories, (url) async {
                  asked.add(url);
                  throw error;
                }),
              ).then<Object?>(
                (report) => report.stopped,
                onError: (Object error) => error,
              );

          expect(await ends(ExtensionCancelled(rig.one(_b))), isTrue);
          expect(await ends(StateError('no room')), isStateError);
          expect(await ends(StateError('no room')), isStateError);
          expect(asked, [rig.at(_b), rig.at(_b), rig.at(_c)]);
        });

        test('with none unread it asks for nothing', () async {
          await rig.seed(_a);
          var asked = 0;
          final report = await rig.catalog.update(
            racePass(
              reach: CatalogReachUnread(),
              beforeStep: () async {
                asked++;
                return true;
              },
            ),
          );
          expect(asked, 0);
          expect(rig.asked, isEmpty);
          expect(reported(report), nothingReported);
        });

        test("v2's list, which nobody has checked, counts as read", () async {
          await rig.seed(_a, version: null);
          await rig.stores.repositories.recordCheck(
            rig.system,
            rig.at(_a),
            at: raceTime,
            listingJson: rig.listingOf(_a, 1),
            updatedAt: raceTime,
          );
          // The import writes a row with its list and without this time; no
          // check does (6G-3a).
          await rig.stores.db.customStatement(
            'UPDATE extension_repositories SET last_updated_at_ms = NULL',
          );
          expect((await rig.row(_a))!.lastUpdatedAt, isNull);
          await rig.catalog.update(racePass(reach: CatalogReachUnread()));
          expect(rig.asked, isEmpty);
        });
      });
    });
  }

  // 6C-10's review: what a cancel does once an add has its turn to write. The
  // write is one transaction, and the last look at the cancel is right before
  // it.
  group(
    'a SkyStream repository is being written, and its add is cancelled',
    () {
      late SkyStreamRace rig;
      late CallScope scope;

      /// Adds [_a], up to its turn to write.
      Future<(RaceHold, Future<Object?>)> atItsTurn() async {
        rig = SkyStreamRace()..serve(_a);
        scope = CallScope();
        final lock = await rig.holdLock();
        final adding = rig
            .add(_a, scope: scope)
            .then<Object?>((view) => view, onError: (Object error) => error);
        await lockAwaited();
        return (lock, adding);
      }

      test('before the write begins: nothing is written', () async {
        final (lock, adding) = await atItsTurn();
        rig.onTime = scope.cancel;
        lock.release();
        expect(await adding, isA<ExtensionCancelled>());
        expect(scope.isCancelled, isTrue);
        expect(await rig.everything(), isEmpty);
      });

      test('once it has begun: it lands whole, and the add says so', () async {
        final (lock, adding) = await atItsTurn();
        rig.onWrite = scope.cancel;
        lock.release();
        expect(await adding, isA<CatalogRepositoryView>());
        expect(scope.isCancelled, isTrue);
        expect(await rig.active(), [_a]);
        expect(await rig.listed(_a), 1);
      });
    },
  );
}
