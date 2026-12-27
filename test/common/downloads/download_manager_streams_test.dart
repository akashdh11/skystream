// Plan 5D (Task 5D-4; R1, R2, R4, R12): downloads whose link leads to a list of
// parts, in the download manager. What a check finds out is in
// site_check_test.dart, a whole stream over the real engine in
// download_manager_engine_test.dart.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/side_files.dart' show WantedSubtitle;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

import '../../support/fake_download_executor.dart';
import 'support/download_bench.dart';

const _list =
    '''
#EXTM3U
#EXT-X-TARGETDURATION:4
#EXTINF:4,
https://cdn.site.test/1.ts?token=$kPlantedToken
#EXTINF:4,
https://cdn.site.test/2.ts?token=$kPlantedToken
#EXT-X-ENDLIST
''';
const _refused = StateStopped(StopReason.refused, bytes: 5, total: 100);
const int _spare = 200 * 1024 * 1024;
final _own = DownloadId.of(filmOf(1));

void main() {
  late DownloadBench bench;
  setUp(() => bench = DownloadBench());

  Future<DownloadRecord> only() async =>
      (await bench.store.record((await bench.rows()).single.taskId))!;
  Future<SavedLink> link() async => SavedLink.read((await only()).link)!;

  /// The last order of the only download.
  Future<DownloadOrder> order() async =>
      bench.world.orders[(await only()).taskId]!;

  Future<DownloadStart> start(
    AppRun run, {
    StreamResult? chosen,
    int? bytes = 100,
  }) => run.manager.start(
    DownloadRequest(item: filmOf(1), link: chosen ?? linkTo('a'), bytes: bytes),
  );

  /// Looks at the link as the dialog does, where the site has a stream of about
  /// a hundred bytes.
  Future<DownloadCheck> check(AppRun run, [String name = 'a']) {
    bench.check.onAsk = (_, {required inCompany}) async =>
        const LinkAnswer(bytes: 100, isStream: true);
    return run.manager.check(linkTo(name), scope: CallScope());
  }

  Future<void> comesTo(DownloadPhase phase) =>
      until(() async => (await only()).phase == phase, reason: '$phase');

  /// A row whose link leads to a stream, with 5 of about 100 bytes.
  Future<void> stream(DownloadPhase phase, {StreamWish? wish}) => bench.row(
    'v3-a',
    phase: phase,
    total: 100,
    link: SavedLink.of(
      linkTo('old'),
      siteOf: bench.sites.siteOf,
      isStream: true,
      choice: wish ?? const StreamWish(atMost: 720),
    )!.toLink(),
  );

  test('what a check found to be a stream is one from the first order on: its '
      'size is said to be a guess, and never handed over as a fact', () async {
    final run = bench.open();
    final checked = await check(run);
    expect((checked.bytes, checked.isSizeGuess), (100, true));
    expect(await start(run), DownloadStart.started);

    final recipe = (await order()).recipe;
    expect((recipe.isStream, recipe.size), (true, null));
    expect((recipe.wish.named, recipe.wish.atMost), (1080, 1080));
    expect((await order()).list, isNull);
    final row = (await bench.rows()).single;
    expect((row.totalBytes, row.isSizeGuess), (100, true));
    expect((await link()).isStream, isTrue);
  });

  test('a film stays one, also when the same address was a stream '
      'before', () async {
    final run = bench.open();
    await check(run);
    bench.check.onAsk = (_, {required inCompany}) async =>
        const LinkAnswer(bytes: 10);
    final checked = await run.manager.check(linkTo('a'), scope: CallScope());
    expect(checked.isSizeGuess, isFalse);
    await start(run, bytes: 10);
    final recipe = (await order()).recipe;
    expect((recipe.isStream, recipe.size), (false, 10));
    expect((await bench.rows()).single.isSizeGuess, isFalse);
  });

  test('one that nobody has checked turns out to be one while it runs: the row '
      'says so before it says how large it is about', () async {
    final run = bench.open();
    await start(run, bytes: null);
    expect((await order()).recipe.isStream, isFalse);
    final id = (await only()).taskId;
    final writes = run.store.writes..clear();
    bench.world.say(
      id,
      const StateRunning(bytes: 5, total: 100, isSizeGuess: true),
    );
    await comesTo(DownloadPhase.running);
    await run.manager.saveBytes();
    int links() => writes.where((it) => it == 'link').length;
    expect((links(), writes.contains('size')), (1, true));
    expect(writes.indexOf('link'), lessThan(writes.indexOf('size')));
    await run.manager.saveBytes();
    expect(links(), 1, reason: 'said once');

    await run.manager.pause(_own);
    await run.manager.resume(_own);
    await until(() => bench.world.toldTo('add').length == 2);
    final recipe = (await order()).recipe;
    expect((recipe.isStream, recipe.size), (true, null));
    final row = (await bench.rows()).single;
    expect(
      (row.receivedBytes, row.totalBytes, row.isSizeGuess),
      (5, 100, true),
    );
  });

  test('nobody is turned away for a guess that can be twice as much as it '
      'is', () async {
    final run = bench.open();
    bench.space.free = _spare + 50;
    expect((await check(run)).problem, isNull);
    expect(await start(run), DownloadStart.started);
    await run.manager.cancel(_own);

    bench.space.free = _spare + 49;
    expect((await check(run)).problem, DownloadProblem.noSpace);
    expect(await start(run), DownloadStart.noSpace);
    expect(await bench.rows(), isEmpty);
  });

  test('the check hears how much room there is, and the choice of the picture '
      'keeps to it, after a pause to the room of then', () async {
    final run = bench.open();
    bench.space.free = _spare + 70;
    await check(run);
    expect(bench.check.rooms, [70]);
    expect(await start(run), DownloadStart.started);
    expect((await order()).recipe.wish.room, 70);

    await run.manager.pause(_own);
    bench.space.free = _spare + 60;
    await run.manager.resume(_own);
    await until(() => bench.world.toldTo('add').length == 2);
    expect((await order()).recipe.wish.room, 60, reason: 'nothing is there');
  });

  test('with a part there the choice of the picture stays as it was after a '
      'pause, however little room there is', () async {
    await stream(
      DownloadPhase.paused,
      wish: const StreamWish(atMost: 2160, room: 70),
    );
    bench.space.free = _spare + 5;
    await bench.open().manager.resume(_own);
    await until(() => bench.world.toldTo('add').isNotEmpty);
    expect((await order()).recipe.wish.room, 70);
  });

  test('room is what is free without the spare and what others need, and no '
      'more than the drive takes in one file', () async {
    await bench.row('v3-b', item: filmOf(2), bytes: 100, total: 1000);
    final run = bench.open();
    bench.space.free = _spare + 900 + 40;
    await check(run);
    bench.space.largestFile = 30;
    await check(run);
    bench.space.free = _spare;
    await check(run);
    bench.space
      ..free = null
      ..largestFile = null;
    await check(run);
    expect(bench.check.rooms, [40, 30, 0, null]);
  });

  test('of the others all counts that they may still need: a season on Auto '
      'does not begin more than fits', () async {
    await bench.row(
      'v3-b',
      item: filmOf(2),
      bytes: 500,
      total: 1000,
      link: SavedLink.of(
        linkTo('b'),
        siteOf: bench.sites.siteOf,
        isStream: true,
      )!.toLink(),
    );
    final run = bench.open();
    bench.space.free = _spare + 900;
    await check(run);
    expect(bench.check.rooms, [400]);
  });

  test('what others may still need counts by half too, where it is a '
      'guess', () async {
    await bench.row(
      'v3-b',
      item: filmOf(2),
      bytes: 100,
      total: 1000,
      link: SavedLink.of(
        linkTo('b'),
        siteOf: bench.sites.siteOf,
        isStream: true,
      )!.toLink(),
    );
    final run = bench.open();
    // Half of 1000 without what is there, and half of 100.
    bench.space.free = _spare + 400 + 49;
    expect((await check(run)).problem, DownloadProblem.noSpace);
    bench.space.free = _spare + 400 + 50;
    expect((await check(run)).problem, isNull);
  });

  test('the choice of the start counts to the end, on whichever network it '
      'goes on', () async {
    bench.choice = const StreamWish(atMost: 720, languages: ['hi']);
    final run = bench.open();
    await check(run);
    await start(run);
    await run.manager.pause(_own);
    bench.choice = const StreamWish(atMost: 360);
    await run.manager.resume(_own);
    await until(() => bench.world.toldTo('add').length == 2);
    final wish = (await order()).recipe.wish;
    expect(wish.atMost, 720);
    expect(wish.languages, ['hi']);
  });

  test('what the extension said of the addresses in the list goes '
      'along', () async {
    await bench.row(
      'v3-a',
      phase: DownloadPhase.paused,
      link: SavedLink(
        address: Uri.parse('https://cdn.site.test/main.m3u8'),
        site: 'site.test',
        isStream: true,
        rules: const SiteRules(mirrors: ['parts'], cookies: {'hd'}),
      ).toLink(),
    );
    await bench.open().manager.resume(_own);
    await until(() => bench.world.orders.isNotEmpty);
    final rules = (await order()).recipe.rules!;
    expect(rules.mirrors, ['parts']);
    expect(rules.cookies, {'hd'});
  });

  group('a new link in the place of one that has died', () {
    /// A stream runs, and its link dies: [found] is what is there instead.
    Future<Recipe> after(LinkFound found) async {
      await stream(DownloadPhase.running);
      bench.finder.onFind = (_, _) => found;
      await bench.open().manager.attend();
      await until(() => bench.world.toldTo('add').length == 1);
      bench.world.say('v3-a', _refused);
      await until(() => bench.world.toldTo('add').length == 2);
      return (await order()).recipe;
    }

    test('that is a stream too: the same choice, and about as '
        'large', () async {
      bench.choice = const StreamWish(atMost: 360);
      final recipe = await after(LinkFound(linkTo('new'), isStream: true));
      expect(recipe.address, contains('/new.mkv'));
      expect((recipe.isStream, recipe.size), (true, null));
      expect(recipe.wish.atMost, 720);
      final row = (await bench.rows()).single;
      expect((row.totalBytes, row.isSizeGuess), (100, true));
      final wanted = bench.finder.asked.single;
      expect((wanted.size, wanted.guess), (null, 100));
    });

    test('that is a stream too, before anything had come: the room of '
        'today', () async {
      bench.space.free = _spare + 90;
      await bench.row(
        'v3-a',
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
        bytes: 0,
        total: 100,
        link: SavedLink.of(
          linkTo('old'),
          siteOf: bench.sites.siteOf,
          isStream: true,
          choice: const StreamWish(atMost: 2160, room: 9000),
        )!.toLink(),
      );
      bench.finder.onFind = (_, _) =>
          LinkFound(linkTo('new'), bytes: 80, isStream: true);
      await bench.open().manager.retry(_own);
      await until(() => bench.world.toldTo('add').isNotEmpty);
      final wish = (await order()).recipe.wish;
      expect((wish.atMost, wish.room), (2160, 90));
      expect(bench.finder.asked.single.room, 90);
    });

    test('that the person has picked: with a part there the same picture '
        'goes on', () async {
      await stream(DownloadPhase.failed, wish: const StreamWish(atMost: 720));
      bench.choice = const StreamWish();
      expect(
        await start(bench.open(), chosen: linkTo('new')),
        DownloadStart.started,
      );
      final recipe = (await order()).recipe;
      expect(recipe.address, contains('/new.mkv'));
      expect((recipe.wish.atMost, recipe.wish.room), (720, null));
    });

    // 95 of about 100 bytes are missing.
    for (final (free, room, which) in [
      (95, 9000, 'has room: the same picture'),
      (94, 99, 'has none any more: the one that fits'),
    ]) {
      test('that the person has picked, and the rest of the picture '
          '$which', () async {
        await stream(
          DownloadPhase.failed,
          wish: const StreamWish(atMost: 2160, room: 9000),
        );
        bench
          ..choice = const StreamWish()
          ..space.free = _spare + free;
        final run = bench.open();
        await check(run, 'new');
        expect(await start(run, chosen: linkTo('new')), DownloadStart.started);
        final recipe = (await order()).recipe;
        expect(recipe.address, contains('/new.mkv'));
        expect((recipe.wish.atMost, recipe.wish.room), (2160, room));
      });
    }

    test('that the person has picked, after a film of which half is there: '
        'that half counts as room', () async {
      bench
        ..space.free = _spare + 90
        ..choice = const StreamWish();
      await bench.row(
        'v3-a',
        phase: DownloadPhase.failed,
        bytes: 50,
        total: 100,
      );
      expect(
        await start(bench.open(), chosen: linkTo('new')),
        DownloadStart.started,
      );
      expect((await order()).recipe.wish.room, 140);
    });

    test('that is a film: the old guess is not its size', () async {
      final recipe = await after(LinkFound(linkTo('new')));
      expect((recipe.isStream, recipe.size), (false, null));
      final row = (await bench.rows()).single;
      expect((row.totalBytes, row.isSizeGuess), (null, false));
    });
  });

  group('one of which nothing is there, on a drive that has got fuller: Retry '
      'goes by the room of today,', () {
    StreamResult plain(String name) => StreamResult(
      url: 'https://cdn.site.test/$name.m3u8',
      source: 'Server',
      headers: const {},
    );

    /// It was about a thousand bytes, and there is room for 90.
    Future<void> failed(StreamResult from, {bool hasPlace = true}) async {
      final link = SavedLink.of(
        from,
        siteOf: bench.sites.siteOf,
        isStream: true,
        choice: const StreamWish(atMost: 2160, room: 9000),
      )!.toLink();
      bench.space.free = _spare + 90;
      await bench.store.save(
        DownloadRecord.of(
          taskId: 'v3-a',
          item: filmOf(1),
          createdAtMs: 5000,
          phase: DownloadPhase.failed,
          problem: DownloadProblem.noSpace,
          file: hasPlace ? DownloadFile(bench.target('v3-a')) : null,
          totalBytes: 1000,
          link: link,
        ),
      );
    }

    for (final (hasPlace, where) in [
      (true, 'where it was'),
      (false, 'and in another folder'),
    ]) {
      test('and its smaller picture is taken, $where', () async {
        await failed(plain('own'), hasPlace: hasPlace);
        await bench.open().manager.retry(_own);
        await until(() => bench.world.toldTo('add').isNotEmpty);
        final recipe = (await order()).recipe;
        expect(recipe.address, contains('/own.m3u8'));
        expect((recipe.wish.atMost, recipe.wish.room), (2160, 90));
        expect((await link()).wish.room, 90);
        expect(bench.finder.asked, isEmpty);
      });
    }

    test('but not on one that has no room at all', () async {
      await failed(plain('own'));
      bench.space.free = _spare;
      bench.finder.onFind = (_, _) => const NoLinkFound();
      await bench.open().manager.retry(_own);
      await until(() => bench.finder.asked.isNotEmpty);
      await comesTo(DownloadPhase.failed);
      expect((await only()).problem, DownloadProblem.noSpace);
      expect(bench.world.toldTo('add'), isEmpty);
    });

    test('and for one whose link names its height another is looked '
        'for', () async {
      await failed(linkTo('own'));
      bench.finder.onFind = (_, _) =>
          LinkFound(plain('low'), bytes: 80, isStream: true);
      await bench.open().manager.retry(_own);
      await until(() => bench.world.toldTo('add').isNotEmpty);
      expect((await order()).recipe.address, contains('/low.m3u8'));
      expect(bench.finder.asked.single.isAsked, isTrue);
    });
  });

  group('the subtitles that its list names', () {
    WantedSubtitle track(String label, {String at = 'today', String? lang}) =>
        WantedSubtitle(
          url: 'https://cdn.site.test/$label-$at.m3u8',
          label: label,
          lang: lang,
          isList: true,
        );

    /// Those that the row still waits for.
    Future<List<String>> missing() async => [
      for (final it in (await link()).subtitles) it.label,
    ];

    setUp(() {
      bench.tracks
        ..isThere = true
        ..wanted = [track('English', lang: 'en'), track('Hindi', lang: 'hi')];
    });

    test('are saved like those of a link, and the lists are read once '
        'for all', () async {
      final run = bench.open();
      await check(run);
      await start(run);
      await until(() async => (await only()).sideFiles.length == 2);
      await until(() => bench.tracks.closed == 1);
      expect(bench.tracks.opened, [('/a.mkv', null)]);
      expect(bench.subtitles.asked.last, ['English', 'Hindi']);
      expect(bench.subtitles.readers.last, isNotNull);
      final now = await link();
      expect(now.knowsTracks, isTrue);
      expect(now.subtitles, isEmpty);
      expect(now.needsLists, isFalse);
    });

    test('those that are missing are tried again when the film is there. Until '
        'then the row keeps the link, and after that nothing', () async {
      final fetch = bench.subtitles.onFetch;
      bench.subtitles.onFetch = (wanted, beside, note) async {
        await fetch(wanted.take(1).toList(), beside, note);
        return wanted.skip(1).toList();
      };
      final run = bench.open();
      await check(run);
      await start(run);
      await until(() => bench.tracks.closed == 1);
      expect(await missing(), ['Hindi']);

      final gate = Completer<void>();
      bench.subtitles.onFetch = (wanted, _, _) async {
        await gate.future;
        return const [];
      };
      final row = await only();
      final path = bench.film('x', at: row.file!.path);
      bench.world.say(row.taskId, StateDone(path, size: 10));
      await comesTo(DownloadPhase.done);
      await until(() => bench.subtitles.asked.length == 2);
      expect((await link()).address.path, '/a.mkv');
      expect(bench.tracks.opened, hasLength(2));
      gate.complete();
      await until(() async => (await only()).link == null);
      expect(bench.tracks.closed, 2);
    });

    test('lists that could not be read are read again when the film is there, '
        'and then no more', () async {
      bench.tracks.isThere = false;
      final run = bench.open();
      await check(run);
      await start(run);
      await until(() => bench.tracks.opened.length == 1);
      expect((await link()).knowsTracks, isFalse);
      final row = await only();
      final path = bench.film('x', at: row.file!.path);
      bench.world.say(row.taskId, StateDone(path, size: 10));
      await until(() async => (await only()).link == null);
      expect((await only()).phase, DownloadPhase.done);
      expect(bench.tracks.opened, hasLength(2));
    });

    test(
      'a film has none, and one that turns out to be a stream has',
      () async {
        final run = bench.open();
        await start(run, bytes: null);
        await pumpEventQueue(times: 50);
        expect(bench.tracks.opened, isEmpty);
        final id = (await only()).taskId;
        bench.world.say(
          id,
          const StateRunning(bytes: 5, total: 100, isSizeGuess: true),
        );
        await run.manager.saveBytes();
        await until(() async => (await only()).sideFiles.length == 2);
        expect(bench.tracks.opened, hasLength(1));
      },
    );

    test('are fetched too when it turns out while those of the link still '
        'are', () async {
      final gate = Completer<void>();
      final fetch = bench.subtitles.onFetch;
      bench.subtitles.onFetch = (wanted, beside, note) async {
        await gate.future;
        return fetch(wanted, beside, note);
      };
      final run = bench.open();
      await start(
        run,
        bytes: null,
        chosen: StreamResult(
          url: 'https://site.test/a.mkv',
          source: 'a',
          subtitles: [
            SubtitleFile(
              url: 'https://site.test/fr.vtt',
              label: 'French',
              lang: 'fr',
            ),
          ],
        ),
      );
      await until(() => bench.subtitles.asked.length == 1);
      bench.world.say(
        (await only()).taskId,
        const StateRunning(bytes: 5, total: 100, isSizeGuess: true),
      );
      await run.manager.saveBytes();
      await until(() async => (await link()).isStream);
      expect(bench.tracks.opened, isEmpty);
      gate.complete();
      await until(() async => (await only()).sideFiles.length == 3);
      expect(bench.subtitles.asked, [
        ['French'],
        ['English', 'Hindi'],
      ]);
    });

    test('a new link brings its own, but for those that are there '
        'already', () async {
      await bench.row(
        'v3-a',
        phase: DownloadPhase.running,
        total: 100,
        sideFiles: [
          const DownloadSideFile(
            file: DownloadFile('/films/x.en.vtt'),
            label: 'English',
            lang: 'en',
          ),
        ],
        link:
            SavedLink.of(
                  linkTo('old'),
                  siteOf: bench.sites.siteOf,
                  isStream: true,
                )!
                .copyWith(
                  subtitles: [track('Hindi', at: 'yesterday', lang: 'hi')],
                  knowsTracks: true,
                )
                .toLink(),
      );
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), isStream: true);
      bench.subtitles.onFetch = (wanted, _, _) async => wanted;
      await bench.open().manager.attend();
      await until(() => bench.world.orders.isNotEmpty);
      bench.world.say('v3-a', _refused);
      await until(() => bench.tracks.opened.isNotEmpty);
      await until(() => bench.subtitles.asked.isNotEmpty);
      expect(bench.tracks.opened, [('/new.mkv', null)]);
      expect(bench.subtitles.asked, [
        ['Hindi'],
      ]);
      expect((await link()).subtitles.single.url, contains('today'));
    });
  });

  group('a list that an extension has written itself', () {
    final proxy = LocalProxyService.instance;
    setUp(proxy.startServer);
    tearDown(proxy.shutdown);
    StreamResult madeUp() =>
        StreamResult(url: proxy.serveM3u8(_list), source: 'Server');

    test('is handed over once, and the link is that of its first '
        'address', () async {
      final run = bench.open();
      expect(
        await start(run, chosen: madeUp(), bytes: null),
        DownloadStart.started,
      );
      final first = await order();
      expect(first.list, _list);
      expect(first.recipe.isStream, isTrue);
      expect(first.recipe.address, contains('cdn.site.test/1.ts'));
      expect((await link()).address.path, '/1.ts');

      await run.manager.pause(_own);
      await run.manager.resume(_own);
      await until(() => bench.world.toldTo('add').length == 2);
      expect((await order()).list, isNull, reason: 'the engine keeps it');
      expect(bench.tracks.opened, [('/1.ts', _list)]);
      expect((await order()).recipe.address, first.recipe.address);
    });

    test('goes along with the next order when the first was not '
        'taken', () async {
      await stream(DownloadPhase.running);
      bench.finder.onFind = (_, _) => LinkFound(madeUp(), isStream: true);
      final run = bench.open();
      await run.manager.attend();
      await until(() => bench.world.toldTo('add').length == 1);
      bench.world
        ..refusesAll = true
        ..say('v3-a', _refused);
      await comesTo(DownloadPhase.failed);
      expect((await link()).address.path, '/1.ts');

      bench.finder.onFind = (_, _) => const NoLinkFound();
      bench.world.refusesAll = false;
      await run.manager.retry(_own);
      await until(() => bench.world.toldTo('add').length == 3);
      expect((await order()).list, _list);
    });

    test('that was not taken goes with its link: the one before never gets '
        'it', () async {
      await stream(DownloadPhase.failed);
      final run = bench.open();
      bench.world.refusesAll = true;
      expect(
        await start(run, chosen: madeUp(), bytes: null),
        DownloadStart.failed,
      );
      expect((await link()).address.path, '/old.mkv');
      bench.world.refusesAll = false;
      await run.manager.retry(_own);
      await until(() => bench.world.orders.isNotEmpty);
      expect((await order()).recipe.address, contains('/old.mkv'));
      expect((await order()).list, isNull);
    });

    test('that our proxy has no more: nothing is started', () async {
      final there = madeUp();
      final gone = there.copyWith(
        url: '${Uri.parse(there.url).replace(path: '/1_1.m3u8')}',
      );
      expect(
        await start(bench.open(), chosen: gone, bytes: null),
        DownloadStart.failed,
      );
      expect(await bench.rows(), isEmpty);
      expect(bench.world.told.where((it) => it.startsWith('add')), isEmpty);
    });

    test('after a kill right before the order the engine is asked for a list '
        'that it never got, and another link is looked for', () async {
      final kill = KillSwitch();
      final run = bench.open(kill: kill);
      bench.world.meanwhile = (order, _) async => kill.isDead = true;
      bench.world.refusesAll = true;
      final going = start(run, chosen: madeUp(), bytes: null);
      await until(() => kill.isDead);
      going.ignore();
      bench.world
        ..meanwhile = null
        ..refusesAll = false;
      bench.finder.onFind = (_, _) => LinkFound(linkTo('new'), isStream: true);

      await bench.open().manager.attend();
      await until(() => bench.world.orders.isNotEmpty);
      final id = (await only()).taskId;
      expect(bench.world.orders[id]!.list, isNull);
      bench.world.say(id, const StateStopped(StopReason.refused));
      await until(
        () => bench.world.orders[id]!.recipe.address.contains('/new.mkv'),
      );
    });
  });
}
