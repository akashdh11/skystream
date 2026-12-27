// Plan 5D (Task 5D-6; R13, R15): downloads whose link has died, and those that
// never had one, in the download manager. Who is asked for a link is in
// link_finder_test.dart, in which order in link_searches_test.dart.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/downloads/download_executor.dart';
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_manager.dart';
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/out_of_sight.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/side_files.dart' show WantedSubtitle;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show
        DebridConfig,
        DebridProvider,
        DebridSettings,
        DebridWhy,
        debridSettingsProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';

import '../../app/support/test_preferences.dart';
import 'support/download_bench.dart';

const _refused = StateStopped(StopReason.refused, bytes: 5, total: 10);
const _offline = NotNow(NotNowReason.noInternet);
StateRunning _runs(int bytes) => StateRunning(bytes: bytes, total: 10);
final _own = DownloadId.of(filmOf(1));

/// The debrid settings, as the test says them.
final class _Settings extends DebridSettings {
  // ignore: riverpod_lint/avoid_public_notifier_properties
  DebridConfig now = const DebridConfig(
    provider: DebridProvider.realDebrid,
    apiKey: 'old',
    setup: 1,
  );

  @override
  Future<DebridConfig> build() async => now;

  void say(DebridConfig config) => state = AsyncData(now = config);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DownloadBench bench;
  setUp(() => bench = DownloadBench());

  Future<DownloadRecord> only() async =>
      (await bench.store.record((await bench.rows()).single.taskId))!;

  Future<void> comesTo(
    String id,
    DownloadPhase phase, [
    DownloadProblem? problem,
  ]) => until(() async {
    final record = await bench.store.record(id);
    return record?.phase == phase && record?.problem == problem;
  }, reason: '$phase $problem');

  /// Nothing before it was handed over.
  String addressOf(String id) => bench.world.orders[id]?.recipe.address ?? '';

  group('a link that no longer works', () {
    /// The app with a film that runs and has half of its bytes.
    Future<AppRun> running({List<WantedSubtitle> subtitles = const []}) async {
      await bench.row(
        'v3-a',
        link: SavedLink.of(
          linkTo('old'),
          siteOf: bench.sites.siteOf,
          subtitles: subtitles,
        )!.toLink(),
      );
      final run = bench.open();
      await run.manager.attend();
      bench.world.say('v3-a', _runs(5));
      await comesTo('v3-a', DownloadPhase.running);
      return run;
    }

    test('is replaced by itself. Meanwhile the row says so, and its part '
        'stays', () async {
      await running();
      final gate = Completer<LinkSearch>();
      bench.finder.onFind = (_, _) => gate.future;
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.waiting, DownloadProblem.linkExpired);
      await until(() => bench.finder.asked.isNotEmpty);
      final wanted = bench.finder.asked.single;
      expect((wanted.isAsked, wanted.hasPart, wanted.size), (false, true, 10));
      expect(bench.world.toldTo('add'), hasLength(1));

      gate.complete(LinkFound(linkTo('new'), bytes: 10));
      await until(() => bench.world.toldTo('add').length == 2);
      final recipe = bench.world.orders['v3-a']!.recipe;
      expect(recipe.address, contains('/new.mkv'));
      expect((recipe.justChosen, recipe.size), (false, 10));
      expect(recipe.target, bench.target('v3-a'));
      final record = await only();
      expect((record.phase, record.problem), (DownloadPhase.queued, null));
      expect(record.receivedBytes, 5);
      expect(
        SavedLink.read(record.link)!.address.path,
        '/new.mkv',
        reason: 'a kill now goes on with it',
      );
      expect(bench.world.toldTo('remove'), isEmpty);
    });

    test('whoever looks for another hears how much room there is, with what '
        'is there already', () async {
      bench.space.free = 200 * 1024 * 1024 + 40;
      await running();
      bench.world.say('v3-a', _refused);
      await until(() => bench.finder.asked.isNotEmpty);
      expect(bench.finder.asked.single.room, 45);
    });

    test('and its numbers go with it: a film in the place of a stream has its '
        'own, before a word of it has come', () async {
      final run = await running();
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 10);
      bench.world.onAdd = (_, _) => const StateQueued();
      bench.world.say(
        'v3-a',
        const StateStopped(
          StopReason.refused,
          bytes: 5,
          total: 900,
          isSizeGuess: true,
        ),
      );
      await until(() => bench.world.toldTo('add').length == 2);
      bench.world.say('v3-a', const StateStarting());
      await comesTo('v3-a', DownloadPhase.starting);
      await run.manager.pause(_own);
      final record = await only();
      expect(record.phase, DownloadPhase.paused);
      expect(record.totalBytes, 10);
      expect(SavedLink.read(record.link)!.isStream, isFalse);
    });

    test('once by itself, and not twice; Resume and Retry count '
        'anew', () async {
      final run = await running();
      bench.finder.onFind = (_, _) =>
          LinkFound(linkTo('new${bench.finder.asked.length}'));
      bench.world.say('v3-a', _refused);
      await until(() => bench.world.toldTo('add').length == 2);
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      expect(bench.finder.asked, hasLength(1));

      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 3);
      expect(bench.finder.asked.last.isAsked, isTrue);
      expect(bench.world.orders['v3-a']!.recipe.justChosen, isTrue);
      expect(addressOf('v3-a'), contains('/new2.mkv'));
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      expect(bench.finder.asked, hasLength(2));

      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 4);
      bench.world.say('v3-a', _runs(6));
      await comesTo('v3-a', DownloadPhase.running);
      await run.manager.pause(_own);
      await run.manager.resume(_own);
      bench.world.say('v3-a', _refused);
      await until(() => bench.finder.asked.length == 4);
      expect(bench.finder.asked.last.isAsked, isFalse);
    });

    test('nobody has another: it has failed. Retry asks again, and then tries '
        'the old one once more', () async {
      final run = await running();
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      expect((await only()).receivedBytes, 5);
      expect(bench.world.toldTo('add'), hasLength(1));

      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 2);
      expect(bench.finder.asked.map((it) => it.isAsked), [false, true]);
      expect(addressOf('v3-a'), contains('/old.mkv'));
      expect(bench.world.orders['v3-a']!.recipe.justChosen, isFalse);
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      expect(bench.finder.asked, hasLength(2));
    });

    test('and its add-on was removed while it was paused: it goes on with the '
        'link it has, and when that has died it has failed, with a reason to '
        'read', () async {
      const addon = 'https://addon.test/made-up-key/manifest.json';
      await bench.row(
        'v3-a',
        phase: DownloadPhase.paused,
        item: MultimediaItem(
          title: 'Film',
          url: 'own:film',
          posterUrl: '',
          contentType: MultimediaContentType.movie,
          source: 'stremio',
          addonUrl: addon,
          streamAddonUrl: addon,
          addonType: 'movie',
        ),
        link: SavedLink.of(linkTo('old'), siteOf: bench.sites.siteOf)!.toLink(),
      );
      // What the finder says of a title whose add-on is gone.
      bench.finder.onFind = (_, _) => const NotNow(NotNowReason.timeUp);
      // The next start of the app.
      final run = bench.open();
      await run.manager.attend();
      await bench.store.readdress(addon, null);
      await run.manager.resumeTask('v3-a');
      await until(() => bench.world.toldTo('add').isNotEmpty);
      expect(addressOf('v3-a'), contains('/old.mkv'), reason: 'its own link');
      bench.world.say('v3-a', _runs(5));
      await comesTo('v3-a', DownloadPhase.running);

      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      expect(
        bench.finder.asked,
        hasLength(bench.searchPauses.length + 1),
        reason: 'when its pauses are over, and not later',
      );
      expect(
        bench.finder.asked.any(
          (it) => it.streamAddonUrl != null || it.item.addonUrl != null,
        ),
        isFalse,
        reason: 'nobody is looked for by the address',
      );
      expect((await only()).receivedBytes, 5, reason: 'its part stays');
    });

    for (final isCancel in [false, true]) {
      test('${isCancel ? 'Cancel' : 'Pause'} ends the search, and what it '
          'says later starts nothing', () async {
        final run = await running();
        final gate = Completer<LinkSearch>();
        bench.finder.onFind = (_, _) => gate.future;
        bench.world.say('v3-a', _refused);
        await until(() => bench.finder.asked.isNotEmpty);
        isCancel
            ? await run.manager.cancel(_own)
            : await run.manager.pause(_own);
        expect(bench.finder.scopes.single.isCancelled, isTrue);
        gate.complete(LinkFound(linkTo('new')));
        await pumpEventQueue(times: 200);
        expect(bench.world.toldTo('add'), hasLength(1));
        expect(
          await bench.phaseOf('v3-a'),
          isCancel ? isNull : DownloadPhase.paused,
        );
      });
    }

    test('what else is heard of it meanwhile changes nothing', () async {
      final run = await running();
      final gate = Completer<LinkSearch>();
      bench.finder.onFind = (_, _) => gate.future;
      bench.world.say('v3-a', _refused);
      await until(() => bench.finder.asked.isNotEmpty);
      for (var times = 0; times < 3; times++) {
        bench.world.say('v3-a', _refused);
        await run.manager.attend();
        await pumpEventQueue(times: 20);
      }
      gate.complete(LinkFound(linkTo('new')));
      // Also in the moment in which the link comes.
      bench.world.say('v3-a', _refused);
      await until(() => bench.world.toldTo('add').length == 2);
      await pumpEventQueue(times: 50);
      expect(await bench.phaseOf('v3-a'), DownloadPhase.queued);
      expect(addressOf('v3-a'), contains('/new.mkv'));
      expect(bench.finder.asked, hasLength(1));
    });

    test('the row names the add-on that the new link is from, so that Next '
        'asks that one, and none for a link that no add-on gave', () async {
      final run = await running();
      bench.finder.onFind = (_, _) =>
          LinkFound(linkTo('new'), streamAddonUrl: 'https://two.test');
      bench.world.say('v3-a', _refused);
      await until(() => bench.world.toldTo('add').length == 2);
      expect((await only()).title.streamAddonUrl, 'https://two.test');

      bench.finder.onFind = (_, _) => LinkFound(linkTo('newer'));
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 3);
      expect((await only()).title.streamAddonUrl, isNull);
    });

    test(
      'Retry tries the old link after one pause when nobody answers',
      () async {
        bench.searchPauses = const [
          Duration(milliseconds: 20),
          Duration(hours: 1),
        ];
        final run = await running();
        bench.finder.onFind = (_, _) => const NoLinkFound();
        bench.world.say('v3-a', _refused);
        await comesTo(
          'v3-a',
          DownloadPhase.failed,
          DownloadProblem.linkExpired,
        );
        final before = bench.finder.asked.length;
        bench.finder.onFind = (_, _) => const NotNow(NotNowReason.timeUp);
        await run.manager.retry(_own);
        await until(() => bench.world.toldTo('add').length == 2);
        expect(bench.finder.asked, hasLength(before + 2));
        expect(addressOf('v3-a'), isNot(contains('new')));
      },
    );

    test('a kill meanwhile: the next start of the app looks again', () async {
      final run = await running();
      bench.finder.onFind = (_, _) => Completer<LinkSearch>().future;
      bench.world.say('v3-a', _refused);
      await until(() => bench.finder.asked.isNotEmpty);
      await run.manager.close();
      expect(await bench.phaseOf('v3-a'), DownloadPhase.waiting);

      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'));
      await bench.open().manager.attend();
      await until(() => bench.world.toldTo('add').length == 2);
      expect(addressOf('v3-a'), contains('/new.mkv'));
    });

    test('without the internet it waits for that, and then looks '
        'again', () async {
      await running();
      bench.finder.onFind = (_, _) => _offline;
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.waiting, DownloadProblem.noNetwork);
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'));
      await until(() => bench.world.toldTo('add').length == 2);
      expect(addressOf('v3-a'), contains('/new.mkv'));
    });

    test('while the app is out of sight nobody looks, and the one try by '
        'itself is still there after it', () async {
      final run = await running();
      run.manager.searches.pause();
      bench.world.say('v3-a', _refused);
      await comesTo('v3-a', DownloadPhase.waiting, DownloadProblem.linkExpired);
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, isEmpty);
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'));
      run.manager.searches.resume();
      await until(() => bench.world.toldTo('add').length == 2);
    });

    test('a site that refuses for another reason loses no link', () async {
      await running();
      for (final reason in [
        StopReason.busy,
        StopReason.playlist,
        StopReason.noSpace,
      ]) {
        bench.world.say('v3-a', StateStopped(reason, bytes: 5, total: 10));
        await until(
          () async => await bench.phaseOf('v3-a') == DownloadPhase.failed,
        );
      }
      expect(bench.finder.asked, isEmpty);
    });

    test('the subtitles that are still missing stay, when the new link has '
        'none', () async {
      const hindi = WantedSubtitle(
        url: 'https://cdn.site.test/hi.srt',
        label: 'Hindi',
        lang: 'hi',
      );
      bench.subtitles.onFetch = (wanted, _, _) async => wanted;
      await running(subtitles: [hindi]);
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'));
      bench.world.say('v3-a', _refused);
      await until(() => bench.world.toldTo('add').length == 2);
      expect(
        SavedLink.read((await only()).link)!.subtitles.single.label,
        'Hindi',
      );
    });
  });

  group('one with a link, of which nothing is there, and the drive has got '
      'fuller:', () {
    const spare = 200 * 1024 * 1024;

    Future<AppRun> failed({
      DownloadPhase phase = DownloadPhase.failed,
      int free = 50,
      int? total = 51,
    }) async {
      await bench.row(
        'v3-a',
        phase: phase,
        problem: phase == DownloadPhase.failed ? DownloadProblem.noSpace : null,
        bytes: 0,
        total: total,
        link: SavedLink.of(linkTo('old'), siteOf: bench.sites.siteOf)!.toLink(),
      );
      bench.space.free = spare + free;
      return bench.open();
    }

    for (final phase in [DownloadPhase.failed, DownloadPhase.paused]) {
      final press = phase == DownloadPhase.failed ? 'Retry' : 'Resume';
      test('$press looks for one that fits', () async {
        final run = await failed(phase: phase);
        bench.finder.onFind = (_, _) => LinkFound(linkTo('low'), bytes: 40);
        phase == DownloadPhase.failed
            ? await run.manager.retry(_own)
            : await run.manager.resume(_own);
        await until(() => bench.world.toldTo('add').isNotEmpty);
        expect(addressOf('v3-a'), contains('/low.mkv'));
        final wanted = bench.finder.asked.single;
        expect((wanted.isAsked, wanted.room), (true, 50));
      });
    }

    test('there is no other: it says so, and is not begun', () async {
      final run = await failed();
      bench.finder.onFind = (_, _) => const NoLinkFound();
      await run.manager.retry(_own);
      await until(() => bench.finder.asked.isNotEmpty);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.noSpace);
      expect(bench.world.toldTo('add'), isEmpty);
    });

    test('there is room again: it goes on with its own', () async {
      final run = await failed(free: 51);
      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').isNotEmpty);
      expect(addressOf('v3-a'), contains('/old.mkv'));
      expect(bench.finder.asked, isEmpty);
    });

    test('its link is dead, and the next one too large: from then on Retry '
        'knows that', () async {
      final run = await failed(total: null);
      bench.finder.onFind = (wanted, _) =>
          LinkFound(linkTo('new'), bytes: wanted.isAsked ? 40 : 60);
      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 1);
      bench.world.say('v3-a', const StateStopped(StopReason.refused, bytes: 0));
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.noSpace);
      expect((await only()).totalBytes, 60);
      expect(SavedLink.read((await only()).link)!.address.path, '/old.mkv');
      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 2);
      expect(addressOf('v3-a'), contains('/new.mkv'));
      expect(bench.finder.asked.last.isAsked, isTrue);
    });
  });

  test('another file for one with a part needs room for what is missing: else '
      'it says so before the drive is full, and the part stays', () async {
    await bench.row(
      'v3-a',
      phase: DownloadPhase.failed,
      problem: DownloadProblem.linkExpired,
      bytes: 10,
      total: 100,
    );
    bench.space.free = 200 * 1024 * 1024 + 50;
    bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 61);
    final run = bench.open();
    await run.manager.retry(_own);
    await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.noSpace);
    expect(bench.world.toldTo('add'), isEmpty);
    expect((await only()).receivedBytes, 10);
    bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 60);
    await run.manager.retry(_own);
    await until(() => bench.world.toldTo('add').isNotEmpty);
  });

  group('again by itself, when the link that it found has died too:', () {
    const mb = 1024 * 1024;
    StateRunning runs(int bytes, {int total = 4096 * mb}) =>
        StateRunning(bytes: bytes, total: total);

    /// A film of 4 GB, or of [total], runs with 3 GB of it, or [bytes]. Its link
    /// has died, and the next one runs from where it stood.
    Future<AppRun> mended({
      int bytes = 3072 * mb,
      int total = 4096 * mb,
    }) async {
      bench.finder.onFind = (_, _) =>
          LinkFound(linkTo('new${bench.finder.asked.length}'), bytes: total);
      await bench.row('v3-a', bytes: bytes, total: total);
      final run = bench.open();
      await run.manager.attend();
      await until(() => bench.world.toldTo('add').length == 1);
      bench.world.say('v3-a', runs(bytes, total: total));
      await comesTo('v3-a', DownloadPhase.running);
      bench.world.say(
        'v3-a',
        StateStopped(StopReason.refused, bytes: bytes, total: total),
      );
      await until(() => bench.world.toldTo('add').length == 2);
      bench.world.say('v3-a', runs(bytes, total: total));
      await comesTo('v3-a', DownloadPhase.running);
      return run;
    }

    /// The link dies with so many [bytes] there. Whether the next was looked for.
    Future<bool> asksAgain(int bytes, {int total = 4096 * mb}) async {
      final asked = bench.finder.asked.length;
      final orders = bench.world.toldTo('add').length;
      bench.world.say(
        'v3-a',
        StateStopped(StopReason.refused, bytes: bytes, total: total),
      );
      await until(
        () async =>
            bench.world.toldTo('add').length > orders ||
            (await only()).phase == DownloadPhase.failed,
        reason: 'mended or failed',
      );
      return bench.finder.asked.length > asked;
    }

    test('each time it has brought 32 MB, all night long', () async {
      await mended();
      var bytes = 3072 * mb;
      for (var hour = 0; hour < 4; hour++) {
        bytes += 32 * mb;
        expect(await asksAgain(bytes), isTrue, reason: 'hour $hour');
        bench.world.say('v3-a', runs(bytes));
        await comesTo('v3-a', DownloadPhase.running);
      }
      expect(await asksAgain(bytes + 32 * mb - 1), isFalse);
      expect((await only()).problem, DownloadProblem.linkExpired);
    });

    test('but no more than a day of them: a site that cuts each one short is '
        'not asked a hundred times', () async {
      const total = 100 * 1024 * mb;
      await mended(total: total);
      var bytes = 3072 * mb;
      var times = 1;
      do {
        bytes += 32 * mb;
        bench.world.say('v3-a', runs(bytes, total: total));
        expect(times++, lessThan(30), reason: 'it would never end');
      } while (await asksAgain(bytes, total: total));
      expect(bench.finder.asked, hasLength(24));
      expect((await only()).problem, DownloadProblem.linkExpired);
    });

    for (final (why, rest) in [
      (
        'a film that is watched needed the line',
        const StateQueued(bytes: 3073 * mb, total: 4096 * mb),
      ),
      (
        'there was no network',
        const StateWaiting(
          WaitReason.noNetwork,
          bytes: 3073 * mb,
          total: 4096 * mb,
        ),
      ),
    ]) {
      test('also when it has brought little, but was left because $why: it can '
          'be one to ask for only once', () async {
        await mended();
        const bytes = 3073 * mb;
        for (var times = 0; times < 3; times++) {
          bench.world
            ..say('v3-a', runs(bytes))
            ..say('v3-a', rest)
            ..say('v3-a', const StateStarting(bytes: bytes, total: 4096 * mb));
          expect(await asksAgain(bytes), isTrue, reason: 'rest $times');
        }
        // This one was not left.
        bench.world.say('v3-a', runs(bytes));
        expect(await asksAgain(bytes), isFalse);
        expect((await only()).problem, DownloadProblem.linkExpired);
      });
    }

    test('nor is a site asked a hundred times because its links are left so '
        'often', () async {
      await mended();
      var times = 1;
      do {
        expect(times++, lessThan(30), reason: 'it would never end');
        bench.world
          ..say('v3-a', runs(3072 * mb))
          ..say('v3-a', const StateQueued(bytes: 3072 * mb, total: 4096 * mb))
          ..say(
            'v3-a',
            const StateStarting(bytes: 3072 * mb, total: 4096 * mb),
          );
      } while (await asksAgain(3072 * mb));
      expect(bench.finder.asked, hasLength(24));
    });

    test(
      'but not because it waited for its turn, or for a busy site',
      () async {
        await mended();
        const bytes = 3073 * mb;
        bench.world
          ..say('v3-a', runs(bytes))
          ..say(
            'v3-a',
            const StateWaiting(WaitReason.busy, bytes: bytes, total: 4096 * mb),
          )
          ..say('v3-a', const StateQueued(bytes: bytes, total: 4096 * mb))
          ..say('v3-a', const StateStarting(bytes: bytes, total: 4096 * mb));
        expect(await asksAgain(bytes), isFalse);
      },
    );

    test('or a tenth of a small film', () async {
      await mended(bytes: 10 * mb, total: 100 * mb);
      expect(await asksAgain(20 * mb, total: 100 * mb), isTrue);
      bench.world.say('v3-a', runs(20 * mb, total: 100 * mb));
      await comesTo('v3-a', DownloadPhase.running);
      expect(await asksAgain(30 * mb - 1, total: 100 * mb), isFalse);
    });

    test('also when it had to begin the film anew: what it brought '
        'counts, not what was there', () async {
      await mended();
      bench.world.say('v3-a', runs(0));
      expect(await asksAgain(500 * mb), isTrue);
    });

    test('but not on and on, when every one of them begins the film '
        'anew', () async {
      await mended();
      var times = 0;
      do {
        bench.world.say('v3-a', runs(0));
        times++;
        expect(times, lessThan(10), reason: 'it would never end');
      } while (await asksAgain(500 * mb));
      expect((await only()).problem, DownloadProblem.linkExpired);
    });

    test('nor when each start of the app finds a link that brings '
        'nothing: once in each', () async {
      final run = await mended();
      expect(await asksAgain(3072 * mb), isFalse);
      await run.manager.close();
      await bench.open().manager.attend();
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, hasLength(1));
      expect((await only()).phase, DownloadPhase.failed);
    });
  });

  group('one of v2', () {
    test("without a quality of its own gets the person's settings with a new "
        'link', () async {
      bench.choice = const StreamWish(atMost: 720, languages: ['hi']);
      await bench.row(
        'v3-a',
        link: SavedLink.of(
          const StreamResult(url: 'https://cdn.site.test/v2.mkv', source: ''),
          siteOf: bench.sites.siteOf,
        )!.toLink(),
      );
      expect(
        SavedLink.read((await only()).link)!.wish,
        const StreamWish(),
        reason: 'as v2 left it',
      );
      final run = bench.open();
      await run.manager.attend();
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), isStream: true);
      await until(() => bench.world.toldTo('add').length == 1);
      bench.world.say('v3-a', _refused);
      await until(() => bench.world.toldTo('add').length == 2);
      final wish = bench.world.orders['v3-a']!.recipe.wish;
      expect(wish.atMost, 720);
      expect(wish.languages, ['hi']);
    });

    test('whose file nobody knows gets a place with its new link, and stays '
        'the row that it was', () async {
      final item = filmOf(1);
      final old = DownloadRecord.of(
        taskId: 'v3-old',
        item: item,
        createdAtMs: 5000,
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
        link: SavedLink.of(linkTo('old'), siteOf: bench.sites.siteOf)!.toLink(),
      );
      await bench.store.save(old);
      final run = bench.open();
      await run.manager.attend();
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 10);
      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').isNotEmpty);
      final now = await only();
      expect((now.taskId, now.createdAtMs), ('v3-old', 5000));
      expect((now.title, now.key), (old.title, old.key));
      expect(now.file, isNotNull);
      expect(
        bench.world.orders['v3-old']!.recipe.target,
        startsWith(bench.device.usual),
      );
      expect(addressOf('v3-old'), contains('/new.mkv'));
      bench.world.say('v3-old', _runs(1));
      await comesTo('v3-old', DownloadPhase.running);
    });

    test('whose file nobody knows fails for what is in the way of a place, and '
        'is asked for leave at the press alone', () async {
      await bench.store.save(
        DownloadRecord.of(
          taskId: 'v3-old',
          item: filmOf(1),
          createdAtMs: 5000,
          phase: DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
          link: SavedLink.of(
            linkTo('old'),
            siteOf: bench.sites.siteOf,
          )!.toLink(),
        ),
      );
      bench.space.free = 5;
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), bytes: 10);
      final run = bench.open();
      await run.manager.retry(_own);
      expect(bench.folder.asked, [bench.device.usual]);
      await comesTo('v3-old', DownloadPhase.failed, DownloadProblem.noSpace);
      expect(bench.folder.asked, hasLength(1));
      expect(bench.world.toldTo('add'), isEmpty);
      expect(
        SavedLink.read((await only()).link)!.address.path,
        '/old.mkv',
        reason: 'nothing was taken',
      );
    });
  });

  group('one that v2 had lost the link of', () {
    test('is looked for on Retry, and by nobody before', () async {
      await bench.row(
        'v3-a',
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
        hasLink: false,
      );
      final run = bench.open();
      await run.manager.attend();
      expect(bench.finder.asked, isEmpty);
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'));
      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 1);
      final wanted = bench.finder.asked.single;
      expect((wanted.dead, wanted.like, wanted.isAsked), (null, null, true));
    });

    test('and nobody has one: the link is dead', () async {
      await bench.row('v3-a', phase: DownloadPhase.paused, hasLink: false);
      final run = bench.open();
      await run.manager.resume(_own);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.linkExpired);
      expect(bench.finder.asked, hasLength(1));
      expect(bench.world.toldTo('add'), isEmpty);
    });
  });

  group('several episodes at once', () {
    final series = seriesOf(
      1,
      episodes: [for (var n = 1; n <= 12; n++) episodeOf(n)],
    );
    final picked = linkTo('picked');

    Future<void> startAll(AppRun run) async {
      for (final episode in series.episodes!) {
        expect(
          await run.manager.start(
            DownloadRequest(item: series, episode: episode, like: picked),
          ),
          DownloadStart.started,
        );
      }
    }

    Future<Map<int, DownloadRecord>> all() async {
      final records = [
        for (final row in await bench.rows())
          ?await bench.store.record(row.taskId),
      ];
      return {for (final it in records) it.episode!.episode: it};
    }

    int numberOf(WantedLink wanted) => wanted.episode!.episode;

    test('each finds its link when its turn is near, in their order, and '
        'those that have none fail alone', () async {
      const none = {3, 7, 12};
      bench.finder.onFind = (wanted, _) => none.contains(numberOf(wanted))
          ? const NoLinkFound()
          : LinkFound(linkTo('e${numberOf(wanted)}'));
      final run = bench.open();
      await startAll(run);
      final ordered = <int>[];
      while (ordered.length < 9) {
        await until(
          () => bench.world.toldTo('add').length > ordered.length,
          reason: 'the next order',
        );
        final id = bench.world.toldTo('add').last;
        ordered.add((await bench.store.record(id))!.episode!.episode);
        // It waits for its place there: no other is looked for yet.
        await pumpEventQueue(times: 50);
        expect(bench.world.toldTo('add'), hasLength(ordered.length));
        bench.world.say(id, _runs(1));
      }
      expect(ordered, [1, 2, 4, 5, 6, 8, 9, 10, 11]);
      await until(() => bench.finder.asked.length == 12);
      expect(bench.finder.asked.map(numberOf), [
        for (var n = 1; n <= 12; n++) n,
      ]);
      final wanted = bench.finder.asked.first;
      expect(wanted.like, LinkPattern.of(picked));
      expect((wanted.isAsked, wanted.dead), (false, null));
      await until(() async => (await all())[12]!.problem != null);
      for (final MapEntry(key: n, value: record) in (await all()).entries) {
        final isNone = none.contains(n);
        expect(record.phase == DownloadPhase.failed, isNone, reason: '$n');
        expect(record.problem, isNone ? DownloadProblem.noLink : null);
      }
    });

    test('an episode that can not fit is not begun, and the drive is not '
        'filled with it. Retry looks anew', () async {
      bench.space.free = 200 * 1024 * 1024 + 50;
      bench.finder.onFind = (_, _) => LinkFound(linkTo('large'), bytes: 51);
      final run = bench.open();
      final id = DownloadId.of(series, episodeOf(1));
      await run.manager.start(
        DownloadRequest(item: series, episode: episodeOf(1), like: picked),
      );
      await until(
        () async => (await all())[1]!.problem == DownloadProblem.noSpace,
      );
      expect(bench.world.toldTo('add'), isEmpty);
      expect((await all())[1]!.link!.data.keys, ['like']);
      expect(bench.finder.asked.single.room, 50);

      bench.space.free = 200 * 1024 * 1024 + 51;
      await run.manager.retry(id);
      await until(() => bench.world.toldTo('add').length == 1);
      expect(bench.finder.asked.last.room, 51);
      expect((await all())[1]!.problem, isNull);
    });

    test('until then a row is queued and holds no address; the app closed '
        'after the fourth goes on with the fifth', () async {
      bench.finder.onFind = (wanted, _) =>
          LinkFound(linkTo('e${numberOf(wanted)}'));
      var run = bench.open();
      await startAll(run);
      for (var n = 1; n <= 4; n++) {
        await until(() => bench.world.toldTo('add').length == n);
        if (n < 4) bench.world.say(bench.world.toldTo('add').last, _runs(1));
      }
      await pumpEventQueue(times: 50);
      await run.manager.close();
      for (final MapEntry(key: n, value: record) in (await all()).entries) {
        if (n <= 4) continue;
        expect(record.phase, DownloadPhase.queued);
        expect(record.link!.data.keys, ['like']);
      }

      run = bench.open();
      await run.manager.attend();
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, hasLength(4), reason: 'the fourth waits');
      for (var n = 5; n <= 12; n++) {
        bench.world.say(bench.world.toldTo('add').last, _runs(1));
        await until(() => bench.world.toldTo('add').length == n);
      }
      expect(bench.finder.asked.map(numberOf), [
        for (var n = 1; n <= 12; n++) n,
      ]);
      expect(
        {
          for (final record in (await all()).values)
            SavedLink.read(record.link)!.address.path,
        },
        {for (var n = 1; n <= 12; n++) '/e$n.mkv'},
      );
    });

    /// The rows of the season as an earlier start has left them.
    Future<void> leaveAll({DownloadProblem? problem}) async {
      for (var n = 1; n <= 12; n++) {
        await bench.row(
          'v3-$n',
          item: series,
          episode: episodeOf(n),
          phase: problem == null ? DownloadPhase.queued : DownloadPhase.failed,
          problem: problem,
          bytes: null,
          total: null,
          link: LinkPattern.of(picked).toLink(),
          age: 100 - n,
        );
      }
    }

    test('after a new start the oldest is looked for first', () async {
      await leaveAll();
      bench.finder.onFind = (_, _) => const NoLinkFound();
      await bench.open().manager.attend();
      await until(() => bench.finder.asked.length == 12);
      expect(bench.finder.asked.map(numberOf), [
        for (var n = 1; n <= 12; n++) n,
      ]);
    });

    test('while their site is busy only two are looked for, and none without '
        'the internet', () async {
      bench.finder.onFind = (wanted, _) =>
          LinkFound(linkTo('e${numberOf(wanted)}'));
      bench.world.onAdd = (_, _) => const StateWaiting(WaitReason.busy);
      await startAll(bench.open());
      await until(() => bench.world.toldTo('add').length == 2);
      await pumpEventQueue(times: 200);
      expect(bench.finder.asked, hasLength(2));
      final [first, second] = bench.world.toldTo('add');
      bench.world
        ..say(first, const StateWaiting(WaitReason.noNetwork))
        ..say(second, _runs(1));
      await pumpEventQueue(times: 200);
      expect(bench.finder.asked, hasLength(2));
      bench.world.say(first, _runs(1));
      await until(() => bench.finder.asked.length > 2);
    });

    test('a season whose site is busy holds up no other title', () async {
      bench.finder.onFind = (wanted, _) => LinkFound(
        linkTo(wanted.episode == null ? 'film' : 'e${numberOf(wanted)}'),
      );
      bench.world.onAdd = (_, _) => const StateWaiting(WaitReason.busy);
      final run = bench.open();
      await startAll(run);
      await until(() => bench.world.toldTo('add').length == 2);
      await pumpEventQueue(times: 200);
      await run.manager.start(DownloadRequest(item: filmOf(9), like: picked));
      await until(() => bench.world.toldTo('add').length == 3);
      expect(bench.finder.asked.last.episode, isNull);

      // The next start of the app knows whose they are too.
      await run.manager.close();
      final again = bench.open();
      await again.manager.start(DownloadRequest(item: filmOf(8), like: picked));
      await until(() => bench.finder.asked.length == 4);
      expect(bench.finder.asked.last.item.url, filmOf(8).url);
    });

    test('Resume all takes up those that found none, each when its turn is '
        'near', () async {
      await leaveAll(problem: DownloadProblem.noLink);
      bench.finder.onFind = (wanted, _) =>
          LinkFound(linkTo('e${numberOf(wanted)}'));
      bench.world.onAdd = (_, _) => const StateQueued();
      final run = bench.open();
      expect(await run.manager.resumeAll(), 0);
      await until(() => bench.world.toldTo('add').isNotEmpty);
      await pumpEventQueue(times: 200);
      expect(bench.finder.asked.map(numberOf), [1]);
      expect(bench.finder.asked.single.isAsked, isFalse);
      for (final record in (await all()).values) {
        expect(record.phase, DownloadPhase.queued);
      }
    });

    test('while its link is looked for it is starting; the internet goes: it '
        'waits for that', () async {
      final gate = Completer<LinkSearch>();
      bench.finder.onFind = (_, _) => gate.future;
      final run = bench.open();
      await run.manager.start(DownloadRequest(item: filmOf(1), like: picked));
      final id = (await only()).taskId;
      await comesTo(id, DownloadPhase.starting);
      bench.finder.onFind = (_, _) => _offline;
      gate.complete(_offline);
      await comesTo(id, DownloadPhase.waiting, DownloadProblem.noNetwork);
      bench.finder.onFind = (_, _) => LinkFound(linkTo('a'));
      await comesTo(id, DownloadPhase.queued);
      expect(addressOf(id), contains('/a.mkv'));
    });

    test('one that nobody answers for fails in the end, alone, with no '
        'link', () async {
      bench.finder.onFind = (wanted, _) => numberOf(wanted) == 1
          ? const NotNow(NotNowReason.timeUp)
          : LinkFound(linkTo('e${numberOf(wanted)}'));
      final run = bench.open();
      await startAll(run);
      final first = (await all())[1]!.taskId;
      await comesTo(first, DownloadPhase.failed, DownloadProblem.noLink);
      expect(
        bench.finder.asked.map(numberOf).where((it) => it == 1),
        hasLength(bench.searchPauses.length + 1),
      );
      await until(() => bench.world.toldTo('add').isNotEmpty);
    });

    test('a paused one goes back to its place, and Retry of one without a '
        'link asks at once', () async {
      final run = bench.open();
      bench.world.onAdd = (_, _) => const StateQueued();
      bench.finder.onFind = (_, _) => LinkFound(linkTo('a'));
      await run.manager.start(
        DownloadRequest(item: filmOf(2), link: linkTo('first')),
      );
      await run.manager.start(DownloadRequest(item: filmOf(1), like: picked));
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, isEmpty, reason: 'the first still waits');
      await run.manager.pause(_own);
      await run.manager.resume(_own);
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, isEmpty);
      final id = (await bench.rows())
          .firstWhere((row) => row.title == 'Film 1')
          .taskId;
      expect(await bench.phaseOf(id), DownloadPhase.queued);

      bench.finder.onFind = (_, _) => const NoLinkFound();
      bench.world.say(bench.world.toldTo('add').single, _runs(1));
      await comesTo(id, DownloadPhase.failed, DownloadProblem.noLink);
      bench.world.say(bench.world.toldTo('add').single, const StateQueued());
      bench.finder.onFind = (_, _) => LinkFound(linkTo('a'));
      await run.manager.retry(_own);
      await until(() => bench.finder.asked.length == 2);
      expect(bench.finder.asked.last.isAsked, isTrue);
      await until(() => bench.world.toldTo('add').length == 2);
    });

    test('started again: one that goes on is there already, a failed one is '
        'looked for anew, and a link takes the place of the '
        'search', () async {
      final run = bench.open();
      Future<DownloadStart> start({StreamResult? link}) => run.manager.start(
        DownloadRequest(
          item: filmOf(1),
          link: link,
          like: link == null ? picked : null,
        ),
      );
      final gate = Completer<LinkSearch>();
      bench.finder.onFind = (_, _) => gate.future;
      expect(await start(), DownloadStart.started);
      expect(await start(), DownloadStart.alreadyThere);
      gate.complete(const NoLinkFound());
      final id = (await only()).taskId;
      await comesTo(id, DownloadPhase.failed, DownloadProblem.noLink);
      expect(await start(), DownloadStart.started);
      await until(() => bench.finder.asked.length == 2);
      await comesTo(id, DownloadPhase.failed, DownloadProblem.noLink);
      expect(await start(link: linkTo('mine')), DownloadStart.started);
      expect(addressOf(id), contains('/mine.mkv'));
      expect((await only()).taskId, id);
    });
  });

  group('a link of debrid', () {
    const fetches = DebridCant(DebridWhy.fetching);
    const signIn = DebridCant(DebridWhy.signIn);
    const account = DebridCant(DebridWhy.account);

    StreamResult ofDebrid(String name) => linkTo(name).copyWith(
      madeFrom: (magnet: 'magnet:?dn=$kPlantedToken', filename: '$name.mkv'),
    );
    DownloadLink saved(StreamResult link) =>
        SavedLink.of(link, siteOf: bench.sites.siteOf)!.toLink();

    /// The app with films that ran until their links died, those called in
    /// [others] without debrid.
    Future<AppRun> dead(
      List<String> ids, {
      Set<String> others = const {},
    }) async {
      for (final (n, id) in ids.indexed) {
        await bench.row(
          id,
          item: filmOf(n + 1),
          link: saved((others.contains(id) ? linkTo : ofDebrid)('old-$id')),
          age: 100 - n,
        );
      }
      final run = bench.open();
      await run.manager.attend();
      for (final id in ids) {
        bench.world.say(id, _runs(5));
        await comesTo(id, DownloadPhase.running);
      }
      return run;
    }

    test('that is dead is fetched anew: the row says so, and keeps its link, '
        'its part and its day over a new start', () async {
      var run = await dead(['v3-a']);
      bench.finder.onFind = (_, _) => fetches;
      bench.world.say('v3-a', _refused);
      await comesTo(
        'v3-a',
        DownloadPhase.waiting,
        DownloadProblem.debridFetches,
      );
      final wanted = bench.finder.asked.single;
      expect(wanted.dead!.madeFrom, isNotNull);
      final before = await only();
      final since = DebridFetch.read(before.link)!.sinceMs;
      expect(SavedLink.read(before.link)!.address.path, '/old-v3-a.mkv');
      expect(before.receivedBytes, 5);
      await run.manager.close();

      run = bench.open();
      await run.manager.attend();
      await until(() => bench.finder.asked.length == 2);
      await pumpEventQueue(times: 50);
      final after = await only();
      expect(after.phase, DownloadPhase.waiting);
      expect(DebridFetch.read(after.link)!.sinceMs, since);
      await run.manager.close();

      bench.finder.onFind = (_, _) => LinkFound(ofDebrid('new'), bytes: 10);
      await bench.open().manager.attend();
      await until(() => addressOf('v3-a').contains('/new.mkv'));
      final record = await only();
      expect(DebridFetch.read(record.link), isNull);
      expect(SavedLink.read(record.link)!.madeFrom, isNotNull);
      expect(record.receivedBytes, 5);
    });

    test('takes what debrid made it from with it: nothing of that is in the '
        'database when the film is there, or the download removed', () async {
      Future<String> database() async => [
        for (final table in bench.device.db.allTables)
          for (final row
              in await bench.device.db
                  .customSelect('SELECT * FROM ${table.actualTableName}')
                  .get())
            '${row.data}',
      ].join();
      final run = await dead(['v3-a', 'v3-b']);
      expect('magnet:'.allMatches(await database()), hasLength(2));
      bench.world.say('v3-a', StateDone(bench.film('v3-a'), size: 10));
      await comesTo('v3-a', DownloadPhase.done);
      expect('magnet:'.allMatches(await database()), hasLength(1));
      await run.manager.cancel(DownloadId.of(filmOf(2)));
      await until(() async => (await bench.rows()).length == 1);
      final left = await database();
      expect(left, isNot(contains('magnet:')));
      expect(left, isNot(contains(kPlantedToken)));
    });

    test('is asked for by nobody once the account is in the way: all that '
        'wait for one stop with that word, and no other', () async {
      final run = await dead(['v3-a', 'v3-b', 'v3-c'], others: {'v3-c'});
      final gate = Completer<LinkSearch>();
      bench.finder.onFind = (_, _) => gate.future;
      for (final id in ['v3-a', 'v3-b', 'v3-c']) {
        bench.world.say(id, _refused);
        await comesTo(id, DownloadPhase.waiting, DownloadProblem.linkExpired);
      }
      expect(bench.finder.asked, hasLength(1));
      bench.finder.onFind = (wanted, _) => LinkFound(linkTo('new'));
      gate.complete(account);
      for (final id in ['v3-a', 'v3-b']) {
        await comesTo(id, DownloadPhase.failed, DownloadProblem.debridAccount);
      }
      await until(() => addressOf('v3-c').contains('/new.mkv'));
      expect(bench.finder.asked, hasLength(2));

      // The person has seen to it.
      bench.finder.onFind = (wanted, _) => LinkFound(ofDebrid('again'));
      await run.manager.debridIsBack();
      for (final id in ['v3-a', 'v3-b']) {
        await until(() => addressOf(id).contains('/again.mkv'));
      }
      expect(bench.finder.asked.last.isAsked, isFalse);
    });

    test('Retry asks for that one, also when the others may not. It works: '
        'the others go on', () async {
      final run = await dead(['v3-a', 'v3-b']);
      bench.finder.onFind = (_, _) => signIn;
      for (final id in ['v3-a', 'v3-b']) {
        bench.world.say(id, _refused);
        await comesTo(id, DownloadPhase.failed, DownloadProblem.debridSignIn);
      }
      expect(bench.finder.asked, hasLength(1));
      await run.manager.retry(_own);
      await until(() => bench.finder.asked.length == 2);
      expect(bench.finder.asked.last.isAsked, isTrue);
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.debridSignIn);
      bench.finder.onFind = (_, _) => LinkFound(ofDebrid('new'));
      await run.manager.retry(_own);
      for (final id in ['v3-a', 'v3-b']) {
        await until(() => addressOf(id).contains('/new.mkv'));
      }
    });

    /// Two that stopped for want of a sign-in, before the app was opened.
    Future<void> stopped() async {
      for (final (n, id) in ['v3-a', 'v3-b'].indexed) {
        await bench.row(
          id,
          item: filmOf(n + 1),
          phase: DownloadPhase.failed,
          problem: DownloadProblem.debridSignIn,
          link: saved(ofDebrid('old-$id')),
          age: 100 - n,
        );
      }
    }

    test('a Retry that works has the others go on, also after a new start of '
        'the app', () async {
      await stopped();
      final run = bench.open();
      await run.manager.attend();
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, isEmpty);
      bench.finder.onFind = (_, _) => LinkFound(ofDebrid('new'));
      await run.manager.retry(_own);
      for (final id in ['v3-a', 'v3-b']) {
        await until(() => addressOf(id).contains('/new.mkv'));
      }
      expect(bench.finder.asked, hasLength(2));
    });

    test('that was found by itself has nobody go on who stopped before this '
        'start', () async {
      await stopped();
      await bench.row(
        'v3-c',
        item: filmOf(3),
        phase: DownloadPhase.queued,
        link: LinkPattern.of(ofDebrid('picked')).toLink(),
      );
      bench.finder.onFind = (_, _) => LinkFound(ofDebrid('new'));
      await bench.open().manager.attend();
      await until(() => addressOf('v3-c').contains('/new.mkv'));
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, hasLength(1));
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.debridSignIn);
    });

    test('that Resume has brought has them go on', () async {
      await stopped();
      await bench.row(
        'v3-c',
        item: filmOf(3),
        phase: DownloadPhase.paused,
        link: LinkPattern.of(ofDebrid('picked')).toLink(),
      );
      bench.finder.onFind = (_, _) => LinkFound(ofDebrid('new'));
      final run = bench.open();
      await run.manager.attend();
      await run.manager.resume(DownloadId.of(filmOf(3)));
      for (final id in ['v3-a', 'v3-b', 'v3-c']) {
        await until(() => addressOf(id).contains('/new.mkv'));
      }
    });

    test('that somebody has just picked for another film has them go on '
        'too', () async {
      await stopped();
      final run = bench.open();
      await run.manager.attend();
      bench.finder.onFind = (_, _) => LinkFound(ofDebrid('new'));
      expect(
        await run.manager.start(
          DownloadRequest(item: filmOf(3), link: ofDebrid('picked')),
        ),
        DownloadStart.started,
      );
      for (final id in ['v3-a', 'v3-b']) {
        await until(() => addressOf(id).contains('/new.mkv'));
      }
    });

    test('is made again once somebody has signed in, and not when that has '
        'failed', () async {
      await stopped();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(await testPreferences()),
          appDatabaseProvider.overrideWithValue(bench.device.db),
          appSupportDirectoryProvider.overrideWithValue(bench.device.root),
          savedFilesProvider.overrideWithValue(bench.device.files),
          downloadExecutorProvider.overrideWithValue(bench.world.handle()),
          downloadFolderProvider.overrideWithValue(bench.folder),
          linkFinderProvider.overrideWithValue(bench.finder),
          debridSettingsProvider.overrideWith(_Settings.new),
        ],
      );
      addTearDown(container.dispose);
      await container.read(downloadManagerProvider).attend();
      final settings =
          container.read(debridSettingsProvider.notifier) as _Settings;
      await container.read(debridSettingsProvider.future);
      bench.finder.onFind = (_, _) => fetches;
      // Nothing was kept, and then debrid was switched off.
      for (final config in [settings.now, const DebridConfig(setup: 2)]) {
        settings.say(config);
        await pumpEventQueue(times: 50);
        expect(bench.finder.asked, isEmpty);
      }
      // The same code, which the service has taken once more.
      settings.say(
        const DebridConfig(
          provider: DebridProvider.realDebrid,
          apiKey: 'old',
          setup: 3,
        ),
      );
      for (final id in ['v3-a', 'v3-b']) {
        await comesTo(id, DownloadPhase.waiting, DownloadProblem.debridFetches);
      }
    });

    for (final (what, leave) in [
      ('Pause', (AppRun run, DownloadId id) => run.manager.pause(id)),
      ('Cancel', (AppRun run, DownloadId id) => run.manager.cancel(id)),
    ]) {
      test('that is fetched has one place less for the others: after $what the '
          'next one is asked for', () async {
        for (var n = 1; n <= 4; n++) {
          await bench.row(
            'v3-$n',
            item: filmOf(n),
            phase: DownloadPhase.queued,
            link: LinkPattern.of(ofDebrid('picked')).toLink(),
            age: 100 - n,
          );
        }
        bench.finder.onFind = (_, _) => fetches;
        final run = bench.open();
        await run.manager.attend();
        await until(() => bench.finder.asked.length == 3);
        await pumpEventQueue(times: 50);
        expect(bench.finder.asked, hasLength(3));
        await leave(run, DownloadId.of(filmOf(1)));
        await until(() => bench.finder.asked.length == 4);
        expect(bench.finder.asked.last.item.url, filmOf(4).url);
      });
    }

    test('that nobody could fetch in a day has failed, and Retry gives it a '
        'new one', () async {
      final day = DateTime.now().subtract(const Duration(days: 1, hours: 1));
      await bench.row(
        'v3-a',
        phase: DownloadPhase.failed,
        problem: DownloadProblem.debridFetches,
        link: DebridFetch.on(
          saved(ofDebrid('old')),
          DebridFetch(sinceMs: day.millisecondsSinceEpoch),
        ),
      );
      final run = bench.open();
      await run.manager.attend();
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, isEmpty);
      bench.finder.onFind = (_, _) => fetches;
      await run.manager.retry(_own);
      await comesTo(
        'v3-a',
        DownloadPhase.waiting,
        DownloadProblem.debridFetches,
      );
      final since = DebridFetch.read((await only()).link)!.sinceMs;
      expect(since, greaterThan(day.millisecondsSinceEpoch + 3600000));
    });

    test('for each episode of a season, one at a time: the account takes no '
        'more at the second, and no third one is asked for', () async {
      final series = seriesOf(
        1,
        episodes: [for (var n = 1; n <= 5; n++) episodeOf(n)],
      );
      bench.finder.onFind = (wanted, _) =>
          wanted.episode!.episode == 1 ? LinkFound(ofDebrid('e1')) : account;
      final run = bench.open();
      for (final episode in series.episodes!) {
        await run.manager.start(
          DownloadRequest(
            item: series,
            episode: episode,
            like: ofDebrid('picked'),
          ),
        );
      }
      await until(() => bench.world.toldTo('add').isNotEmpty);
      bench.world.say(bench.world.toldTo('add').single, _runs(1));
      await until(
        () async =>
            (await bench.rows())
                .where((row) => row.phase == DownloadPhase.failed)
                .length ==
            4,
      );
      for (final row in await bench.rows()) {
        if (row.phase != DownloadPhase.failed) continue;
        expect(row.problem, DownloadProblem.debridAccount);
      }
      expect(bench.finder.asked, hasLength(2));
      expect(bench.finder.asked.last.like!.isDebrid, isTrue);

      // "Resume all" is a person's word: they are asked for again.
      bench.finder.onFind = (wanted, _) => account;
      expect(await run.manager.resumeAll(), greaterThanOrEqualTo(0));
      await until(() => bench.finder.asked.length == 3);
      await pumpEventQueue(times: 50);
      expect(bench.finder.asked, hasLength(3));
    });
  });

  group('a torrent that the person has picked, and debrid fetches', () {
    const torrent = StreamResult(
      url: 'magnet:?dn=$kPlantedToken',
      source: 'Film Hindi 1080p',
      providerName: 'Made up',
      quality: 1080,
    );
    // The search names the torrent that it has asked for.
    const fetches = DebridCant(DebridWhy.fetching, torrent: torrent);
    Future<DownloadStart> pick(AppRun run, [StreamResult? link]) => run.manager
        .start(DownloadRequest(item: filmOf(1), link: link ?? torrent));
    Future<void> isFetched(String id) =>
        comesTo(id, DownloadPhase.waiting, DownloadProblem.debridFetches);

    /// What the last search was asked for.
    WantedLink wanted() => bench.finder.asked.last;

    test('waits for it, over a new start too, and is loaded then', () async {
      bench.finder.onFind = (_, _) => fetches;
      final run = bench.open();
      expect(await pick(run), DownloadStart.started);
      final id = (await only()).taskId;
      await isFetched(id);
      expect(await pick(run), DownloadStart.alreadyThere);
      await until(() => bench.finder.asked.length == 1);
      expect(wanted().fetched!.url, torrent.url);
      expect(wanted().like, LinkPattern.of(torrent));
      expect(bench.world.toldTo('add'), isEmpty);
      final since = DebridFetch.read((await only()).link)!.sinceMs;
      await run.manager.close();

      bench.finder.onFind = (wanted, _) => wanted.fetched?.url == torrent.url
          ? LinkFound(linkTo('mine'), bytes: 10)
          : const NoLinkFound();
      expect(DebridFetch.read((await only()).link)!.sinceMs, since);
      await bench.open().manager.attend();
      await until(() => bench.world.toldTo('add').isNotEmpty);
      expect(addressOf(id), contains('/mine.mkv'));
      await until(
        () async => DebridFetch.read((await only()).link) == null,
        reason: 'the magnet leaves the row',
      );
      expect('${(await only()).link!.data}', isNot(contains('magnet:')));
    });

    test('stays that one after Pause and Resume, and after a day in '
        'vain', () async {
      bench.finder.onFind = (_, _) => fetches;
      final run = bench.open();
      await pick(run);
      final id = (await only()).taskId;
      await isFetched(id);
      await run.manager.pause(_own);
      expect(await bench.phaseOf(id), DownloadPhase.paused);
      await run.manager.resume(_own);
      await until(() => bench.finder.asked.length == 2);
      expect(wanted().fetched!.url, torrent.url);
      await isFetched(id);

      await run.manager.pause(_own);
      final day = DateTime.now().subtract(const Duration(days: 1, hours: 1));
      final long = DebridFetch(
        sinceMs: day.millisecondsSinceEpoch,
        torrent: torrent,
        isChosen: true,
      );
      await bench.store.setLink(id, DebridFetch.on((await only()).link!, long));
      await bench.store.setState(
        id,
        DownloadPhase.failed,
        problem: DownloadProblem.debridFetches,
      );
      await run.manager.retry(_own);
      await until(() => bench.finder.asked.length == 3);
      expect(wanted().fetched!.url, torrent.url);
      expect(wanted().isAsked, isTrue);
      await isFetched(id);
      expect(
        DebridFetch.read((await only()).link)!.sinceMs,
        greaterThan(day.millisecondsSinceEpoch + 3600000),
      );
    });

    test('takes the place of a link that has failed: what the engine said of '
        'that one says nothing of it, now or after a new start', () async {
      await bench.row('v3-a');
      final run = bench.open();
      await run.manager.attend();
      bench.world.say('v3-a', _runs(5));
      await comesTo('v3-a', DownloadPhase.running);
      bench.world.say('v3-a', const StateStopped(StopReason.noSpace));
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.noSpace);
      bench.finder.onFind = (_, _) => fetches;
      expect(await pick(run), DownloadStart.started);
      await isFetched('v3-a');
      expect((await only()).taskId, 'v3-a');
      expect(wanted().dead, isNull);
      await run.manager.close();

      await bench.open().manager.attend();
      await until(() => bench.finder.asked.length == 2);
      await pumpEventQueue(times: 50);
      await isFetched('v3-a');
      expect(wanted().fetched!.url, torrent.url);
    });

    test(
      'may bring a film that is much smaller than the one before, whose part '
      'is still there',
      () async {
        await bench.row('v3-a');
        final run = bench.open();
        await run.manager.attend();
        bench.world.say('v3-a', _runs(5));
        await comesTo('v3-a', DownloadPhase.running);
        bench.finder.onFind = (_, _) => const NoLinkFound();
        bench.world.say('v3-a', _refused);
        await comesTo(
          'v3-a',
          DownloadPhase.failed,
          DownloadProblem.linkExpired,
        );
        bench.finder.onFind = (_, _) => LinkFound(linkTo('mine'), bytes: 2);
        expect(await pick(run), DownloadStart.started);
        await until(() => addressOf('v3-a').contains('/mine.mkv'));
        expect(SavedLink.read((await only()).link)!.isJustChosen, isTrue);
        expect(bench.world.orders['v3-a']!.recipe.justChosen, isTrue);
      },
    );

    test('is asked for although the account was in the way before: debrid has '
        'just said that it fetches it', () async {
      final run = bench.open();
      await run.manager.attend();
      bench.finder.onFind = (_, _) => const DebridCant(DebridWhy.account);
      await pick(run);
      final id = (await only()).taskId;
      await comesTo(id, DownloadPhase.failed, DownloadProblem.debridAccount);

      bench.finder.onFind = (_, _) => fetches;
      expect(
        await run.manager.start(
          DownloadRequest(item: filmOf(2), link: torrent),
        ),
        DownloadStart.started,
      );
      // The one that stopped for it goes on as well.
      await until(() => bench.finder.asked.length == 3);
      await until(
        () async => (await bench.rows()).every(
          (it) => it.problem == DownloadProblem.debridFetches,
        ),
      );
    });

    test('stops when somebody signs out meanwhile, and goes on as the same one '
        'once they are back', () async {
      bench.finder.onFind = (_, _) => fetches;
      final run = bench.open();
      await pick(run);
      final id = (await only()).taskId;
      await isFetched(id);
      await run.manager.pause(_own);
      bench.finder.onFind = (_, _) => const DebridCant(DebridWhy.signIn);
      await run.manager.resume(_own);
      await comesTo(id, DownloadPhase.failed, DownloadProblem.debridSignIn);
      bench.finder.onFind = (_, _) => fetches;
      await run.manager.debridIsBack();
      await isFetched(id);
      expect(wanted().fetched!.url, torrent.url);
      expect((wanted().isPicked, wanted().isAsked), (true, false));
    });

    test(
      'has to be a magnet: the address of a torrent file can hold a key, and '
      'debrid is never sent one',
      () async {
        final run = bench.open();
        const file = StreamResult(
          url: 'https://tracker.site.test/1.torrent?key=$kPlantedToken',
          source: 'Film 1080p',
        );
        expect(await pick(run, file), DownloadStart.failed);
        expect(await bench.rows(), isEmpty);
      },
    );

    test('leaves nothing behind when it is cancelled, nor does the link before '
        'it', () async {
      await bench.row('v3-a', phase: DownloadPhase.failed);
      bench.world.say('v3-a', const StateStopped(StopReason.refused));
      bench.finder.onFind = (_, _) => fetches;
      final run = bench.open();
      await run.manager.attend();
      await pick(run);
      await isFetched('v3-a');
      await run.manager.cancel(_own);
      await until(() async => (await bench.rows()).isEmpty);
      expect(bench.world.toldTo('remove'), ['v3-a']);
    });
  });

  group('whether a download is at work', () {
    /// What it has said since [run] opened, each change once.
    List<bool> listenTo(AppRun run) {
      final said = <bool>[];
      final isAtWork = run.manager.isAtWork;
      isAtWork.addListener(() => said.add(isAtWork.value));
      return said;
    }

    test('it is while one runs or waits by itself, and is not once it is '
        'paused, has failed, is done or is gone', () async {
      bench.finder.onFind = (_, _) => const NoLinkFound();
      await bench.row('v3-a');
      final run = bench.open();
      final isAtWork = run.manager.isAtWork;
      expect(isAtWork.value, isFalse);
      await run.manager.attend();
      await until(() => bench.world.toldTo('add').isNotEmpty);
      await until(() => isAtWork.value, reason: 'queued');

      for (final state in [
        const StateStarting(),
        _runs(6),
        const StateWaiting(WaitReason.noNetwork),
        const StateWaiting(WaitReason.busy),
      ]) {
        bench.world.say('v3-a', state);
        await pumpEventQueue(times: 50);
        expect(isAtWork.value, isTrue, reason: '$state');
        // A busy site passes. A network that is gone may stay so for the night.
        expect(run.manager.isRunning.value, switch (state) {
          StateRunning() || StateWaiting(reason: WaitReason.busy) => true,
          _ => false,
        }, reason: '$state');
      }
      final isRunning = run.manager.isRunning;
      Future<void> runs() async {
        bench.world.say('v3-a', _runs(6));
        await until(() => isRunning.value, reason: 'runs');
      }

      await run.manager.pause(_own);
      await until(() => !isAtWork.value, reason: 'paused');
      expect(isRunning.value, isFalse, reason: 'paused');
      await run.manager.resume(_own);
      await until(() => isAtWork.value, reason: 'resumed');
      await runs();

      bench.world.say('v3-a', const StateStopped(StopReason.noSpace));
      await until(() => !isAtWork.value, reason: 'failed');
      expect(isRunning.value, isFalse, reason: 'failed');
      await run.manager.retry(_own);
      await until(() => isAtWork.value, reason: 'retried');
      await runs();

      bench.world.say('v3-a', StateDone(bench.film('v3-a'), size: 10));
      await comesTo('v3-a', DownloadPhase.done);
      await until(() => !isAtWork.value, reason: 'done');
      expect(isRunning.value, isFalse, reason: 'done');
    });

    test('nor is it when it was cancelled, or the app ends', () async {
      await bench.row('v3-a');
      final run = bench.open();
      await run.manager.attend();
      await until(() => run.manager.isAtWork.value);
      bench.world.say('v3-a', _runs(6));
      await until(() => run.manager.isRunning.value);
      await run.manager.cancel(_own);
      await until(() => !run.manager.isAtWork.value, reason: 'cancelled');
      expect(run.manager.isRunning.value, isFalse);

      await bench.row('v3-b', item: filmOf(2));
      final next = bench.open();
      await next.manager.attend();
      await until(() => next.manager.isAtWork.value);
      bench.world.say('v3-b', _runs(6));
      await until(() => next.manager.isRunning.value);
      await next.manager.close();
      expect(next.manager.isAtWork.value, isFalse);
      expect(next.manager.isRunning.value, isFalse);
    });

    test('from a link that dies to the next one it never says no', () async {
      await bench.row('v3-a');
      final gate = Completer<LinkSearch>();
      bench.finder.onFind = (_, _) => gate.future;
      final run = bench.open();
      final said = listenTo(run);
      await run.manager.attend();
      await until(() => bench.world.toldTo('add').isNotEmpty);
      bench.world.say('v3-a', _refused);
      await until(() => bench.finder.asked.isNotEmpty);
      await pumpEventQueue(times: 50);
      gate.complete(LinkFound(linkTo('new'), bytes: 10));
      await until(() => bench.world.toldTo('add').length == 2);
      await pumpEventQueue(times: 50);
      expect(said, [true]);
    });

    test('it is while one waits for its link, however long nobody answers, and '
        'is not when there is none', () async {
      bench.searchPauses = const [Duration(milliseconds: 50)];
      bench.finder.onFind = (_, _) => const NotNow(NotNowReason.timeUp);
      await bench.row(
        'v3-a',
        phase: DownloadPhase.queued,
        link: LinkPattern.of(linkTo('picked')).toLink(),
      );
      final run = bench.open();
      final said = listenTo(run);
      await run.manager.attend();
      await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.noLink);
      await until(() => !run.manager.isAtWork.value);
      expect(said, [true, false]);
    });
  });

  test('on a computer the searches go on while its window is '
      'minimized', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final prefs = await testPreferences();
    final lifecycle = AppLifecycleController();
    addTearDown(lifecycle.dispose);
    await bench.row(
      'v3-a',
      phase: DownloadPhase.queued,
      link: LinkPattern.of(linkTo('picked')).toLink(),
    );
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(bench.device.db),
        appSupportDirectoryProvider.overrideWithValue(bench.device.root),
        appLifecycleControllerProvider.overrideWithValue(lifecycle),
        savedFilesProvider.overrideWithValue(bench.device.files),
        downloadExecutorProvider.overrideWithValue(bench.world.handle()),
        downloadFolderProvider.overrideWithValue(bench.folder),
        linkFinderProvider.overrideWithValue(bench.finder),
      ],
    );
    addTearDown(container.dispose);
    void comes(List<AppLifecycleState> states) => states.forEach(
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged,
    );
    comes([AppLifecycleState.inactive, AppLifecycleState.hidden]);
    addTearDown(
      () => comes([AppLifecycleState.inactive, AppLifecycleState.resumed]),
    );
    final isAtWork = container.read(downloadsGoOnProvider);
    expect(isAtWork.value, isFalse);
    // Nobody answers, and it would wait for half a minute: whoever comes back
    // to the window doesn't.
    bench.finder.onFind = (_, _) => const NotNow(NotNowReason.timeUp);
    await container.read(downloadManagerProvider).attend();
    await until(() => bench.finder.asked.isNotEmpty);
    await pumpEventQueue(times: 50);
    expect(bench.finder.asked, hasLength(1));
    expect(isAtWork.value, isTrue);
    bench.finder.onFind = (_, _) => const NoLinkFound();
    comes([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await comesTo('v3-a', DownloadPhase.failed, DownloadProblem.noLink);
    await until(() => !isAtWork.value);
  });

  test('the app holds the searches while it is out of sight', () async {
    final prefs = await testPreferences();
    final lifecycle = AppLifecycleController();
    addTearDown(lifecycle.dispose);
    await bench.row(
      'v3-a',
      phase: DownloadPhase.queued,
      link: LinkPattern.of(linkTo('picked')).toLink(),
    );
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(bench.device.db),
        appSupportDirectoryProvider.overrideWithValue(bench.device.root),
        appLifecycleControllerProvider.overrideWithValue(lifecycle),
        savedFilesProvider.overrideWithValue(bench.device.files),
        downloadExecutorProvider.overrideWithValue(bench.world.handle()),
        downloadFolderProvider.overrideWithValue(bench.folder),
        linkFinderProvider.overrideWithValue(bench.finder),
      ],
    );
    addTearDown(container.dispose);
    void comes(List<AppLifecycleState> states) => states.forEach(
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged,
    );
    const back = [
      ...[AppLifecycleState.hidden, AppLifecycleState.inactive],
      AppLifecycleState.resumed,
    ];
    comes([...back.reversed, AppLifecycleState.paused]);
    await container.read(downloadManagerProvider).attend();
    await pumpEventQueue(times: 100);
    expect(bench.finder.asked, isEmpty);
    comes(back);
    await until(() => bench.finder.asked.isNotEmpty);
  });
}
