// Plan 4E (Task 4E-7; 4E-R7, steps 3 to 5): one link on its way to being saved.
// It is checked, a person says yes, it starts; and nothing goes on once the
// dialog over it has gone. A torrent goes through debrid before that, and not
// before the yes (Task 4E-14; 4E-R15). Every address is synthetic.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/sources/source_debrid.dart' show DebridToSave;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/download_flow.dart';

import '../../support/fake_title_downloads.dart';

const _link = StreamResult(
  url: 'https://cdn.test/secret-path/1.mkv',
  source: 'One',
);
const _torrent = StreamResult(
  url: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
  source: 'One',
);
const _direct = StreamResult(
  url: 'https://debrid.test/dl/1.mkv',
  source: 'One',
  madeFrom: (
    magnet: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
    filename: null,
  ),
);

/// Debrid, which waits for the test's [answer].
final class _Debrid {
  final answers = <Completer<DebridToSave>>[];
  late CallScope scope;
  late void Function(DebridProgress progress) onStep;

  Future<DebridToSave> ask({
    required CallScope scope,
    required void Function(DebridProgress progress) onStep,
  }) {
    this
      ..scope = scope
      ..onStep = onStep;
    return (answers..add(Completer())).last.future;
  }

  Future<void> answer(StreamResult? link, [DebridWhy? why]) {
    answers.last.complete((link: link, why: why));
    return pumpEventQueue();
  }
}

final _film = MultimediaItem(
  title: 'Glass Harbor',
  url: 'https://site.test/dune',
  posterUrl: '',
);

/// Downloads whose check waits for [answer], and whose start waits for
/// [started] when a test sets it.
final class _Slow implements TitleDownloads {
  final given = FakeTitleDownloads();
  final checks = <Completer<DownloadCheck>>[];
  final scopes = <CallScope>[];
  final cancelled = <DownloadId>[];
  Completer<DownloadStart>? started;
  void Function(DownloadId id)? onCancel;

  void answer([DownloadCheck check = const DownloadCheck(bytes: 1420000000)]) =>
      checks.last.complete(check);

  @override
  Future<DownloadCheck> check(StreamResult link, {required CallScope scope}) {
    scopes.add(scope);
    return (checks..add(Completer())).last.future;
  }

  @override
  Future<DownloadStart> start(DownloadRequest request) {
    final answer = given.start(request);
    return started?.future ?? answer;
  }

  @override
  Future<void> cancel(DownloadId id) async {
    cancelled.add(id);
    onCancel?.call(id);
  }

  @override
  Future<SavedTitle?> savedTitle(TitleTarget target) =>
      given.savedTitle(target);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Slow downloads;
  late List<DownloadStep> steps;
  var isInSight = true;

  DownloadFlow begin({Future<void>? after}) {
    final flow = DownloadFlow(
      downloads: downloads,
      item: _film,
      episode: null,
      link: _link,
      isInSight: () => isInSight,
      after: after,
    );
    flow.addListener(() => steps.add(flow.step));
    return flow;
  }

  setUp(() {
    downloads = _Slow();
    steps = [];
    isInSight = true;
  });

  test('it asks at once, and starts nothing by itself', () async {
    final flow = begin();
    addTearDown(flow.dispose);
    expect(flow.step, isA<DownloadChecking>());
    downloads.answer();
    await pumpEventQueue();
    expect((flow.step as DownloadReady).check.bytes, 1420000000);
    expect(downloads.given.requests, isEmpty);
  });

  test(
    'a yes after the check starts it, once however often it is said',
    () async {
      final flow = begin();
      addTearDown(flow.dispose);
      downloads
        ..answer()
        ..started = Completer();
      await pumpEventQueue();
      flow
        ..download()
        ..download();
      await pumpEventQueue();
      expect(flow.step, isA<DownloadStarting>());
      flow.download();
      final request = downloads.given.requests.single;
      expect(request.item, same(_film));
      expect(request.link, same(_link));
      expect(request.bytes, 1420000000);
      downloads.started!.complete(DownloadStart.started);
      await pumpEventQueue();
      expect((flow.step as DownloadBegun).isNew, isTrue);
    },
  );

  test('a yes before the check waits for it, and starts then', () async {
    final flow = begin();
    addTearDown(flow.dispose);
    flow
      ..download()
      ..download();
    expect((flow.step as DownloadChecking).isWanted, isTrue);
    expect(steps, hasLength(1), reason: 'the second one changes nothing');
    expect(downloads.given.requests, isEmpty);
    downloads.answer();
    await pumpEventQueue();
    expect(downloads.given.requests, hasLength(1));
    expect(flow.step, isA<DownloadBegun>());
  });

  test('a yes before a check that fails starts nothing', () async {
    final flow = begin();
    addTearDown(flow.dispose);
    flow.download();
    downloads.answer(const DownloadCheck(problem: DownloadProblem.linkExpired));
    await pumpEventQueue();
    expect((flow.step as DownloadStopped).problem, DownloadProblem.linkExpired);
    expect(downloads.given.requests, isEmpty);
    // Nor does a late press on what the button was.
    flow.download();
    await pumpEventQueue();
    expect(downloads.given.requests, isEmpty);
  });

  test('a busy site is no refusal: it can be saved, and a yes from before '
      'starts it', () async {
    const busy = DownloadCheck(problem: DownloadProblem.siteBusy);
    final asked = begin();
    addTearDown(asked.dispose);
    downloads.answer(busy);
    await pumpEventQueue();
    expect((asked.step as DownloadReady).check, busy);
    expect(downloads.given.requests, isEmpty);

    final wanted = begin();
    addTearDown(wanted.dispose);
    wanted.download();
    downloads.answer(busy);
    await pumpEventQueue();
    expect(wanted.step, isA<DownloadBegun>());
    expect(downloads.given.requests.single.bytes, isNull);
  });

  test('a yes whose check passes while nobody sees the app is asked for once '
      'more', () async {
    final flow = begin();
    addTearDown(flow.dispose);
    flow.download();
    isInSight = false;
    downloads.answer();
    await pumpEventQueue();
    expect(flow.step, isA<DownloadReady>());
    expect(downloads.given.requests, isEmpty);
    isInSight = true;
    flow.download();
    await pumpEventQueue();
    expect(downloads.given.requests, hasLength(1));
  });

  test(
    'once more asks once more, and the yes from before is not kept',
    () async {
      final flow = begin();
      addTearDown(flow.dispose);
      flow.download();
      downloads.answer(const DownloadCheck(problem: DownloadProblem.noNetwork));
      await pumpEventQueue();
      flow
        ..again()
        ..again();
      expect(downloads.checks, hasLength(2));
      expect((flow.step as DownloadChecking).isWanted, isFalse);
      downloads.answer();
      await pumpEventQueue();
      expect(flow.step, isA<DownloadReady>());
      expect(downloads.given.requests, isEmpty);
    },
  );

  for (final (refusal, problem) in [
    (DownloadStart.noPermission, DownloadProblem.noPermission),
    (DownloadStart.noSpace, DownloadProblem.noSpace),
    (DownloadStart.failed, DownloadProblem.other),
  ]) {
    test('a start that ends ${refusal.name} says so', () async {
      final flow = begin();
      addTearDown(flow.dispose);
      downloads
        ..given.refusal = refusal
        ..answer();
      await pumpEventQueue();
      flow.download();
      await pumpEventQueue();
      expect((flow.step as DownloadStopped).problem, problem);
    });
  }

  test('one that was begun elsewhere meanwhile is there already', () async {
    final flow = begin();
    addTearDown(flow.dispose);
    downloads.given.put(
      DownloadId.of(_film),
      const DownloadState(phase: DownloadPhase.running),
    );
    downloads.answer();
    await pumpEventQueue();
    flow.download();
    await pumpEventQueue();
    expect((flow.step as DownloadBegun).isNew, isFalse);
  });

  test('one whose place another link takes as it starts is taken back before '
      'that one starts', () async {
    final first = begin()..download();
    downloads
      ..started = Completer()
      ..answer();
    await pumpEventQueue();
    expect(first.step, isA<DownloadStarting>());
    final gone = first.gone;
    first.dispose();
    final second = begin(after: gone)..download();
    downloads.answer();
    await pumpEventQueue();
    expect(second.step, isA<DownloadStarting>());
    expect(downloads.given.requests, hasLength(1));
    final late = downloads.started!;
    downloads.started = null;
    downloads.onCancel = (id) => downloads.given.put(id, null);
    late.complete(DownloadStart.started);
    await pumpEventQueue();
    expect(downloads.cancelled, [DownloadId.of(_film)]);
    expect(downloads.given.requests, hasLength(2));
    expect(second.step, const DownloadBegun(isNew: true));
    second.dispose();
  });

  test('the link before holds it up for ten seconds at most, when nobody ever '
      'answers for that one', () {
    fakeAsync((async) {
      downloads = _Slow();
      final flow = begin(after: Completer<void>().future)..download();
      downloads.answer();
      async.elapse(const Duration(milliseconds: 9900));
      expect(flow.step, isA<DownloadStarting>());
      expect(downloads.given.requests, isEmpty);
      async.elapse(const Duration(milliseconds: 200));
      expect(flow.step, const DownloadBegun(isNew: true));
      flow.dispose();
    });
  });

  test('a yes after it has ended starts nothing', () async {
    final flow = begin();
    downloads.answer();
    await pumpEventQueue();
    flow
      ..end()
      ..download();
    await pumpEventQueue();
    expect(downloads.given.requests, isEmpty);
    flow.dispose();
  });

  test('one that is ended while it waits for that starts nothing', () async {
    final before = Completer<void>();
    final flow = begin(after: before.future)..download();
    downloads.answer();
    await pumpEventQueue();
    final gone = flow.gone;
    flow.dispose();
    before.complete();
    await gone;
    expect(downloads.given.requests, isEmpty);
    expect(downloads.cancelled, isEmpty);
  });

  test('a check that throws is a problem, and no address is logged', () async {
    final before = talker.history.length;
    final flow = begin();
    addTearDown(flow.dispose);
    downloads.checks.last.completeError(StateError(_link.url));
    await pumpEventQueue();
    expect((flow.step as DownloadStopped).problem, DownloadProblem.other);
    final logged = talker.history.skip(before).toList();
    expect(logged, isNotEmpty);
    for (final entry in logged) {
      expect(entry.generateTextMessage(), isNot(contains('cdn.test')));
    }
  });

  group('a torrent', () {
    late _Debrid debrid;
    setUp(() => debrid = _Debrid());

    DownloadFlow beginTorrent({bool canWait = true}) {
      final flow = DownloadFlow(
        downloads: downloads,
        item: _film,
        episode: null,
        link: _torrent,
        isInSight: () => isInSight,
        byDebrid: debrid.ask,
        canWait: canWait,
      );
      flow.addListener(() => steps.add(flow.step));
      return flow;
    }

    test('goes to nobody before the yes; then to debrid, whose link is checked '
        'and saved', () async {
      final flow = beginTorrent();
      addTearDown(flow.dispose);
      await pumpEventQueue();
      expect(flow.step, isA<DownloadByDebrid>());
      expect(debrid.answers, isEmpty);
      expect(downloads.checks, isEmpty);

      flow
        ..download()
        ..download();
      expect(debrid.answers, hasLength(1));
      expect((flow.step as DownloadFetching).progress, isNull);
      debrid.onStep((
        step: DebridStep.fetching,
        service: DebridProvider.realDebrid,
        percent: 12,
      ));
      expect((flow.step as DownloadFetching).progress?.percent, 12);
      expect(downloads.checks, isEmpty);

      await debrid.answer(_direct);
      expect((flow.step as DownloadChecking).isWanted, isTrue);
      expect(downloads.checks, hasLength(1));
      expect(downloads.given.requests, isEmpty);
      downloads.answer();
      await pumpEventQueue();
      expect(flow.step, isA<DownloadBegun>());
      expect(downloads.given.requests.single.link, same(_direct));
      expect(flow.link, same(_direct));
    });

    for (final (why, problem, isComing) in [
      (null, DownloadProblem.unsupported, false),
      (DebridWhy.off, DownloadProblem.debridSignIn, false),
      (DebridWhy.signIn, DownloadProblem.debridSignIn, false),
      (DebridWhy.account, DownloadProblem.debridAccount, false),
      (DebridWhy.fetching, DownloadProblem.debridFetches, true),
      (DebridWhy.busy, DownloadProblem.debridFetches, false),
    ]) {
      test(
        'that debrid has nothing for, ${why?.name ?? 'since it is no good'}, '
        'says so and starts nothing',
        () async {
          // One that debrid fetches says so where the download can't wait.
          final flow = beginTorrent(canWait: false)..download();
          addTearDown(flow.dispose);
          await debrid.answer(null, why);
          final step = flow.step as DownloadStopped;
          expect((step.problem, step.isComing), (problem, isComing));
          // Only a torrent that is no good itself is marked.
          expect(
            speaksAgainstSource(step.problem, isByDebrid: true),
            why == null,
          );
          expect(downloads.checks, isEmpty);
          expect(downloads.given.requests, isEmpty);
        },
      );
    }

    // What the real check says of every torrent, beside where things go.
    const ofTorrent = DownloadCheck(
      problem: DownloadProblem.unsupported,
      folder: '/media/Films',
    );

    test(
      'that debrid still fetches is handed over as it is, whatever the check '
      'says of a torrent, and the download waits for it',
      () async {
        final flow = beginTorrent()..download();
        addTearDown(flow.dispose);
        await debrid.answer(null, DebridWhy.fetching);
        expect(downloads.given.requests, isEmpty);
        downloads.answer(ofTorrent);
        await pumpEventQueue();
        expect(flow.step, isA<DownloadBegun>());
        final starting = steps.whereType<DownloadStarting>().single.check;
        expect(
          (starting.problem, starting.folder),
          (DownloadProblem.debridFetches, '/media/Films'),
        );
        final request = downloads.given.requests.single;
        expect(request.link, same(_torrent));
        expect(request.bytes, isNull);
        expect(flow.link, same(_torrent));
      },
    );

    test('that debrid still fetches starts nothing while the app is out of '
        'sight, nor once it has been ended', () async {
      isInSight = false;
      final flow = beginTorrent()..download();
      addTearDown(flow.dispose);
      await debrid.answer(null, DebridWhy.fetching);
      downloads.answer(ofTorrent);
      await pumpEventQueue();
      expect(flow.step, isA<DownloadReady>());
      expect(downloads.given.requests, isEmpty);
      isInSight = true;
      flow.download();
      await pumpEventQueue();
      expect(downloads.given.requests.single.link, same(_torrent));

      final ended = beginTorrent()
        ..download()
        ..end();
      addTearDown(ended.dispose);
      await debrid.answer(null, DebridWhy.fetching);
      await pumpEventQueue();
      expect(downloads.checks, hasLength(1));
      expect(downloads.given.requests, hasLength(1));
    });

    test('that debrid still fetches begins only once the person has read that '
        'their folder is gone, and a folder of their own that lets nothing in '
        'is called that', () async {
      final flow = beginTorrent()..download();
      addTearDown(flow.dispose);
      await debrid.answer(null, DebridWhy.fetching);
      downloads.answer(
        const DownloadCheck(
          problem: DownloadProblem.unsupported,
          hasLostFolder: true,
        ),
      );
      await pumpEventQueue();
      expect((flow.step as DownloadReady).check.hasLostFolder, isTrue);
      expect(downloads.given.requests, isEmpty);
      flow.download();
      await pumpEventQueue();
      expect(downloads.given.requests, hasLength(1));

      downloads.given.refusal = DownloadStart.noPermission;
      final own = beginTorrent()..download();
      addTearDown(own.dispose);
      await debrid.answer(null, DebridWhy.fetching);
      downloads.answer(ofTorrent);
      await pumpEventQueue();
      final stopped = own.step as DownloadStopped;
      expect(
        (stopped.problem, stopped.isChosenFolder),
        (DownloadProblem.noPermission, true),
      );
    });

    test('that debrid still fetches does not begin while a broken check leaves '
        'open where it goes, and does once a second one says so', () async {
      final flow = beginTorrent()..download();
      addTearDown(flow.dispose);
      await debrid.answer(null, DebridWhy.fetching);
      downloads.answer(const DownloadCheck(problem: DownloadProblem.other));
      await pumpEventQueue();
      expect((flow.step as DownloadStopped).problem, DownloadProblem.other);
      expect(downloads.given.requests, isEmpty);
      flow.again();
      downloads.answer(ofTorrent);
      await pumpEventQueue();
      expect((flow.step as DownloadReady).check.folder, '/media/Films');
      flow.download();
      await pumpEventQueue();
      expect(downloads.given.requests.single.link, same(_torrent));
    });

    test(
      'that ends while debrid is asked ends that, and nothing starts',
      () async {
        final flow = beginTorrent()..download();
        expect(debrid.scope.isCancelled, isFalse);
        flow.dispose();
        expect(debrid.scope.isCancelled, isTrue);
        final said = steps.length;
        await debrid.answer(_direct);
        expect(downloads.checks, isEmpty);
        expect(steps, hasLength(said));
      },
    );

    test(
      'for which debrid throws is a problem, and no address is logged',
      () async {
        final before = talker.history.length;
        final flow = beginTorrent()..download();
        addTearDown(flow.dispose);
        debrid.answers.last.completeError(StateError(_torrent.url));
        await pumpEventQueue();
        expect(flow.step, isA<DownloadStopped>());
        final logged = talker.history.skip(before).toList();
        expect(logged, isNotEmpty);
        for (final entry in logged) {
          expect(entry.generateTextMessage(), isNot(contains('btih')));
        }
      },
    );
  });

  test('one that was stopped before it began asks nobody', () async {
    final flow = DownloadFlow.stopped(
      DownloadStopped.byDebrid(DebridWhy.account),
      downloads: downloads,
      item: _film,
      episode: null,
      link: _torrent,
    )..download();
    addTearDown(flow.dispose);
    await pumpEventQueue();
    expect(
      (flow.step as DownloadStopped).problem,
      DownloadProblem.debridAccount,
    );
    expect(downloads.checks, isEmpty);
  });

  group('once its dialog has gone', () {
    test('the check ends, and a yes from before starts nothing', () async {
      final flow = begin()..download();
      expect(downloads.scopes.single.isCancelled, isFalse);
      flow.dispose();
      expect(downloads.scopes.single.isCancelled, isTrue);
      final said = steps.length;
      downloads.answer();
      await pumpEventQueue();
      expect(downloads.given.requests, isEmpty);
      expect(steps, hasLength(said));
    });

    for (final (answer, isTakenBack) in [
      (DownloadStart.started, true),
      // Not this dialog's to end.
      (DownloadStart.alreadyThere, false),
      (DownloadStart.noPermission, false),
    ]) {
      test('a start that then ends ${answer.name} is '
          '${isTakenBack ? '' : 'not '}taken back', () async {
        final flow = begin();
        downloads
          ..answer()
          ..started = Completer();
        await pumpEventQueue();
        flow
          ..download()
          ..dispose();
        downloads.started!.complete(answer);
        await pumpEventQueue();
        expect(downloads.cancelled, [if (isTakenBack) DownloadId.of(_film)]);
      });
    }
  });
}
