// Nuvio's code store (plan 2E-3, Ruling 2E-11): a scraper's code from v2's
// folder and names, else fetched on the `http` lane, capped, written
// atomically, one fetch per file.
//
// The code-store cases are v2's (`test/core/nuvio/nuvio_test.dart`, "plugin
// code cache"), their values kept and their hosts moved to `.invalid`; the
// rest is new. The fakes are modelled on 2G's `stremio_rig.dart`: the port
// reads every body with the real `readCappedBody`, as the app's port does.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/src/js/ports.dart';
import 'package:sky_extensions/src/model/extension_failure.dart';
import 'package:sky_extensions/src/nuvio/nuvio_code_store.dart';
import 'package:sky_extensions/src/nuvio/nuvio_models.dart';
import 'package:sky_extensions/src/scheduler/call.dart';
import 'package:sky_extensions/src/scheduler/call_scope.dart';
import 'package:sky_extensions/src/scheduler/extension_scheduler.dart';
import 'package:sky_extensions/src/scheduler/lane_scheduler.dart';
import 'package:sky_extensions/src/scheduler/lanes.dart';
import 'package:sky_test/thread_time.dart';

const repo = 'https://repo.invalid/main/manifest.json';

/// The text the app's port fails a cancelled request with.
const cancelledText = 'the request was cancelled';

const code = 'module.exports = { getStreams: async () => [] };';

/// A scraper of [repositoryUrl] whose code is at `providers/<id>.js`.
NuvioScraper scraperOf({
  String id = 'alpha',
  String version = '1.0.0',
  String? filename,
  String repositoryUrl = repo,
}) => NuvioScraper(
  repositoryUrl: repositoryUrl,
  scraperId: id,
  name: id,
  version: version,
  filename: filename ?? 'providers/$id.js',
);

/// Times one warm run of [read], which feeds 100,000 characters of its worst
/// input to one read: under 200 ms (Ruling 2E-18, 2G's C1).
void fast(void Function() read) {
  read();
  expect(threadTime(read).inMilliseconds, lessThan(200));
}

void main() {
  group('names', () {
    test('file names are unique per repository, scraper and version', () {
      final slug = ExtensionIds.nuvioSlug('https://repo.invalid/manifest.json');
      final a = nuvioCodeFileName(slug, '4khdpod', '1.0.0');
      final newer = nuvioCodeFileName(slug, '4khdpod', '1.0.5');
      final otherRepo = nuvioCodeFileName(
        ExtensionIds.nuvioSlug('https://other.invalid/manifest.json'),
        '4khdpod',
        '1.0.0',
      );
      expect(a, isNot(newer));
      expect(a, isNot(otherRepo));
      expect(a, endsWith('.js'));
      // No path separators or query characters can leak into the name.
      expect(a.contains('/'), isFalse);
    });

    test('unsafe scraper ids are sanitised', () {
      final name = nuvioCodeFileName(
        ExtensionIds.nuvioSlug('https://repo.invalid/manifest.json?token=x'),
        '../../etc/passwd',
        '1.0',
      );
      expect(name.contains('..'), isFalse);
      expect(name.contains('/'), isFalse);
    });

    test("names are v2's: encodeComponent, with dots encoded too", () {
      expect(
        nuvioCodeFileName('0123456789ab', '4khdpod', '1.0.0'),
        '0123456789ab.4khdpod@1%2E0%2E0.js',
      );
      expect(
        nuvioCodeFileName('0123456789ab', 'a@b#c', '1.0'),
        '0123456789ab.a%40b%23c@1%2E0.js',
      );
      expect(
        nuvioCodeFileName('0123456789ab', '.hidden', 'v 2'),
        '0123456789ab.%2Ehidden@v%202.js',
      );
    });
    test('a lone surrogate is encoded as U+FFFD, as v2 encoded it', () {
      // So three ids share one file, as they did in v2's folder.
      for (final id in const ['\uD800', '\uDC00', '\uFFFD']) {
        expect(
          nuvioCodeFileName('0123456789ab', id, '1'),
          '0123456789ab.%EF%BF%BD@1.js',
        );
      }
    });

    test('a 100,000-character id or version names its file fast', () {
      // Ruling 2E-18: no pattern here, but it reads scraper text.
      fast(() {
        expect(
          nuvioCodeFileName('0123456789ab', '.' * 100000, '1'),
          // The slug and its dot, each dot as %2E, '@1', '.js'.
          hasLength(13 + 100000 * 3 + 2 + 3),
        );
        expect(
          nuvioCodeFileName('0123456789ab', '1', '\u{1F600}' * 50000),
          // The slug and its dot, '1@', each emoji as four %XX, '.js'.
          hasLength(13 + 2 + 50000 * 12 + 3),
        );
      });
    });
  });

  group('NuvioCodeStore', () {
    late Directory root;
    late Directory folder;
    late FakeCodeHttp http;
    late RecordingScheduler scheduler;
    late List<({String line, bool warning})> lines;
    late NuvioCodeStore store;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('nuvio_code_store_test');
      // Not made here: the store makes it on its first write.
      folder = Directory('${root.path}/nuvio_plugins');
      http = FakeCodeHttp();
      scheduler = RecordingScheduler();
      lines = [];
      store = NuvioCodeStore(
        folder,
        http: http,
        scheduler: scheduler,
        log: (line, {warning = false}) =>
            lines.add((line: line, warning: warning)),
      );
      debugNuvioCodeDecodedOn = null;
    });

    tearDown(() async {
      await scheduler.close();
      await root.delete(recursive: true);
    });

    /// [scraper]'s file in the folder, by v2's name.
    File fileOf(NuvioScraper scraper, {String repositoryUrl = repo}) => File(
      '${folder.path}/'
      '${nuvioCodeFileName(ExtensionIds.nuvioSlug(repositoryUrl), scraper.scraperId, scraper.version)}',
    );

    /// Writes [text] as [scraper]'s file, as v2's store left it.
    Future<void> keep(NuvioScraper scraper, String text) async {
      await folder.create(recursive: true);
      await fileOf(scraper).writeAsString(text);
    }

    List<String> folderNames() => folder.existsSync()
        ? [
            for (final entity in folder.listSync())
              entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
          ]
        : const [];

    test('a present file is read, off this isolate, with no request', () async {
      final scraper = scraperOf();
      await keep(scraper, code);

      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(http.sent, isEmpty);
      expect(scheduler.calls, isEmpty);
      expect(debugNuvioCodeDecodedOn, 'nuvio code');
      expect(debugNuvioCodeDecodedOn, isNot(Isolate.current.debugName));
    });

    test('a missing file is fetched on the http lane, then kept', () async {
      final scraper = scraperOf();
      http.text(scraper.codeUrl, code);

      expect(await store.codeFor(scraper, scope: CallScope()), code);

      final call = scheduler.calls.single;
      expect(call.lane, ExtensionLane.http);
      expect(call.priority, CallPriority.sources);
      expect(call.timeout, const Duration(seconds: 25));
      expect(call.extension, scraper.id);

      final request = http.sent.single.request;
      expect(request.method, 'GET');
      expect(
        request.url,
        Uri.parse('https://repo.invalid/main/providers/alpha.js'),
      );
      expect(request.headers, isEmpty);
      expect(request.maxBytes, kNuvioMaxCodeBytes);
      expect(kNuvioMaxCodeBytes, 4 * 1024 * 1024);
      expect(request.timeout, const Duration(seconds: 25));
      expect(debugNuvioCodeDecodedOn, 'nuvio code');

      // The folder is made on the first write; the file is the body, and no
      // temporary file is left.
      expect(await fileOf(scraper).readAsString(), code);
      expect(folderNames(), [fileOf(scraper).uri.pathSegments.last]);

      // Kept: the next read sends nothing.
      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(http.sent, hasLength(1));
      expect(scheduler.calls, hasLength(1));
      expect(lines, isEmpty);
    });

    test('the fetch runs at the priority given', () async {
      final scraper = scraperOf();
      http.text(scraper.codeUrl, code);

      await store.codeFor(
        scraper,
        scope: CallScope(),
        priority: CallPriority.background,
      );
      expect(scheduler.calls.single.priority, CallPriority.background);
    });

    test('two codeFor calls at once make one request', () async {
      final scraper = scraperOf();
      final release = http.hold(scraper.codeUrl);

      final first = store.codeFor(scraper, scope: CallScope());
      final second = store.codeFor(scraperOf(), scope: CallScope());
      await http.waitForRequests(1);
      release.complete(FakeCodeAnswer.text(code));

      expect(await first, code);
      expect(await second, code);
      expect(http.sent, hasLength(1));
      expect(scheduler.calls, hasLength(1));
    });

    test('a less urgent caller joins a more urgent fetch', () async {
      final scraper = scraperOf();
      final release = http.hold(scraper.codeUrl);

      final person = store.codeFor(
        scraper,
        scope: CallScope(),
        priority: CallPriority.onScreen,
      );
      await http.waitForRequests(1);
      final background = store.codeFor(
        scraper,
        scope: CallScope(),
        priority: CallPriority.background,
      );
      release.complete(FakeCodeAnswer.text(code));

      expect(await person, code);
      expect(await background, code);
      expect(http.sent, hasLength(1));
      expect(scheduler.calls, hasLength(1));
    });

    test('a more urgent caller never waits on a background fetch', () async {
      // While the scheduler is paused, a background call waits in its
      // queue (Ruling 2G-22): a person's run must not wait with it.
      final scraper = scraperOf();
      http.text(scraper.codeUrl, code);
      scheduler.pause();

      final background = store.codeFor(
        scraper,
        scope: CallScope(),
        priority: CallPriority.background,
      );
      await scheduler.waitForCalls(1);
      expect(http.sent, isEmpty);

      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(http.sent, hasLength(1));

      // Resumed, the background call finds the file its turn left, and
      // sends nothing.
      scheduler.resume();
      expect(await background, code);
      expect(http.sent, hasLength(1));
      expect(scheduler.calls, hasLength(2));
      expect(scheduler.calls.map((c) => c.exclusiveKey).toSet(), hasLength(1));
    });

    test('flights of one file at two priorities take turns', () async {
      // A background fetch is running when a person's run asks: their
      // flight does not join it, but its call waits for the file's turn,
      // then reads what the first one wrote. One request in all.
      final scraper = scraperOf();
      final release = http.hold(scraper.codeUrl);

      final background = store.codeFor(
        scraper,
        scope: CallScope(),
        priority: CallPriority.background,
      );
      await http.waitForRequests(1);
      final person = store.codeFor(scraper, scope: CallScope());
      await scheduler.waitForCalls(2);
      await pumpEventQueue();
      expect(http.sent, hasLength(1));

      release.complete(FakeCodeAnswer.text(code));
      expect(await background, code);
      expect(await person, code);
      expect(http.sent, hasLength(1));
      expect(scheduler.calls[0].exclusiveKey, isNotNull);
      expect(scheduler.calls[1].exclusiveKey, scheduler.calls[0].exclusiveKey);
      expect(scheduler.calls[1].priority, CallPriority.sources);
    });

    test(
      "each caller's cancel leaves at once; the last ends the request",
      () async {
        final scraper = scraperOf();
        final release = http.hold(scraper.codeUrl);
        final firstScope = CallScope();
        final secondScope = CallScope();

        final first = store.codeFor(scraper, scope: firstScope);
        final second = store.codeFor(scraper, scope: secondScope);
        await http.waitForRequests(1);

        firstScope.cancel();
        await expectLater(first, throwsA(isA<ExtensionCancelled>()));
        expect(http.sent.single.cancelledWhileHeld, isFalse);

        secondScope.cancel();
        await expectLater(second, throwsA(isA<ExtensionCancelled>()));
        await http.waitUntil(() => http.sent.single.cancelledWhileHeld);

        // An answer after everyone left is never written.
        release.complete(FakeCodeAnswer.text(code));
        await pumpEventQueue();
        expect(fileOf(scraper).existsSync(), isFalse);
      },
    );

    test("one caller's cancel leaves the other its code", () async {
      final scraper = scraperOf();
      final release = http.hold(scraper.codeUrl);
      final firstScope = CallScope();

      final first = store.codeFor(scraper, scope: firstScope);
      final second = store.codeFor(scraper, scope: CallScope());
      await http.waitForRequests(1);
      firstScope.cancel();
      await expectLater(first, throwsA(isA<ExtensionCancelled>()));

      release.complete(FakeCodeAnswer.text(code));
      expect(await second, code);
      expect(await fileOf(scraper).readAsString(), code);
    });

    test('a cancelled scope is refused with no request', () async {
      final scope = CallScope()..cancel();
      await expectLater(
        store.codeFor(scraperOf(), scope: scope),
        throwsA(isA<ExtensionCancelled>()),
      );
      expect(http.sent, isEmpty);
      expect(scheduler.calls, isEmpty);
    });

    test('a 5 MiB answer is refused, and nothing is written', () async {
      final scraper = scraperOf();
      http.answer(
        scraper.codeUrl,
        FakeCodeAnswer(body: Uint8List(5 * 1024 * 1024)),
      );

      await expectLater(
        store.codeFor(scraper, scope: CallScope()),
        throwsA(
          isA<ExtensionNetworkFailed>().having(
            (f) => f.extension,
            'extension',
            scraper.id,
          ),
        ),
      );
      expect(http.sent.single.ended, isTrue);
      expect(folderNames(), isEmpty);
    });

    test('a declared length past the cap is refused before a byte', () async {
      final scraper = scraperOf();
      http.answer(
        scraper.codeUrl,
        FakeCodeAnswer.text(code, declaredLength: kNuvioMaxCodeBytes + 1),
      );
      await expectLater(
        store.codeFor(scraper, scope: CallScope()),
        throwsA(isA<ExtensionNetworkFailed>()),
      );
      expect(folderNames(), isEmpty);
    });

    test('an answer exactly at the cap is the code', () async {
      final scraper = scraperOf();
      final body = Uint8List(kNuvioMaxCodeBytes)
        ..fillRange(0, kNuvioMaxCodeBytes, 0x61);
      http.answer(scraper.codeUrl, FakeCodeAnswer(body: body));
      final got = await store.codeFor(scraper, scope: CallScope());
      expect(got, hasLength(kNuvioMaxCodeBytes));
      expect(await fileOf(scraper).length(), kNuvioMaxCodeBytes);
    });

    test(
      'a failed write leaves no partial file, and the code answers',
      () async {
        // A folder where the file goes: the rename over it fails.
        final scraper = scraperOf();
        await Directory(fileOf(scraper).path).create(recursive: true);
        http.text(scraper.codeUrl, code);

        expect(await store.codeFor(scraper, scope: CallScope()), code);

        expect(FileSystemEntity.isFileSync(fileOf(scraper).path), isFalse);
        expect(File('${fileOf(scraper).path}.tmp').existsSync(), isFalse);
        expect(folderNames(), [fileOf(scraper).uri.pathSegments.last]);
        final warning = lines.single;
        expect(warning.warning, isTrue);
        expect(warning.line, startsWith(scraper.id.label));
        expect(warning.line, contains('could not be saved'));
        expect(warning.line, isNot(contains('repo.invalid')));
        expect(warning.line, isNot(contains(folder.path)));
      },
    );

    test('a temporary file that cannot be made still answers', () async {
      final scraper = scraperOf();
      await Directory('${fileOf(scraper).path}.tmp').create(recursive: true);
      http.text(scraper.codeUrl, code);

      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(fileOf(scraper).existsSync(), isFalse);
      // The folder in its way is not the store's to delete.
      expect(Directory('${fileOf(scraper).path}.tmp').existsSync(), isTrue);
      expect(lines.single.warning, isTrue);
    });

    test('a non-200 answer fails with its status and host', () async {
      final scraper = scraperOf();
      http.text(scraper.codeUrl, 'Not Found', status: 404);
      await expectLater(
        store.codeFor(scraper, scope: CallScope()),
        throwsA(
          isA<ExtensionFailed>()
              .having((f) => f.message, 'message', 'HTTP 404 from repo.invalid')
              .having((f) => f.extension, 'extension', scraper.id),
        ),
      );

      // The host without what looks like a person's key in it.
      final keyed = scraperOf(
        repositoryUrl: 'https://a1s2d3f4g5h6j7k8.repo.invalid/manifest.json',
      );
      http.text(keyed.codeUrl, 'Not Found', status: 404);
      await expectLater(
        store.codeFor(keyed, scope: CallScope()),
        throwsA(
          isA<ExtensionFailed>().having(
            (f) => f.message == 'HTTP 404 from ….repo.invalid',
            'its host is cut',
            isTrue,
          ),
        ),
      );

      final redirected = scraperOf(id: 'beta');
      http.text(
        redirected.codeUrl,
        code,
        status: 204,
        finalUrl: Uri.parse('https://mirror.invalid/beta.js'),
      );
      await expectLater(
        store.codeFor(redirected, scope: CallScope()),
        throwsA(
          isA<ExtensionFailed>().having(
            (f) => f.message,
            'message',
            'HTTP 204 from mirror.invalid',
          ),
        ),
      );
      expect(folderNames(), isEmpty);
    });

    test("a failure of the port is the network's", () async {
      final scraper = scraperOf();
      http.refuse(scraper.codeUrl);
      await expectLater(
        store.codeFor(scraper, scope: CallScope()),
        throwsA(isA<ExtensionNetworkFailed>()),
      );
      expect(folderNames(), isEmpty);
    });

    test('an empty answer fails, and nothing is written', () async {
      for (final (index, body) in const ['', ' \n\t '].indexed) {
        final scraper = scraperOf(id: 'empty$index');
        http.text(scraper.codeUrl, body);
        await expectLater(
          store.codeFor(scraper, scope: CallScope()),
          throwsA(
            isA<ExtensionFailed>().having(
              (f) => f.message,
              'message',
              'the scraper file is empty',
            ),
          ),
        );
      }
      expect(folderNames(), isEmpty);
    });

    test('an empty file is a miss', () async {
      final scraper = scraperOf();
      await keep(scraper, '  \n');
      http.text(scraper.codeUrl, code);

      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(http.sent, hasLength(1));
      expect(await fileOf(scraper).readAsString(), code);
    });

    test('a body that is not valid UTF-8 reads as v2 read it', () async {
      // v2's dio decoded plain text with malformed bytes allowed.
      final scraper = scraperOf();
      http.answer(
        scraper.codeUrl,
        FakeCodeAnswer(
          body: [...utf8.encode('var a = "'), 0xFF, ...utf8.encode('";')],
        ),
      );
      expect(
        await store.codeFor(scraper, scope: CallScope()),
        'var a = "\uFFFD";',
      );
      expect(
        await store.codeFor(scraper, scope: CallScope()),
        'var a = "\uFFFD";',
      );
      expect(http.sent, hasLength(1));
    });

    test('a scraper with no usable file name fails with no request', () async {
      final scraper = scraperOf(filename: '   ');
      await expectLater(
        store.codeFor(scraper, scope: CallScope()),
        throwsA(
          isA<ExtensionFailed>().having(
            (f) => f.message,
            'message',
            'the scraper has no usable file name',
          ),
        ),
      );
      expect(http.sent, isEmpty);
      expect(scheduler.calls, isEmpty);
    });

    test('an id with a lone surrogate is fetched and kept', () async {
      // Its name never throws (v2's _safeName), so nothing refuses it.
      final scraper = scraperOf(id: '\uD800');
      http.text(scraper.codeUrl, code);

      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(folderNames(), [
        '${ExtensionIds.nuvioSlug(repo)}.%EF%BF%BD@1%2E0%2E0.js',
      ]);
      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(http.sent, hasLength(1));
    });

    test('the slug is of the address as stored', () async {
      // A row's address that is not normalised: the id and the file name
      // hash it as it is, while the code resolves against the normalised one.
      const stored = 'repo.invalid/main';
      final scraper = scraperOf(repositoryUrl: stored);
      http.text(
        Uri.parse('https://repo.invalid/main/providers/alpha.js'),
        code,
      );

      expect(await store.codeFor(scraper, scope: CallScope()), code);
      expect(fileOf(scraper, repositoryUrl: stored).existsSync(), isTrue);
      expect(fileOf(scraper).existsSync(), isFalse);
    });

    test(
      'ids with # or @ are kept and read back under their encoded name',
      () async {
        // v2's "ids with # or @ round-trip without colliding with the key
        // shape". Deleting is 2H's.
        final scraper = scraperOf(id: 'a@b#c', version: '1.0');
        http.text(scraper.codeUrl, 'module.exports = {};');

        expect(
          await store.codeFor(scraper, scope: CallScope()),
          'module.exports = {};',
        );
        expect(folderNames(), [
          '${ExtensionIds.nuvioSlug(repo)}.a%40b%23c@1%2E0.js',
        ]);
        expect(
          await store.codeFor(scraper, scope: CallScope()),
          'module.exports = {};',
        );
        expect(http.sent, hasLength(1));
      },
    );

    test(
      'a new version is a different file, so the old one never runs',
      () async {
        // v2's "reads and writes through a temporary directory". Pruning is
        // 2H's.
        final old = scraperOf(version: '1.0.0');
        await keep(old, 'module.exports = {old: true};');
        final newer = scraperOf(version: '1.0.1');
        http.text(newer.codeUrl, 'module.exports = {};');

        expect(
          await store.codeFor(old, scope: CallScope()),
          'module.exports = {old: true};',
        );
        expect(
          await store.codeFor(newer, scope: CallScope()),
          'module.exports = {};',
        );
        expect(http.sent, hasLength(1));
        expect(folderNames(), hasLength(2));
      },
    );

    // Ruling 2E-64 (3): what the runtime calls before its gate, so that a
    // slow code host holds no place, and a fan-out's waiting runs hold no
    // code in memory.
    group('fetchIfMissing', () {
      test('a missing file is fetched on the http lane, as codeFor fetches '
          'it, and kept', () async {
        final scraper = scraperOf();
        http.text(scraper.codeUrl, code);

        await store.fetchIfMissing(
          scraper,
          scope: CallScope(),
          priority: CallPriority.onScreen,
        );
        final call = scheduler.calls.single;
        expect(call.lane, ExtensionLane.http);
        expect(call.priority, CallPriority.onScreen);
        expect(call.extension, scraper.id);
        expect(http.sent.single.request.maxBytes, kNuvioMaxCodeBytes);
        expect(await fileOf(scraper).readAsString(), code);
        // Kept: codeFor reads it, and sends nothing.
        expect(await store.codeFor(scraper, scope: CallScope()), code);
        expect(http.sent, hasLength(1));
      });

      test('a kept file is neither read nor fetched', () async {
        final scraper = scraperOf();
        await keep(scraper, code);

        await store.fetchIfMissing(scraper, scope: CallScope());
        expect(http.sent, isEmpty);
        expect(scheduler.calls, isEmpty);
        // No worker read it: its text was never in memory.
        expect(debugNuvioCodeDecodedOn, isNull);
      });

      test('an empty file is fetched again', () async {
        final scraper = scraperOf();
        await keep(scraper, '');
        http.text(scraper.codeUrl, code);

        await store.fetchIfMissing(scraper, scope: CallScope());
        expect(http.sent, hasLength(1));
        expect(await fileOf(scraper).readAsString(), code);
      });

      test("it shares the file's fetch with codeFor, whichever comes first: "
          'one call, one request', () async {
        for (final keptFirst in [true, false]) {
          final scraper = scraperOf(id: keptFirst ? 'first' : 'second');
          final release = http.hold(scraper.codeUrl);
          final before = scheduler.calls.length;

          late final Future<void> kept;
          late final Future<String> read;
          if (keptFirst) {
            kept = store.fetchIfMissing(scraper, scope: CallScope());
            read = store.codeFor(scraper, scope: CallScope());
          } else {
            read = store.codeFor(scraper, scope: CallScope());
            kept = store.fetchIfMissing(scraper, scope: CallScope());
          }
          await http.waitUntil(
            () => http.sent.any((sent) => sent.request.url == scraper.codeUrl),
          );
          release.complete(FakeCodeAnswer.text(code));

          await kept;
          expect(await read, code);
          expect(
            http.sent.where((sent) => sent.request.url == scraper.codeUrl),
            hasLength(1),
          );
          expect(scheduler.calls.length - before, 1, reason: '$keptFirst');
        }
      });

      test('its cancel ends its wait at once; the last caller gone ends the '
          'fetch', () async {
        final scraper = scraperOf();
        http.hold(scraper.codeUrl);
        final scope = CallScope();

        final kept = store.fetchIfMissing(scraper, scope: scope);
        await http.waitForRequests(1);
        scope.cancel();
        await expectLater(kept, throwsA(isA<ExtensionCancelled>()));
        await http.waitUntil(() => http.sent.single.cancelledWhileHeld);
        expect(fileOf(scraper).existsSync(), isFalse);

        final refused = CallScope()..cancel();
        await expectLater(
          store.fetchIfMissing(scraperOf(id: 'beta'), scope: refused),
          throwsA(isA<ExtensionCancelled>()),
        );
        expect(http.sent, hasLength(1));
      });

      test('it fails as codeFor fails, typed', () async {
        final refused = scraperOf(id: 'refused');
        http.refuse(refused.codeUrl);
        await expectLater(
          store.fetchIfMissing(refused, scope: CallScope()),
          throwsA(isA<ExtensionNetworkFailed>()),
        );
        final missing = scraperOf(id: 'missing');
        await expectLater(
          store.fetchIfMissing(missing, scope: CallScope()),
          throwsA(
            isA<ExtensionFailed>().having(
              (failure) => failure.message,
              'message',
              'HTTP 404 from repo.invalid',
            ),
          ),
        );
        await expectLater(
          store.fetchIfMissing(scraperOf(filename: ' '), scope: CallScope()),
          throwsA(isA<ExtensionFailed>()),
        );
      });
    });

    // Plan 2H-4 (Ruling 2H-16): what the catalog's prune and removal, and the
    // runtime's hold and refetch, ask of the store.
    group('names, holds, prune, deleteRepository and refetch', () {
      final slug = ExtensionIds.nuvioSlug(repo);

      /// Writes [text] as the file [name] in the folder.
      Future<File> file(String name, [String text = code]) async {
        await folder.create(recursive: true);
        return File('${folder.path}/$name')..writeAsStringSync(text);
      }

      List<String> sortedNames() => folderNames()..sort();

      test("fileNameOf is v2's name: its id's slug, its id and its version; "
          'entries of one id and version share it', () {
        final scraper = scraperOf(id: 'a@b', version: '1.0');
        expect(
          store.fileNameOf(scraper),
          nuvioCodeFileName(slug, 'a@b', '1.0'),
        );
        expect(
          store.fileNameOf(scraper),
          fileOf(scraper).uri.pathSegments.last,
        );
        expect(
          store.fileNameOf(scraperOf(filename: 'ios/alpha.js')),
          store.fileNameOf(scraperOf(filename: 'android/alpha.js')),
        );
        // The slug is of the address as stored.
        expect(
          store.fileNameOf(scraperOf(repositoryUrl: 'repo.invalid/main')),
          startsWith('${ExtensionIds.nuvioSlug('repo.invalid/main')}.'),
        );
      });

      test('prune and hold go by name ignoring case', () async {
        final upper = scraperOf(id: 'Foo', version: '1');
        final lower = scraperOf(id: 'foo', version: '1');
        expect(store.fileNameOf(upper), isNot(store.fileNameOf(lower)));
        final kept = await file(store.fileNameOf(upper));

        // `….Foo@1.js` stays while `….foo@1.js` is kept.
        expect(await store.prune({store.fileNameOf(lower)}), 0);
        expect(kept.existsSync(), isTrue);

        // A hold of either holds it.
        for (final scraper in [upper, lower]) {
          final release = store.hold(scraper);
          expect(await store.prune({}), 0, reason: scraper.scraperId);
          expect(kept.existsSync(), isTrue, reason: scraper.scraperId);
          release();
        }

        // Holds count per file, and a release lets go of its own hold once.
        final first = store.hold(upper);
        final second = store.hold(lower);
        first();
        first();
        expect(await store.prune({}), 0);
        expect(kept.existsSync(), isTrue, reason: 'the second hold stands');
        second();
        expect(await store.prune({}), 1);
        expect(kept.existsSync(), isFalse);
        expect(http.sent, isEmpty);
      });

      test('prune deletes each *.js and *.tmp that no name keeps, and answers '
          'how many went', () async {
        final kept = await file('$slug.a@1.js');
        final dropped = await file('$slug.b@1.js');
        // A crash's leftover: its own name is kept by nothing, though its
        // file's is.
        final leftover = await file('$slug.a@1.js.tmp', 'cut sho');
        final upperCase = await file('$slug.c@1.JS');
        final other = await file('notes.txt');
        final inside = Directory('${folder.path}/sub.js')..createSync();

        expect(await store.prune({'$slug.a@1.js'}), 3);
        expect(kept.existsSync(), isTrue);
        expect(dropped.existsSync(), isFalse);
        expect(leftover.existsSync(), isFalse);
        expect(upperCase.existsSync(), isFalse);
        expect(other.existsSync(), isTrue, reason: 'not a code file');
        expect(inside.existsSync(), isTrue, reason: 'not a file');
        expect(lines, isEmpty);
      });

      test('prune with no folder deletes nothing', () async {
        expect(folder.existsSync(), isFalse);
        expect(await store.prune({}), 0);
        await store.deleteRepository(slug);
        expect(folder.existsSync(), isFalse);
        expect(lines, isEmpty);
      });

      test('prune leaves a file whose fetch is in flight, and its temporary '
          'file', () async {
        final scraper = scraperOf();
        final release = http.hold(scraper.codeUrl);
        // An empty file is a miss: it is fetched, and is there meanwhile.
        await keep(scraper, '');
        final temporary = await file(
          '${store.fileNameOf(scraper)}.tmp',
          'cut sho',
        );

        final reading = store.codeFor(scraper, scope: CallScope());
        await http.waitForRequests(1);
        expect(await store.prune({}), 0);
        expect(fileOf(scraper).existsSync(), isTrue);
        expect(temporary.existsSync(), isTrue);

        release.complete(FakeCodeAnswer.text(code));
        expect(await reading, code);
        expect(await fileOf(scraper).readAsString(), code);
        expect(await store.prune({}), 1, reason: 'its flight is over');
        expect(folderNames(), isEmpty);
      });

      test('deleteRepository deletes the files of its slug alone, but a held '
          'one', () async {
        const other = 'https://other.invalid/manifest.json';
        final held = scraperOf(id: 'held');
        final gone = scraperOf(id: 'gone');
        final older = scraperOf(id: 'gone', version: '0.9');
        final theirs = scraperOf(id: 'gone', repositoryUrl: other);
        for (final scraper in [held, gone, older, theirs]) {
          await file(store.fileNameOf(scraper));
        }
        await file('${store.fileNameOf(gone)}.tmp', 'cut sho');
        final release = store.hold(held);

        await store.deleteRepository(slug);
        expect(
          sortedNames(),
          [store.fileNameOf(held), store.fileNameOf(theirs)]..sort(),
        );

        release();
        await store.deleteRepository(slug);
        expect(folderNames(), [store.fileNameOf(theirs)]);
        expect(http.sent, isEmpty);
        expect(lines, isEmpty);
      });

      test(
        "deleteRepository's prefix is the slug and its dot, ignoring case",
        () async {
          for (final name in [
            'abc.x@1.js',
            'ABC.y@1.js',
            'abc.x@1.js.tmp',
            'abcd.x@1.js',
            'xabc.z@1.js',
            'abc.notes.txt',
          ]) {
            await file(name);
          }

          await store.deleteRepository('abc');

          expect(sortedNames(), [
            'abc.notes.txt',
            'abcd.x@1.js',
            'xabc.z@1.js',
          ]);
        },
      );

      test("refetch deletes the file and fetches it again, in the file's "
          'flight, which codeFor and a second refetch join', () async {
        final scraper = scraperOf();
        await keep(scraper, 'function getStreams( {');
        final release = http.hold(scraper.codeUrl);

        final refetching = store.refetch(scraper, scope: CallScope());
        await http.waitForRequests(1);
        expect(fileOf(scraper).existsSync(), isFalse, reason: 'deleted first');
        final reading = store.codeFor(scraper, scope: CallScope());
        final again = store.refetch(scraper, scope: CallScope());
        await pumpEventQueue();
        release.complete(FakeCodeAnswer.text(code));

        expect(await refetching, code);
        expect(await reading, code, reason: 'the old file is never read');
        expect(await again, code);
        expect(http.sent, hasLength(1));
        final call = scheduler.calls.single;
        expect(call.lane, ExtensionLane.http);
        expect(call.priority, CallPriority.sources);
        expect(call.extension, scraper.id);
        expect(http.sent.single.request.maxBytes, kNuvioMaxCodeBytes);
        expect(await fileOf(scraper).readAsString(), code);
      });

      test('a refetch never joins a flight that may read the file it '
          'replaces', () async {
        final scraper = scraperOf();
        await keep(scraper, 'function getStreams( {');
        http.text(scraper.codeUrl, code);

        // A read of the old file is under way when the refetch asks.
        final reading = store.codeFor(scraper, scope: CallScope());
        final refetching = store.refetch(scraper, scope: CallScope());

        expect(await refetching, code);
        await reading;
        expect(http.sent, hasLength(1));
        expect(await fileOf(scraper).readAsString(), code);
      });

      test("a refetch fails as a miss's fetch fails, and a cancelled one "
          'deletes nothing', () async {
        final scraper = scraperOf();
        await keep(scraper, 'function getStreams( {');
        await expectLater(
          store.refetch(scraper, scope: CallScope()..cancel()),
          throwsA(isA<ExtensionCancelled>()),
        );
        expect(fileOf(scraper).existsSync(), isTrue);
        expect(http.sent, isEmpty);

        await expectLater(
          store.refetch(scraper, scope: CallScope()),
          throwsA(
            isA<ExtensionFailed>()
                .having(
                  (f) => f.message,
                  'message',
                  'HTTP 404 from repo.invalid',
                )
                .having((f) => f.extension, 'extension', scraper.id),
          ),
        );
        expect(fileOf(scraper).existsSync(), isFalse);
        expect(http.sent, hasLength(1));
      });
    });
  });
}

// -- The fakes ---------------------------------------------------------------

/// What [FakeCodeHttp] answers one request with.
final class FakeCodeAnswer {
  FakeCodeAnswer({
    this.status = 200,
    List<int> body = const [],
    this.finalUrl,
    this.declaredLength,
  }) : body = body is Uint8List ? body : Uint8List.fromList(body);

  /// [text] as UTF-8.
  factory FakeCodeAnswer.text(
    String text, {
    int status = 200,
    Uri? finalUrl,
    int? declaredLength,
  }) => FakeCodeAnswer(
    status: status,
    body: utf8.encode(text),
    finalUrl: finalUrl,
    declaredLength: declaredLength,
  );

  final int status;
  final Uint8List body;

  /// Where the request ended: the request's own address when null.
  final Uri? finalUrl;

  /// The body's length as the answer declares it, or null for none.
  final int? declaredLength;
}

/// One request [FakeCodeHttp] was sent, and what became of it.
final class FakeCodeSent {
  FakeCodeSent(this.request, this.scope);

  final ExtensionHttpRequest request;
  final CallScope scope;

  /// Whether its scope was cancelled while it waited for its answer.
  bool cancelledWhileHeld = false;

  /// Whether the port ended it itself: on its cancel, or at its cap.
  bool ended = false;
}

/// The app's HTTP port, faked: it answers by full address (404 with no
/// route), reads each body with the real [readCappedBody] under the request's
/// cap, fails a request whose scope is cancelled before its answer as the
/// app's port does, and keeps every request it is sent.
final class FakeCodeHttp implements ExtensionHttp {
  final sent = <FakeCodeSent>[];
  final _routes = <String, FutureOr<FakeCodeAnswer> Function()>{};

  void answer(Uri url, FakeCodeAnswer answer) => _routes['$url'] = () => answer;

  void text(Uri url, String text, {int status = 200, Uri? finalUrl}) => answer(
    url,
    FakeCodeAnswer.text(text, status: status, finalUrl: finalUrl),
  );

  /// Fails every request to [url] as the app's port fails one that finds no
  /// connection.
  void refuse(Uri url) => _routes['$url'] = () =>
      throw const ExtensionHttpException(
        'DioException [connection error]: SocketException',
      );

  /// Holds every request to [url] until the completer completes.
  Completer<FakeCodeAnswer> hold(Uri url) {
    final release = Completer<FakeCodeAnswer>();
    _routes['$url'] = () => release.future;
    return release;
  }

  /// Completes once [count] requests have been sent.
  Future<void> waitForRequests(int count) =>
      waitUntil(() => sent.length >= count);

  /// Completes once [condition] holds, polling the event queue.
  Future<void> waitUntil(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('timed out waiting');
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    final one = FakeCodeSent(request, scope);
    sent.add(one);
    if (scope.isCancelled) {
      one
        ..cancelledWhileHeld = true
        ..ended = true;
      throw const ExtensionHttpException(cancelledText);
    }
    final route = _routes['${request.url}'];
    final pending = Future<FakeCodeAnswer>.sync(
      () => route == null ? FakeCodeAnswer(status: 404) : route(),
    );
    final watch = CallScope(parent: scope);
    final FakeCodeAnswer? answer;
    try {
      answer = await Future.any<FakeCodeAnswer?>([
        pending,
        watch.whenCancelled.then((_) => null),
      ]);
    } finally {
      watch.detach();
    }
    if (answer == null || scope.isCancelled) {
      one
        ..cancelledWhileHeld = true
        ..ended = true;
      throw const ExtensionHttpException(cancelledText);
    }
    const chunk = 64 * 1024;
    final body = answer.body;
    final CappedBody capped;
    try {
      capped = await readCappedBody(
        Stream.fromIterable([
          for (var at = 0; at < body.length; at += chunk)
            Uint8List.sublistView(body, at, min(at + chunk, body.length)),
        ]),
        maxBytes: request.maxBytes,
        declaredLength: answer.declaredLength,
      );
    } on ExtensionHttpException {
      one.ended = true;
      rethrow;
    }
    return ExtensionHttpResponse(
      statusCode: answer.status,
      headers: const {},
      finalUrl: answer.finalUrl ?? request.url,
      body: capped.body,
      head: capped.head,
    );
  }
}

/// A [LaneScheduler] that keeps every call it is given.
final class RecordingScheduler implements ExtensionScheduler {
  final LaneScheduler _inner = LaneScheduler(
    limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
  );

  final calls = <ExtensionCall<Object?>>[];

  @override
  Future<T> run<T>(ExtensionCall<T> call) {
    calls.add(call);
    return _inner.run(call);
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) {
    final all = calls.toList();
    this.calls.addAll(all);
    return _inner.runAll(all);
  }

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  SchedulerStats get stats => _inner.stats;

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  /// Completes once [count] calls have been given.
  Future<void> waitForCalls(int count) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (calls.length < count) {
      if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  Future<void> close() => _inner.close();
}
