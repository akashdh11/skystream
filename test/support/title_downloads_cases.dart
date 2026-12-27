// Plan 5B (Task 5B-8; contract 2): what every `TitleDownloads` does, as the cases
// that `titles` wrote for its stand-in (`fake_title_downloads_test.dart`), over a
// small driver, so that the real downloads are held to the same.
import 'dart:async';
import 'dart:io' show File;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart';

/// Plays the outside of some [TitleDownloads]: the site, the disk, the person's
/// earlier downloads.
abstract interface class DownloadsDriver {
  TitleDownloads get downloads;

  /// Sets how the download of [item]'s [episode] is doing. A finished one is on a
  /// card that is out, so there is no copy to play.
  Future<void> put(MultimediaItem item, Episode episode, DownloadState state);

  /// Finishes it, with a film to play. With [isStuck] the system won't delete it.
  /// Gives its path, or null when the driver has no disk.
  Future<String?> save(
    MultimediaItem item,
    Episode episode, {
    bool isStuck = false,
  });

  /// Takes the film of a finished one away, outside the app.
  Future<void> loseFile(MultimediaItem item, Episode episode);

  /// Lets [TitleDownloads.start] find no room.
  void fill();

  /// What the site answers a check.
  set onCheck(Future<DownloadCheck> Function() answer);

  /// The address of the last link that is being fetched.
  String? get lastAddress;
}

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

const _link = StreamResult(url: 'https://cdn.site.test/1.mp4', source: '1080p');
const _newLink = StreamResult(
  url: 'https://cdn.site.test/2.mp4',
  source: '1080p',
);

/// [tenths] of ten bytes: the real downloads know a share by its bytes.
DownloadState _at(
  DownloadPhase phase,
  int tenths, [
  DownloadProblem? problem,
]) => DownloadState(
  phase: phase,
  progress: tenths / 10,
  receivedBytes: tenths,
  totalBytes: 10,
  problem: problem,
);

final _paused = _at(DownloadPhase.paused, 5);
final _waiting = _at(DownloadPhase.waiting, 5, DownloadProblem.noNetwork);
final _failed = _at(DownloadPhase.failed, 5, DownloadProblem.linkExpired);
final _done = _at(DownloadPhase.done, 10);
DownloadState _running(int tenths) => _at(DownloadPhase.running, tenths);

/// Registers the cases for what [make] gives, a new one for each.
void titleDownloadsCases(DownloadsDriver Function() make) {
  final series = _series(1);
  final one = _episode(1);
  final two = _episode(2);
  final first = DownloadId.of(series, one);
  final second = DownloadId.of(series, two);

  DownloadRequest request(StreamResult link) =>
      DownloadRequest(item: series, episode: one, link: link, bytes: 10);

  /// What a page of [series] sees, from now on.
  List<Map<DownloadId, DownloadState>> watch(DownloadsDriver driver) {
    final told = <Map<DownloadId, DownloadState>>[];
    final listening = driver.downloads.watchTitle(series).listen(told.add);
    addTearDown(listening.cancel);
    return told;
  }

  /// Waits until the page sees [what].
  Future<void> sees(
    List<Map<DownloadId, DownloadState>> told,
    Object? what,
  ) async {
    final over = DateTime.now().add(const Duration(seconds: 20));
    while (told.isEmpty || !wrapMatcher(what).matches(told.last, {})) {
      if (DateTime.now().isAfter(over)) {
        expect(told.isEmpty ? null : told.last, what);
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// A page's [first] in [phase], whatever has arrived.
  Matcher firstIs(DownloadPhase phase) => containsPair(
    first,
    isA<DownloadState>().having((state) => state.phase, 'phase', phase),
  );

  test('a title is told what there is on listen, then only of its own '
      'changes; a state that did not change stays the same object', () async {
    final driver = make();
    await driver.put(series, one, _running(1));
    await driver.put(series, two, _paused);
    await driver.put(_series(2), one, _running(1));
    final told = watch(driver);
    await sees(told, {first: _running(1), second: _paused});
    expect(told, hasLength(1));

    await driver.put(_series(2), one, _running(2));
    await driver.put(series, one, _running(1));
    await driver.put(series, one, _running(2));
    await sees(told, {first: _running(2), second: _paused});
    expect(told, hasLength(2), reason: 'nothing else changed for this title');
    expect(told.last[second], same(told.first[second]));

    // Whoever listens later gets the answer as it is now, not from the start.
    expect(await driver.downloads.watchTitle(series).first, told.last);
    expect(await driver.downloads.watchTitle(_series(3)).first, isEmpty);
  });

  test('a check answers what the site says, once it says so; a cancelled one '
      'ends at once, with nothing to download', () async {
    final driver = make();
    final answer = Completer<DownloadCheck>();
    driver.onCheck = () => answer.future;
    DownloadCheck? got;
    unawaited(
      driver.downloads
          .check(_link, scope: CallScope())
          .then((check) => got = check),
    );
    await pumpEventQueue();
    expect(got, isNull, reason: 'the site has not answered');
    answer.complete(const DownloadCheck(bytes: 7));
    await until0(() => got != null);
    expect(got!.canDownload, isTrue);
    expect(got!.bytes, 7);

    driver.onCheck = () => Completer<DownloadCheck>().future;
    final scope = CallScope();
    final waiting = driver.downloads.check(_link, scope: scope);
    scope.cancel();
    expect((await waiting).canDownload, isFalse);
    expect(
      (await driver.downloads.check(_link, scope: scope)).canDownload,
      isFalse,
    );
  });

  test('one id never runs twice: a new one is queued, a paused one goes on, a '
      'failed one starts again, and any other stays as it is', () async {
    final driver = make();
    final DownloadsDriver(:downloads) = driver;
    final told = watch(driver);
    expect(await downloads.start(request(_link)), DownloadStart.started);
    await sees(told, firstIs(DownloadPhase.queued));
    for (final state in [_running(4), _waiting, _done]) {
      await driver.put(series, one, state);
      await sees(told, {first: state});
      expect(await downloads.start(request(_link)), DownloadStart.alreadyThere);
      expect(await downloads.watchTitle(series).first, {first: state});
    }
    await driver.put(series, one, _paused);
    expect(await downloads.start(request(_link)), DownloadStart.started);
    await sees(told, {first: _running(5)});
    await driver.put(series, one, _failed);
    await sees(told, {first: _failed});
    expect(await downloads.start(request(_newLink)), DownloadStart.started);
    await sees(told, firstIs(DownloadPhase.queued));
    expect(driver.lastAddress, _newLink.url);
  });

  test('a refusal queues nothing', () async {
    final driver = make()..fill();
    expect(await driver.downloads.start(request(_link)), DownloadStart.noSpace);
    expect(await driver.downloads.watchTitle(series).first, isEmpty);
  });

  test('pause, resume, retry and cancel do what they say, and nothing when '
      'they come too late', () async {
    final driver = make();
    final DownloadsDriver(:downloads) = driver;
    final told = watch(driver);
    await driver.put(series, one, _running(5));
    await sees(told, {first: _running(5)});
    // What has arrived is kept, by both.
    await downloads.pause(first);
    await sees(told, {first: _paused});
    await downloads.resume(first);
    await sees(told, {first: _running(5)});
    // One that waits goes on by itself, but can be paused.
    await driver.put(series, one, _waiting);
    await sees(told, {first: _waiting});
    await downloads.resume(first);
    await downloads.retry(first);
    expect(await downloads.watchTitle(series).first, {first: _waiting});
    await downloads.pause(first);
    await sees(told, {first: _paused});
    await driver.put(series, one, _failed);
    await sees(told, {first: _failed});
    await downloads.retry(first);
    await sees(told, firstIs(DownloadPhase.queued));
    for (final state in [_running(5), _waiting, _paused, _failed]) {
      await driver.put(series, one, state);
      await sees(told, {first: state});
      await downloads.cancel(first);
      await sees(told, isEmpty);
    }

    await driver.put(series, one, _done);
    await sees(told, {first: _done});
    await downloads.pause(first);
    await downloads.resume(first);
    await downloads.retry(first);
    await downloads.cancel(first);
    await downloads.pause(second);
    expect(await downloads.watchTitle(series).first, {first: _done});
  });

  test('a saved copy plays until it is deleted, or its folder is out of reach, '
      'when the download is still listed; one whose file was removed outside '
      'the app is not, and is saved again', () async {
    final driver = make();
    final DownloadsDriver(:downloads) = driver;
    final told = watch(driver);
    final path = await driver.save(series, one);
    await sees(told, firstIs(DownloadPhase.done));
    final copy = await downloads.copyOf(series, one);
    expect(copy, isNotNull);
    if (path != null) expect(copy!.path, path);
    expect(await downloads.copyOf(series, two), isNull);
    expect(await downloads.delete(first), isTrue);
    expect(await downloads.copyOf(series, one), isNull);
    await sees(told, isEmpty);

    // The card is out: the download is still one.
    await driver.put(series, one, _done);
    await driver.put(series, two, _running(5));
    await sees(told, {first: _done, second: _running(5)});
    expect(await downloads.copyOf(series, one), isNull);
    expect(await downloads.start(request(_link)), DownloadStart.alreadyThere);
    expect(await downloads.delete(second), isFalse, reason: 'not finished');

    await driver.save(series, one);
    await driver.loseFile(series, one);
    final later = watch(driver);
    await sees(later, {second: _running(5)});
    expect(await downloads.start(request(_link)), DownloadStart.started);
    await sees(later, firstIs(DownloadPhase.queued));
  });

  test("a film that can't be deleted keeps its entry; without the film the "
      'entry goes, and the film stays', () async {
    final driver = make();
    final DownloadsDriver(:downloads) = driver;
    final path = await driver.save(series, one, isStuck: true);
    final told = watch(driver);
    await sees(told, firstIs(DownloadPhase.done));
    if (path != null) {
      expect(await downloads.delete(first), isFalse);
      expect(await downloads.copyOf(series, one), isNotNull);
      await sees(told, firstIs(DownloadPhase.done));
    }
    expect(await downloads.delete(first, entryOnly: true), isTrue);
    await sees(told, isEmpty);
    if (path != null) expect(File(path).existsSync(), isTrue);
  });

  test('a title is known by its finished downloads, and has the entries that '
      'its page is told are finished', () async {
    final driver = make();
    final DownloadsDriver(:downloads) = driver;
    final target = ProviderTitle(
      const ExtensionId(ExtensionSystem.skystream, 'com.example.plugin'),
      series.url,
      name: series.title,
    );
    Future<List<DownloadId>> saved() async {
      final (:item, :episodes) = (await downloads.savedTitle(target))!;
      expect(item.url, series.url);
      expect(item.title, series.title);
      expect(
        item.episodes,
        hasLength(2),
        reason: 'the ids go by the whole list',
      );
      final done = [
        for (final MapEntry(key: id, value: state)
            in (await downloads.watchTitle(item).first).entries)
          if (state.phase == DownloadPhase.done) id,
      ];
      final ids = [for (final it in episodes) DownloadId.of(item, it)];
      expect(ids, unorderedEquals(done));
      return ids;
    }

    expect(await downloads.savedTitle(target), isNull);
    await driver.put(series, two, _running(5));
    expect(await downloads.savedTitle(target), isNull, reason: 'not finished');
    await driver.save(series, one);
    expect(await saved(), [first]);
    // One on a card that is out counts.
    await driver.put(series, two, _done);
    expect(await saved(), [first, second]);
    await driver.loseFile(series, one);
    // The page hears it once the disk has been asked.
    await sees(watch(driver), {second: _done});
    expect(await downloads.savedTitle(target), isNotNull);
    expect(
      [
        for (final it in (await downloads.savedTitle(target))!.episodes)
          DownloadId.of(series, it),
      ],
      [second],
    );
  });
}

/// Waits until [isSo].
Future<void> until0(bool Function() isSo) async {
  final over = DateTime.now().add(const Duration(seconds: 20));
  while (!isSo()) {
    if (DateTime.now().isAfter(over)) fail('It never came.');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}
