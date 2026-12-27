// Plan 4A (Task 4A-1b; contract 2): the stand-in for the downloads keeps the
// contract's rules, so a page tested over it finds the same with the real one.
//
// Every address is synthetic, and no timer runs.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart';

import 'fake_title_downloads.dart';

MultimediaItem _series(int id) => MultimediaItem(
  title: 'Series $id',
  url: 'https://site.test/$id',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: [_episode(1), _episode(2)],
);

Episode _episode(int number) => Episode(
  name: 'Episode $number',
  url: 'https://site.test/watch/$number',
  season: 1,
  episode: number,
);

const _link = StreamResult(url: 'https://cdn.test/1.mp4', source: '1080p');
const _newLink = StreamResult(url: 'https://cdn.test/2.mp4', source: '1080p');

const _paused = DownloadState(phase: DownloadPhase.paused, progress: 0.5);
const _waiting = DownloadState(
  phase: DownloadPhase.waiting,
  progress: 0.5,
  problem: DownloadProblem.noNetwork,
);
const _failed = DownloadState(
  phase: DownloadPhase.failed,
  problem: DownloadProblem.linkExpired,
);
const _done = DownloadState(phase: DownloadPhase.done);

DownloadState _running(double progress) =>
    DownloadState(phase: DownloadPhase.running, progress: progress);

void main() {
  final series = _series(1);
  final first = DownloadId.of(series, _episode(1));
  final second = DownloadId.of(series, _episode(2));
  final elsewhere = DownloadId.of(_series(2), _episode(1));

  DownloadRequest request(StreamResult link) =>
      DownloadRequest(item: series, episode: _episode(1), link: link);

  test('a title is told what there is on listen, then only of its own '
      'changes; a state that did not change stays the same object', () async {
    final downloads = FakeTitleDownloads()
      ..put(first, _running(0.1))
      ..put(second, _paused)
      ..put(elsewhere, _running(0.1));
    final told = <Map<DownloadId, DownloadState>>[];
    final listening = downloads.watchTitle(series).listen(told.add);
    addTearDown(listening.cancel);

    await pumpEventQueue();
    expect(told, [
      {first: _running(0.1), second: _paused},
    ]);

    downloads
      ..put(elsewhere, _running(0.2))
      ..put(first, _running(0.1));
    await pumpEventQueue();
    expect(told, hasLength(1), reason: 'nothing changed for this title');

    downloads.put(first, _running(0.2));
    await pumpEventQueue();
    expect(told, hasLength(2));
    expect(told.last, {first: _running(0.2), second: _paused});
    expect(told.last[second], same(told.first[second]));

    // Whoever listens later gets the answer as it is now, not from the start.
    expect(await downloads.watchTitle(series).first, told.last);
    expect(await downloads.watchTitle(_series(3)).first, isEmpty);
  });

  test('a check answers what the test says, or once it says so; a cancelled '
      'one ends at once, with nothing to download', () async {
    final downloads = FakeTitleDownloads();
    expect(
      (await downloads.check(_link, scope: CallScope())).canDownload,
      isTrue,
    );

    final answer = Completer<DownloadCheck>();
    downloads.onCheck = (_) => answer.future;
    DownloadCheck? got;
    unawaited(
      downloads.check(_link, scope: CallScope()).then((check) => got = check),
    );
    await pumpEventQueue();
    expect(got, isNull, reason: 'the site has not answered');
    answer.complete(const DownloadCheck(bytes: 7));
    await pumpEventQueue();
    expect(got?.bytes, 7);

    downloads.onCheck = (_) => Completer<DownloadCheck>().future;
    final scope = CallScope();
    final waiting = downloads.check(_link, scope: scope);
    scope.cancel();
    expect((await waiting).canDownload, isFalse);
    expect((await downloads.check(_link, scope: scope)).canDownload, isFalse);
    expect(downloads.checked, hasLength(4));
  });

  test('one id never runs twice: a new one is queued, a paused one goes on, a '
      'failed one starts again, and any other stays as it is', () async {
    final downloads = FakeTitleDownloads();
    expect(await downloads.start(request(_link)), DownloadStart.started);
    expect(downloads.stateOf(first)?.phase, DownloadPhase.queued);
    for (final state in [_running(0.4), _waiting, _done]) {
      downloads.put(first, state);
      expect(await downloads.start(request(_link)), DownloadStart.alreadyThere);
      expect(downloads.stateOf(first), state);
    }
    downloads.put(first, _paused);
    expect(await downloads.start(request(_link)), DownloadStart.started);
    expect(downloads.stateOf(first), _running(0.5));
    downloads.put(first, _failed);
    expect(await downloads.start(request(_newLink)), DownloadStart.started);
    expect(downloads.stateOf(first)?.phase, DownloadPhase.queued);
    expect(downloads.requests.last.link, _newLink);
  });

  test('a refusal is answered as the test says, and queues nothing', () async {
    final downloads = FakeTitleDownloads()..refusal = DownloadStart.noSpace;
    expect(await downloads.start(request(_link)), DownloadStart.noSpace);
    expect(downloads.stateOf(first), isNull);
  });

  test('pause, resume, retry and cancel do what they say, and nothing when '
      'they come too late', () async {
    final downloads = FakeTitleDownloads()..put(first, _running(0.5));
    await downloads.pause(first);
    expect(downloads.stateOf(first), _paused);
    await downloads.resume(first);
    expect(downloads.stateOf(first), _running(0.5));
    // One that waits goes on by itself, but can be paused.
    downloads.put(first, _waiting);
    await downloads.resume(first);
    await downloads.retry(first);
    expect(downloads.stateOf(first), _waiting);
    await downloads.pause(first);
    expect(downloads.stateOf(first), _paused);
    downloads.put(first, _failed);
    await downloads.retry(first);
    expect(downloads.stateOf(first)?.phase, DownloadPhase.queued);
    for (final state in [_running(0.5), _waiting, _paused, _failed]) {
      downloads.put(first, state);
      await downloads.cancel(first);
      expect(downloads.stateOf(first), isNull, reason: '$state');
    }

    downloads.put(first, _done);
    await downloads.pause(first);
    await downloads.resume(first);
    await downloads.retry(first);
    await downloads.cancel(first);
    expect(downloads.stateOf(first), _done);
    await downloads.pause(second);
    expect(downloads.stateOf(second), isNull);
  });

  test('a pause and a resume keep what has arrived', () async {
    final downloads = FakeTitleDownloads()
      ..put(
        first,
        const DownloadState(
          phase: DownloadPhase.running,
          progress: 0.5,
          receivedBytes: 5,
          totalBytes: 10,
          bytesPerSecond: 1,
          left: Duration(seconds: 5),
        ),
      );
    for (final (move, phase) in [
      (downloads.pause, DownloadPhase.paused),
      (downloads.resume, DownloadPhase.running),
    ]) {
      await move(first);
      expect(
        downloads.stateOf(first),
        DownloadState(
          phase: phase,
          progress: 0.5,
          receivedBytes: 5,
          totalBytes: 10,
        ),
      );
    }
  });

  test('a saved copy plays until it is deleted, or its folder is out of reach, '
      'when the download is still listed; one whose file was removed outside '
      'the app is not, and is saved again', () async {
    const copy = DownloadedCopy(path: '/downloads/1.mp4');
    final downloads = FakeTitleDownloads()..save(first, copy);
    expect(downloads.stateOf(first), _done);
    expect(await downloads.copyOf(series, _episode(1)), same(copy));
    expect(await downloads.copyOf(series, _episode(2)), isNull);
    expect(await downloads.delete(first), isTrue);
    expect(await downloads.copyOf(series, _episode(1)), isNull);
    expect(downloads.stateOf(first), isNull);

    // The card is out: nothing about its state has changed.
    downloads
      ..save(first, copy)
      ..put(first, _done)
      ..put(second, _running(0.5));
    expect(await downloads.copyOf(series, _episode(1)), isNull);
    expect(downloads.stateOf(first), _done);
    expect(await downloads.start(request(_link)), DownloadStart.alreadyThere);

    downloads
      ..save(first, copy)
      ..put(first, null);
    expect(await downloads.watchTitle(series).first, {second: _running(0.5)});
    expect(await downloads.start(request(_link)), DownloadStart.started);

    expect(await downloads.delete(second), isFalse, reason: 'not finished');
    expect(downloads.stateOf(second), _running(0.5));
  });

  test('it takes the place of the app\'s downloads', () {
    final downloads = FakeTitleDownloads();
    final container = ProviderContainer(
      overrides: [titleDownloadsProvider.overrideWithValue(downloads)],
    );
    addTearDown(container.dispose);
    expect(container.read(titleDownloadsProvider), same(downloads));
  });
}
