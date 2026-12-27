// Where downloads go when the folder that a person chose in v2 isn't to be had
// any more: on an iPhone or iPad, where an app reaches nothing but its own files
// and iOS moves these with each update, and elsewhere, when a card or a drive is
// out. Over real folders, a real database and a downloader played by hand.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/link_finder.dart' show LinkFound;
import 'package:skystream/common/downloads/title_downloads.dart';

import 'support/download_bench.dart';

/// Folders that v2.8 and v2.9 let a person choose on an iPhone, and what is left
/// of each below the app's own files. Null for one that the app can't reach.
const _ofV2 = <String, String?>{
  // As the test files of the released v2.9.0 hold it.
  '/storage/emulated/0/Films': null,
  // On My iPhone > SkyStream > Films, in the container of the app before the
  // update.
  '/private/var/mobile/Containers/Data/Application/'
          '0F1E2D3C-0000-4000-8000-00000000000A/Documents/Films':
      'Films',
  // The app's own folder itself.
  '/private/var/mobile/Containers/Data/Application/'
          '0F1E2D3C-0000-4000-8000-00000000000A/Documents':
      '',
  // On My iPhone > Films.
  '/private/var/mobile/Containers/Shared/AppGroup/'
          '0F1E2D3C-0000-4000-8000-00000000000B/File Provider Storage/Films':
      null,
  // iCloud Drive > Films.
  '/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Films':
      null,
};

/// A disk that says nothing at the first look, as on a slow start.
class _SlowOnce {
  bool _wasSlow = false;

  Future<R> call<R>(FutureOr<R> Function() look) async {
    if (!_wasSlow) {
      _wasSlow = true;
      return Completer<R>().future;
    }
    return look();
  }
}

void main() {
  late DownloadBench bench;
  setUp(
    () => bench = DownloadBench()
      // The disk itself says what can be written.
      ..ownFolder = DownloadFolder(leave: const NoStorageLeave()),
  );

  DownloadRequest request(int film) =>
      DownloadRequest(item: filmOf(film), link: linkTo('x$film'), bytes: 10);

  /// Where the film of [id] goes, as the downloader was told.
  String targetOf(String id) => bench.world.orders[id]!.recipe.target;

  Future<DownloadRecord> only() async =>
      (await bench.store.record((await bench.rows()).single.taskId))!;

  /// None of them ever says that it can't get at a folder.
  Future<void> expectAccess() async {
    for (final id in bench.world.orders.keys) {
      await until(() => bench.world.states.containsKey(id));
      expect(bench.world.states[id], isNot(isA<StateStopped>()), reason: id);
    }
    for (final row in await bench.rows()) {
      expect(row.phase, isNot(DownloadPhase.failed));
      expect(row.problem, isNot(DownloadProblem.noPermission));
    }
  }

  for (final MapEntry(key: old, value: inside) in _ofV2.entries) {
    group('on an iPhone, with v2 set to $old', () {
      /// The folder that films go to.
      String films() => p.normalize(
        p.join(bench.device.documents!, inside ?? '', 'Skystream'),
      );

      /// A place in the folder that v2 was set to, as the import leaves it.
      DownloadFile oldPlace(String name) => DownloadFile.at(
        p.join(old, 'Skystream', name, name),
        documents: bench.device.documents,
      );

      setUp(() {
        bench.device
          ..documents = bench.device.usual
          ..chosen = old;
        // Nothing was ever saved there.
        Directory(p.join(bench.device.usual, 'Skystream')).deleteSync();
      });

      test('a check says so beside a problem too: a torrent that debrid still '
          'fetches begins all the same', () async {
        bench.check.onAsk = (_, {required inCompany}) async =>
            const LinkAnswer(problem: DownloadProblem.unsupported);
        final run = bench.open();
        final check = await run.manager.check(linkTo('x1'), scope: CallScope());
        expect(check.problem, DownloadProblem.unsupported);
        expect(check.hasLostFolder, inside == null);
      });

      test('a new download goes to the app\'s own files, also after one more '
          'update', () async {
        final run = bench.open();
        final check = await run.manager.check(linkTo('x1'), scope: CallScope());
        expect(check.problem, isNull);
        expect(check.folder, isNull);
        expect(check.hasLostFolder, inside == null);
        expect(await run.manager.start(request(1)), DownloadStart.started);
        // It was said, and once is enough. One that is used stays set.
        final again = await run.manager.check(linkTo('x2'), scope: CallScope());
        expect(again.hasLostFolder, isFalse);
        expect(bench.device.chosen, inside == null ? isNull : old);
        final first = await only();
        expect(p.isWithin(films(), targetOf(first.taskId)), isTrue);
        expect(first.file!.root, DownloadRoot.documents);
        expect(Directory(films()).existsSync(), isTrue);

        // iOS brings the files along, and the setting still says the old one.
        final next = p.join(bench.device.root.path, 'B', 'Documents');
        Directory(p.dirname(next)).createSync();
        Directory(bench.device.usual).renameSync(next);
        bench.device
          ..chosen = old
          ..documents = next;
        final after = bench.open();
        expect(await after.manager.start(request(2)), DownloadStart.started);
        final second = bench.world.toldTo('add').last;
        expect(p.isWithin(films(), targetOf(second)), isTrue);
        await expectAccess();
      });

      test("v2's unfinished ones go on there by themselves", () async {
        await bench.row('v2-1', file: oldPlace('one'));
        final run = bench.open();
        await run.manager.attend();
        await until(() => bench.world.toldTo('add').contains('v2-1'));
        expect(p.isWithin(bench.device.documents!, targetOf('v2-1')), isTrue);
        await expectAccess();
      });

      test('also when the disk was slow for once', () async {
        await bench.row('v2-1', file: oldPlace('one'));
        bench
          ..places = DownloadPlaces(
            limit: const Duration(milliseconds: 50),
            runInWorker: _SlowOnce().call,
          )
          ..engineAgain = const Duration(milliseconds: 20);
        await bench.open().manager.attend();
        await until(() => bench.world.toldTo('add').contains('v2-1'));
        await expectAccess();
      });

      test('Resume and Retry in Library take them there', () async {
        await bench.row(
          'v2-1',
          file: oldPlace('one'),
          phase: DownloadPhase.paused,
        );
        await bench.row(
          'v2-2',
          item: filmOf(2),
          file: oldPlace('two'),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.siteBusy,
        );
        // Nobody could read what v2 had asked for: another link is found.
        await bench.row(
          'v2-3',
          item: filmOf(3),
          file: oldPlace('three'),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
          hasLink: false,
        );
        bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 10);
        final run = bench.open();
        await run.manager.resumeTask('v2-1');
        await run.manager.retryTask('v2-2');
        await run.manager.retryTask('v2-3');
        await until(() => bench.world.toldTo('add').length == 3);
        for (final id in ['v2-1', 'v2-2', 'v2-3']) {
          expect(
            p.isWithin(bench.device.documents!, targetOf(id)),
            isTrue,
            reason: id,
          );
        }
        await expectAccess();
      });

      test('Resume all does too', () async {
        await bench.row(
          'v2-1',
          file: oldPlace('one'),
          phase: DownloadPhase.paused,
        );
        await bench.row(
          'v2-2',
          item: filmOf(2),
          file: oldPlace('two'),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.noPermission,
        );
        final run = bench.open();
        expect(await run.manager.resumeAll(), 0);
        await until(() => bench.world.toldTo('add').length == 2);
        await expectAccess();
      });

      test('the next episodes of a season go there', () async {
        final series = seriesOf(1);
        bench.finder.onFind = (wanted, _) =>
            LinkFound(linkTo('e${wanted.episode!.episode}'), bytes: 10);
        final run = bench.open();
        for (final episode in series.episodes!) {
          expect(
            await run.manager.start(
              DownloadRequest(
                item: series,
                episode: episode,
                like: linkTo('picked'),
              ),
            ),
            DownloadStart.started,
          );
        }
        for (var count = 1; count <= 2; count++) {
          await until(() => bench.world.toldTo('add').length == count);
          final id = bench.world.toldTo('add').last;
          expect(p.isWithin(films(), targetOf(id)), isTrue);
          bench.world.say(id, const StateRunning(bytes: 1, total: 10));
        }
        await expectAccess();
      });
    });
  }

  group('elsewhere, with a folder on a card', () {
    late String card;
    DownloadFile onCard(String name) =>
        DownloadFile(p.join(card, 'Skystream', name, name));
    setUp(() => bench.device.chosen = card = bench.device.card);

    test('that is out: a new download is not begun, and nothing is made in '
        'its place', () async {
      final run = bench.open();
      final check = await run.manager.check(linkTo('x1'), scope: CallScope());
      expect(check.folder, card, reason: 'whoever says why can name it');
      expect(check.hasLostFolder, isFalse);
      bench.check.onAsk = (_, {required inCompany}) async =>
          const LinkAnswer(problem: DownloadProblem.unsupported);
      final other = await run.manager.check(linkTo('x1'), scope: CallScope());
      expect(other.folder, card, reason: 'also beside a problem');
      expect(await run.manager.start(request(1)), DownloadStart.noPermission);
      expect(await bench.rows(), isEmpty);
      expect(Directory(card).existsSync(), isFalse);
    });

    test('that is out: its downloads wait for it, and go on where they were '
        'once it is back', () async {
      await bench.row('v2-1', file: onCard('one'), phase: DownloadPhase.paused);
      final run = bench.open();
      await run.manager.resumeTask('v2-1');
      final row = await only();
      expect(
        (row.phase, row.problem, row.file, row.receivedBytes),
        (DownloadPhase.failed, DownloadProblem.noPermission, onCard('one'), 5),
      );
      expect(bench.world.toldTo('add'), isEmpty);
      bench.device.insert();
      await run.manager.retryTask('v2-1');
      expect(targetOf('v2-1'), onCard('one').path);
    });

    test('and another one is chosen since: Retry takes them there, whether '
        'their link works or not', () async {
      await bench.row(
        'v2-1',
        file: onCard('one'),
        phase: DownloadPhase.failed,
        problem: DownloadProblem.noPermission,
      );
      await bench.row(
        'v2-2',
        item: filmOf(2),
        file: onCard('two'),
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
        bytes: null,
      );
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 10);
      final other = bench.device.chosen = p.join(bench.device.root.path, 'new');
      Directory(other).createSync();
      final run = bench.open();
      await run.manager.retryTask('v2-1');
      await run.manager.retryTask('v2-2');
      await until(() => bench.world.toldTo('add').length == 2);
      for (final id in ['v2-1', 'v2-2']) {
        expect(p.isWithin(other, targetOf(id)), isTrue, reason: id);
        expect((await bench.store.record(id))!.receivedBytes, isNull);
      }
    });

    test('and another one is chosen since, which has no room for the film of '
        'the new link: it says so', () async {
      await bench.row(
        'v2-1',
        file: onCard('one'),
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
        bytes: null,
        total: null,
      );
      bench.device.chosen = null;
      bench.space.free = 5;
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 10);
      await bench.open().manager.retryTask('v2-1');
      await until(
        () async => (await only()).problem == DownloadProblem.noSpace,
      );
      expect((await only()).phase, DownloadPhase.failed);
      expect(bench.world.toldTo('add'), isEmpty);
    });

    test('and another one is chosen since: what has arrived is not given up '
        'before the person has read that the card is out', () async {
      for (final (k, name) in ['one', 'two'].indexed) {
        await bench.row(
          'v2-${k + 1}',
          item: filmOf(k + 1),
          file: onCard(name),
          phase: DownloadPhase.paused,
          age: 2 - k,
        );
      }
      final other = bench.device.chosen = p.join(bench.device.root.path, 'new');
      Directory(other).createSync();
      final run = bench.open();
      // None has come to nothing: each row says something new.
      expect(await run.manager.resumeAll(), 0);
      for (final (id, name) in [('v2-1', 'one'), ('v2-2', 'two')]) {
        final row = (await bench.store.record(id))!;
        expect(
          (row.phase, row.problem, row.file, row.receivedBytes),
          (DownloadPhase.failed, DownloadProblem.noPermission, onCard(name), 5),
        );
      }
      expect(bench.world.toldTo('add'), isEmpty);
      // The first one's card was only slow. The second is started once more.
      bench.device.insert();
      await run.manager.retryTask('v2-1');
      expect(targetOf('v2-1'), onCard('one').path);
      Directory(card).deleteSync(recursive: true);
      await run.manager.retryTask('v2-2');
      expect(p.isWithin(other, targetOf('v2-2')), isTrue);
    });

    test('and the person picks another link for it: its subtitles come along, '
        'also those that lie on the card', () async {
      final subtitles = [
        SubtitleFile(url: 'https://cdn.site.test/en.srt', label: 'English'),
      ];
      await bench.row(
        'v2-1',
        file: onCard('one'),
        phase: DownloadPhase.failed,
        problem: DownloadProblem.noPermission,
        sideFiles: [
          DownloadSideFile(
            file: DownloadFile('${onCard('one').path}.srt'),
            label: 'English',
          ),
        ],
      );
      bench.device.chosen = null;
      final run = bench.open();
      expect(
        await run.manager.start(
          DownloadRequest(
            item: filmOf(1),
            link: linkTo('x1', subtitles: subtitles),
            bytes: 10,
          ),
        ),
        DownloadStart.started,
      );
      await until(() => bench.subtitles.asked.isNotEmpty);
      expect(bench.subtitles.asked.single, ['English']);
    });

    test('and the person picks another link for it: it goes to the folder that '
        'is chosen now', () async {
      await bench.row(
        'v2-1',
        file: onCard('one'),
        phase: DownloadPhase.failed,
        problem: DownloadProblem.noPermission,
      );
      bench.device.chosen = null;
      final run = bench.open();
      expect(await run.manager.start(request(1)), DownloadStart.started);
      expect((await bench.rows()).single.taskId, 'v2-1');
      expect(p.isWithin(bench.device.usual, targetOf('v2-1')), isTrue);
    });

    test('that is there: its downloads stay on it, whatever is chosen '
        'now', () async {
      bench.device
        ..insert()
        ..chosen = null;
      await bench.row('v2-1', file: onCard('one'), phase: DownloadPhase.paused);
      await bench.open().manager.resumeTask('v2-1');
      expect(targetOf('v2-1'), onCard('one').path);
      expect((await only()).receivedBytes, 5);
    });
  });
}
