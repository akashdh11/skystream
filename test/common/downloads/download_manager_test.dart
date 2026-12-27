// Plan 5B (Task 5B-8; 5B-R1 to R3, R10, R12, R15, R17, R23): the download manager
// over real files, a real database and a downloader played by hand. What a kill
// between two steps leaves is in download_manager_kill_test.dart, what a page is
// told in title_watch_test.dart.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_check.dart' show LinkAnswer;
import 'package:skystream/common/downloads/download_executor.dart' show RunsV2;
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/order_words.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/side_files.dart'
    show WantedSubtitle, subtitlesToSave;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/fake_download_executor.dart';
import 'support/download_bench.dart';

const _refused = StateStopped(StopReason.refused);
const _botCheck = StateStopped(StopReason.botCheck);
StateRunning _runs(int bytes) => StateRunning(bytes: bytes, total: 10);

void main() {
  late DownloadBench bench;
  setUp(() => bench = DownloadBench());

  DownloadRequest request(
    StreamResult link, {
    MultimediaItem? item,
    int? bytes = 10,
  }) => DownloadRequest(item: item ?? filmOf(1), link: link, bytes: bytes);

  /// The one download there is.
  Future<DownloadRecord> only() async =>
      (await bench.store.record((await bench.rows()).single.taskId))!;

  /// Starts the app with a download that runs, and gives its id.
  Future<(AppRun, String)> running({List<SubtitleFile>? subtitles}) async {
    final run = bench.open();
    final answer = await run.manager.start(
      request(linkTo('a', subtitles: subtitles)),
    );
    expect(answer, DownloadStart.started);
    final id = (await only()).taskId;
    bench.world.say(id, _runs(3));
    await until(() async => await bench.phaseOf(id) == DownloadPhase.running);
    return (run, id);
  }

  Future<void> comesTo(
    String id,
    DownloadPhase phase, [
    DownloadProblem? problem,
  ]) async {
    await until(() async => await bench.phaseOf(id) == phase, reason: '$phase');
    expect((await bench.store.record(id))!.problem, problem);
  }

  group('nothing runs without a reason', () {
    test('Library and a page with nothing to go on never make the executor, '
        'and neither does any question', () async {
      await bench.row('v3-paused', phase: DownloadPhase.paused);
      await bench.row(
        'v3-failed',
        item: filmOf(2),
        phase: DownloadPhase.failed,
        problem: DownloadProblem.siteBusy,
      );
      await bench.row(
        'v3-done',
        item: filmOf(3),
        phase: DownloadPhase.done,
        file: DownloadFile(bench.film('v3-done')),
      );
      final run = bench.open();
      await run.manager.attend();
      for (var id = 1; id <= 4; id++) {
        final page = run.manager.watchTitle(filmOf(id)).listen((_) {});
        await pumpEventQueue();
        await run.manager.copyOf(filmOf(id));
        await run.manager.check(linkTo('a'), scope: CallScope());
        await page.cancel();
      }
      // Nor what comes too late, nor a finished one that is deleted.
      await run.manager.pause(const DownloadId('https://site.test/film/1'));
      expect(
        await run.manager.delete(const DownloadId('https://site.test/film/3')),
        isTrue,
      );
      await run.manager.pauseAll();
      expect(bench.world.made, 0);
    });

    test("the page of a title with one to go on makes it, another title's "
        "doesn't", () async {
      await bench.row('v3-a');
      final run = bench.open();
      final other = run.manager.watchTitle(filmOf(2)).listen((_) {});
      addTearDown(other.cancel);
      await pumpEventQueue();
      expect(bench.world.made, 0);
      final own = run.manager.watchTitle(filmOf(1)).listen((_) {});
      addTearDown(own.cancel);
      await until(() => bench.world.toldTo('add').contains('v3-a'));
      expect(bench.world.made, 1);
    });

    test('on iOS a paused one makes it too', () async {
      await bench.row('v3-a', phase: DownloadPhase.paused);
      await bench.open(isForPaused: true).manager.attend();
      expect(bench.world.made, 1);
      expect(bench.world.toldTo('add'), isEmpty);
    });

    test("on iOS one that v2's downloader still has makes it too: only there "
        'it can become ours', () async {
      await bench.row(
        'v2-waits',
        phase: DownloadPhase.paused,
        link: DownloadLink(const {
          'v2': {'task': 'x'},
        }),
      );
      for (final (isForPaused, made) in [(false, 0), (true, 1)]) {
        final run = bench.open(isForPaused: isForPaused);
        await run.manager.attend();
        expect(bench.world.made, made);
        expect(bench.world.toldTo('add'), isEmpty);
      }
    });

    test(
      "on iOS Pause stops one that v2's downloader still runs, and Pause all "
      'too',
      () async {
        final v2 = DownloadLink(const {
          'v2': {'task': 'x'},
        });
        await bench.row('v2-one', link: v2);
        await bench.row('v2-two', link: v2);
        final maker = _RunsV2(bench.world);
        bench.engine = (_) => maker;
        final run = bench.open(isForPaused: true);
        await run.manager.pauseTask('v2-one');
        expect(maker.stopped, ['v2-one']);
        expect(await bench.phaseOf('v2-one'), DownloadPhase.paused);
        expect(await bench.phaseOf('v2-two'), DownloadPhase.running);
        await run.manager.pauseAll();
        expect(maker.stopped, ['v2-one', 'v2-two']);
        expect(await bench.phaseOf('v2-two'), DownloadPhase.paused);
      },
    );

    test('a performance run starts none by itself, but what a person asks '
        'for', () async {
      await bench.row('v3-a');
      final run = bench.open(goesOnByItself: false);
      await run.manager.attend();
      final page = run.manager.watchTitle(filmOf(1)).listen((_) {});
      addTearDown(page.cancel);
      await pumpEventQueue();
      expect(bench.world.made, 0);
      expect(
        await run.manager.start(request(linkTo('b'), item: filmOf(2))),
        DownloadStart.started,
      );
      expect(bench.world.toldTo('add'), hasLength(1));
      expect(bench.world.toldTo('add'), isNot(contains('v3-a')));
    });

    test('a system without a downloader answers "failed", and asks nobody '
        'for anything', () async {
      bench.hasMaker = false;
      await bench.row('v3-a', item: filmOf(2));
      final run = bench.open();
      expect(
        await run.manager.start(request(linkTo('a'))),
        DownloadStart.failed,
      );
      expect(bench.folder.asked, isEmpty);
      await run.manager.attend();
      expect(await bench.phaseOf('v3-a'), DownloadPhase.running);
    });

    test('another copy of the app downloads: nothing is changed, and the next '
        'need tries again', () async {
      await bench.row('v3-a');
      bench.world.isInUse = true;
      final run = bench.open();
      await run.manager.attend();
      expect(
        await run.manager.start(request(linkTo('b'), item: filmOf(2))),
        DownloadStart.failed,
      );
      expect(await bench.rows(), hasLength(1));
      expect(await bench.phaseOf('v3-a'), DownloadPhase.running);
      bench.world.isInUse = false;
      await run.manager.attend();
      expect(bench.world.toldTo('add'), ['v3-a']);
    });
  });

  group('what is matched', () {
    test("rows of v2's and those without a phase are never touched, not even "
        'by Pause all and Resume all', () async {
      final v2 = DownloadLink(const {
        'v2': {'task': 'x'},
      });
      await bench.row('v2-runs', link: v2);
      await bench.row('v2-waits', link: v2, phase: DownloadPhase.paused);
      await bench.row('v3-a', item: filmOf(2));
      await bench.store.save(
        DownloadRecord.of(taskId: 'old', item: filmOf(3), createdAtMs: 1),
      );
      // iOS: the package has it still.
      bench.world.states['v2-runs'] = const StateStarting();
      bench.world.states['v2-lost'] = const StateStarting();
      final run = bench.open();
      await run.manager.attend();
      await run.manager.pauseAll();
      await run.manager.resumeAll();
      expect(await bench.phaseOf('v2-runs'), DownloadPhase.running);
      expect(await bench.phaseOf('v2-waits'), DownloadPhase.paused);
      expect(await bench.phaseOf('old'), isNull);
      expect(
        {for (final line in bench.world.told) line.split(' ').last},
        {'v3-a'},
      );
    });

    test('a step before the match can take one over; one that fails keeps '
        'nobody back', () async {
      await bench.row(
        'v3-a',
        link: DownloadLink(const {
          'v2': {'task': 'x'},
        }),
      );
      final run = bench.open();
      run.manager.onAttach
        ..add(() async => throw StateError('broken'))
        ..add(
          () => bench.store.setLink(
            'v3-a',
            SavedLink.of(linkTo('a'), siteOf: bench.sites.siteOf)!.toLink(),
          ),
        );
      await run.manager.attend();
      expect(bench.world.toldTo('add'), ['v3-a']);
    });

    test('a root that was closed while it waited for the engine before makes '
        'none beside the next one', () async {
      final others = Completer<void>();
      bench.world.folderTakes = others.future;
      await bench.row('v3-a');
      final run = bench.open();
      final attending = run.manager.attend();
      await pumpEventQueue();
      final closing = run.manager.close();
      others.complete();
      await [attending, closing].wait;
      await pumpEventQueue();
      expect(bench.world.made, 0);
    });

    test('rows that came with a backup are paused, and wait for the '
        'person', () async {
      bench.world.hasFolder = false;
      await bench.row('v3-a');
      await bench.row('v3-b', item: filmOf(2), phase: DownloadPhase.queued);
      await bench.row('v3-c', item: filmOf(3), phase: DownloadPhase.paused);
      final run = bench.open();
      await run.manager.resume(const DownloadId('https://site.test/film/3'));
      await until(() => bench.world.toldTo('add').isNotEmpty);
      await run.manager.attend();
      expect(bench.world.toldTo('add'), ['v3-c']);
      expect(await bench.phaseOf('v3-a'), DownloadPhase.paused);
      expect(await bench.phaseOf('v3-b'), DownloadPhase.paused);
    });

    test('a database that is not read stops and deletes nothing, and the row '
        'follows as soon as it is', () async {
      final (run, id) = await running();
      run.store.cannotRead = true;
      bench.world.told.clear();
      bench.world.say(id, const StateStopped(StopReason.other));
      await pumpEventQueue(times: 200);
      expect(bench.world.told, isEmpty);
      expect(await bench.phaseOf(id), DownloadPhase.running);
      run.store.cannotRead = false;
      await comesTo(id, DownloadPhase.failed);
    });

    test('one whose row is gone is removed there, once', () async {
      bench.world.tellsRemovals = true;
      final (_, id) = await running();
      await bench.store.remove(id);
      bench.world.say(id, const StateWaiting(WaitReason.busy));
      await until(() => bench.world.toldTo('remove').isNotEmpty);
      await pumpEventQueue(times: 200);
      expect(bench.world.toldTo('remove'), [id]);
    });
  });

  group('start', () {
    test('a new one: the row holds the link and its place, and the order the '
        "same, with today's cookies, which the row never has", () async {
      bench.sites.cookies['cdn.site.test'] = {'cf_clearance': 'made-up-cookie'};
      final run = bench.open();
      expect(
        await run.manager.start(
          request(
            linkTo(
              'a',
              headers: {
                'Cookie': '$kPlantedCookie; cf_clearance=older',
                'Referer': 'https://site.test/',
              },
            ),
          ),
        ),
        DownloadStart.started,
      );
      final record = await only();
      expect(isDownloadId(record.taskId), isTrue);
      expect(record.taskId, startsWith('v3-'));
      expect(record.phase, DownloadPhase.queued);
      expect((record.totalBytes, record.receivedBytes), (10, null));
      expect(record.file!.path, bench.target('Film 1'));
      final link = SavedLink.read(record.link)!;
      expect(link.headers['Cookie'] == kPlantedCookie, isTrue);
      expect('${record.link!.data}'.contains('cf_clearance'), isFalse);

      final recipe = bench.world.orders[record.taskId]!.recipe;
      expect(recipe.address == '${link.address}', isTrue);
      expect(recipe.site, 'site.test');
      expect(recipe.homeCookies, {'cf_clearance'});
      expect(
        recipe.headers['Cookie']!.endsWith('cf_clearance=made-up-cookie'),
        isTrue,
      );
      expect(recipe.justChosen, isFalse);
      expect(recipe.size, 10);
      expect(recipe.target, bench.target('Film 1'));
      expect(
        p.relative(recipe.part, from: bench.device.usual),
        p.join(
          'Skystream',
          '.parts',
          'app.test-0123456789ab',
          '${record.taskId}.part',
        ),
      );
    });

    test('two starts of one id at once are one download, and two of two '
        "don't wait for each other", () async {
      final run = bench.open();
      final hold = Completer<void>();
      String? held;
      bench.world.meanwhile = (order, id) async {
        if (order != 'add' || held != null) return;
        held = id;
        await hold.future;
      };
      final one = run.manager.start(request(linkTo('a')));
      final again = run.manager.start(request(linkTo('b')));
      await until(() => held != null);
      expect(
        await run.manager.start(request(linkTo('c'), item: filmOf(2))),
        DownloadStart.started,
      );
      expect(bench.begun, 1);
      hold.complete();
      expect(await one, DownloadStart.started);
      expect(await again, DownloadStart.alreadyThere);
      expect(bench.begun, 2, reason: 'the one that was there began before');
      expect(await bench.rows(), hasLength(2));
      expect(bench.world.toldTo('add'), hasLength(2));
    });

    for (final phase in [
      DownloadPhase.queued,
      DownloadPhase.starting,
      DownloadPhase.running,
      DownloadPhase.waiting,
    ]) {
      test('one that is ${phase.name} is there already', () async {
        await bench.row('v3-a', phase: phase);
        final run = bench.open();
        expect(
          await run.manager.start(request(linkTo('b'))),
          DownloadStart.alreadyThere,
        );
        expect(await bench.rows(), hasLength(1));
      });
    }

    test('a finished one is there already while its film is, or its card is '
        'out', () async {
      await bench.row(
        'v3-a',
        phase: DownloadPhase.done,
        file: DownloadFile(bench.film('v3-a')),
      );
      await bench.row(
        'v3-b',
        item: filmOf(2),
        phase: DownloadPhase.done,
        file: DownloadFile(
          p.join(bench.device.card, 'Skystream', 'b', 'b.mkv'),
        ),
      );
      final run = bench.open();
      for (final id in [1, 2]) {
        expect(
          await run.manager.start(request(linkTo('x'), item: filmOf(id))),
          DownloadStart.alreadyThere,
        );
      }
      expect(bench.world.made, 0);
    });

    test(
      'a finished one whose film is gone starts anew in its own row',
      () async {
        await bench.row(
          'v3-a',
          phase: DownloadPhase.done,
          file: DownloadFile('${bench.target('v3-a')}.mkv'),
        );
        final run = bench.open();
        expect(
          await run.manager.start(request(linkTo('b'), bytes: 20)),
          DownloadStart.started,
        );
        final record = await only();
        expect(record.taskId, 'v3-a');
        expect(record.phase, DownloadPhase.queued);
        expect((record.totalBytes, record.receivedBytes), (20, null));
        expect(record.finishedAtMs, isNull);
        expect(p.extension(record.file!.path), isEmpty);
        expect(bench.world.orders['v3-a']!.recipe.address, contains('/b.mkv'));
      },
    );

    test('the words for the notice go with it where the engine shows one, and '
        'nowhere else', () async {
      await bench.open().manager.start(request(linkTo('a')));
      expect(bench.world.orders.values.single.words, isNull);

      final english = AppLocalizationsEn();
      final phone = DownloadBench()
        ..wordsFor = (record) => orderWordsFor(english, record);
      await phone.open().manager.start(request(linkTo('a')));
      final row = await phone.store.record((await phone.rows()).single.taskId);
      final words = phone.world.orders[row!.taskId]!.words!;
      expect(words.toPlain(), orderWordsFor(english, row).toPlain());
      expect(words.name, filmOf(1).title);
    });

    test('a paused one goes on, with its own link', () async {
      await bench.row('v3-a', phase: DownloadPhase.paused);
      final run = bench.open();
      expect(
        await run.manager.start(request(linkTo('b'))),
        DownloadStart.started,
      );
      expect(await bench.phaseOf('v3-a'), DownloadPhase.queued);
      final recipe = bench.world.orders['v3-a']!.recipe;
      expect(recipe.address, contains('/v3-a.mkv'));
      expect(recipe.justChosen, isFalse);
    });

    test('a failed one takes the new link, marked as just chosen until the '
        'film arrives', () async {
      await bench.row(
        'v3-a',
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
        bytes: 4,
      );
      final run = bench.open();
      expect(
        await run.manager.start(request(linkTo('b'), bytes: 8)),
        DownloadStart.started,
      );
      final recipe = bench.world.orders['v3-a']!.recipe;
      expect(recipe.address, contains('/b.mkv'));
      expect((recipe.justChosen, recipe.size), (true, 8));
      expect(recipe.target, bench.target('v3-a'), reason: 'its part goes on');
      final record = await only();
      expect((record.totalBytes, record.receivedBytes), (8, 4));
      expect(record.problem, isNull);

      // Paused before anything came: it is still the new link.
      await run.manager.pause(DownloadId.of(filmOf(1)));
      await run.manager.resume(DownloadId.of(filmOf(1)));
      expect(bench.world.orders['v3-a']!.recipe.justChosen, isTrue);
      bench.world.say('v3-a', _runs(5));
      await until(
        () async => !SavedLink.read((await only()).link)!.isJustChosen,
      );
      await run.manager.pause(DownloadId.of(filmOf(1)));
      await run.manager.resume(DownloadId.of(filmOf(1)));
      expect(bench.world.orders['v3-a']!.recipe.justChosen, isFalse);
    });

    test('with a new link the row names the add-on it is from, so that Next '
        'asks that one', () async {
      final before = filmOf(1).copyWith(streamAddonUrl: 'https://one.test');
      await bench.row(
        'v3-a',
        item: before,
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
      );
      final run = bench.open();
      final now = filmOf(1).copyWith(streamAddonUrl: 'https://two.test');
      expect(
        await run.manager.start(request(linkTo('b'), item: now)),
        DownloadStart.started,
      );
      final record = await only();
      expect(record.title.streamAddonUrl, 'https://two.test');
      expect(record.title.title, before.title);

      // And one that no add-on gave names none.
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      await run.manager.start(request(linkTo('c')));
      expect((await only()).title.streamAddonUrl, isNull);
    });

    test('what stands in the way is said, and queues nothing', () async {
      final run = bench.open();
      Future<DownloadStart> start() => run.manager.start(request(linkTo('a')));
      for (final (answer, start_) in [
        (FolderAnswer.full, DownloadStart.noSpace),
        (FolderAnswer.notAllowed, DownloadStart.noPermission),
        (FolderAnswer.unwritable, DownloadStart.noPermission),
        (FolderAnswer.gone, DownloadStart.noPermission),
      ]) {
        bench.folder.answer = answer;
        expect(await start(), start_, reason: '$answer');
      }
      expect(bench.begun, 0);
      bench.folder.answer = FolderAnswer.ready;
      bench.space.free = 200 * 1024 * 1024 + 9;
      expect(await start(), DownloadStart.noSpace);
      bench.space
        ..free = null
        ..largestFile = 9;
      expect(await start(), DownloadStart.failed);
      expect(
        await run.manager.start(
          request(const StreamResult(url: 'rtmp://made.up/film', source: '')),
        ),
        DownloadStart.failed,
      );
      expect(await bench.rows(), isEmpty);
      expect(bench.world.made, 0);
    });

    test('there must be room for what the others still need, too', () async {
      await bench.row('v3-a', item: filmOf(2), bytes: 100, total: 1000);
      await bench.row(
        'v3-b',
        item: filmOf(3),
        phase: DownloadPhase.paused,
        total: 5000,
      );
      final run = bench.open();
      const spare = 200 * 1024 * 1024;
      bench.space.free = spare + 10 + 899;
      expect(
        await run.manager.start(request(linkTo('x'))),
        DownloadStart.noSpace,
      );
      bench.space.free = spare + 10 + 900;
      expect(
        await run.manager.start(request(linkTo('x'))),
        DownloadStart.started,
      );
    });

    test('the executor refuses: a new row goes again, one that was there is '
        'as it was', () async {
      final before = await bench.row(
        'v3-a',
        phase: DownloadPhase.failed,
        problem: DownloadProblem.siteBusy,
      );
      final paused = await bench.row(
        'v3-p',
        item: filmOf(2),
        phase: DownloadPhase.paused,
      );
      bench.world.refusesAll = true;
      final run = bench.open();
      for (final item in [filmOf(1), filmOf(2), filmOf(3)]) {
        expect(
          await run.manager.start(request(linkTo('x'), item: item)),
          DownloadStart.failed,
        );
      }
      expect(await bench.rows(), hasLength(2));
      expect(await bench.store.record('v3-a') == before, isTrue);
      expect(await bench.store.record('v3-p') == paused, isTrue);
    });

    test('a start waits for a removal of the same id, and a new download has '
        'an id that was never used before', () async {
      final (run, first) = await running();
      final id = DownloadId.of(filmOf(1));
      final hold = Completer<void>();
      bench.world.meanwhile = (order, _) =>
          order == 'remove' ? hold.future : Future.value();
      final leaving = run.manager.cancel(id);
      await until(() async => (await bench.rows()).isEmpty);
      DownloadStart? answer;
      unawaited(
        run.manager.start(request(linkTo('b'))).then((it) => answer = it),
      );
      await pumpEventQueue(times: 100);
      expect(answer, isNull);
      expect(await bench.rows(), isEmpty);
      hold.complete();
      await leaving;
      await until(() => answer != null);
      expect(answer, DownloadStart.started);
      final second = (await only()).taskId;
      expect(second, isNot(first));

      // A finished one that is deleted, the same.
      final path = bench.film('x', at: (await only()).file!.path);
      bench.world.say(second, StateDone(path, size: 10));
      await comesTo(second, DownloadPhase.done);
      expect(await run.manager.delete(id), isTrue);
      expect(File(path).existsSync(), isFalse);
      expect(
        await run.manager.start(request(linkTo('c'))),
        DownloadStart.started,
      );
      expect({first, second, (await only()).taskId}, hasLength(3));
    });
  });

  group('how it ends', () {
    test('a film that is there is done, and the executor forgets it', () async {
      final (_, id) = await running();
      final path = bench.film('x', at: (await only()).file!.path);
      bench.world.say(id, StateDone(path, size: 10));
      await comesTo(id, DownloadPhase.done);
      final record = await only();
      expect(record.file!.path, path);
      expect((record.totalBytes, record.receivedBytes), (10, 10));
      expect(record.finishedAtMs, isNotNull);
      expect(record.link, isNull);
      await until(() => bench.world.toldTo('forget').isNotEmpty);
      expect(bench.world.states, isEmpty);
    });

    test('a film that is shorter than it should be, or not there, has '
        'failed, and nothing says "done" again', () async {
      final (run, id) = await running();
      final path = bench.film('x', at: (await only()).file!.path, bytes: 9);
      bench.world.say(id, StateDone(path, size: 10));
      await comesTo(id, DownloadPhase.failed);
      await until(() => bench.world.toldTo('remove').isNotEmpty);
      File(path).deleteSync();
      await run.manager.retry(DownloadId.of(filmOf(1)));
      expect(await bench.phaseOf(id), DownloadPhase.queued);
      bench.world.say(id, StateDone(path, size: 10));
      await comesTo(id, DownloadPhase.failed);
    });

    test('a film whose card went out is found when it is back', () async {
      final (run, id) = await running();
      bench.device.insert();
      final path = bench.film('x', at: p.join(bench.device.card, 'x', 'x'));
      final away = '${bench.device.card}-away';
      Directory(bench.device.card).renameSync(away);
      bench.world.say(id, StateDone(path, size: 10));
      await comesTo(id, DownloadPhase.failed, DownloadProblem.noPermission);
      expect(bench.world.toldTo('remove'), isEmpty);
      Directory(away).renameSync(bench.device.card);
      await run.manager.attend();
      await comesTo(id, DownloadPhase.done);
    });

    test('a film that was said to be done long ago is not what lies at its '
        'place now: Cancel leaves that', () async {
      final (run, id) = await running();
      bench.device.insert();
      final path = bench.film('x', at: p.join(bench.device.card, 'x', 'x'));
      final away = '${bench.device.card}-away';
      Directory(bench.device.card).renameSync(away);
      bench.world.say(id, StateDone(path, size: 10));
      await comesTo(id, DownloadPhase.failed, DownloadProblem.noPermission);
      Directory(away).renameSync(bench.device.card);
      // The executor looks again, and that isn't its film any more.
      bench.world.meanwhile = (order, id) async {
        if (order == 'remove') bench.world.states.remove(id);
      };
      await run.manager.cancel(DownloadId.of(filmOf(1)));
      expect(await bench.rows(), isEmpty);
      expect(File(path).existsSync(), isTrue);
    });

    for (final (reason, problem) in [
      (StopReason.refused, DownloadProblem.linkExpired),
      (StopReason.busy, DownloadProblem.siteBusy),
      (StopReason.noSpace, DownloadProblem.noSpace),
      (StopReason.tooLarge, DownloadProblem.tooLarge),
      (StopReason.noAccess, DownloadProblem.noPermission),
      (StopReason.playlist, DownloadProblem.unsupported),
      (StopReason.other, null),
    ]) {
      test('stopped, ${reason.name}: failed, ${problem?.name}', () async {
        final (_, id) = await running();
        bench.world.say(id, StateStopped(reason, bytes: 7, total: 10));
        await comesTo(id, DownloadPhase.failed, problem);
        expect((await only()).receivedBytes, 7, reason: 'its part is there');
        expect(bench.world.toldTo('remove'), isEmpty);
      });
    }

    test('a drive so full that not even its row can be written: that is tried '
        'until it says so', () async {
      final (run, id) = await running();
      run.store.cannotWrite = true;
      // The engine says it once, and nothing after it.
      bench.world.say(
        id,
        const StateStopped(StopReason.noSpace, bytes: 7, total: 10),
      );
      await until(() => run.store.refused > 3);
      expect(await bench.phaseOf(id), DownloadPhase.running);
      run.store.cannotWrite = false;
      await comesTo(id, DownloadPhase.failed, DownloadProblem.noSpace);
      expect((await only()).receivedBytes, 7);
      final writes = run.store.writes.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(run.store.writes, hasLength(writes), reason: 'it is written once');
      expect(bench.world.toldTo('add'), hasLength(1));
    });

    test('where nobody says why, the folder tells: no room for the '
        'rest', () async {
      final (_, id) = await running();
      bench.space.free = 2;
      bench.world.say(
        id,
        const StateStopped(StopReason.other, bytes: 7, total: 10),
      );
      await comesTo(id, DownloadPhase.failed, DownloadProblem.noSpace);
    });

    test('it waits for a network, or for the site', () async {
      final (_, id) = await running();
      bench.world.say(id, const StateWaiting(WaitReason.noNetwork));
      await comesTo(id, DownloadPhase.waiting, DownloadProblem.noNetwork);
      bench.world.say(id, const StateWaiting(WaitReason.busy));
      await until(
        () async => (await only()).problem == DownloadProblem.siteBusy,
      );
      bench.world.say(id, _runs(4));
      await comesTo(id, DownloadPhase.running);
    });
  });

  group('a bot check', () {
    const host = 'cdn.site.test';

    test('the app has newer cookies: it is handed over with them, and nobody '
        'solves anything', () async {
      bench.sites.cookies[host] = {'check': 'old'};
      final (_, id) = await running();
      bench.sites.cookies[host] = {'check': 'new'};
      bench.world.say(id, _botCheck);
      await until(() => bench.world.toldTo('add').length == 2);
      expect(
        bench.world.orders[id]!.recipe.headers['Cookie']!.endsWith('check=new'),
        isTrue,
      );
      expect(bench.sites.solved, isEmpty);
    });

    test('the solver earns them behind the scenes, once for a refusal, and '
        'the row says "starting"; refused again, the link is dead', () async {
      final earned = Completer<Map<String, String>>();
      bench.sites.onSolve = (_) => earned.future;
      final (run, id) = await running();
      bench.world.say(id, _botCheck);
      await comesTo(id, DownloadPhase.starting);
      await run.manager.attend();
      earned.complete({'check': 'earned'});
      await until(() => bench.world.toldTo('add').length == 2);
      expect(bench.sites.solved, [host]);
      final recipe = bench.world.orders[id]!.recipe;
      expect(recipe.homeCookies, {'check'});
      expect(recipe.headers['Cookie']!.endsWith('check=earned'), isTrue);

      bench.world.say(id, _botCheck);
      await comesTo(id, DownloadPhase.failed, DownloadProblem.linkExpired);
      expect(bench.sites.solved, [host]);
      expect(bench.world.toldTo('add'), hasLength(2));
    });

    test('once it was served, or a person tries again, the next one is asked '
        'about anew', () async {
      bench.sites.onSolve = (_) async => {
        'check': '${bench.sites.solved.length}',
      };
      final (run, id) = await running();
      for (var times = 1; times <= 2; times++) {
        bench.world.say(id, _botCheck);
        await until(() => bench.world.toldTo('add').length == times + 1);
        bench.world.say(id, _runs(3 + times));
        await comesTo(id, DownloadPhase.running);
      }
      bench.world.say(id, _refused);
      await comesTo(id, DownloadPhase.failed, DownloadProblem.linkExpired);
      await run.manager.retry(DownloadId.of(filmOf(1)));
      // Nobody has another link, so the old one is tried once more.
      await until(() => bench.world.toldTo('add').length == 4);
      bench.world.say(id, _botCheck);
      await until(() => bench.sites.solved.length == 3);
    });

    test('nobody gets past it: the link is dead', () async {
      final (_, id) = await running();
      bench.world.say(id, _botCheck);
      await comesTo(id, DownloadPhase.failed, DownloadProblem.linkExpired);
      expect(bench.sites.solved, [host]);
      expect(bench.world.toldTo('add'), hasLength(1));
    });

    test('a pause and a cancel do not wait for it, and it starts nothing '
        'afterwards', () async {
      for (final isCancel in [false, true]) {
        bench = DownloadBench();
        final earned = Completer<Map<String, String>>();
        bench.sites.onSolve = (_) => earned.future;
        final (run, id) = await running();
        bench.world.say(id, _botCheck);
        await until(() => bench.sites.solved.isNotEmpty);
        final own = DownloadId.of(filmOf(1));
        isCancel ? await run.manager.cancel(own) : await run.manager.pause(own);
        earned.complete({'check': 'late'});
        await pumpEventQueue(times: 200);
        expect(bench.world.toldTo('add'), hasLength(1));
        expect(
          await bench.phaseOf(id),
          isCancel ? isNull : DownloadPhase.paused,
        );
      }
    });
  });

  group('what a person asks for', () {
    test('a quick Pause and Resume leaves it running, whatever the pause '
        'brings', () async {
      final (run, id) = await running();
      final own = DownloadId.of(filmOf(1));
      for (var times = 0; times < 5; times++) {
        final pause = run.manager.pause(own);
        final resume = run.manager.resume(own);
        await (pause, resume).wait;
      }
      await pumpEventQueue(times: 200);
      expect(await bench.phaseOf(id), DownloadPhase.queued);
      expect(bench.world.isAtWork(id), isTrue);
      expect(bench.world.toldTo('remove'), isEmpty);
      expect(bench.world.toldTo('add'), hasLength(6), reason: 'one each');
      // The last word on a pause can come after the hand-over. It is the answer
      // to an order, not the system's own stop, and orders nothing itself.
      bench.world.say(id, const StatePaused(PausedBy.order));
      await pumpEventQueue(times: 50);
      expect(bench.world.toldTo('add'), hasLength(6), reason: 'a late echo');
      bench.world.say(id, _runs(4));
      await comesTo(id, DownloadPhase.running);
    });

    test('a pause from the notice while the app is open: its row says it, and '
        'Resume goes on', () async {
      final (run, id) = await running();
      bench.world.say(id, const StatePaused(PausedBy.notification));
      await comesTo(id, DownloadPhase.paused);
      await pumpEventQueue(times: 50);
      expect(bench.world.toldTo('add'), hasLength(1), reason: 'It stays so.');
      await run.manager.resume(DownloadId.of(filmOf(1)));
      expect(bench.world.toldTo('add'), hasLength(2));
      expect(bench.world.isAtWork(id), isTrue);
    });

    test('a pause from the notice while the app was closed: the next start '
        'finds it, and hands nothing over', () async {
      await bench.row('v3-a', phase: DownloadPhase.running);
      bench.world.states['v3-a'] = const StatePaused(PausedBy.notification);
      final run = bench.open();
      await run.manager.attend();
      await comesTo('v3-a', DownloadPhase.paused);
      await pumpEventQueue(times: 50);
      expect(bench.world.toldTo('add'), isEmpty);
      await run.manager.resume(DownloadId.of(filmOf(1)));
      expect(bench.world.toldTo('add'), ['v3-a']);
    });

    group('while no engine gets ready', () {
      setUp(() => bench.world.isAlone = true);

      const byNotice = StatePaused(PausedBy.notification);
      final film = DownloadId.of(filmOf(1));

      /// The app has looked, and no more than that.
      Future<void> look(AppRun run) async {
        await run.manager.attend();
        await pumpEventQueue(times: 50);
      }

      test('Resume after a pause from the notice: it stays queued, and is '
          'handed over when the app looks next', () async {
        final (run, id) = await running();
        bench.world.say(id, byNotice);
        await comesTo(id, DownloadPhase.paused);
        bench.world
          ..isAway = true
          ..told.clear();
        expect(await run.manager.resumeTask(id), isTrue);
        expect(await bench.phaseOf(id), DownloadPhase.queued);
        await look(run);
        expect(await bench.phaseOf(id), DownloadPhase.queued);
        expect(bench.world.states[id], byNotice, reason: 'It has not heard.');

        bench.world.isAway = false;
        expect(await bench.phaseOf(id), DownloadPhase.queued);
        await look(run);
        expect(bench.world.toldTo('add'), [id]);
        expect(await bench.phaseOf(id), DownloadPhase.queued);
        expect(bench.world.isAtWork(id), isTrue);
      });

      test('the same before the app has ever reached one', () async {
        await bench.row('v3-a', phase: DownloadPhase.paused);
        bench.world
          ..states['v3-a'] = byNotice
          ..isAway = true;
        final run = bench.open();
        expect(await run.manager.resumeTask('v3-a'), isTrue);
        expect(await bench.phaseOf('v3-a'), DownloadPhase.queued);
        bench.world.isAway = false;
        await look(run);
        expect(bench.world.toldTo('add'), ['v3-a']);
        expect(await bench.phaseOf('v3-a'), DownloadPhase.queued);
      });

      test(
        'a pause from the notice that comes after the Resume counts',
        () async {
          final (run, id) = await running();
          bench.world.say(id, byNotice);
          await comesTo(id, DownloadPhase.paused);
          bench.world.isAway = true;
          await run.manager.resume(film);
          bench.world
            ..isAway = false
            ..told.clear()
            ..say(id, byNotice);
          await comesTo(id, DownloadPhase.paused);
          await look(run);
          expect(bench.world.toldTo('add'), isEmpty);
        },
      );

      test('Resume after a Pause of the app, and Retry: they stay queued '
          'too', () async {
        await bench.row(
          'v3-b',
          item: filmOf(2),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.noSpace,
        );
        bench.world.states['v3-b'] = const StateStopped(StopReason.noSpace);
        final run = bench.open();
        await run.manager.start(request(linkTo('a')));
        final id = (await bench.rows())
            .firstWhere((row) => row.taskId != 'v3-b')
            .taskId;
        bench.world.say(id, _runs(3));
        await comesTo(id, DownloadPhase.running);
        await run.manager.pause(film);
        bench.world
          ..isAway = true
          ..told.clear();
        expect(await run.manager.resumeTask(id), isTrue);
        expect(await run.manager.retryTask('v3-b'), isTrue);
        await look(run);
        expect(await bench.phaseOf(id), DownloadPhase.queued);
        expect(await bench.phaseOf('v3-b'), DownloadPhase.queued);
        bench.world.isAway = false;
        await look(run);
        expect(bench.world.toldTo('add'), unorderedEquals([id, 'v3-b']));
      });

      test('Cancel before the app has reached one: no list shows it, a word is '
          'left, and the next look finishes it, also after a kill', () async {
        for (final isKilled in [false, true]) {
          final bench = DownloadBench();
          await bench.row('v3-a', phase: DownloadPhase.running);
          bench.world
            ..isAlone = true
            ..states['v3-a'] = _runs(3)
            ..isAway = true;
          var run = bench.open();
          expect((await run.manager.remove(['v3-a'])).gone, {'v3-a'});
          expect(bench.world.left, {'v3-a': LeftOrder.cancelled});
          expect(await bench.rows(), isEmpty);
          if (isKilled) run = bench.open();
          // Nothing but the engine can finish it.
          expect(await run.manager.finishLeftOvers(), isEmpty);
          await look(run);
          expect(await bench.store.removing(), hasLength(1));
          expect(await bench.rows(), isEmpty);

          bench.world.isAway = false;
          await look(run);
          expect(bench.world.toldTo('remove'), ['v3-a']);
          expect(await bench.store.removing(), isEmpty);
          expect(await bench.rows(), isEmpty);
        }
      });

      test('Cancel when the engine has gone: it stays cancelled', () async {
        final (run, id) = await running();
        bench.world.isAway = true;
        expect((await run.manager.remove([id])).refused, isEmpty);
        expect(bench.world.left, {id: LeftOrder.cancelled});
        await look(run);
        expect(await bench.rows(), isEmpty);
        expect(await bench.store.removing(), hasLength(1));
        bench.world.isAway = false;
        await look(run);
        expect(bench.world.states, isEmpty);
        expect(await bench.store.removing(), isEmpty);
      });

      test('a Cancel that the engine refuses is taken back. It is paused, for '
          'the next engine too', () async {
        final (run, id) = await running();
        bench.world.meanwhile = (order, _) async {
          if (order == 'remove') throw StateError('made up');
        };
        expect((await run.manager.remove([id])).refused, {id});
        // It only stands still there: its journal says that it goes on.
        expect(bench.world.left, {id: LeftOrder.paused});
        expect(await bench.phaseOf(id), DownloadPhase.paused);
      });

      test('Pause: a word is left, and a Resume takes it back', () async {
        final (run, id) = await running();
        bench.world.isAway = true;
        await run.manager.pauseTask(id);
        expect(await bench.phaseOf(id), DownloadPhase.paused);
        expect(bench.world.left, {id: LeftOrder.paused});
        await run.manager.resumeTask(id);
        expect(await bench.phaseOf(id), DownloadPhase.queued);
        expect(bench.world.left, isEmpty);
      });

      test('Pause before the app has reached one leaves a word too', () async {
        await bench.row('v3-a', phase: DownloadPhase.running);
        bench.world.isAway = true;
        final run = bench.open();
        await run.manager.pauseTask('v3-a');
        expect(bench.world.left, {'v3-a': LeftOrder.paused});
      });

      test('a new one has its row, and goes when the app looks next', () async {
        // What makes the app reach the engine.
        final (run, _) = await running();
        bench.world
          ..isAway = true
          ..told.clear();
        final other = request(linkTo('b'), item: filmOf(2));
        expect(await run.manager.start(other), DownloadStart.started);
        final row = (await bench.rows()).firstWhere(
          (row) => row.phase == DownloadPhase.queued,
        );
        bench.world.isAway = false;
        await look(run);
        expect(bench.world.toldTo('add'), [row.taskId]);
      });
    });

    test('a pause while it starts: it ends paused', () async {
      final run = bench.open();
      final hold = Completer<void>();
      bench.world.meanwhile = (order, _) =>
          order == 'add' ? hold.future : Future.value();
      final starting = run.manager.start(request(linkTo('a')));
      await until(() => bench.world.told.isNotEmpty);
      final pausing = run.manager.pause(DownloadId.of(filmOf(1)));
      await pumpEventQueue();
      hold.complete();
      expect(await starting, DownloadStart.started);
      await pausing;
      await pumpEventQueue(times: 100);
      expect((await only()).phase, DownloadPhase.paused);
      expect(bench.world.states.values.single, isA<StatePaused>());
    });

    test('a removal while it starts: nothing is left', () async {
      final run = bench.open();
      final hold = Completer<void>();
      bench.world.meanwhile = (order, _) =>
          order == 'add' ? hold.future : Future.value();
      final starting = run.manager.start(request(linkTo('a')));
      await until(() => bench.world.told.isNotEmpty);
      final leaving = run.manager.cancel(DownloadId.of(filmOf(1)));
      await until(() async => (await bench.rows()).isEmpty);
      hold.complete();
      await (starting, leaving).wait;
      expect(await bench.store.removing(), isEmpty);
      expect(await bench.rows(), isEmpty);
      expect(bench.world.states, isEmpty);
    });

    test('a removal while it finishes takes the film with it', () async {
      final (run, id) = await running();
      final path = '${(await only()).file!.path}.mkv';
      bench.world.meanwhile = (order, _) async {
        if (order != 'remove') return;
        bench.film('x', at: p.withoutExtension(path));
        bench.world.say(id, StateDone(path, size: 10));
      };
      await run.manager.cancel(DownloadId.of(filmOf(1)));
      expect(File(path).existsSync(), isFalse);
      expect(await bench.rows(), isEmpty);
      expect(await bench.store.removing(), isEmpty);
      expect(bench.world.states, isEmpty);
    });

    test('a pause while it finishes: it is done', () async {
      final (run, id) = await running();
      final path = '${(await only()).file!.path}.mkv';
      bench.world.meanwhile = (order, _) async {
        if (order != 'pause') return;
        bench.film('x', at: p.withoutExtension(path));
        bench.world.say(id, StateDone(path, size: 10));
      };
      await run.manager.pause(DownloadId.of(filmOf(1)));
      await comesTo(id, DownloadPhase.done);
    });

    for (final (what, go) in [
      ('Resume', (AppRun run) => run.manager.resumeTask('v3-a')),
      (
        'Download',
        (AppRun run) async => expect(
          await run.manager.start(request(linkTo('b'))),
          DownloadStart.started,
        ),
      ),
    ]) {
      test('$what on a paused one that had come to its end before a kill: it '
          'is done, and nothing is fetched again', () async {
        await bench.row('v3-a', phase: DownloadPhase.paused);
        final path = bench.film('v3-a');
        bench.world.states['v3-a'] = StateDone(path, size: 10);
        await go(bench.open());
        await comesTo('v3-a', DownloadPhase.done);
        expect(bench.world.toldTo('add'), isEmpty);
        expect((await only()).file!.path, endsWith('.mkv'));
        expect(bench.world.states, isEmpty);
      });
    }

    test('the same for a failed one, by Try again and by a new link; when the '
        'film is gone since, it begins anew', () async {
      for (final (n, isThere) in [(1, true), (2, true), (3, false)]) {
        final id = 'v3-$n';
        await bench.row(id, item: filmOf(n), phase: DownloadPhase.failed);
        final path = isThere ? bench.film(id) : '${bench.target(id)}.mkv';
        bench.world.states[id] = StateDone(path, size: 10);
      }
      final run = bench.open(goesOnByItself: false);
      await run.manager.retryTask('v3-1');
      expect(await bench.phaseOf('v3-1'), DownloadPhase.done);
      expect(
        await run.manager.start(request(linkTo('b'), item: filmOf(2))),
        DownloadStart.alreadyThere,
      );
      expect(await bench.phaseOf('v3-2'), DownloadPhase.done);
      expect(bench.world.toldTo('add'), isEmpty);
      await run.manager.retryTask('v3-3');
      await comesTo('v3-3', DownloadPhase.queued);
      expect(bench.world.toldTo('add'), ['v3-3']);
      expect(bench.world.isAtWork('v3-3'), isTrue);
    });

    test("one that can't be removed stays, paused, and nothing starts it "
        'again', () async {
      final (run, id) = await running();
      bench.world.meanwhile = (order, _) async {
        if (order == 'remove') throw StateError('its part is held');
      };
      final removal = await run.manager.remove([id]);
      expect(removal.gone, isEmpty);
      expect(removal.refused, {id});
      expect(await bench.phaseOf(id), DownloadPhase.paused);
      bench.world.meanwhile = null;
      await run.manager.attend();
      expect(bench.world.toldTo('add'), hasLength(1));
      // The way out: the row alone.
      final entry = await run.manager.remove([id], entryOnly: true);
      expect(entry.gone, {id});
      expect(await bench.rows(), isEmpty);
    });

    // It has no film yet that could be left behind, and the sweep takes its part
    // once the card is back.
    test('one whose card is out goes all the same', () async {
      bench.device.chosen = bench.device.card;
      bench.device.insert();
      final (run, id) = await running();
      Directory(bench.device.card).deleteSync(recursive: true);
      final removal = await run.manager.remove([id]);
      expect(removal.gone, {id});
      expect(await bench.rows(), isEmpty);
      expect(bench.world.isAtWork(id), isFalse);
    });

    test('an order finds its download by the id of today, when the list has '
        'changed', () async {
      final before = seriesOf(1);
      await bench.row('v3-a', item: before, episode: before.episodes!.first);
      final today = seriesOf(
        1,
        episodes: [
          episodeOf(1),
          episodeOf(1, name: 'Episode 1 Hindi'),
          episodeOf(2),
        ],
      );
      final own = DownloadId.of(today, today.episodes!.first);
      expect(own, isNot(DownloadId.of(before, before.episodes!.first)));
      final run = bench.open();
      final page = <Map<DownloadId, DownloadState>>[];
      final listening = run.manager.watchTitle(today).listen(page.add);
      addTearDown(listening.cancel);
      await until(() => page.isNotEmpty);
      expect(page.last.keys, [own]);
      await run.manager.pause(own);
      expect(await bench.phaseOf('v3-a'), DownloadPhase.paused);
    });

    test('Pause all stops the newest first, and Resume all takes the oldest '
        'first', () async {
      for (var id = 0; id < 4; id++) {
        await bench.row('v3-$id', item: filmOf(id), age: 10 - id);
      }
      final run = bench.open();
      await run.manager.attend();
      bench.world.told.clear();
      await run.manager.pauseAll();
      expect(bench.world.toldTo('pause'), ['v3-3', 'v3-2', 'v3-1', 'v3-0']);
      for (final row in await bench.rows()) {
        expect(row.phase, DownloadPhase.paused);
      }
      await run.manager.resumeAll();
      expect(bench.world.toldTo('add'), ['v3-0', 'v3-1', 'v3-2', 'v3-3']);
    });

    test('Pause all wins over a Resume all that is still at work', () async {
      for (var id = 0; id < 3; id++) {
        await bench.row(
          'v3-$id',
          item: filmOf(id),
          phase: DownloadPhase.paused,
          age: 10 - id,
        );
      }
      final run = bench.open();
      final gate = Completer<void>();
      bench.world.meanwhile = (order, _) =>
          order == 'add' ? gate.future : Future.value();
      final resumed = run.manager.resumeAll();
      await until(() => bench.world.toldTo('add').isNotEmpty);
      final paused = run.manager.pauseAll();
      gate.complete();
      expect(await resumed, 0);
      await paused;
      for (final row in await bench.rows()) {
        expect(row.phase, DownloadPhase.paused);
        expect(bench.world.isAtWork(row.taskId), isFalse);
      }
      // And the other way round.
      final again = run.manager.pauseAll();
      expect(await run.manager.resumeAll(), 0);
      await again;
      for (final row in await bench.rows()) {
        expect(bench.world.isAtWork(row.taskId), isTrue);
      }
    });

    test(
      'an order that comes to nothing says so, unless the row does',
      () async {
        await bench.row('v3-a', phase: DownloadPhase.paused);
        await bench.row(
          'v3-b',
          item: filmOf(2),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.siteBusy,
        );
        await bench.row(
          'v3-c',
          item: filmOf(3),
          phase: DownloadPhase.paused,
          hasLink: false,
        );
        final run = bench.open();
        bench.world.refusesAll = true;
        expect(await run.manager.resumeTask('v3-a'), isFalse);
        expect(await bench.phaseOf('v3-a'), DownloadPhase.paused);
        expect(await run.manager.retryTask('v3-b'), isFalse);
        expect(await run.manager.resumeAll(), 2);
        // Its row says that the link is dead.
        expect(await run.manager.resumeTask('v3-c'), isTrue);
        bench.world.refusesAll = false;
        expect(await run.manager.resumeTask('v3-a'), isTrue);
        // It goes on already, or is gone: nothing is missing.
        expect(await run.manager.resumeTask('v3-a'), isTrue);
        expect(await run.manager.resumeTask('v3-none'), isTrue);
      },
    );

    test('the hidden folder of the parts is looked at once the last one is '
        'gone, whichever way that went', () async {
      await bench.row('v3-a', phase: DownloadPhase.paused);
      for (final (n, id) in [(2, 'v3-b'), (3, 'v3-c')]) {
        await bench.row(
          id,
          item: filmOf(n),
          phase: DownloadPhase.done,
          file: DownloadFile(bench.film(id)),
        );
      }
      bench.world
        ..hasFolder = true
        ..states['v3-a'] = const StatePaused(PausedBy.order);
      final run = bench.open(goesOnByItself: false);
      await run.manager.finishLeftOvers();
      await run.manager.remove(['v3-a']);
      await run.manager.remove(['v3-b']);
      expect(run.maker.tidied, 0);
      await run.manager.remove(['v3-c']);
      expect(run.maker.tidied, 1);
      await run.manager.finishLeftOvers();
      expect(run.maker.tidied, 1);

      await bench.row('v3-d', item: filmOf(4), phase: DownloadPhase.paused);
      await run.manager.remove(['v3-d'], entryOnly: true);
      expect(run.maker.tidied, 2);

      // A kill came after the mark. The film is no younger than its row says, or
      // it would be somebody else's and stay.
      bench.now = DateTime.now();
      await bench.row(
        'v3-e',
        item: filmOf(5),
        phase: DownloadPhase.done,
        file: DownloadFile(bench.film('v3-e')),
      );
      await bench.store.markRemoving(['v3-e']);
      final next = bench.open(goesOnByItself: false);
      await next.manager.finishLeftOvers();
      expect(await bench.rows(), isEmpty);
      expect(next.maker.tidied, 1);
    });

    test('and nothing is made for that where no engine has ever run', () async {
      await bench.row(
        'v3-a',
        phase: DownloadPhase.done,
        file: DownloadFile(bench.film('v3-a')),
      );
      bench.world.hasFolder = false;
      final run = bench.open(goesOnByItself: false);
      await run.manager.remove(['v3-a']);
      expect(await bench.rows(), isEmpty);
      expect(bench.world.hasFolder, isFalse);
      expect(run.maker.tidied, 0);
    });

    test('what a kill has left of a removal goes at the engine too, and those '
        'that stay are told once', () async {
      await bench.row('v3-a', phase: DownloadPhase.paused);
      final stays = bench.film('v3-b');
      await bench.row(
        'v3-b',
        item: filmOf(2),
        phase: DownloadPhase.done,
        file: DownloadFile(stays),
      );
      bench.world.states['v3-a'] = const StatePaused(PausedBy.order);
      await bench.store.markRemoving(['v3-a', 'v3-b']);
      Process.runSync('chmod', ['555', p.dirname(stays)]);
      addTearDown(() => Process.runSync('chmod', ['755', p.dirname(stays)]));
      final run = bench.open(goesOnByItself: false);
      expect(await run.manager.finishLeftOvers(), {'v3-b'});
      // Also one whose row is done: the kill can have come before the engine was
      // told to forget it.
      expect(bench.world.toldTo('remove'), unorderedEquals(['v3-a', 'v3-b']));
      expect((await bench.rows()).single.taskId, 'v3-b');
      expect(File(stays).existsSync(), isTrue);
      expect(await run.manager.finishLeftOvers(), isEmpty);
    }, skip: Platform.isWindows ? 'It has no chmod.' : null);

    for (final (trouble, problem, answer) in [
      (DiskTrouble.noSpace, DownloadProblem.noSpace, DownloadStart.noSpace),
      (
        DiskTrouble.refused,
        DownloadProblem.noPermission,
        DownloadStart.noPermission,
      ),
    ]) {
      test('the executor cannot write an order down, ${trouble.name}: each row '
          'says so, and whoever starts one is told', () async {
        await bench.row('v3-goes');
        await bench.row('v3-a', item: filmOf(2), phase: DownloadPhase.paused);
        await bench.row(
          'v3-b',
          item: filmOf(3),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.siteBusy,
        );
        await bench.row('v3-c', item: filmOf(4), phase: DownloadPhase.paused);
        bench.world.refusal = DiskException(trouble);
        final run = bench.open();
        await run.manager.attend();
        await run.manager.resumeTask('v3-a');
        await run.manager.retryTask('v3-b');
        expect(
          await run.manager.start(request(linkTo('x'), item: filmOf(4))),
          answer,
        );
        expect(
          await run.manager.start(request(linkTo('x'), item: filmOf(5))),
          answer,
        );
        for (final id in ['v3-goes', 'v3-a', 'v3-b', 'v3-c']) {
          await comesTo(id, DownloadPhase.failed, problem);
        }
        expect(await bench.rows(), hasLength(4));
      });
    }

    test('what a person starts again has its own folder made ready first, and '
        'what goes on by itself never asks for one', () async {
      await bench.row('v3-goes');
      for (final (n, phase) in [
        (2, DownloadPhase.paused),
        (3, DownloadPhase.failed),
        (4, DownloadPhase.paused),
      ]) {
        await bench.row('v3-$n', item: filmOf(n), phase: phase);
      }
      final run = bench.open();
      await run.manager.attend();
      expect(bench.folder.asked, isEmpty);
      await run.manager.resumeTask('v3-2');
      await run.manager.retryTask('v3-3');
      expect(
        await run.manager.start(request(linkTo('x'), item: filmOf(4))),
        DownloadStart.started,
      );
      expect(bench.folder.asked.toSet(), {bench.device.usual});
      expect(bench.folder.asked, hasLength(3));
      expect(bench.world.toldTo('add'), ['v3-goes', 'v3-2', 'v3-3', 'v3-4']);
    });

    test('a folder that is not to be had is what the row says, and the '
        'executor hears of nothing', () async {
      final run = bench.open();
      for (final (answer, problem, start_) in [
        (FolderAnswer.full, DownloadProblem.noSpace, DownloadStart.noSpace),
        for (final answer in [
          FolderAnswer.notAllowed,
          FolderAnswer.unwritable,
          FolderAnswer.gone,
        ])
          (answer, DownloadProblem.noPermission, DownloadStart.noPermission),
      ]) {
        bench.folder.answer = answer;
        await bench.row('v3-a', phase: DownloadPhase.paused);
        await run.manager.resumeTask('v3-a');
        await comesTo('v3-a', DownloadPhase.failed, problem);
        await bench.row('v3-a', phase: DownloadPhase.paused);
        expect(await run.manager.start(request(linkTo('x'))), start_);
        await comesTo('v3-a', DownloadPhase.failed, problem);
      }
      expect(bench.world.toldTo('add'), isEmpty);
    });

    test('Resume all after a full disk stopped five: these go on, those with '
        'a dead link stay', () async {
      for (var id = 0; id < 5; id++) {
        await bench.row(
          'v3-$id',
          item: filmOf(id),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.noSpace,
        );
      }
      for (final (id, problem) in [
        ('v3-dead', DownloadProblem.linkExpired),
        ('v3-kind', DownloadProblem.unsupported),
        ('v3-line', DownloadProblem.siteBusy),
        ('v3-access', DownloadProblem.noPermission),
      ]) {
        await bench.row(
          id,
          item: filmOf(id.hashCode),
          phase: DownloadPhase.failed,
          problem: problem,
        );
      }
      final run = bench.open();
      await run.manager.resumeAll();
      expect(bench.world.toldTo('add').toSet(), {
        for (var id = 0; id < 5; id++) 'v3-$id',
        'v3-line',
        'v3-access',
      });
      expect(await bench.phaseOf('v3-dead'), DownloadPhase.failed);
      expect(await bench.phaseOf('v3-kind'), DownloadPhase.failed);
    });

    test('Resume all has every folder made ready once, and all of them come '
        'with one question', () async {
      final others = p.join(bench.device.root.path, 'others');
      DownloadFile inOthers(String name) =>
          DownloadFile(p.join(others, 'Skystream', name, name));
      await bench.row('v3-1', phase: DownloadPhase.paused);
      await bench.row('v3-2', item: filmOf(2), phase: DownloadPhase.paused);
      for (final n in [3, 4]) {
        await bench.row(
          'v3-$n',
          item: filmOf(n),
          phase: DownloadPhase.paused,
          file: inOthers('$n'),
        );
      }
      final run = bench.open();
      bench.folder.answer = FolderAnswer.notAllowed;
      expect(
        await run.manager.resumeAll(),
        0,
        reason: 'each row has changed, and says what is in the way',
      );
      for (final n in [1, 2, 3, 4]) {
        final row = (await bench.store.record('v3-$n'))!;
        expect(row.phase, DownloadPhase.failed);
        expect(row.problem, DownloadProblem.noPermission);
      }
      expect(bench.folder.asked, unorderedEquals([bench.device.usual, others]));
      final question = bench.folder.questions.first;
      expect(question, isNotNull);
      expect(bench.folder.questions, everyElement(same(question)));

      // The next order may ask again. This time no row has anything new to say.
      expect(await run.manager.resumeAll(), 4);
      expect(bench.folder.asked, hasLength(4));
      expect(bench.folder.questions.last, isNot(same(question)));
      expect(bench.world.toldTo('add'), isEmpty);
    });

    test(
      'Resume without a link of its own says that the link is dead',
      () async {
        await bench.row('v3-a', phase: DownloadPhase.paused, hasLink: false);
        final run = bench.open();
        await run.manager.resume(DownloadId.of(filmOf(1)));
        await comesTo(
          'v3-a',
          DownloadPhase.failed,
          DownloadProblem.linkExpired,
        );
      },
    );
  });

  group('subtitles', () {
    final offered = [
      SubtitleFile(
        url: 'https://cdn.site.test/en.srt',
        label: 'English',
        lang: 'en',
      ),
      SubtitleFile(
        url: 'https://cdn.site.test/hi.srt',
        label: 'Hindi',
        lang: 'hi',
      ),
    ];

    test('they are fetched at the start, and the row knows each', () async {
      final (_, _) = await running(subtitles: offered);
      await until(() async => (await only()).sideFiles.length == 2);
      await until(
        () async => SavedLink.read((await only()).link)!.subtitles.isEmpty,
      );
      expect(bench.subtitles.asked, [
        ['English', 'Hindi'],
      ]);
    });

    test('one that is missing stays with the finished film, is tried again '
        'then, and leaves no link when it is there', () async {
      final fetch = bench.subtitles.onFetch;
      bench.subtitles.onFetch = (wanted, beside, note) async {
        await fetch(wanted.take(1).toList(), beside, note);
        return wanted.skip(1).toList();
      };
      final (_, id) = await running(subtitles: offered);
      await until(
        () async => SavedLink.read((await only()).link)!.subtitles.length == 1,
      );
      final again = Completer<void>();
      bench.subtitles.onFetch = (wanted, beside, note) async {
        await again.future;
        return fetch(wanted, beside, note);
      };
      final path = bench.film('x', at: (await only()).file!.path);
      bench.world.say(id, StateDone(path, size: 10));
      await comesTo(id, DownloadPhase.done);
      final left = SavedLink.read((await only()).link)!;
      expect(left.subtitles.single.label, 'Hindi');
      expect('${left.address}'.contains(kPlantedToken), isFalse);
      again.complete();
      await until(() async => (await only()).link == null);
      expect((await only()).sideFiles, hasLength(2));
      expect(bench.subtitles.asked.last, ['Hindi']);
    });

    test('what the link before still brings is not written over the list of '
        'the next', () async {
      final gate = Completer<void>();
      final fetch = bench.subtitles.onFetch;
      bench.subtitles.onFetch = (wanted, beside, note) async {
        await gate.future;
        await fetch(wanted, beside, note);
        return const [];
      };
      final (run, id) = await running(subtitles: offered.sublist(0, 1));
      bench.world.say(id, const StateStopped(StopReason.refused));
      await comesTo(id, DownloadPhase.failed, DownloadProblem.linkExpired);
      bench.subtitles.onFetch = (wanted, _, _) async => wanted;
      final next = run.manager.start(
        request(linkTo('b', subtitles: offered.sublist(1))),
      );
      await pumpEventQueue();
      gate.complete();
      expect(await next, DownloadStart.started);
      await until(() => bench.subtitles.asked.length == 2);
      await pumpEventQueue(times: 50);
      expect(bench.subtitles.asked.last, ['Hindi']);
      final row = await only();
      expect(SavedLink.read(row.link)!.subtitles.map((it) => it.label), [
        'Hindi',
      ]);
      // What had come by then is still known.
      expect(row.sideFiles.map((it) => it.label), ['English']);
    });

    test('Library asks for a missing one once in a run, and makes no executor '
        'for it', () async {
      await bench.row(
        'v3-a',
        phase: DownloadPhase.done,
        file: DownloadFile(bench.film('v3-a')),
        link:
            SavedLink.of(
                  linkTo('a'),
                  siteOf: bench.sites.siteOf,
                  subtitles: const [],
                )!
                .copyWith(
                  subtitles: subtitlesToSave(
                    offered,
                    appLanguage: 'en',
                    languageName: (_) => null,
                  ),
                )
                .left!
                .toLink(),
      );
      bench.subtitles.onFetch = (wanted, _, _) async => wanted;
      final run = bench.open();
      await run.manager.attend();
      await run.manager.attend();
      expect(bench.subtitles.asked, hasLength(1));
      expect(bench.world.made, 0);
    });
  });

  test('a check says the folder a person chose, whether another film of the '
      'site is on its way, and never throws', () async {
    final asked = <bool>[];
    bench.check.onAsk = (_, {required inCompany}) async {
      asked.add(inCompany);
      return const LinkAnswer(bytes: 7);
    };
    final (run, _) = await running();
    var answer = await run.manager.check(linkTo('b'), scope: CallScope());
    expect((answer.bytes, answer.folder, answer.canDownload), (7, null, true));
    bench.device.chosen = bench.device.card;
    answer = await run.manager.check(
      const StreamResult(url: 'https://cdn.other.test/1.mp4', source: ''),
      scope: CallScope(),
    );
    expect(answer.folder, bench.device.card);
    expect(asked, [true, false]);
    bench.check.onAsk = (link, {required inCompany}) async =>
        throw StateError(link.url);
    answer = await run.manager.check(linkTo('b'), scope: CallScope());
    expect(answer.canDownload, isFalse);
  });

  test('a look asks quietly, and not at all where a film of the site is on its '
      'way, where nobody waits, where there is no site, and where a debrid '
      'service would make the film', () async {
    bench.check.onAsk = (_, {required inCompany}) async =>
        const LinkAnswer(bytes: 7, wantsCheck: true);
    final (run, _) = await running();
    final manager = run.manager;
    expect(await manager.look(linkTo('b'), scope: CallScope()), isNull);
    expect(
      await manager.look(
        const StreamResult(url: 'magnet:?xt=urn:btih:0', source: ''),
        scope: CallScope(),
      ),
      isNull,
    );
    expect(
      await manager.look(
        const StreamResult(
          url: 'https://cdn.other.test/resolve/1.mp4',
          source: '',
        ),
        scope: CallScope(),
      ),
      isNull,
    );
    const other = StreamResult(url: 'https://cdn.other.test/1.mp4', source: '');
    expect(await manager.look(other, scope: CallScope()..cancel()), isNull);
    expect(bench.check.areQuiet, isEmpty);

    final look = await manager.look(other, scope: CallScope());
    expect((look!.bytes, look.wantsCheck), (7, true));
    await manager.check(other, scope: CallScope());
    expect(bench.check.areQuiet, [true, false]);

    // Nobody waits any more.
    bench.check.onAsk = (_, {required inCompany}) =>
        Completer<LinkAnswer>().future;
    final scope = CallScope();
    final looking = manager.look(other, scope: scope);
    scope.cancel();
    expect(await looking, isNull);
  });

  test('what a site refuses right after a look at another of its links is no '
      'verdict', () async {
    final inCompanies = <bool>[];
    bench.check.onAsk = (_, {required inCompany}) async {
      inCompanies.add(inCompany);
      return const LinkAnswer();
    };
    final manager = bench.open().manager;
    const one = StreamResult(url: 'https://s1.other.test/1.mp4', source: '');
    const two = StreamResult(url: 'https://s2.other.test/2.mp4', source: '');
    await manager.look(one, scope: CallScope());
    await manager.check(two, scope: CallScope());
    bench.now = bench.now.add(const Duration(seconds: 5));
    await manager.check(two, scope: CallScope());
    expect(inCompanies, [false, true, false]);
  });

  test('a check says when the drive has no room, or can hold no such file, and '
      'asks for no leave', () async {
    const spare = 200 * 1024 * 1024;
    await bench.row('v3-a', item: filmOf(2), bytes: 100, total: 1000);
    for (var id = 0; id < 10; id++) {
      await bench.row(
        'v3-failed-$id',
        item: filmOf(10 + id),
        phase: DownloadPhase.failed,
        problem: DownloadProblem.siteBusy,
        total: 1000000,
      );
    }
    final run = bench.open();
    int? bytes = 10;
    DownloadProblem? found;
    bench.check.onAsk = (_, {required inCompany}) async =>
        LinkAnswer(problem: found, bytes: bytes);
    Future<DownloadProblem?> check() async =>
        (await run.manager.check(linkTo('x'), scope: CallScope())).problem;

    // Ten that failed take no room, the one that goes on takes its rest.
    bench.space.free = spare + 10 + 899;
    expect(await check(), DownloadProblem.noSpace);
    bench.space.free = spare + 10 + 900;
    expect(await check(), isNull);
    bench.space.largestFile = 9;
    expect(await check(), DownloadProblem.tooLarge);
    // What the site says comes first.
    found = DownloadProblem.linkExpired;
    expect(await check(), DownloadProblem.linkExpired);
    found = null;
    bytes = null;
    expect(await check(), isNull, reason: 'nobody knows the size');
    bytes = 10;
    bench.space
      ..free = null
      ..largestFile = null;
    expect(await check(), isNull, reason: "the drive doesn't answer");
    expect(bench.folder.asked, isEmpty);
    expect(bench.world.made, 0);
  });

  test('where a new download goes', () async {
    Future<NewFolder?> on(DownloadFolders folders, {bool isAndroid = false}) =>
        newDownloadFolder(
          folders,
          isAndroid: isAndroid,
          ownFolder: () async => '/storage/emulated/10',
        );
    const both = DownloadFolders(chosen: '/card', usual: '/usual');
    expect(await on(both), (path: '/card', isUsual: false));
    expect(await on(both, isAndroid: true), (path: '/card', isUsual: false));
    const usual = DownloadFolders(usual: '/usual');
    expect(await on(usual), (path: '/usual', isUsual: true));
    expect(await on(usual, isAndroid: true), (
      path: p.join('/storage/emulated/10', 'Download'),
      isUsual: true,
    ));
    expect(await on(const DownloadFolders()), isNull);
    // An iPhone: one of the app's own is made when it isn't there, and any other
    // gives way to these.
    for (final (chosen, path) in [
      (null, '/app/Documents'),
      ('/app/Documents', '/app/Documents'),
      ('/app/Documents/Films', '/app/Documents/Films'),
      ('/storage/emulated/0/Films', '/app/Documents'),
    ]) {
      expect(
        await on(
          DownloadFolders(
            chosen: chosen,
            usual: '/app/Documents',
            documents: '/app/Documents',
          ),
        ),
        (path: path, isUsual: true),
        reason: chosen,
      );
    }
  });

  test('how far one is that runs is written down when the app goes to the '
      'background', () async {
    final (run, id) = await running();
    bench.world.say(id, _runs(8), isTick: true);
    await until(() => run.ticks[id]?.bytes == 8);
    expect((await only()).receivedBytes, isNot(8));
    await run.manager.saveBytes();
    expect((await only()).receivedBytes, 8);
  });

  test('the link, and with it its cookie, goes from the row with the film, or '
      'with its last subtitle', () async {
    for (final n in [1, 2]) {
      final id = 'v3-$n';
      await bench.row(
        id,
        item: filmOf(n),
        link: SavedLink.of(
          linkTo(id),
          siteOf: bench.sites.siteOf,
          subtitles: [
            if (n == 2)
              const WantedSubtitle(
                url: 'https://cdn.site.test/en.srt',
                label: 'English',
                lang: 'en',
              ),
          ],
        )!.toLink(),
      );
      final link = '${(await bench.store.record(id))!.link!.data}';
      expect(link.contains(kPlantedCookie), isTrue);
      bench.world.states[id] = StateDone(bench.film(id), size: 10);
    }
    await bench.open().manager.attend();
    await until(
      () async => [
        for (final n in [1, 2]) (await bench.store.record('v3-$n'))!.link,
      ].nonNulls.isEmpty,
      reason: 'both are done, and have no link',
    );
    expect(await bench.phaseOf('v3-2'), DownloadPhase.done);
  });

  test('no log line shows a link, a header, a title or a path', () async {
    final from = talker.history.length;
    final (run, id) = await running();
    bench.world.refusesAll = true;
    await run.manager.start(request(linkTo('b'), item: filmOf(2)));
    await run.manager.pause(DownloadId.of(filmOf(1)));
    await run.manager.resume(DownloadId.of(filmOf(1)));
    run.store.cannotRead = true;
    bench.world.say(id, _refused);
    await pumpEventQueue(times: 100);
    await run.manager.pause(DownloadId.of(filmOf(1)));
    final lines = [
      for (final entry in talker.history.skip(from))
        '${entry.message} ${entry.exception} ${entry.error} '
            '${entry.stackTrace}',
    ];
    expect(lines, isNotEmpty);
    for (final planted in [
      kPlantedToken,
      kPlantedCookie,
      'site.test',
      'Film ',
      bench.device.root.path,
    ]) {
      expect(lines.any((line) => line.contains(planted)), isFalse);
    }
  });
}

/// A system on which v2's downloader goes on.
class _RunsV2 extends FakeExecutorMaker implements RunsV2 {
  _RunsV2(FakeExecutorWorld world)
    : super(world, KillSwitch(), isForPaused: true);

  final stopped = <String>[];

  @override
  Future<void> pauseV2(String id) async => stopped.add(id);
}
