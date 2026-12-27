// What the app gives iOS's executor (plan 5B, R21), with a system that is played
// on this Mac.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:sky_data/sky_data.dart'
    show DownloadEpisode, DownloadRecord, DownloadTitle;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart' show caseSettings;
import 'package:sky_net/sky_net.dart' show DohResolver;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/ios_downloads.dart';
import 'package:skystream/common/downloads/order_words.dart';
import 'package:skystream/common/downloads/package_executor.dart'
    show SystemCancel;
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/fake_system_downloader.dart';

void main() {
  group('the maker', () {
    late Directory container;
    late Directory support;
    late String films;
    late FakeSystem system;
    late Asker asker;
    late DownloadsAtWork atWork;

    setUp(() async {
      container = await Directory.systemTemp.createTemp('ios_downloads_');
      support = Directory(
        p.join(container.path, 'Library', 'Application Support'),
      );
      films = p.join(documentsBeside(support), 'Skystream');
      await Directory(films).create(recursive: true);
      system = FakeSystem(container);
      asker = Asker.through(DohResolver());
      atWork = DownloadsAtWork();
    });
    tearDown(() async {
      asker.close();
      await system.close();
      await container.delete(recursive: true);
    });

    IosDownloads downloads({Future<void> Function()? takeV2}) => IosDownloads(
      support: support,
      system: system.connect,
      asker: () => asker,
      isInternetThere: () async => true,
      network: () => const Stream.empty(),
      films: () async => {films: true},
      settings: caseSettings,
      changes: const Stream.empty(),
      returns: const Stream.empty(),
      takeV2: takeV2,
      atWork: atWork,
    );

    test("finds the documents beside the support folder's library", () {
      expect(
        documentsBeside(
          Directory(
            '/var/mobile/Containers/Data/1/Library/Application Support',
          ),
        ),
        '/var/mobile/Containers/Data/1/Documents',
      );
    });

    test('has a folder once it was needed, keeps its name, and is needed for '
        'a paused one', () async {
      final it = downloads();
      expect(await it.hasFolder(), isFalse);
      final name = await it.installation();
      expect(await it.hasFolder(), isTrue);
      expect(await downloads().installation(), name);
      expect(it.isForPaused, isTrue);
    });

    test("makes v2's ours once, and not before the rows of a backup are "
        'stopped', () async {
      var taken = 0;
      final it = downloads(takeV2: () async => taken++);
      expect(await it.hasFolder(), isFalse);
      expect(taken, 0);
      await it.installation();
      expect(taken, 1);
      await it.hasFolder();
      expect(taken, 1);
      expect(await downloads(takeV2: () async => taken++).hasFolder(), isTrue);
      expect(taken, 2, reason: 'the next start of the app looks again');
    });

    test('has no backup take the notes along, its own and those of the '
        'package, from before the first one on', () async {
      final kept = <String>[];
      IosDownloads aStart() => IosDownloads(
        support: support,
        system: system.connect,
        asker: () => asker,
        isInternetThere: () async => true,
        network: () => const Stream.empty(),
        films: () async => {films: true},
        settings: caseSettings,
        changes: const Stream.empty(),
        returns: const Stream.empty(),
        // From here on the package can write.
        takeV2: () async => kept.add('v2 is taken'),
        keepFromBackup: (folder) async {
          expect(Directory(folder).existsSync(), isTrue);
          kept.add(p.relative(folder, from: support.path));
        },
        atWork: atWork,
      );
      const ofPackage = [
        'backgroundDownloaderResumeData',
        'backgroundDownloaderPausedTasks',
      ];
      await Directory(p.join(support.path, 'backgroundDownloaderTaskRecords'))
          .create(recursive: true);

      final first = aStart();
      expect(await first.hasFolder(), isFalse);
      // What v2 has left, and nothing is made that nobody needs yet.
      expect(kept, ['backgroundDownloaderTaskRecords']);
      kept.clear();
      const all = [
        'download_engine',
        ...ofPackage,
        'backgroundDownloaderTaskRecords',
        'v2 is taken',
      ];
      await first.installation();
      expect(kept, all);

      kept.clear();
      await Directory(p.join(support.path, ofPackage.first)).delete();
      expect(await aStart().hasFolder(), isTrue);
      expect(kept, all, reason: 'the next start marks them again');
    });

    test('sweeps away what no download has', () async {
      final it = downloads();
      final name = await it.installation();
      File put(String id) =>
          File(partPath((folder: films, installation: name, id: id)))
            ..createSync(recursive: true);
      final wanted = put('v3-wanted');
      final gone = put('v3-gone');
      await it.sweep({'v3-wanted'});
      expect(wanted.existsSync(), isTrue);
      expect(gone.existsSync(), isFalse);

      await it.tidy();
      expect(wanted.existsSync(), isTrue);
      wanted.deleteSync();
      await it.tidy();
      expect(Directory(partsFolder(films)).existsSync(), isFalse);
      expect(Directory(films).existsSync(), isTrue);
    });

    test('makes none once the app has erased them', () async {
      final it = downloads();
      await it.installation();
      final executor = it.make();
      await executor.attach();
      await atWork.stopAll();
      expect(it.make, throwsStateError);
      // The folder is free: the one that was there has let it go.
      final next = EngineFolder(
        const RealDisk(),
        p.join(support.path, 'download_engine'),
      );
      expect(await next.take(), FolderHold.ours);
      await next.letGo();
    });
  });

  group('what the system says', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    DownloadRecord record(String title, [DownloadEpisode? episode]) =>
        DownloadRecord(
          taskId: 'v3-1',
          title: DownloadTitle(
            url: 'http://127.0.0.1/1',
            title: title,
            posterUrl: '',
            contentType: MultimediaContentType.movie,
          ),
          episode: episode,
          createdAtMs: 1,
        );

    test('is the name of a film, and which episode of a show', () {
      final film = orderWordsFor(l10n, record(' The Long Road '));
      expect(film.name, 'The Long Road');
      expect(film.running, 'Downloading');
      expect(film.finished, 'Downloaded');
      expect(film.stopped, 'Stopped. Open SkyStream to go on.');

      OrderWords of(int season, int number, {bool isPlace = false}) =>
          orderWordsFor(
            l10n,
            record(
              'A Show',
              DownloadEpisode(
                name: 'Finale',
                url: '',
                season: season,
                episode: number,
                numberIsPlace: isPlace,
              ),
            ),
          );
      expect(of(2, 5).name, 'A Show');
      expect(
        of(2, 5).finished,
        '${l10n.playerSeasonEpisode(2, 5)} · Downloaded',
      );
      expect(of(0, 5).running, '${l10n.playerEpisodeNumber(5)} · Downloading');
      expect(of(1, 5, isPlace: true).finished, 'Finale · Downloaded');
    });

    test('is cut when a site gives a page for a name', () {
      final words = orderWordsFor(l10n, record('अ' * 5000));
      expect(words.name.length, lessThan(300));
      expect(words.name, endsWith('…'));
    });
  });

  group("the system's own progress", () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = IosProgress.channel;
    const words = OrderWords(
      name: 'A Film',
      running: 'Downloading',
      finished: 'Downloaded',
      stopped: 'Stopped',
    );
    final calls = <MethodCall>[];
    late IosProgress progress;
    Object? Function() answer = () => true;

    setUp(() {
      calls.clear();
      answer = () => true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return answer();
      });
      progress = IosProgress();
    });
    tearDown(() {
      progress.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('begins once, follows, and says how it ended', () async {
      progress
        ..show('1', words, bytes: 1, total: 10)
        ..show('1', words, bytes: 5, total: 10)
        ..end('1', words, isDone: true)
        ..end('1', words, isDone: true)
        ..show('1', words, bytes: 5, total: 10)
        ..end('1', words)
        ..end('2', words, isDone: false);
      await pumpEventQueue();
      expect(
        [for (final call in calls) call.method],
        ['start', 'update', 'end', 'start', 'end'],
      );
      expect(calls[1].arguments, {
        'taskId': '1',
        'title': 'A Film',
        'subtitle': 'Downloading',
        'bytes': 5,
        'totalBytes': 10,
      });
      expect(calls[2].arguments, {
        'taskId': '1',
        'isDone': true,
        'title': 'A Film',
        'subtitle': 'Downloaded',
      });
      // One that only stands still has no last words.
      expect(calls[4].arguments, {'taskId': '1', 'isDone': false});
    });

    test('hears a cancel there and nothing else, and answers once the film '
        'stands still', () async {
      final answered = <String>[];
      Future<void> says(String name, [Object? arguments]) =>
          messenger.handlePlatformMessage(
            channel.name,
            channel.codec.encodeMethodCall(MethodCall(name, arguments)),
            (_) => answered.add(name),
          );
      // Nobody downloads: iOS isn't kept waiting.
      await says('cancel', {'taskId': '1'});
      expect(answered, ['cancel']);
      answered.clear();

      final cancelled = <SystemCancel>[];
      final heard = progress.cancelled.listen(cancelled.add);
      await says('cancel');
      await says('else', {'taskId': '2'});
      expect(answered, ['cancel', 'else']);
      answered.clear();
      final cancel = says('cancel', {'taskId': '1'});
      await pumpEventQueue();
      expect(cancelled.single.id, '1');
      expect(answered, isEmpty);
      cancelled.single.isPaused();
      await cancel;
      expect(answered, ['cancel']);
      await heard.cancel();
    });

    test('begins anew when it is told to, and asks for time out of sight '
        'while a stream runs', () async {
      progress
        ..keepAwake(isOn: true)
        ..show('1', words, bytes: 1, total: 10)
        ..show('1', words, bytes: 5, total: 10, isAnew: true)
        ..show('1', words, bytes: 6, total: 10)
        ..keepAwake(isOn: false);
      await pumpEventQueue();
      expect(
        [for (final call in calls) call.method],
        ['keepAwake', 'start', 'start', 'update', 'keepAwake'],
      );
      expect(calls.first.arguments, {'isOn': true});
      expect(calls.last.arguments, {'isOn': false});
    });

    test('an error of the system is no error of the download', () async {
      answer = () => throw PlatformException(code: 'CONTINUED_PROCESSING');
      progress.show('1', words, bytes: 1, total: 10);
      await pumpEventQueue();
      expect(calls, hasLength(1));
    });
  });
}
