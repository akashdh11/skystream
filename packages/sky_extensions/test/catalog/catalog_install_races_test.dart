// What may happen to an extension while its files are fetched (plan 6C-3, R6),
// in the two systems that download them: a person's install and a pass's update
// hold no lock while they fetch, and what they fetched is dropped, without a
// word, when somebody was faster. The pairs are those of the table in 6C-3's
// report, by their numbers there.
//
// The clock stands still, so an extension that was removed and installed again
// reads exactly as before.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'catalog_race_rig.dart';

const _a = 'a.test';
const _b = 'b.test';
const _c = 'c.test';

void main() {
  for (final MapEntry(key: name, value: make) in installRigs.entries) {
    group(name, () {
      late InstallRaceRig rig;
      setUp(() => rig = make());

      /// The extension of [_a] and its files are at [version], nothing is left
      /// of an install, and no failure is noted.
      Future<void> expectAt(int? version) async {
        expect(await rig.installed(_a), version == null ? null : '$version');
        expect(rig.onDisk(_a), version);
        expect(rig.staged, isEmpty);
        expect(await rig.failuresOf(_a), isEmpty);
      }

      test('while its host hangs, a person adds, removes, switches and '
          'installs another', () async {
        await rig.seed(_a);
        await rig.seed(_b, position: 1);
        rig
          ..serve(_b)
          ..serve(_c);
        final hold = rig.holdFile(_a, 1);
        final installing = rig.install(_a);
        await hold.reached;

        await rig.add(_c).timeout(raceLimit);
        await rig.install(_b).timeout(raceLimit);
        expect(await rig.installed(_b), '1');
        await rig.catalog.setEnabled(rig.one(_b), false).timeout(raceLimit);
        await rig.uninstall(_b).timeout(raceLimit);
        await rig.remove(_b).timeout(raceLimit);
        expect(await rig.installed(_b), isNull);

        hold.release();
        await installing;
        await expectAt(1);
        expect(await rig.active(), [_a, _c]);
      });

      test('while a check waits for a host, a person installs', () async {
        await rig.seed(_a);
        await rig.seed(_b, position: 1);
        rig.serve(_a);
        final hold = rig.holdList(_b);
        final checking = rig.catalog.update(racePass());
        await hold.reached;
        await rig.install(_a).timeout(raceLimit);
        await expectAt(1);
        hold.release();
        expect((await checking).failures, isEmpty);
        await expectAt(1);
      });

      group("a person's install", () {
        /// [_a] listed at [version] and fetched up to its last byte while
        /// [meanwhile] happens.
        Future<Object?> installedWhile(
          Future<void> Function() meanwhile, {
          int version = 2,
          CallScope? scope,
        }) async {
          final hold = rig.holdFile(_a, version);
          final installing = rig.install(_a, scope: scope);
          await hold.reached;
          await meanwhile();
          hold.release();
          try {
            await installing;
            return null;
          } on Object catch (error) {
            return error;
          }
        }

        setUp(() => rig.seed(_a, version: 2));

        test('whose repository is removed is dropped (D1)', () async {
          expect(await installedWhile(() => rig.remove(_a)), isNull);
          await expectAt(null);
        });

        test(
          'whose repository is removed and added again is dropped (D2)',
          () async {
            final gone = await installedWhile(() async {
              await rig.remove(_a);
              rig.serve(_a, version: 2);
              await rig.add(_a);
            });
            expect(gone, isNull);
            await expectAt(null);
          },
        );

        test('whose repository is removed by another writer, which only its '
            'row tells, is dropped (D1)', () async {
          expect(await installedWhile(() => rig.removeUnseen(_a)), isNull);
          await expectAt(null);
        });

        test(
          'of an update, whose extension is uninstalled, is dropped (D3)',
          () async {
            await rig.seedInstalled(_a);
            expect(await installedWhile(() => rig.uninstall(_a)), isNull);
            expect(await rig.installed(_a), isNull);
            expect(await rig.failuresOf(_a), isEmpty);
            expect(rig.staged, isEmpty);
          },
        );

        test(
          'that is uninstalled before it ever landed is dropped (D3)',
          () async {
            expect(await installedWhile(() => rig.uninstall(_a)), isNull);
            await expectAt(null);
          },
        );

        test('whose extension is uninstalled and installed again, at the '
            'version it had, is dropped (D4)', () async {
          await rig.seedInstalled(_a);
          await installedWhile(() async {
            await rig.uninstall(_a);
            await rig.seedInstalled(_a);
          });
          // By its row nobody could tell: it reads as it did.
          await expectAt(1);
        });

        test(
          'goes on when a pass checks its repository meanwhile (D5)',
          () async {
            await installedWhile(() async {
              rig.serve(_a, version: 3);
              final report = await rig.catalog.update(racePass());
              expect(report.failures, isEmpty);
              expect(await rig.listed(_a), 3);
            });
            await expectAt(2);
          },
        );

        test(
          'is dropped when the pass has updated it first, to a newer one that '
          'is listed by then (D6)',
          () async {
            await rig.seedInstalled(_a);
            expect(
              await installedWhile(() async {
                rig.serve(_a, version: 3);
                final report = await rig.catalog.update(racePass());
                expect(report.updated, ['One of $_a']);
              }),
              isNull,
            );
            await expectAt(3);
          },
        );

        test(
          'of two at once the first stays, and the second is dropped (D6)',
          () async {
            expect(
              await installedWhile(() async {
                await rig.install(_a);
                await expectAt(2);
              }),
              isNull,
            );
            await expectAt(2);
          },
        );

        test('keeps the switch the person sets meanwhile (D8)', () async {
          await rig.seedInstalled(_a);
          await installedWhile(
            () => rig.catalog.setEnabled(rig.one(_a), false),
          );
          await expectAt(2);
          expect((await rig.plugin(_a))!.enabled, isFalse);
        });

        test(
          'that is cancelled while it fetches writes nothing (D9)',
          () async {
            final scope = CallScope();
            expect(
              await installedWhile(() async => scope.cancel(), scope: scope),
              isA<ExtensionCancelled>(),
            );
            await expectAt(null);
          },
        );

        test('that is cancelled while it waits to be written writes nothing '
            '(D9)', () async {
          rig.serveTheRest(_a);
          final lock = await rig.holdLock();
          final scope = CallScope();
          final installing = raceError(rig.install(_a, scope: scope));
          await lockAwaited();
          scope.cancel();
          lock.release();
          expect(await installing, isA<ExtensionCancelled>());
          await expectAt(null);
        });
      });

      group("a pass's update", () {
        /// The pass's report, with [meanwhile] happening while it fetches the
        /// update of [_a] from 1 to 2, which [fails] or not, and what it told.
        Future<(CatalogSystemReport, List<CatalogStep>)> updatedWhile(
          Future<void> Function() meanwhile, {
          bool fails = false,
        }) async {
          rig.serve(_a, version: 2);
          final hold = rig.holdFile(_a, 2, fails: fails);
          final steps = <CatalogStep>[];
          final checking = rig.catalog.update(racePass(steps: steps));
          await hold.reached;
          await meanwhile();
          hold.release();
          return (await checking, steps);
        }

        List<CatalogItemState> statesOf(List<CatalogStep> steps) => [
          for (final step in steps.whereType<CatalogItemStep>()) step.state,
        ];

        setUp(() async {
          await rig.seed(_a);
          await rig.seedInstalled(_a);
        });

        test('is told as it is fetched and once it is written', () async {
          final (report, steps) = await updatedWhile(() async {
            expect(await rig.installed(_a), '1');
          });
          expect(report.updated, ['One of $_a']);
          expect(steps, [
            const CatalogChecked(0, 1),
            const CatalogChecked(1, 1),
            for (final state in [
              CatalogItemState.updating,
              CatalogItemState.updated,
            ])
              CatalogItemStep(
                id: rig.one(_a),
                name: 'One of $_a',
                version: '2',
                state: state,
              ),
          ]);
          expect(await rig.installed(_a), '2');
        });

        for (final fails in [false, true]) {
          final what = fails ? 'that fails' : 'that comes';
          test(
            '$what is dropped when its repository is removed (E1, E2)',
            () async {
              final (report, steps) = await updatedWhile(
                () => rig.remove(_a),
                fails: fails,
              );
              expect(reported(report), nothingReported);
              expect(statesOf(steps).last, CatalogItemState.dropped);
              expect(await rig.installed(_a), isNull);
              expect(await rig.failuresOf(_a), isEmpty);
              expect(rig.staged, isEmpty);
            },
          );

          test('$what is dropped when its repository is removed by another '
              'writer, which only its row tells (E1, E2)', () async {
            final (report, steps) = await updatedWhile(
              () => rig.removeUnseen(_a),
              fails: fails,
            );
            expect(reported(report), nothingReported);
            expect(statesOf(steps).last, CatalogItemState.dropped);
            // Nobody uninstalled it.
            await expectAt(1);
          });

          test('$what is dropped when another writer has installed the '
              'extension, which only its row tells (E1, E2)', () async {
            final (report, steps) = await updatedWhile(
              () => rig.stores.plugins.setInstalled(
                rig.one(_a),
                version: '5',
                repositoryUrl: rig.at(_a),
              ),
              fails: fails,
            );
            expect(reported(report), nothingReported);
            expect(statesOf(steps).last, CatalogItemState.dropped);
            expect(await rig.installed(_a), '5');
            expect(await rig.failuresOf(_a), isEmpty);
            expect(rig.staged, isEmpty);
          });

          test('$what is dropped when its repository is removed and added, '
              'and the extension installed, again (E1, E2)', () async {
            final (report, _) = await updatedWhile(() async {
              await rig.remove(_a);
              await rig.seedInstalled(_a);
              await rig.add(_a);
            }, fails: fails);
            expect(reported(report), nothingReported);
            await expectAt(1);
          });

          test(
            '$what is dropped when the extension is uninstalled (E1, E2)',
            () async {
              final (report, steps) = await updatedWhile(
                () => rig.uninstall(_a),
                fails: fails,
              );
              expect(reported(report), nothingReported);
              expect(statesOf(steps).last, CatalogItemState.dropped);
              expect(await rig.installed(_a), isNull);
              expect(await rig.failuresOf(_a), isEmpty);
            },
          );

          test(
            "$what is dropped when a person's update was first (E2, D6)",
            () async {
              final (report, _) = await updatedWhile(
                () => rig.install(_a),
                fails: fails,
              );
              expect(reported(report), nothingReported);
              await expectAt(2);
            },
          );

          test('$what is given up with its pass, and what was written before '
              'stays (E3)', () async {
            await rig.seed(_b, position: 1);
            rig
              ..serve(_a, version: 2)
              ..serve(_b, version: 3);
            final hold = rig.holdFile(_a, 2, fails: fails);
            final scope = CallScope();
            final steps = <CatalogStep>[];
            final checking = rig.catalog.update(
              racePass(scope: scope, steps: steps),
            );
            await hold.reached;
            scope.cancel();
            final told = steps.length;
            expect((await checking).stopped, isTrue);
            hold.release();
            await expectAt(1);
            expect(await rig.listed(_a), 2);
            expect(await rig.listed(_b), 3);
            expect(steps, hasLength(told));
          });
        }

        test('that fails notes one failure', () async {
          final (report, steps) = await updatedWhile(() async {}, fails: true);
          expect(report.failures, hasLength(1));
          expect(report.updated, isEmpty);
          expect(statesOf(steps), [
            CatalogItemState.updating,
            CatalogItemState.failed,
          ]);
          final rows = await rig.stores.failures.list(system: rig.system);
          expect(rows.single.kind, ExtensionFailureKinds.update);
          expect(rows.single.attempts, 1);
          expect(await rig.installed(_a), '1');
        });

        test('is given up while it waits to be written (E3)', () async {
          rig.serve(_a, version: 2);
          final hold = rig.holdFile(_a, 2);
          final scope = CallScope();
          final checking = rig.catalog.update(racePass(scope: scope));
          await hold.reached;
          final lock = await rig.holdLock();
          hold.release();
          await lockAwaited();
          scope.cancel();
          lock.release();
          final report = await checking;
          expect(report.stopped, isTrue);
          expect(report.updated, isEmpty);
          await expectAt(1);
          expect(await rig.listed(_a), 2);
        });
      });

      group('an update that failed and is offered no more', () {
        setUp(() async {
          await rig.seed(_a);
          await rig.seedInstalled(_a);
          await rig.stores.failures.record(
            rig.one(_a),
            ExtensionFailureKinds.update,
            'unreachable: HTTP 500',
          );
        });

        test('stays once the pass is cancelled, though it has read that '
            'nothing newer is offered', () async {
          rig.serve(_a);
          final scope = CallScope();
          final report = await rig.catalog.update(
            CatalogPass(
              scope: scope,
              priority: CallPriority.background,
              beforeStep: () async => true,
              // Told once the check is written: all that is left is this.
              onStep: (step) {
                if (step == const CatalogChecked(1, 1)) scope.cancel();
              },
            ),
          );
          expect(await rig.failuresOf(_a), [ExtensionFailureKinds.update]);
          expect((report.checked, report.stopped), (1, true));
        });

        test('stays when it is a newer one, of the extension that the person '
            'has installed anew since the pass read it', () async {
          rig.serve(_a);
          final (:plan, :report) = await rig.holdPlan(1);
          await rig.uninstall(_a);
          await rig.install(_a);
          expect(await rig.failuresOf(_a), isEmpty);
          await rig.stores.failures.record(
            rig.one(_a),
            ExtensionFailureKinds.update,
            'unreachable: HTTP 500',
          );
          plan.release();
          await report;
          expect(await rig.failuresOf(_a), [ExtensionFailureKinds.update]);
        });

        test('is forgotten by a check (R13)', () async {
          rig.serve(_a);
          await rig.catalog.update(racePass());
          await expectAt(1);
        });

        test(
          'is forgotten by a check of its repository, not of another',
          () async {
            await rig.seed(_b, position: 1);
            rig
              ..serve(_a)
              ..serve(_b);
            await rig.catalog.update(
              racePass(reach: CatalogReachOne(rig.at(_b))),
            );
            expect(await rig.failuresOf(_a), [ExtensionFailureKinds.update]);
            await rig.catalog.update(
              racePass(reach: CatalogReachOne(rig.at(_a))),
            );
            expect(await rig.failuresOf(_a), isEmpty);
          },
        );

        test('stays while its repository cannot be read', () async {
          rig.breakDown(_a);
          await rig.catalog.update(racePass());
          expect(await rig.failuresOf(_a), [ExtensionFailureKinds.update]);
        });

        test('stays while the version is offered, counted once more', () async {
          rig.serve(_a, version: 2);
          final hold = rig.holdFile(_a, 2, fails: true)..release();
          await rig.catalog.update(racePass());
          expect(hold.isReached, isTrue);
          final rows = await rig.stores.failures.list(system: rig.system);
          expect(rows.single.attempts, 2);
        });
      });

      test('a check of one repository updates what comes from it, and nothing '
          'else', () async {
        for (final (index, host) in [_a, _b].indexed) {
          await rig.seed(host, position: index);
          await rig.seedInstalled(host);
          rig.serve(host, version: 2);
        }
        final report = await rig.catalog.update(
          racePass(reach: CatalogReachOne(rig.at(_b))),
        );
        expect(report.updated, ['One of $_b']);
        expect(await rig.installed(_a), '1');
        expect(await rig.installed(_b), '2');
        expect(rig.asked, [_b]);
      });

      test('a reading of the unread lists updates nothing and fetches no '
          'extension', () async {
        await rig.seed(_a, version: null);
        await rig.seedInstalled(_a);
        rig.serve(_a, version: 2);
        final report = await rig.catalog.update(
          racePass(reach: CatalogReachUnread(), retryFailed: true),
        );
        expect(reported(report), nothingReported);
        expect(await rig.listed(_a), 2);
        expect(rig.sentTo(rig.fileAt(_a, 2)), 0);
        await expectAt(1);
      });

      test('one that failed to install is installed by one that lands first, '
          'a retry of a pass or of a person (E1)', () async {
        await rig.seed(_a, version: 2);
        await rig.stores.plugins.upsert(
          ExtensionPluginRecord(
            id: rig.one(_a),
            repositoryUrl: rig.at(_a),
            name: 'One of $_a',
          ),
        );
        await rig.stores.failures.record(
          rig.one(_a),
          ExtensionFailureKinds.install,
          'unreachable: HTTP 500',
        );
        rig.serve(_a, version: 2);
        final hold = rig.holdFile(_a, 2);
        final checking = rig.catalog.update(racePass(retryFailed: true));
        await hold.reached;
        await rig.install(_a);
        await expectAt(2);
        hold.release();
        expect(reported(await checking), nothingReported);
        await expectAt(2);
      });
    });
  }
}
