// What only one or two of the systems have, and may run beside it (plan 6C-3,
// R6): SkyStream's collections and its look at the files, CloudStream's switch
// and the repositories its plugins bring, the listings' total of both, Nuvio's
// clashes and its prune, and Stremio's configurations. The pairs are those of
// the table in 6C-3's report, by their numbers there.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_pass_run.dart';

import 'catalog_race_rig.dart';
import 'catalog_rig.dart' show filesIn;

const _a = 'a.test';
const _b = 'b.test';
const _c = 'c.test';
const _d = 'd.test';

/// How much longer a long list is than a short one.
const _long = 4000;

void main() {
  group('SkyStream: a repository that a collection newly lists', () {
    late SkyStreamRace rig;
    setUp(() => rig = SkyStreamRace());

    /// The report of a pass that finds [_b] in the collection at [_c], and
    /// fetches its list while [meanwhile] happens.
    Future<CatalogSystemReport> broughtWhile(
      Future<void> Function() meanwhile,
    ) async {
      await rig.seedCollection(_c, [_a]);
      await rig.seed(_a, position: 1);
      rig
        ..serveCollection(_c, [_a, _b])
        ..serve(_a);
      final hold = rig.holdList(_b, version: 2);
      final checking = rig.catalog.update(racePass());
      await hold.reached;
      await meanwhile();
      hold.release();
      return checking;
    }

    test('is added, and told as news', () async {
      final report = await broughtWhile(() async {});
      expect(report.addedRepositories, {
        rig.nameOf(_c): [rig.nameOf(_b)],
      });
      expect(await rig.active(), containsAll([_a, _b, _c]));
      expect(await rig.listed(_b), 2);
    });

    test(
      "is the person's when they add it meanwhile, and no news (B1)",
      () async {
        final report = await broughtWhile(() => rig.add(_b));
        expect(reported(report), nothingReported);
        expect(await rig.active(), containsAll([_a, _b, _c]));
        expect(await rig.listed(_b), 1);
      },
    );

    test('stays removed when they add and remove it meanwhile (B1)', () async {
      final report = await broughtWhile(() async {
        await rig.add(_b);
        await rig.remove(_b);
      });
      expect(reported(report), nothingReported);
      expect(await rig.active(), isNot(contains(_b)));
    });

    test(
      'is not added when they remove the collection meanwhile (B2)',
      () async {
        final report = await broughtWhile(() => rig.remove(_c));
        expect(reported(report), nothingReported);
        expect(await rig.row(_b), isNull);
        expect(await rig.active(), [_a]);
      },
    );

    test("is the pass's own: its extensions wait for the next one", () async {
      // An import from v2 whose repository only the collection knows.
      await rig.seedInstalled(_b);
      final report = await broughtWhile(() async {});
      expect(report.updated, isEmpty);
      expect(await rig.installed(_b), '1');
    });
  });

  test('SkyStream: a repository that a collection newly lists is not added '
      'once the pass is cancelled, though its list is here and only waits to be '
      'written', () async {
    final rig = SkyStreamRace();
    await rig.seedCollection(_c, [_a]);
    await rig.seed(_a, position: 1);
    rig
      ..serveCollection(_c, [_a, _b])
      ..serve(_a);
    final hold = rig.holdList(_b);
    final scope = CallScope();
    final checking = rig.catalog.update(racePass(scope: scope));
    await hold.reached;
    final lock = await rig.holdLock();
    hold.release();
    await lockAwaited();
    scope.cancel();
    lock.release();
    final report = await checking;
    expect(await rig.row(_b), isNull);
    expect(report.addedRepositories, isEmpty);
    expect(report.stopped, isTrue);
  });

  group("SkyStream: a person's add of a collection", () {
    late SkyStreamRace rig;
    setUp(() => rig = SkyStreamRace());

    /// Adds the collection at [_c], which lists [_a] and [_b], while
    /// [meanwhile] happens once [_a] has been fetched and [_b] is being.
    Future<void> addedWhile(Future<void> Function() meanwhile) async {
      rig
        ..serveCollection(_c, [_a, _b])
        ..serve(_a, version: 2);
      final hold = rig.holdList(_b, version: 2);
      final adding = rig.add(_c);
      await hold.reached;
      rig.serve(_a);
      await meanwhile();
      hold.release();
      expect((await adding).url, rig.at(_c));
    }

    test('leaves one that they add meanwhile as it is, and adds the rest '
        '(C4)', () async {
      await addedWhile(() async {
        await rig.add(_a);
        await rig.add(_b);
      });
      expect(await rig.active(), unorderedEquals([_a, _b, _c]));
      expect([await rig.listed(_a), await rig.listed(_b)], [1, 1]);
    });

    test(
      'leaves one that they add and remove meanwhile removed (C4)',
      () async {
        await addedWhile(() async {
          await rig.add(_a);
          await rig.remove(_a);
        });
        expect(await rig.active(), unorderedEquals([_b, _c]));
        expect(await rig.listed(_b), 2);
      },
    );
  });

  for (final MapEntry(key: name, value: make) in installRigs.entries) {
    group('$name: two lists that fit alone, and not together (A5)', () {
      late InstallRaceRig rig;

      /// [host]'s list with [_long] characters more than the seeded one.
      String longBody(String host) {
        final plugins = jsonDecode(rig.listBody(host, 1)) as List<Object?>;
        (plugins.first! as Map<String, Object?>)['description'] = 'x' * _long;
        return jsonEncode(plugins);
      }

      /// [_a] stored, with a short list, and beside it as much as leaves room
      /// for one long list and a half.
      setUp(() async {
        rig = make();
        await rig.seed(_a);
        final stored = rig.listingOf(_a, 1).length;
        await rig.seed(_d, version: null, position: 1);
        await rig.stores.repositories.recordCheck(
          rig.system,
          rig.at(_d),
          at: raceTime,
          // Nobody reads it: only its length counts.
          listingJson:
              'x' * (kCatalogSystemListingsMaxBytes - stored - _long * 3 ~/ 2),
          updatedAt: raceTime,
        );
      });

      test('an add that lands first leaves none for a check', () async {
        final hold = rig.holdList(_a, body: longBody(_a));
        rig.serve(_b);
        rig.route(rig.listAt(_b), () async => longBody(_b));
        final before = await rig.stores.repositories.listing(
          rig.system,
          rig.at(_a),
        );
        final checking = rig.catalog.update(
          racePass(reach: CatalogReachOne(rig.at(_a))),
        );
        await hold.reached;
        await rig.add(_b);
        hold.release();
        final report = await checking;
        expect(
          report.failures.single,
          isA<CatalogTooLarge>().having(
            (error) => error.fault.code,
            'its code',
            CatalogFaultCode.noRoom,
          ),
        );
        expect((await rig.row(_a))!.lastError, isNotNull);
        expect(
          await rig.stores.repositories.listing(rig.system, rig.at(_a)),
          before,
        );
        expect(await rig.active(), contains(_b));
      });

      test('a check that lands first leaves none for an add', () async {
        rig.serve(_a);
        rig.route(rig.listAt(_a), () async => longBody(_a));
        final hold = rig.holdList(_b, body: longBody(_b));
        final adding = raceError(rig.add(_b));
        await hold.reached;
        final report = await rig.catalog.update(
          racePass(reach: CatalogReachOne(rig.at(_a))),
        );
        expect(report.failures, isEmpty);
        hold.release();
        expect(
          await adding,
          isA<CatalogTooLarge>().having(
            (error) => error.fault.code,
            'its code',
            CatalogFaultCode.noRoom,
          ),
        );
        expect(await rig.row(_b), isNull);
      });
    });
  }

  for (final MapEntry(key: name, value: make) in installRigs.entries) {
    // The review of 6C-4 (M2): the look ran at a launch's first pass alone. In
    // CloudStream it uninstalled what it found gone, and remembered the
    // download it owed, until the app closed (the review of 6C-3, 1).
    group('$name: the look at the files', () {
      late InstallRaceRig rig;
      setUp(() async {
        rig = make();
        await rig.seed(_a);
        await rig.seed(_b, position: 1);
        await rig.seedInstalled(_a);
        rig
          ..serve(_a)
          ..serve(_b);
        // The launch's first pass, which finds everything there.
        await rig.catalog.update(racePass());
      });

      for (final (what, reach) in [
        ('another repository', () => CatalogReachOne(rig.at(_b))),
        ('the unread lists', CatalogReachUnread.new),
      ]) {
        test('comes first in a pass over $what: it marks what is gone, and '
            'takes the mark back', () async {
          rig.loseFiles(_a);
          final sent = rig.stores.http.requests.length;
          await rig.catalog.update(racePass(reach: reach()));
          expect(await rig.filesMissing(_a), isTrue);
          rig.putFiles(_a, 1);
          await rig.catalog.update(racePass(reach: reach()));
          expect(await rig.filesMissing(_a), isFalse);
          expect(
            [
              for (final request in rig.stores.http.requests.skip(sent))
                request.url.host,
            ],
            isNot(contains(_a)),
            reason: 'nothing is fetched for it',
          );
        });
      }

      test('in a pass over everything, or over its repository, is followed by '
          'the download', () async {
        for (final reach in [
          const CatalogReachAll(),
          CatalogReachOne(rig.at(_a)),
        ]) {
          rig.loseFiles(_a);
          final report = await rig.catalog.update(racePass(reach: reach));
          expect(await rig.filesMissing(_a), isFalse);
          expect(await rig.failuresOf(_a), isEmpty);
          expect(rig.onDisk(_a), 1);
          expect(report.updated, isEmpty, reason: 'that is no update');
        }
      });

      test('alone reads the disk, and sends nothing; one that finds nothing '
          'new writes nothing', () async {
        final sent = rig.stores.http.requests.length;
        rig.loseFiles(_a);
        await rig.lookAtFiles();
        expect(await rig.installed(_a), '1');
        expect(await rig.filesMissing(_a), isTrue);
        final before = await rig.everything();
        await rig.lookAtFiles();
        // The failure isn't counted a second time.
        expect(await rig.everything(), before);
        rig.putFiles(_a, 1);
        await rig.lookAtFiles();
        expect(await rig.filesMissing(_a), isFalse);
        expect(rig.stores.http.requests, hasLength(sent));
      });

      test('waits for an install that is being written, and marks nothing '
          '(F1)', () async {
        await rig.stores.repositories.recordCheck(
          rig.system,
          rig.at(_a),
          at: raceTime,
          listingJson: rig.listingOf(_a, 2),
          updatedAt: raceTime,
        );
        final lock = await rig.holdLock();
        final installing = rig.install(_a);
        await lockAwaited();
        final looking = rig.lookAtFiles();
        await lockAwaited(2);
        lock.release();
        await installing;
        await looking;
        expect(await rig.filesMissing(_a), isFalse);
        expect(rig.onDisk(_a), 2);
      });

      test('writes nothing while every file is where it was', () async {
        final before = await rig.everything();
        await rig.lookAtFiles();
        expect(await rig.everything(), before);
      });

      // The program lead, 24 December: it marks a file as gone only where it can
      // tell.
      group('that cannot tell says nothing', () {
        /// The look marks nothing while [act] goes on; the next one, once it is
        /// over, marks the extension that has lost its files.
        Future<void> untilItCanTell(
          Future<void> Function(Future<void> Function() look) act,
        ) async {
          rig.loseFiles(_a);
          final before = await rig.everything();
          await act(() async {
            await rig.lookAtFiles();
            expect(await rig.everything(), before);
          });
          await rig.lookAtFiles();
          expect(await rig.filesMissing(_a), isTrue);
        }

        test('while the folder of all extensions is locked, nor does a '
            'pass', () async {
          await untilItCanTell(
            (look) => rig.whileLocked(rig.filesRoot, () async {
              await look();
              await rig.catalog.update(racePass(reach: CatalogReachUnread()));
              expect(await rig.filesMissing(_a), isFalse);
            }),
          );
        }, testOn: '!windows');

        test('while that folder is gone, nor does a pass that fetches lists '
            'alone, or one repository\'s; a pass over all takes the files for '
            'gone, and fetches them', () async {
          final away = Directory('${rig.filesRoot.path}-away');
          await untilItCanTell((look) async {
            rig.filesRoot.renameSync(away.path);
            await look();
            for (final reach in [
              CatalogReachUnread(),
              const CatalogReachOne('https://nobody.test/repo.json'),
            ]) {
              await rig.catalog.update(racePass(reach: reach));
              expect(
                await rig.filesMissing(_a),
                isFalse,
                reason: '${reach.runtimeType}',
              );
            }
            // What a pass left there is no folder of the person's.
            if (rig.filesRoot.existsSync()) {
              rig.filesRoot.deleteSync(recursive: true);
            }
            away.renameSync(rig.filesRoot.path);
          });

          await rig.catalog.update(racePass());
          expect(rig.onDisk(_a), 1);
          rig.filesRoot.deleteSync(recursive: true);
          await rig.lookAtFiles();
          expect(await rig.filesMissing(_a), isFalse);
          await rig.catalog.update(racePass());
          expect(await rig.filesMissing(_a), isFalse);
          expect(rig.onDisk(_a), 1);
        });

        test('of one whose own folder is locked, but of another', () async {
          await rig.seedInstalled(_b);
          rig.loseFiles(_b);
          await rig.whileLocked(rig.folderOf(_a), () async {
            await rig.lookAtFiles();
            expect(await rig.filesMissing(_a), isFalse);
            expect(await rig.filesMissing(_b), isTrue);
          });
        }, testOn: '!windows');

        test('of one that is being installed; the install brings its files, '
            'though a faster one stands without them', () async {
          rig.loseFiles(_a);
          await rig.lookAtFiles();
          final hold = rig.holdFile(_a, 1);
          final retrying = rig.install(_a);
          await hold.reached;
          // A pass brings them back meanwhile, and they are lost once more.
          await rig.catalog.update(racePass());
          expect(await rig.filesMissing(_a), isFalse);
          rig.loseFiles(_a);
          await rig.lookAtFiles();
          expect(await rig.filesMissing(_a), isFalse);
          hold.release();
          await retrying;
          expect(rig.onDisk(_a), 1);
          expect(await rig.failuresOf(_a), isEmpty);

          rig.loseFiles(_a);
          await rig.lookAtFiles();
          expect(await rig.filesMissing(_a), isTrue, reason: 'it has ended');
        });
      });
    });

    group('$name: an extension whose files are gone', () {
      late InstallRaceRig rig;
      setUp(() async {
        rig = make();
        await rig.seed(_a);
        await rig.seedInstalled(_a, files: false);
        rig.serve(_a);
      });

      /// It stands installed at 1 without its files, and says why.
      Future<void> expectMarked(String code) async {
        expect(await rig.installed(_a), '1');
        expect(await rig.filesMissing(_a), isTrue);
        final failure = (await rig.stores.failures.list(system: rig.system))
            .single;
        expect(failure.kind, ExtensionFailureKinds.install);
        expect(catalogFaultOf(failure.message).code?.name, code);
      }

      /// It stands installed at [version], files and all.
      Future<void> expectBack([int version = 1]) async {
        expect(await rig.installed(_a), '$version');
        expect(await rig.filesMissing(_a), isFalse);
        expect(rig.onDisk(_a), version);
        expect(await rig.failuresOf(_a), isEmpty);
        expect(rig.staged, isEmpty);
      }

      for (final (moment, fetches) in [
        ('at once', 0),
        ('at the download', 2),
      ]) {
        test('stays installed when its pass is stopped $moment and the app is '
            'closed: the next pass of the next start brings it back', () async {
          var asked = 0;
          final report = await rig.catalog.update(
            racePass(beforeStep: () async => asked++ < fetches),
          );
          expect(report.stopped, isTrue);
          expect(rig.sentTo(rig.fileAt(_a, 1)), 0);
          await expectMarked('filesMissing');
          // A background pass: it retries no install that failed.
          await rig.started().update(racePass());
          await expectBack();
        });
      }

      test('stays installed when its download fails: the next pass tries it '
          'again, whatever the last one met', () async {
        final hold = rig.holdFile(_a, 1, fails: true)..release();
        final report = await rig.catalog.update(racePass());
        expect(hold.isReached, isTrue);
        expect(report.failures, hasLength(1));
        await expectMarked('serverError');
        await rig.started().update(racePass());
        await expectBack();
      });

      test('comes back at the version its repository lists now', () async {
        rig.serve(_a, version: 3);
        await rig.catalog.update(racePass());
        await expectBack(3);
      });

      // As v2's import can leave one: no row says where it came from.
      test('stays installed when its repository is gone, with its failure, and '
          'nobody is asked for it', () async {
        await rig.seed(_b);
        await rig.seedInstalled(_b, files: false);
        await rig.uninstall(_a);
        await rig.stores.repositories.remove(rig.system, rig.at(_b));
        rig.serve(_b);
        for (final catalog in [rig.catalog, rig.started()]) {
          await catalog.update(racePass(retryFailed: true));
          expect(await rig.installed(_b), '1');
          expect(await rig.filesMissing(_b), isTrue);
          expect(await rig.failuresOf(_b), [ExtensionFailureKinds.install]);
        }
        expect(rig.asked, isNot(contains(_b)));
        await rig.uninstall(_b);
        expect(await rig.installed(_b), isNull);
        expect(await rig.failuresOf(_b), isEmpty);
      });

      /// The pass's report, with [meanwhile] happening while its download is
      /// held.
      Future<CatalogSystemReport> repairedWhile(
        Future<void> Function() meanwhile,
      ) async {
        final hold = rig.holdFile(_a, 1);
        final checking = rig.catalog.update(racePass());
        await hold.reached;
        await meanwhile();
        hold.release();
        return checking;
      }

      test('is installed by Retry, which is first; the pass drops its own '
          '(F2)', () async {
        late List<Object?> before;
        final report = await repairedWhile(() async {
          await rig.install(_a);
          before = await rig.everything();
        });
        expect(reported(report), nothingReported);
        expect(await rig.everything(), before);
        await expectBack();
      });

      test('is installed by the pass, which is first; Retry drops its own, '
          'without a word (F2)', () async {
        await rig.lookAtFiles();
        final hold = rig.holdFile(_a, 1);
        final retrying = rig.install(_a);
        await hold.reached;
        // The pass's request for the file, the second, isn't held.
        final report = await rig.catalog.update(racePass());
        expect(report.failures, isEmpty);
        final before = await rig.everything();
        hold.release();
        await retrying;
        expect(await rig.everything(), before);
        await expectBack();
      });

      test('is installed by Retry, though they went again after a pass had '
          'brought them', () async {
        await rig.lookAtFiles();
        final hold = rig.holdFile(_a, 1);
        final retrying = rig.install(_a);
        await hold.reached;
        await rig.catalog.update(racePass());
        rig.loseFiles(_a);
        await rig.lookAtFiles();
        hold.release();
        await retrying;
        await expectBack();
      });

      test('keeps the files that are found back (F3)', () async {
        final report = await repairedWhile(() async {
          rig.putFiles(_a, 1);
          await rig.lookAtFiles();
          expect(await rig.failuresOf(_a), isEmpty);
        });
        expect(reported(report), nothingReported);
        await expectBack();
      });

      test('that are found back while the download fails gets no failure, '
          'which would say that they are gone (F3)', () async {
        final hold = rig.holdFile(_a, 1, fails: true);
        final checking = rig.catalog.update(racePass());
        await hold.reached;
        rig.putFiles(_a, 1);
        await rig.lookAtFiles();
        hold.release();
        expect(reported(await checking), nothingReported);
        await expectBack();
      });

      test('stays uninstalled when the person uninstalls it, or removes its '
          'repository (F4)', () async {
        for (final act in [() => rig.uninstall(_a), () => rig.remove(_a)]) {
          await rig.seedInstalled(_a, files: false);
          expect(reported(await repairedWhile(act)), nothingReported);
          expect(await rig.installed(_a), isNull);
          expect(rig.onDisk(_a), isNull);
          expect(await rig.failuresOf(_a), isEmpty);
        }
      });

      test('keeps the switch the person sets (F4)', () async {
        final report = await repairedWhile(
          () => rig.catalog.setEnabled(rig.one(_a), false),
        );
        expect(report.failures, isEmpty);
        await expectBack();
        expect((await rig.plugin(_a))!.enabled, isFalse);
      });
    });

    // It has a row for every package that was ever listed, and each update is
    // a write of its own.
    test('$name: the table of plugins is read whole by no install, and by a '
        'pass no oftener for what it updates', () async {
      final rig = make();
      for (final (index, host) in [_a, _b, _c].indexed) {
        await rig.seed(host, position: index);
        rig.serve(host);
      }
      for (final host in [_a, _b]) {
        await rig.seedInstalled(host);
      }
      // A launch's first look at the files goes through all of them.
      await rig.catalog.update(racePass());
      rig.plugins.wholeReads = 0;
      await rig.install(_c);
      expect(rig.plugins.wholeReads, 0);

      await rig.catalog.update(racePass());
      final withNothingNew = rig.plugins.wholeReads;
      for (final host in [_a, _b, _c]) {
        rig.serve(host, version: 2);
      }
      rig.plugins.wholeReads = 0;
      final report = await rig.catalog.update(racePass());
      expect(report.updated, hasLength(3));
      expect(rig.plugins.wholeReads, withNothingNew);
    });

    group('$name: an install that cannot be written', () {
      late InstallRaceRig rig;
      setUp(() async {
        rig = make();
        for (final (index, host) in [_a, _b].indexed) {
          await rig.seed(host, position: index);
        }
      });

      /// A pass while whose download of [_a] at [version] [meanwhile] happens.
      Future<CatalogSystemReport> passWhile(
        int version,
        Future<void> Function() meanwhile,
      ) async {
        final hold = rig.holdFile(_a, version);
        final checking = rig.catalog.update(racePass());
        await hold.reached;
        await meanwhile();
        hold.release();
        return checking;
      }

      for (final (what, files, version, kind) in [
        ('an update', true, 2, ExtensionFailureKinds.update),
        ('a repair', false, 1, ExtensionFailureKinds.install),
      ]) {
        test('is that extension\'s failure, $what: its row says so, the report '
            'counts it, and the next one is installed', () async {
          await rig.seedInstalled(_a, files: files);
          await rig.seedInstalled(_b);
          rig
            ..serve(_a, version: version)
            ..serve(_b, version: 2);
          final report = await passWhile(version, () async {
            // A repair moves no old folder aside.
            if (!files && rig is SkyStreamRace) rig.putFiles(_a, 1);
            rig.obstruct(_a, version);
          });
          expect(report.stopped, isFalse);
          expect(report.updated, ['One of $_b']);
          expect(report.failures, [
            isA<CatalogUnexpected>().having(
              (error) => error.subject,
              'the extension, by its label',
              rig.one(_a).label,
            ),
          ]);
          expect([report.checked, report.unreached], [2, 0]);
          expect(await rig.installed(_a), '1');
          expect(await rig.failuresOf(_a), [kind]);
          expect(await rig.installed(_b), '2');
          expect(rig.onDisk(_b), 2);
          expect(await rig.failuresOf(_b), isEmpty);
        });
      }

      test('for a cancel is no failure: the pass was stopped', () async {
        final report = await CatalogPassRun.of(
          racePass(),
          rig.system,
          (run) async => run.notCommitted(
            rig.one(_a),
            ExtensionCancelled(rig.one(_a)),
            StackTrace.current,
          ),
        );
        expect(report.stopped, isTrue);
      });

      for (final (what, act) in [
        (
          'the disk is full',
          () async {
            final db = rig.stores.db;
            final pages = await db
                .customSelect('PRAGMA page_count')
                .getSingle();
            final most = pages.read<int>('page_count');
            await db.customSelect('PRAGMA max_page_count = $most').get();
          },
        ),
        ('the database is closed', () => rig.stores.db.close()),
      ]) {
        test(
          'for $what ends the pass: every next one would fail too',
          () async {
            // More than the pages that are there have room for.
            rig.description = 'x' * 200000;
            for (final host in [_a, _b]) {
              await rig.seedInstalled(host);
              rig.serve(host, version: 2);
            }
            final ended = await raceError(passWhile(2, act));
            expect(ended, isNot(isA<ExtensionCancelled>()));
            expect(rig.sentTo(rig.fileAt(_b, 2)), 0);
            expect(rig.onDisk(_a), 1);
            expect(rig.staged, isEmpty);
          },
        );
      }
    });
  }

  // Two repositories may offer one SkyStream package. In CloudStream an
  // extension's id holds its repository, so each has its own.
  group('SkyStream: a person takes an extension from another repository', () {
    late SkyStreamRace rig;
    setUp(() async {
      rig = SkyStreamRace();
      rig.packages.addAll({_b: rig.packageOf(_a), _c: rig.packageOf(_a)});
      await rig.seed(_a);
      await rig.seed(_b, version: 2, position: 1);
      await rig.seed(_c, version: 2, position: 2);
      await rig.seedInstalled(_a);
    });

    /// What is installed is [host]'s, at [version]: its row, its code, and
    /// nothing else is left.
    Future<void> expectFrom(String host, int? version) async {
      final row = (await rig.plugin(_a))!;
      expect(row.installedVersion, version == null ? null : '$version');
      if (version != null) expect(row.repositoryUrl, rig.at(host));
      expect(rig.codeOf(_a), version == null ? null : host);
      expect(rig.onDisk(_a), version);
      expect(await rig.failuresOf(_a), isEmpty);
      expect(rig.staged, isEmpty);
    }

    /// What the install of [_b]'s at 2 ends with, null when well, with
    /// [meanwhile] happening while it is fetched.
    Future<Object?> takenWhile(Future<void> Function() meanwhile) async {
      final hold = rig.holdFile(_b, 2);
      final taking = rig.install(_b);
      await hold.reached;
      await meanwhile();
      hold.release();
      try {
        await taking;
        return null;
      } on Object catch (error) {
        return error;
      }
    }

    for (final (what, version) in [
      ('at the same version', 2),
      ('at a higher one', 3),
    ]) {
      test('while a pass updates it from the old one, $what, and is first: '
          "the person's holds, its code too", () async {
        rig
          ..serve(_a, version: version)
          ..serve(_b, version: 4)
          ..serve(_c);
        expect(
          await takenWhile(() async {
            final report = await rig.catalog.update(racePass());
            expect(report.updated, ['One of $_a']);
            await expectFrom(_a, version);
          }),
          isNull,
        );
        await expectFrom(_b, 2);
      });
    }

    test('while a pass fetches it again, for its files were gone, and is '
        "first: the person's holds", () async {
      rig
        ..loseFiles(_a)
        ..serve(_a)
        ..serve(_b, version: 2)
        ..serve(_c);
      expect(
        await takenWhile(() async {
          await rig.catalog.update(racePass());
          await expectFrom(_a, 1);
        }),
        isNull,
      );
      await expectFrom(_b, 2);
    });

    test('and removes the old one meanwhile: the wish holds', () async {
      expect(await takenWhile(() => rig.remove(_a)), isNull);
      await expectFrom(_b, 2);
    });

    test('which a pass updates first, and removes the old one meanwhile, so '
        'that its extension goes by the new one, a mirror: its code comes '
        'from there too', () async {
      rig.mirrorOf[_b] = _a;
      await rig.seed(_b, version: 2, position: 1);
      rig
        ..serve(_a, version: 2)
        ..serve(_b, version: 2)
        ..serve(_c);
      expect(
        await takenWhile(() async {
          await rig.catalog.update(racePass());
          await rig.remove(_a);
          final row = (await rig.plugin(_a))!;
          expect([row.installedVersion, row.repositoryUrl], ['2', rig.at(_b)]);
          expect(rig.codeOf(_a), _a);
        }),
        isNull,
      );
      await expectFrom(_b, 2);
    });

    test('and takes that back: removing the extension, or that repository, '
        'holds, whatever a pass did before', () async {
      for (final (act, host, version) in [
        (() => rig.uninstall(_a), _a, null),
        (() => rig.remove(_b), _a, 2),
      ]) {
        await rig.seedInstalled(_a);
        rig
          ..serve(_a, version: 2)
          ..serve(_b, version: 2)
          ..serve(_c);
        expect(
          await takenWhile(() async {
            await rig.catalog.update(racePass());
            await act();
          }),
          isNull,
        );
        await expectFrom(host, version);
      }
    });

    test('and then from a third: the later wish holds, whichever lands '
        'first', () async {
      rig.serve(_c, version: 2);
      expect(
        await takenWhile(() async {
          await rig.install(_c);
          await expectFrom(_c, 2);
        }),
        isA<ExtensionCancelled>(),
        reason: "it isn't installed from there, by the person's own choice",
      );
      await expectFrom(_c, 2);

      // The other way round: the earlier one lands while the later is fetched.
      rig.serveTheRest(_b);
      final hold = rig.holdFile(_c, 2);
      await rig.seedInstalled(_a);
      final earlier = rig.holdFile(_b, 2);
      final taking = rig.install(_b);
      await earlier.reached;
      final later = rig.install(_c);
      await hold.reached;
      earlier.release();
      await taking;
      await expectFrom(_b, 2);
      hold.release();
      await later;
      await expectFrom(_c, 2);
    });

    test('twice at once: the first stays, and both end well', () async {
      rig.serve(_b, version: 2);
      late List<Object?> before;
      expect(
        await takenWhile(() async {
          await rig.install(_b);
          before = await rig.everything();
        }),
        isNull,
      );
      expect(await rig.everything(), before);
      await expectFrom(_b, 2);
    });
  });

  test('SkyStream: a source that a pass would pin is dropped when its '
      'repository is removed before that is written (G1)', () async {
    final rig = SkyStreamRace();
    await rig.seed(_a);
    rig.serve(_a);
    // As v2's import leaves one: it knows its repository by an id alone.
    await rig.stores.plugins.setInstalled(
      rig.one(_a),
      version: '1',
      name: 'One of $_a',
      detailsJson: jsonEncode({
        'packageName': rig.packageOf(_a),
        'name': 'One of $_a',
        'version': 1,
        'repositoryId': 'repo.$_a',
      }),
    );
    rig.putFiles(_a, 1);
    late RaceHold lock;
    final taken = Completer<void>();
    final checking = rig.catalog.update(
      CatalogPass(
        scope: CallScope(),
        priority: CallPriority.background,
        beforeStep: () async => true,
        // Told once the check is written, before the pass reads what to move:
        // from here on, a person's action has the lock, and the removal is
        // next.
        onStep: (step) {
          if (step != const CatalogChecked(1, 1)) return;
          lock = rig.takeLock([_a]);
          unawaited(rig.remove(_a));
          taken.complete();
        },
      ),
    );
    await taken.future;
    await lock.reached;
    await lockAwaited(2);
    lock.release();
    expect(reported(await checking), nothingReported);
    final plugin = (await rig.plugin(_a))!;
    expect(plugin.installedVersion, isNull);
    expect(plugin.repositoryUrl, isNull);
  });

  test('SkyStream: a source that a pass would move stays with the repository '
      'the person installed the extension from meanwhile', () async {
    final rig = SkyStreamRace();
    rig.packages[_b] = rig.packageOf(_a);
    await rig.seed(_a);
    await rig.seed(_b, position: 1);
    rig
      ..serve(_a)
      ..serve(_b);
    // As v2's import leaves one: its address is a guess, its id is [_b]'s.
    await rig.stores.plugins.setInstalled(
      rig.one(_a),
      version: '1',
      repositoryUrl: rig.at(_a),
      name: 'One of $_b',
      detailsJson: jsonEncode({
        'packageName': rig.packageOf(_a),
        'name': 'One of $_b',
        'version': 1,
        'repositoryId': 'repo.$_b',
      }),
    );
    rig.putFiles(_a, 1);
    final (:plan, :report) = await rig.holdPlan(2);
    await rig.uninstall(_a);
    await rig.install(_a);
    plan.release();
    expect(reported(await report), nothingReported);
    expect((await rig.plugin(_a))!.repositoryUrl, rig.at(_a));
    final details = await rig.stores.plugins.details(rig.one(_a));
    expect(details, contains(rig.at(_a)));
  });

  test('SkyStream: a repository that is added anew after its check, under '
      'another id, is gone by as it is now', () async {
    final rig = SkyStreamRace();
    rig.mirrorOf[_a] = _c;
    await rig.seed(_a);
    await rig.seed(_b, position: 1);
    rig.serve(_a);
    final hold = rig.holdList(_b);
    // As v2's import leaves one: it knows its repository by an id alone, which
    // none has yet.
    await rig.stores.plugins.setInstalled(
      rig.one(_a),
      version: '1',
      name: 'One of $_a',
      detailsJson: jsonEncode({
        'packageName': rig.packageOf(_a),
        'name': 'One of $_a',
        'version': 1,
        'repositoryId': 'repo.$_a',
      }),
    );
    rig.putFiles(_a, 1);
    final checking = rig.catalog.update(racePass());
    await hold.reached;
    await rig.remove(_a);
    rig
      ..mirrorOf.remove(_a)
      ..serve(_a);
    await rig.add(_a);
    hold.release();
    await checking;
    final plugin = (await rig.plugin(_a))!;
    expect(plugin.installedVersion, '1');
    expect(plugin.repositoryUrl, rig.at(_a));
  });

  group('CloudStream', () {
    late CloudStreamRace rig;
    setUp(() => rig = CloudStreamRace());

    test('a repository that one of its plugins brings stays as the person, '
        'who was faster, left it (B3)', () async {
      for (final (host, removed) in [(_a, false), (_b, true)]) {
        final hold = rig.holdList(host, version: 2);
        final bringing = rig.catalog.repositoryAdded(
          CloudStreamRepositoryAdded(url: rig.at(host)),
        );
        await hold.reached;
        await rig.add(host);
        if (removed) await rig.remove(host);
        final before = await rig.everything();
        hold.release();
        await bringing;
        expect(await rig.everything(), before);
      }
      expect(await rig.active(), [_a]);
      expect(await rig.listed(_a), 1);
    });

    test('switched off while a pass fetches an update: it is dropped, without '
        'a failure (E1)', () async {
      await rig.seed(_a);
      await rig.seedInstalled(_a);
      rig.serve(_a, version: 2);
      final hold = rig.holdFile(_a, 2);
      final checking = rig.catalog.update(racePass());
      await hold.reached;
      rig.enabled = false;
      hold.release();
      final report = await checking;
      expect([report.updated, report.failures], [isEmpty, isEmpty]);
      expect(await rig.installed(_a), '1');
      expect(await rig.failuresOf(_a), isEmpty);
      expect(rig.staged, isEmpty);
    });

    test(
      "switched off while a person's install is fetched: that says so",
      () async {
        await rig.seed(_a);
        final hold = rig.holdFile(_a, 1);
        final installing = raceError(rig.install(_a));
        await hold.reached;
        rig.enabled = false;
        hold.release();
        expect(await installing, isA<CatalogSystemOff>());
        expect(await rig.installed(_a), isNull);
        expect(rig.staged, isEmpty);
      },
    );

    test("a person's update lands though a pass found the old file gone "
        'meanwhile, and nothing is fetched twice', () async {
      await rig.seed(_a, version: 2);
      await rig.seedInstalled(_a);
      final file = rig.holdFile(_a, 2);
      final installing = rig.install(_a);
      await file.reached;
      rig.loseFiles(_a);
      final list = rig.holdList(_a, version: 2);
      final checking = rig.catalog.update(racePass());
      await list.reached;
      expect(await rig.installed(_a), '1');
      expect(await rig.filesMissing(_a), isTrue);

      file.release();
      await installing;
      expect(await rig.installed(_a), '2');
      expect(await rig.failuresOf(_a), isEmpty);
      list.release();
      expect(reported(await checking), nothingReported);
      expect(rig.onDisk(_a), 2);
      expect(rig.sentTo(rig.fileAt(_a, 2)), 1);
    });

    test('while it is switched off nobody looks at its files', () async {
      await rig.seed(_a);
      await rig.seedInstalled(_a, files: false);
      rig.enabled = false;
      final before = await rig.everything();
      await rig.lookAtFiles();
      expect(await rig.everything(), before);
      rig.enabled = true;
      await rig.lookAtFiles();
      expect(await rig.filesMissing(_a), isTrue);
    });

    // On a volume that knows one case alone: a file of the same name in
    // another case is no other extension's, and doesn't keep the new one out.
    test('a lost file comes back though one that nobody owns has its name in '
        'another case', () async {
      await rig.seed(_a);
      await rig.seedInstalled(_a, files: false);
      rig.serve(_a);
      final hold = rig.holdFile(_a, 1);
      final checking = rig.catalog.update(racePass());
      await hold.reached;
      rig.putFiles(_a, 1);
      final file = Directory('${rig.root.path}/plugins')
          .listSync(recursive: true)
          .whereType<File>()
          .singleWhere((file) => !file.path.contains('staged-'));
      file.renameSync('${file.parent.path}/one@1.cs3');
      hold.release();
      expect(reported(await checking), nothingReported);
      expect(await rig.filesMissing(_a), isFalse);
      expect(
        [for (final path in filesIn(rig.root).keys) path.split('/').last],
        ['One@1.cs3'],
      );
    });
  });

  group('Nuvio', () {
    late NuvioRace rig;

    /// A manifest named [name] whose two scrapers' ids differ by their case
    /// alone, so that their code files would be one.
    String clashing(String name) => jsonEncode({
      'name': name,
      'version': '1.0.0',
      'scrapers': [
        for (final id in ['Foo', 'foo'])
          {'id': id, 'name': id, 'version': '1.0.0', 'filename': '$id.js'},
      ],
    });

    setUp(() async {
      rig = NuvioRace();
      for (final (index, host) in [_a, _b].indexed) {
        await rig.seed(host, position: index, listing: clashing(host));
        rig.route(rig.listAt(host), () async => clashing(host));
      }
      await rig.seed(_c, version: null, position: 2);
      rig.serve(_c);
    });

    test("one repository's check tells of its own scrapers' clash alone, and "
        'a reading of none', () async {
      Future<List<String>> clashes(CatalogReach reach) async => [
        for (final failure in (await rig.catalog.update(
          racePass(reach: reach),
        )).failures)
          failure.kind,
      ];
      expect(await clashes(CatalogReachUnread()), isEmpty);
      expect(await rig.listed(_c), 1);
      expect(await clashes(CatalogReachOne(rig.at(_c))), isEmpty);
      expect(await clashes(CatalogReachOne(rig.at(_a))), ['nameClash']);
      expect(await clashes(const CatalogReachAll()), [
        'nameClash',
        'nameClash',
      ]);
    });

    test('a reading, and a pass that was stopped, delete no code file; a '
        'check does', () async {
      final old = File('${rig.code.folder.path}/old.0.0.0.js')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('');
      await rig.catalog.update(racePass(reach: CatalogReachUnread()));
      expect(old.existsSync(), isTrue);
      await rig.catalog.update(racePass(beforeStep: () async => false));
      expect(old.existsSync(), isTrue);
      await rig.catalog.update(racePass(reach: CatalogReachOne(rig.at(_a))));
      expect(old.existsSync(), isFalse);
    });
  });

  group('Stremio: a configuration of an add-on that is there already', () {
    /// The manifest at [host], of one and the same add-on wherever it is.
    String same(StremioRace rig, String host) => jsonEncode({
      ...jsonDecode(rig.listBody(host, 1)) as Map<String, Object?>,
      'id': 'invalid.rig.same',
    });

    /// [_a], of the same add-on, before [_b], another one.
    Future<StremioRace> seeded({Duration lookupMost = raceLimit}) async {
      final rig = StremioRace(lookupMost: lookupMost);
      await rig.seed(_a, listing: same(rig, _a));
      await rig.seed(_b, position: 1);
      return rig;
    }

    for (final (what, act, active, enabled) in [
      (
        'is removed: the new one goes to the end',
        (StremioRace rig) => rig.remove(_a),
        [_b, _c],
        true,
      ),
      (
        'is switched off: the new one takes its place, off',
        (StremioRace rig) => rig.catalog.setEnabled(rig.one(_a), false),
        [_c, _b],
        false,
      ),
      (
        'is moved: the new one takes the place it has now',
        (StremioRace rig) =>
            rig.catalog.reorderRepositories([rig.at(_b), rig.at(_a)]),
        [_b, _c],
        true,
      ),
    ]) {
      test('which, while the new one is fetched, $what (C5)', () async {
        final rig = await seeded();
        final hold = rig.holdList(_c, body: same(rig, _c));
        final adding = rig.add(_c);
        await hold.reached;
        await act(rig);
        hold.release();
        await adding;
        expect(await rig.active(), active);
        expect((await rig.row(_c))!.enabled, enabled);
      });
    }

    test('and two new ones at once: the one that lands last replaces the '
        'other, in its place (C6)', () async {
      final rig = await seeded();
      final hold = rig.holdList(_c, body: same(rig, _c));
      final first = rig.add(_c);
      await hold.reached;
      rig.route(rig.listAt(_d), () async => same(rig, _d));
      await rig.add(_d);
      expect(await rig.active(), [_d, _b]);
      hold.release();
      await first;
      expect(await rig.active(), [_c, _b]);
    });

    test('whose id nobody has read yet, at a host that hangs: the add goes on '
        'without it (C7)', () async {
      final rig = await seeded(lookupMost: const Duration(milliseconds: 50));
      await rig.seed(_d, version: null, position: 2);
      final hold = rig.holdList(_d, body: same(rig, _d));
      rig.route(rig.listAt(_c), () async => same(rig, _c));
      final unread = await rig.row(_d);
      await rig.add(_c).timeout(raceLimit);
      expect(hold.isReached, isTrue);
      expect(await rig.active(), [_c, _b, _d]);
      expect(await rig.row(_d), unread);
      expect(await rig.listed(_d), isNull);
    });

    // The clock stands still, so that its row says it was checked when it had
    // been before: the time doesn't tell the two apart.
    test('by what an add learnt of one that was removed and added again before '
        'the add lands: it is what it is now', () async {
      final rig = await seeded()
        ..clockStands = true;
      // As v2 leaves one: checked, and no list stored.
      await rig.seed(_d, version: null, position: 2);
      await rig.stores.repositories.recordCheck(
        rig.system,
        rig.at(_d),
        at: raceTime,
      );
      final learning = rig.holdList(_d, body: same(rig, _d));
      rig.route(rig.listAt(_c), () async => same(rig, _c));
      final adding = rig.add(_c);
      await learning.reached;
      await rig.remove(_d);
      await rig.add(_d);
      learning.release();
      await adding;
      expect(await rig.active(), [_c, _b, _d]);
      expect(
        await rig.stores.repositories.listing(rig.system, rig.at(_d)),
        rig.listingOf(_d, 1),
      );
    });
  });
}
