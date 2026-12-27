import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:skystream/core/logger/app_logger.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/core/storage/app_temp_directory.dart'
    show debugTempIsShared;

import 'fake_torr_server.dart';

const _sintelHash = '08ada5a7a6183aae1e09d831df6748d566095a10';
const _sintel = 'magnet:?xt=urn:btih:$_sintelHash&dn=Sintel';
const _bbbHash = 'dd8255ecdc7ca55fb0bbf81323d87062db1f6d1c';
const _bbb = 'magnet:?xt=urn:btih:$_bbbHash&dn=BBB';

/// 256 MB, as the service writes it.
const _bytes256 = 256 * 1048576;

TorrentService _service(FakeTorrServer fake, {bool sized = true}) {
  final service = TorrentService.forTesting(fake);
  if (sized) service.bufferForNextStart(cacheMb: 256, readAheadPercent: 75);
  return service;
}

/// A service that keeps its server up for a minute, as the app's does, in the
/// test's fake time.
class _Minute {
  _Minute(this.tester, {FakeTorrServer? fake})
    : fake = fake ?? FakeTorrServer(mobile: true);

  final WidgetTester tester;
  final FakeTorrServer fake;
  late final TorrentService service = TorrentService.forTesting(
    fake,
    keepFor: const Duration(seconds: 60),
  );

  /// Runs [body] to its end. Only the waits inside it take time.
  Future<T> run<T>(Future<T> Function() body) async {
    T? value;
    Object? error;
    var done = false;
    unawaited(
      _on(fake, body)
          .then<void>(
            (result) => value = result,
            onError: (Object e) => error = e,
          )
          .whenComplete(() => done = true),
    );
    for (var i = 0; i < 100 && !done; i++) {
      await tester.pump(Duration(milliseconds: i < 50 ? 0 : 20));
    }
    expect(done, isTrue, reason: 'it never ended: ${fake.log}');
    expect(error, isNull);
    return value as T;
  }

  Future<void> pass(int seconds) => tester.pump(Duration(seconds: seconds));

  /// Opens [link] in the player's order: it holds the server, hands its sizes
  /// over, and only then asks for the stream.
  (Future<TorrentHold>, Future<String?>) open(String link, {int? cacheMb}) {
    final hold = _on(fake, () => service.hold('player'));
    if (cacheMb != null) {
      service.bufferForNextStart(cacheMb: cacheMb, readAheadPercent: 75);
    }
    return (hold, _on(fake, () => service.getStreamUrl(link)));
  }

  /// An [open] that plays.
  Future<TorrentHold> play(String link, {int? cacheMb}) async {
    final (hold, url) = open(link, cacheMb: cacheMb);
    expect(await run(() => url), isNotNull, reason: '${fake.log}');
    return run(() => hold);
  }

  /// Lets [hold] go, as the player does when it closes.
  Future<void> leave(TorrentHold hold) => run(() => service.release(hold));

  /// What [body] had the server do.
  Future<List<String>> logOf(Future<void> Function() body) async {
    final before = fake.log.length;
    await body();
    return fake.log.sublist(before);
  }
}

/// Runs [body] with the service's HTTP going to [fake].
Future<T> _on<T>(FakeTorrServer fake, Future<T> Function() body) =>
    http.runWithClient(body, () => fake.client);

int _count(FakeTorrServer fake, String entry) =>
    fake.log.where((e) => e == entry).length;

/// A server that trusts no site's certificate: it takes a magnet, or a file.
class _OwnRoots extends FakeTorrServer {
  _OwnRoots() : super(mobile: true);

  /// The files it was given, as they were then.
  final List<({String path, List<int> bytes})> given = [];

  /// What it says to a link: that it got no torrent from there.
  int says = 400;

  @override
  Future<String?> addTorrent(String link) async {
    if (link.startsWith('http')) throw Exception('Server returned $says');
    if (!link.startsWith('file:')) return super.addTorrent(link);
    final path = Uri.parse(link).toFilePath();
    given.add((path: path, bytes: File(path).readAsBytesSync()));
    return super.addTorrent(_sintel);
  }
}

/// A server whose start throws, as desktop's does when its binary won't run
/// or the server that answers isn't the one it started.
class _UnstartableTorrServer extends FakeTorrServer {
  @override
  Future<int> start() async {
    log.add('start');
    await until?.future;
    throw Exception('TorrServer failed to start');
  }

  /// Holds the start until completed.
  Completer<void>? until;
}

void main() {
  group('holds (P2 Part 1)', () {
    test('the server stops only when the last holder lets go', () async {
      final fake = FakeTorrServer();
      final service = _service(fake);
      await _on(fake, () async {
        final player = await service.hold('player');
        final other = await service.hold('player');
        expect(_count(fake, 'start'), 1, reason: 'one start for both');
        await service.release(player);
        expect(_count(fake, 'stop'), 0, reason: 'one holder is left');
        await service.release(player);
        expect(_count(fake, 'stop'), 0, reason: 'a hold is released once');
        await service.release(other);
        expect(_count(fake, 'stop'), 1);
      });
    });

    test("an external player's hold keeps the server through the player's "
        'dispose', () async {
      final fake = FakeTorrServer();
      final service = _service(fake);
      await _on(fake, () async {
        final player = await service.hold('player');
        await service.holdExternal();
        await service.release(player); // the built-in player is disposed
        expect(_count(fake, 'stop'), 0, reason: 'the external player plays on');
        await service.releaseExternal(); // the next player open
        expect(_count(fake, 'stop'), 1);
        await service.releaseExternal();
        expect(_count(fake, 'stop'), 1, reason: 'nothing left to release');
      });
    });

    test('stop releases every hold', () async {
      final fake = FakeTorrServer();
      final service = _service(fake);
      await _on(fake, () async {
        final player = await service.hold('player');
        await service.holdExternal();
        await service.stop();
        expect(_count(fake, 'stop'), 1);
        await service.release(player);
        await service.releaseExternal();
        expect(_count(fake, 'stop'), 1, reason: 'the holds went with the stop');
        await service.hold('player');
        expect(_count(fake, 'start'), 2, reason: 'a new hold starts again');
      });
    });
  });

  group('a minute after the last torrent (NP-05 Task 19)', () {
    testWidgets('the server is up, and then it stops', (tester) async {
      final t = _Minute(tester);
      final hold = await t.play(_sintel);
      await t.leave(hold);
      await t.pass(59);
      expect(_count(t.fake, 'stop'), 0);
      expect(t.service.serverUrl, isNotNull);
      await t.pass(1);
      expect(_count(t.fake, 'stop'), 1);
      expect(t.fake.running, isFalse);
      expect(t.service.serverUrl, isNull);
    });

    testWidgets('a hold within it keeps the server, until a minute after '
        'that one', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel));
      await t.pass(30);
      final next = await t.play(_bbb);
      await t.pass(600);
      expect(t.fake.log, isNot(contains('stop')));
      expect(_count(t.fake, 'start'), 1, reason: 'the next plays on it');
      await t.leave(next);
      await t.pass(59);
      expect(t.fake.running, isTrue);
      await t.pass(1);
      expect(t.fake.running, isFalse);
    });

    testWidgets('a start within it that nobody holds gives it a minute more: '
        'nothing else would stop it', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel));
      await t.pass(30);
      await t.run(t.service.start);
      await t.pass(59);
      expect(t.fake.running, isTrue);
      await t.pass(1);
      expect(t.fake.running, isFalse);
      expect(_count(t.fake, 'start'), 1);
    });

    testWidgets('stop() within it stops at once, and the minute goes with '
        'it', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel));
      await t.pass(30);
      await t.run(t.service.stop);
      expect(t.fake.running, isFalse);
      // A server started since isn't the minute's to stop.
      await t.run(t.service.start);
      await t.pass(600);
      expect(t.fake.running, isTrue);
      expect(_count(t.fake, 'stop'), 1);
    });

    testWidgets('a hold as it runs out waits for the stop and gets a server '
        'of its own', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel, cacheMb: 256));
      final stopping = t.fake.holdStop = Completer<void>();
      await t.pass(60);
      expect(t.fake.log.last, 'stop');
      final (hold, url) = t.open(_bbb, cacheMb: 512);
      await t.pass(1);
      expect(_count(t.fake, 'start'), 1, reason: 'the stop is still running');
      stopping.complete();
      expect(await t.run(() => url), isNotNull);
      expect(t.fake.loaded, <String>{_bbbHash});
      expect(t.fake.settings['CacheSize'], 512 << 20);
      await t.pass(600);
      expect(t.fake.running, isTrue, reason: 'held');
      await t.leave(await t.run(() => hold));
      await t.pass(60);
      expect(t.fake.running, isFalse);
    });

    testWidgets('a player closed while the server starts leaves it a '
        'minute', (tester) async {
      final t = _Minute(tester);
      final starting = t.fake.holdStart = Completer<void>();
      // As the player's dispose does.
      final hold = _on(t.fake, () => t.service.hold('player'));
      unawaited(hold.then(t.service.release));
      await t.pass(3);
      starting.complete();
      await t.pass(59);
      expect(t.fake.running, isTrue);
      await t.pass(1);
      expect(t.fake.running, isFalse);

      // A film that is no torrent ends an external player's hold at once.
      final again = t.fake.holdStart = Completer<void>();
      final external = _on(t.fake, t.service.holdExternal);
      await t.pass(3);
      await t.run(t.service.releaseExternal);
      again.complete();
      await t.run(() => external);
      await t.pass(59);
      expect(t.fake.running, isTrue);
      await t.pass(1);
      expect(t.fake.running, isFalse);
    });

    testWidgets('a start that failed is over with its last holder', (
      tester,
    ) async {
      final t = _Minute(tester, fake: _UnstartableTorrServer());
      final hold = await t.run(() => t.service.hold('player'));
      await t.leave(hold);
      expect(t.fake.log, <String>['start', 'stop'], reason: 'nothing to keep');
    });

    testWidgets('other sizes handed over within it are written once, before '
        'their torrent', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel, cacheMb: 256));
      await t.pass(30);
      late TorrentHold hold;
      expect(
        await t.logOf(() async => hold = await t.play(_bbb, cacheMb: 512)),
        <String>[
          'echo', 'get', 'set', 'set done', 'get', //
          'adding', 'add:$_bbbHash', 'status:$_bbbHash',
        ],
      );
      final settings = t.service.takeStartSettings()!;
      expect(settings.outcome, TorrentSettingsOutcome.applied);
      expect((settings.hadMb, settings.wantMb), (256, 512));

      // Beside a torrent that plays, a write could drop it.
      final beside = await t.logOf(() => t.play(_sintel, cacheMb: 128));
      expect(beside, isNot(contains('get')));
      expect(t.service.takeStartSettings(), isNull);
      expect(t.fake.settings['CacheSize'], 512 << 20);
      await t.leave(hold);
      expect(t.fake.running, isTrue, reason: 'the second plays on');
    });

    testWidgets('the same sizes are not written, and the open says so', (
      tester,
    ) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel, cacheMb: 256));
      final again = await t.logOf(() => t.play(_sintel, cacheMb: 256));
      expect(again.take(3), <String>['echo', 'get', 'adding']);
      expect(
        t.service.takeStartSettings()!.outcome,
        TorrentSettingsOutcome.unchanged,
      );
    });

    testWidgets("the last torrent's sizes are never written for the next", (
      tester,
    ) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel, cacheMb: 256));
      t.fake.settings['CacheSize'] = 64 << 20;
      // An open that hands none over.
      final next = await t.logOf(() => t.play(_bbb));
      expect(next.take(2), <String>['echo', 'adding']);
      expect(t.service.takeStartSettings(), isNull);
      expect(await t.run(t.service.getCurrentStatus), isNotNull);
    });

    testWidgets('a torrent let go is never the one the next player asks '
        'about', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel));
      // The player asks every 3 s, from before its own torrent has a name.
      final hold = await t.run(() => t.service.hold('player'));
      expect(await t.run(t.service.getCurrentStatus), isNull);

      // Nor one that is still added as its player closes.
      final adding = t.fake.holdAdd = Completer<void>();
      final given = _on(t.fake, () => t.service.getStreamUrl(_bbb));
      await t.pass(1);
      expect(t.fake.log.last, 'adding');
      await t.leave(hold);
      await t.run(() => t.service.hold('player'));
      adding.complete();
      await t.run(() => given);
      expect(t.fake.loaded, contains(_bbbHash));
      expect(await t.run(t.service.getCurrentStatus), isNull);
    });

    testWidgets('a player closed during that write leaves its server a '
        'minute, and the next its own sizes', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel, cacheMb: 256));
      final writing = t.fake.holdSet = Completer<void>();
      final hold = await t.run(() => t.service.hold('player'));
      t.service.bufferForNextStart(cacheMb: 512, readAheadPercent: 75);
      final open = _on(t.fake, () => t.service.getStreamUrl(_bbb));
      await t.pass(1);
      expect(t.fake.log.last, 'set');
      await t.leave(hold);
      t.fake.holdSet = null;
      writing.complete();
      expect(await t.run(() => open), isNotNull);
      expect(t.service.takeStartSettings(), isNull, reason: 'nobody took it');

      await t.pass(30);
      late TorrentHold last;
      final next = await t.logOf(
        () async => last = await t.play(_sintel, cacheMb: 128),
      );
      expect(next, containsAllInOrder(<String>['get', 'set', 'adding']));
      expect(t.service.takeStartSettings()!.hadMb, 512);
      await t.leave(last);
      await t.pass(60);
      expect(t.fake.running, isFalse);
    });

    testWidgets('sizes handed over while the ones before are still written '
        'are written after them', (tester) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel, cacheMb: 256));
      final writing = t.fake.holdSet = Completer<void>();
      final (hold, given) = t.open(_bbb, cacheMb: 512);
      await t.pass(1);
      expect(t.fake.log.last, 'set');
      await t.leave(await t.run(() => hold));
      final (_, url) = t.open(_sintel, cacheMb: 128);
      await t.pass(1);
      expect(t.fake.log.last, 'echo', reason: 'one write at a time');
      t.fake.holdSet = null;
      writing.complete();
      expect(await t.run(() => url), isNotNull);
      expect(t.fake.settings['CacheSize'], 128 << 20);
      expect(t.service.takeStartSettings()!.wantMb, 128);
      await t.run(() => given);
    });

    testWidgets('a server that died is started again for the one who holds '
        'it, with its sizes', (tester) async {
      final t = _Minute(tester);
      final hold = await t.play(_sintel, cacheMb: 256);
      t.fake.missedEchoes = 2;
      t.service.bufferForNextStart(cacheMb: 512, readAheadPercent: 75);
      expect(await t.run(() => t.service.getStreamUrl(_bbb)), isNotNull);
      expect(_count(t.fake, 'start'), 2);
      expect(
        t.service.takeStartSettings()!.outcome,
        TorrentSettingsOutcome.applied,
      );
      // Its player still holds it, and still lets it go.
      await t.pass(600);
      expect(t.fake.running, isTrue);
      await t.leave(hold);
      await t.pass(60);
      expect(t.fake.running, isFalse);
    });

    testWidgets("an open that goes on after its player closed doesn't keep "
        'the server', (tester) async {
      final t = _Minute(tester);
      final hold = await t.play(_sintel);
      // The next episode asks whether the server is alive: half a second.
      t.fake.missedEchoes = 1;
      final open = _on(t.fake, () => t.service.getStreamUrl(_bbb));
      await tester.pump(const Duration(milliseconds: 100));
      await t.leave(hold);
      expect(await t.run(() => open), isNotNull);
      await t.pass(61);
      expect(t.fake.running, isFalse);
    });

    testWidgets("an external player's hold is told as it begins and as it "
        'ends', (tester) async {
      final t = _Minute(tester);
      final starting = t.fake.holdStart = Completer<void>();
      unawaited(_on(t.fake, t.service.holdExternal));
      await tester.pump();
      expect(t.fake.externalHolds, <bool>[
        true,
      ], reason: "the activity can end before the server's start is through");
      starting.complete();
      expect(await t.run(t.service.holdExternal), isTrue);
      expect(t.fake.externalHolds, <bool>[
        true,
        true,
      ], reason: 'one after another, with no end between them');
      await t.pass(600);
      expect(t.fake.running, isTrue);
      await t.run(t.service.releaseExternal);
      expect(t.fake.externalHolds, <bool>[true, true, false]);
      await t.pass(60);
      expect(t.fake.running, isFalse);

      t.fake.externalHolds.clear();
      await t.run(t.service.holdExternal);
      await t.run(t.service.stop);
      expect(t.fake.externalHolds, <bool>[true, false]);
      await t.run(t.service.stop);
      expect(t.fake.externalHolds, <bool>[true, false], reason: 'told once');
    });

    testWidgets('the platform is asked before the server starts, while the app '
        'is in front, and in the words of that moment', (tester) async {
      final t = _Minute(tester);
      var title = 'Playing';
      t.service.externalWords = () =>
          (channel: 'Torrents', title: title, text: 'It goes on', stop: 'Stop');
      title = 'चल रहा है';
      expect(await t.run(t.service.holdExternal), isTrue);
      expect(t.fake.log.take(2), ['external', 'start']);
      expect(t.fake.externalWords?.title, 'चल रहा है');
    });

    testWidgets('a hold that Android refuses is none', (tester) async {
      final t = _Minute(tester);
      t.fake.allowsExternal = false;
      expect(await t.run(t.service.holdExternal), isFalse);
      expect(t.fake.running, isFalse, reason: 'nothing was started');
      expect(t.fake.externalHolds.last, isFalse, reason: 'it may come up yet');

      // Beside our own player, that one's hold is all there is.
      final hold = await t.play(_sintel);
      expect(await t.run(t.service.holdExternal), isFalse);
      await t.pass(600);
      expect(t.fake.running, isTrue);
      await t.leave(hold);
      await t.pass(60);
      expect(t.fake.running, isFalse);

      t.fake.allowsExternal = true;
      expect(await t.run(t.service.holdExternal), isTrue);
      expect(t.fake.running, isTrue);
    });

    testWidgets('a server in its last minute stays up while Android is asked', (
      tester,
    ) async {
      final t = _Minute(tester);
      await t.leave(await t.play(_sintel));
      await t.pass(58);
      final asked = t.fake.holdExternal = Completer<void>();
      final external = _on(t.fake, t.service.holdExternal);
      await t.pass(4);
      expect(t.fake.running, isTrue);
      asked.complete();
      expect(await t.run(() => external), isTrue);
      expect(_count(t.fake, 'stop'), 0);
    });

    testWidgets('a hold let go while Android is asked is none', (tester) async {
      final t = _Minute(tester);
      final asked = t.fake.holdExternal = Completer<void>();
      final external = _on(t.fake, t.service.holdExternal);
      await t.pass(1);
      await t.run(t.service.releaseExternal);
      asked.complete();
      expect(await t.run(() => external), isFalse);
      expect(t.fake.externalHolds, [true, false]);
      expect(_count(t.fake, 'start'), 0);
    });

    testWidgets('an end that the platform tells of lets the hold go', (
      tester,
    ) async {
      final t = _Minute(tester);
      await t.run(t.service.holdExternal);
      t.fake.externalEnds.add(null);
      await t.pass(0);
      expect(t.fake.running, isTrue, reason: 'as after every last torrent');
      await t.pass(60);
      expect(t.fake.running, isFalse);

      // Our own player's hold keeps it up.
      final hold = await t.play(_sintel);
      await t.run(t.service.holdExternal);
      t.fake.externalEnds.add(null);
      await t.pass(600);
      expect(t.fake.running, isTrue);
      await t.leave(hold);
      await t.pass(60);
      expect(t.fake.running, isFalse);
    });

    testWidgets('a release is told without a hold too: an engine before this '
        'one may have left it', (tester) async {
      final t = _Minute(tester);
      await t.run(t.service.releaseExternal);
      expect(t.fake.externalHolds, <bool>[false]);
      expect(t.fake.log, isEmpty, reason: 'and nothing else happens');
    });
  });

  test('every settings request carries the per-launch token', () async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    await _on(fake, service.start);
    expect(fake.settingsRequests, hasLength(3), reason: 'get, set, get');
    for (final request in fake.settingsRequests) {
      expect(
        request.headers[FlutterTorrentServer.authTokenHeader],
        fake.authToken,
      );
    }

    // A server holding another token refuses, and the torrent still plays.
    final other = FakeTorrServer(acceptToken: 'not this one');
    final refused = _service(other);
    expect(await _on(other, () => refused.getStreamUrl(_sintel)), isNotNull);
    final settings = refused.takeStartSettings()!;
    expect(settings.outcome, TorrentSettingsOutcome.failed);
    expect(settings.error, 'read');
    expect(_count(other, 'set'), 0);
  });

  test('a start reads the settings, changes only the cache and its split, '
      'and writes them back', () async {
    final held = <String, Object?>{
      'RetrackersMode': 3,
      'PreloadCache': 30,
      'EnableIPv6': true,
      'TorrentsSavePath': '/x',
      'UseDisk': true,
      'Foo': 7,
    };
    final fake = FakeTorrServer(settings: held);
    final before = Map<String, Object?>.of(fake.settings);
    final service = _service(fake);
    await _on(fake, service.start);

    expect(fake.log, <String>['start', 'get', 'set', 'get']);
    expect(fake.lastSet, <String, Object?>{
      ...before,
      'CacheSize': _bytes256,
      'ReaderReadAHead': 75,
    });
    // Nothing else moved: a partial write would have zeroed these.
    expect(fake.settings['RetrackersMode'], 3);
    expect(fake.settings['PreloadCache'], 30);
    expect(fake.settings['EnableIPv6'], isTrue);
    final settings = service.takeStartSettings()!;
    expect(settings.outcome, TorrentSettingsOutcome.applied);
    expect(settings.readBackOk, isTrue);
    expect(settings.hadMb, 64);
    expect(settings.hadAhead, 95);
  });

  test(
    'a torrent added after the start is never followed by a write',
    () async {
      final fake = FakeTorrServer();
      final service = _service(fake);
      await _on(fake, () async {
        await service.getStreamUrl(_sintel);
        service.bufferForNextStart(cacheMb: 512, readAheadPercent: 88);
        await service.getStreamUrl(_bbb);
      });
      expect(_count(fake, 'set'), 1);
      final firstAdd = fake.log.indexWhere((e) => e.startsWith('add:'));
      expect(fake.log.indexOf('set'), lessThan(firstAdd));
      expect(
        fake.log.sublist(firstAdd).where((e) => e == 'get' || e == 'set'),
        isEmpty,
        reason: 'a write after an add drops the torrent it took',
      );
      expect(fake.loaded, hasLength(2));
    },
  );

  test('a server that already holds the sizes is not written', () async {
    final fake = FakeTorrServer(
      settings: <String, Object?>{
        'CacheSize': _bytes256,
        'ReaderReadAHead': 75,
      },
    );
    final service = _service(fake);
    await _on(fake, service.start);
    expect(fake.log, <String>['start', 'get']);
    expect(
      service.takeStartSettings()!.outcome,
      TorrentSettingsOutcome.unchanged,
    );
  });

  test('handing sizes over never posts', () async {
    final fake = FakeTorrServer();
    final service = TorrentService.forTesting(fake);
    await _on(fake, () async {
      service.bufferForNextStart(cacheMb: 256, readAheadPercent: 75);
      await Future<void>.delayed(Duration.zero);
      expect(fake.log, isEmpty);
      await service.start();
      final requests = fake.settingsRequests.length;
      service.bufferForNextStart(cacheMb: 512, readAheadPercent: 88);
      await Future<void>.delayed(Duration.zero);
      expect(fake.settingsRequests, hasLength(requests));
    });
  });

  test('two opens at once share one start', () async {
    final fake = FakeTorrServer()..holdSet = Completer<void>();
    final service = _service(fake);
    await _on(fake, () async {
      final first = service.getStreamUrl(_sintel);
      final second = service.getStreamUrl(_bbb);
      await fake.reached('set');
      expect(
        fake.log.where((e) => e == 'adding'),
        isEmpty,
        reason: 'no add before the write has answered',
      );
      fake.holdSet!.complete();
      expect(await first, isNotNull);
      expect(await second, isNotNull);
    });
    expect(_count(fake, 'start'), 1);
    expect(_count(fake, 'set'), 1);
    final setAt = fake.log.indexOf('set');
    for (final add in fake.log.where((e) => e == 'adding')) {
      expect(fake.log.indexOf(add), greaterThan(setAt));
    }
    expect(fake.loaded, hasLength(2), reason: 'both survive: none was dropped');
  });

  test('a stop during the settings write leaves the service stopped', () async {
    final fake = FakeTorrServer()..holdSet = Completer<void>();
    final service = _service(fake);
    await _on(fake, () async {
      final url = service.getStreamUrl(_sintel);
      await fake.reached('set');
      await service.stop();
      fake.holdSet!.complete();
      expect(await url, isNull);
      expect(service.serverUrl, isNull);
      expect(await service.getCurrentStatus(), isNull);
      expect(fake.log.where((e) => e == 'adding'), isEmpty);
      expect(
        fake.settingsRequests,
        hasLength(2),
        reason: 'nothing is read back from a server that is gone',
      );

      fake.holdSet = null;
      expect(await service.getStreamUrl(_sintel), isNotNull);
    });
    expect(_count(fake, 'start'), 2, reason: 'the next open starts again');
  });

  test("a stop while the settings' answer is on its way writes "
      'nothing', () async {
    final fake = FakeTorrServer()..holdGet = Completer<void>();
    final service = _service(fake);
    await _on(fake, () async {
      final url = service.getStreamUrl(_sintel);
      await fake.reached('get');
      await service.stop();
      fake.holdGet!.complete();
      expect(await url, isNull);
    });
    expect(fake.settingsRequests, hasLength(1));
    expect(service.serverUrl, isNull);
    expect(service.takeStartSettings(), isNull);
  });

  for (final mobile in <bool>[true, false]) {
    final where = mobile ? 'mobile' : 'desktop';

    test('$where: a stop during the settings write ends it, and the next '
        'open plays on a server of its own', () async {
      final fake = FakeTorrServer(mobile: mobile)..holdSet = Completer<void>();
      final service = _service(fake);
      await _on(fake, () async {
        final first = service.getStreamUrl(_sintel);
        await fake.reached('set');
        fake.holdSet = null;
        await service.stop();
        service.bufferForNextStart(cacheMb: 512, readAheadPercent: 88);
        final second = service.getStreamUrl(_bbb);
        expect(await second, isNotNull);
        expect(await first, isNull);
      });
      expect(fake.log, <String>[
        'start', 'get', 'set', 'stop', //
        'start', 'get', 'set', if (mobile) 'set done', 'get',
        'adding', 'add:$_bbbHash', 'status:$_bbbHash',
      ], reason: 'nothing of the first open reaches the second server');
      expect(fake.settings['CacheSize'], 512 << 20);
      expect(fake.rebuilding, isFalse);
    });

    test('$where: a stop during a start ends the server it starts, and the '
        'next open gets one of its own', () async {
      final fake = FakeTorrServer(mobile: mobile)
        ..holdStart = Completer<void>();
      final service = _service(fake);
      await _on(fake, () async {
        final first = service.getStreamUrl(_sintel);
        await fake.reached('start');
        final stopped = service.stop();
        final second = service.getStreamUrl(_bbb);
        await pumpEventQueue();
        fake.holdStart!.complete();
        await stopped;
        expect(await first, isNull);
        expect(await second, isNotNull);
      });
      expect(fake.log.where((e) => e == 'start' || e == 'stop'), <String>[
        'start',
        'stop',
        'start',
      ]);
      expect(fake.running, isTrue, reason: 'the second open plays from it');
      expect(fake.log, isNot(contains('add:$_sintelHash')));
    });

    test('$where: a stop while an open waits for a start that was cut short '
        'starts nothing', () async {
      final fake = FakeTorrServer(mobile: mobile)
        ..holdStart = Completer<void>();
      final service = _service(fake);
      await _on(fake, () async {
        final first = service.getStreamUrl(_sintel);
        await fake.reached('start');
        unawaited(service.stop());
        final second = service.getStreamUrl(_bbb);
        await pumpEventQueue();
        // The viewer leaves this one too, before the first start is through.
        final stopped = service.stop();
        fake.holdStart!.complete();
        expect(await second, isNull);
        expect(await first, isNull);
        await stopped;
      });
      expect(
        _count(fake, 'start'),
        1,
        reason: 'a stopped service starts no server: ${fake.log}',
      );
      expect(fake.running, isFalse);
      expect(fake.log, isNot(contains('adding')));
    });
  }

  test('a stop forgets the sizes: an open that hands none over (an external '
      "player's) writes nothing", () async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    await _on(fake, () async {
      expect(await service.getStreamUrl(_sintel), isNotNull);
      await service.stop();
      // The server's sizes changed meanwhile.
      fake.settings['CacheSize'] = 64 << 20;
      expect(await service.getStreamUrl(_bbb), isNotNull);
    });
    expect(_count(fake, 'set'), 1, reason: 'only the first start wrote');
    expect(
      service.takeStartSettings()?.outcome,
      TorrentSettingsOutcome.notAsked,
    );
  });

  test('why a start failed is in the log, but for one that a stop cut '
      'short', () async {
    List<String?> said() => [
      for (final data in talker.history)
        if ('${data.message}'.contains('failed to start')) data.message,
    ];
    talker.cleanHistory();
    final fake = _UnstartableTorrServer();
    final service = _service(fake);
    await _on(fake, () async {
      expect(await service.getStreamUrl(_sintel), isNull);
      expect(said(), hasLength(1));
      final go = fake.until = Completer<void>();
      final starting = service.start();
      await pumpEventQueue();
      final stopping = service.stop();
      go.complete();
      await Future.wait([starting, stopping]);
    });
    expect(_count(fake, 'start'), 2);
    expect(said(), hasLength(1));
  });

  for (final status in <int>[401, 400, 500]) {
    test("a write answered $status doesn't stop the torrent", () async {
      final fake = FakeTorrServer()..setStatus = status;
      final service = _service(fake);
      final url = await _on(fake, () => service.getStreamUrl(_sintel));
      expect(url, isNotNull);
      final settings = service.takeStartSettings()!;
      expect(settings.outcome, TorrentSettingsOutcome.failed);
      expect(settings.error, 'set $status');
      expect(settings.readBackOk, isFalse);
      expect(fake.log.where((e) => e == 'get'), hasLength(2));
    });
  }

  testWidgets("a write that doesn't answer in 20 s doesn't stop the torrent", (
    tester,
  ) async {
    final fake = FakeTorrServer()..holdSet = Completer<void>();
    final service = _service(fake);
    String? url;
    var done = false;
    unawaited(
      _on(fake, () => service.getStreamUrl(_sintel)).then((value) {
        url = value;
        done = true;
      }),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 19));
    expect(done, isFalse, reason: 'TorrServer can take a while to rebuild');
    await tester.pump(const Duration(seconds: 2));
    for (var i = 0; i < 10 && !done; i++) {
      await tester.pump();
    }
    expect(url, isNotNull);
    final settings = service.takeStartSettings()!;
    expect(settings.outcome, TorrentSettingsOutcome.failed);
    expect(settings.error, 'set TimeoutException');
    expect(settings.setMs, greaterThanOrEqualTo(20000));
  });

  test(
    "an answer the service doesn't understand is never written over",
    () async {
      final fake = FakeTorrServer()..settings.remove('CacheSize');
      final service = _service(fake);
      await _on(fake, service.start);
      expect(_count(fake, 'set'), 0);
      final settings = service.takeStartSettings()!;
      expect(settings.outcome, TorrentSettingsOutcome.failed);
      expect(settings.error, 'unknown answer');
    },
  );

  test('the read-back says whether the server took the sizes', () async {
    final fake = FakeTorrServer()..ignoreSet = true;
    final service = _service(fake);
    await _on(fake, service.start);
    final settings = service.takeStartSettings()!;
    expect(settings.outcome, TorrentSettingsOutcome.failed);
    expect(settings.readBackOk, isFalse);
    expect(settings.error, 'not taken');
  });

  test('a start after a stop compares again', () async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    await _on(fake, () async {
      await service.start();
      await service.stop();
      // A stop forgets the sizes: the next open hands its own over.
      service.bufferForNextStart(cacheMb: 256, readAheadPercent: 75);
      await service.start();
    });
    expect(fake.log, <String>[
      'start', 'get', 'set', 'get', 'stop', 'start', 'get', //
    ]);
    expect(
      service.takeStartSettings()!.outcome,
      TorrentSettingsOutcome.unchanged,
    );
  });

  test(
    'with no sizes handed over, a start leaves the settings alone',
    () async {
      final fake = FakeTorrServer();
      final service = _service(fake, sized: false);
      await _on(fake, service.start);
      expect(fake.log, <String>['start']);
      expect(
        service.takeStartSettings()!.outcome,
        TorrentSettingsOutcome.notAsked,
      );
    },
  );

  test('the outcome is handed to one open only', () async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    await _on(fake, () async {
      await service.getStreamUrl(_sintel);
      expect(service.takeStartSettings(), isNotNull);
      await service.getStreamUrl(_bbb);
    });
    expect(service.takeStartSettings(), isNull, reason: 'the server was up');
  });

  group("a torrent's hash", () {
    test('is read from a magnet, hex or base32', () {
      expect(infoHashOf(_sintel), _sintelHash);
      expect(
        infoHashOf('magnet:?xt=urn:btih:${_sintelHash.toUpperCase()}&dn=S'),
        _sintelHash,
      );
      expect(
        infoHashOf('magnet:?xt=urn:btih:BCW2LJ5GDA5K4HQJ3AY56Z2I2VTASWQQ'),
        _sintelHash,
      );
      expect(infoHashOf('magnet:?dn=Sintel'), isNull);
      expect(infoHashOf('magnet:?xt=urn:btmh:1220abcd'), isNull);
      expect(
        infoHashOf('https://webtorrent.io/torrents/sintel.torrent'),
        isNull,
      );
    });

    test('is known before its add returns', () async {
      final fake = FakeTorrServer()..holdAdd = Completer<void>();
      final service = _service(fake);
      await _on(fake, () async {
        final url = service.getStreamUrl(_sintel);
        await fake.reached('adding');
        // The add waits for the metadata, and the poll asks for this hash.
        expect(await service.getCurrentStatus(), isNull);
        expect(fake.log.last, 'status:$_sintelHash');
        fake.holdAdd!.complete();
        await url;
      });
      final status = await _on(fake, service.getCurrentStatus);
      expect(status!.totalPeers, 80);
    });
  });

  testWidgets('the metadata poll looks before it waits', (tester) async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    var done = false;
    unawaited(
      _on(fake, () => service.getStreamUrl(_sintel)).then((_) => done = true),
    );
    for (var i = 0; i < 20 && !done; i++) {
      await tester.pump();
    }
    expect(done, isTrue, reason: 'the add already waited for the metadata');
  });

  testWidgets('the metadata poll ends with its server', (tester) async {
    final fake = FakeTorrServer(mobile: true)..metadata = false;
    final service = _service(fake);
    String? url = 'none yet';
    unawaited(
      _on(fake, () => service.getStreamUrl(_sintel)).then((value) {
        url = value;
      }),
    );
    await tester.pump(const Duration(seconds: 5));
    final asked = _count(fake, 'status:$_sintelHash');
    expect(asked, greaterThan(1));

    // The next torrent's server knows nothing of this one.
    await _on(fake, () async {
      await service.stop();
      await service.start();
    });
    await tester.pump(const Duration(seconds: 5));
    expect(url, isNull);
    expect(_count(fake, 'status:$_sintelHash'), asked);
  });

  testWidgets('a status that failed once is asked again: on phones and TVs '
      'one is given up after 5 s', (tester) async {
    final fake = FakeTorrServer(mobile: true)
      ..metadata = false
      ..missedStatuses = 2;
    final service = _service(fake);
    String? url;
    unawaited(
      _on(fake, () => service.getStreamUrl(_sintel)).then((value) {
        url = value;
      }),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(fake.missedStatuses, 0);
    // It has answered since: two more aren't four.
    fake
      ..metadata = true
      ..missedStatuses = 2;
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(url, isNotNull);

    // One that fails every time isn't there.
    fake.missedStatuses = 100;
    var done = false;
    unawaited(
      _on(fake, () => service.getStreamUrl(_bbb)).then((value) {
        url = value;
        done = true;
      }),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(done, isTrue);
    expect(url, isNull);
  });

  test("the stream URL is the server's /stream address, with no playlist "
      'request', () async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    final url = await _on(fake, () => service.getStreamUrl(_sintel));
    // The first video file: id 1, after the poster's 0.
    expect(url, 'http://127.0.0.1:8090/stream?link=$_sintelHash&index=1&play');
    expect(fake.log, isNot(contains('playlist')));
  });

  test("the server's addresses use the port its start returned", () async {
    // Desktop's server takes another port when someone else's holds 8090.
    final fake = FakeTorrServer(port: 18123);
    final service = _service(fake);
    final url = await _on(fake, () => service.getStreamUrl(_sintel));
    expect(url, 'http://127.0.0.1:18123/stream?link=$_sintelHash&index=1&play');
    expect(fake.settingsRequests.map((r) => r.url.port).toSet(), {18123});
    expect(
      await service.getStreamUrlForFileIndex(2),
      'http://127.0.0.1:18123/stream?link=$_sintelHash&index=2&play',
    );
    expect(service.serverUrl, 'http://127.0.0.1:18123');
  });

  test(
    "an open given up on doesn't take over the torrent that plays",
    () async {
      // Source A waits for its metadata (TorrServer gives it up to 5 minutes;
      // iOS's add now waits 300 s) after the screen has failed over to B. A's
      // late answer moved the status poll, the peer line and the Files tab onto
      // A, and a file picked there played A's.
      final fake = FakeTorrServer();
      final service = _service(fake);
      final held = fake.holdAdd = Completer<void>();
      final abandoned = _on(fake, () => service.getStreamUrl(_sintel));
      await fake.reached('adding');
      fake.holdAdd = null;
      expect(await _on(fake, () => service.getStreamUrl(_bbb)), isNotNull);

      held.complete();
      await abandoned;
      await _on(fake, service.getCurrentStatus);
      expect(fake.log.last, 'status:$_bbbHash');
    },
  );

  test('a server that stopped answering is started again', () async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    await _on(fake, () async {
      await service.getStreamUrl(_sintel);
      fake.echoes = false;
      expect(await service.getStreamUrl(_bbb), isNotNull);
    });
    expect(_count(fake, 'stop'), 1);
    expect(_count(fake, 'start'), 2);
  });

  test('a desktop server that misses one echo is asked again, not started '
      'again', () async {
    final fake = FakeTorrServer();
    final service = _service(fake);
    await _on(fake, () async {
      await service.getStreamUrl(_sintel);
      fake.missedEchoes = 1;
      expect(await service.getStreamUrl(_bbb), isNotNull);
    });
    expect(_count(fake, 'echo'), 2, reason: 'a second look half a second on');
    expect(_count(fake, 'stop'), 0);
    expect(_count(fake, 'start'), 1);
  });

  test('on Android and iOS an open asks an echo too: the server in the app '
      'can stop on its own (a /shutdown, a listener it lost)', () async {
    final fake = FakeTorrServer(mobile: true);
    final service = _service(fake);
    await _on(fake, () async {
      expect(await service.getStreamUrl(_sintel), isNotNull);
      fake.echoes = false;
      expect(await service.getStreamUrl(_bbb), isNotNull);
    });
    expect(fake.log, contains('echo'));
    expect(_count(fake, 'stop'), 1);
    expect(_count(fake, 'start'), 2);
  });

  for (final (why, fake) in <(String, FakeTorrServer)>[
    ('finds no port', FakeTorrServer(port: -1)),
    ('throws', _UnstartableTorrServer()),
  ]) {
    test('a start that $why is recorded as failed, not as a server already '
        'up', () async {
      final service = _service(fake);
      expect(await _on(fake, () => service.getStreamUrl(_sintel)), isNull);
      expect(service.takeStartSettings()?.toJson(), <String, Object?>{
        'settings': 'failed',
        'wantMb': 256,
        'wantAhead': 75,
        'error': 'no server',
      });
      expect(fake.log, <String>['start'], reason: 'nothing else was asked');
    });
  }

  testWidgets('after a write that timed out, a refused add is tried again '
      'every 2 s until the server takes it', (tester) async {
    final fake = FakeTorrServer(mobile: true)..holdSet = Completer<void>();
    final service = _service(fake);
    String? url;
    var done = false;
    unawaited(
      _on(fake, () => service.getStreamUrl(_sintel)).then((value) {
        url = value;
        done = true;
      }),
    );
    await tester.pump();
    // The write gives up at 20 s; the server rebuilds on, turning adds away.
    await tester.pump(const Duration(seconds: 21));
    expect(_count(fake, 'add refused'), 1);
    await tester.pump(const Duration(seconds: 2));
    expect(_count(fake, 'add refused'), 2);
    fake.holdSet!.complete();
    await tester.pump(const Duration(seconds: 2));
    for (var i = 0; i < 10 && !done; i++) {
      await tester.pump();
    }
    expect(url, isNotNull);
    expect(fake.loaded, hasLength(1));
  });

  testWidgets('after a write that timed out, a refused add is given up 60 s '
      'after it', (tester) async {
    final fake = FakeTorrServer(mobile: true)..holdSet = Completer<void>();
    final service = _service(fake);
    String? url;
    var done = false;
    unawaited(
      _on(fake, () => service.getStreamUrl(_sintel)).then((value) {
        url = value;
        done = true;
      }),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 79));
    expect(done, isFalse, reason: 'still trying 59 s after the write');
    await tester.pump(const Duration(seconds: 2));
    expect(done, isTrue);
    expect(url, isNull);
    expect(
      _count(fake, 'add refused'),
      31,
      reason: 'every 2 s from the write at 20 s to 80 s',
    );
  });

  testWidgets('a stop ends that time too: the server after it is new', (
    tester,
  ) async {
    final fake = FakeTorrServer(mobile: true)..holdSet = Completer<void>();
    final service = _service(fake);
    unawaited(_on(fake, () => service.getStreamUrl(_sintel)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    expect(_count(fake, 'add refused'), 1);

    await service.stop();
    fake.refuseAdds = true;
    String? url = 'none yet';
    unawaited(
      _on(fake, () => service.getStreamUrl(_bbb)).then((value) => url = value),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(url, isNull, reason: 'turned away for good, at once');
    expect(_count(fake, 'add refused'), 2);
  });

  group('a link to a torrent file that the server finds nothing at', () {
    const link = 'https://films.test/sintel.torrent';
    final torrent = utf8.encode('d4:infod4:name6:Sintelee');
    const folders = MethodChannel('plugins.flutter.io/path_provider');
    late Directory temp;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      debugTempIsShared = false;
      temp = Directory.systemTemp.createTempSync('torrent_link_test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(folders, (_) async => temp.path);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(folders, null);
      debugTempIsShared = null;
      temp.deleteSync(recursive: true);
    });

    /// What the app opens where [answer] is the site's, and what it gave the
    /// server, on [platform].
    Future<(String?, _OwnRoots)> opened(
      http.Response Function(Uri url) answer, {
      TargetPlatform platform = TargetPlatform.android,
      int says = 400,
    }) async {
      final server = _OwnRoots()..says = says;
      final service = _service(server);
      debugDefaultTargetPlatformOverride = platform;
      try {
        final url = await http.runWithClient(
          () => service.getStreamUrl(link),
          () => MockClient(
            (request) async => request.url.host == 'films.test'
                ? answer(request.url)
                : http.Response.fromStream(await server.client.send(request)),
          ),
        );
        return (url, server);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    test('is fetched by the app, which hands the file over and keeps '
        'none', () async {
      final (url, server) = await opened(
        (url) => url.path == '/sintel.torrent'
            ? http.Response('', 302, headers: {'location': '/files/1'})
            : http.Response.bytes(torrent, 200),
      );
      expect(url, contains(_sintelHash));
      expect(server.given.single.bytes, torrent);
      expect(server.given.single.path, startsWith(temp.path));
      expect(temp.listSync(), isEmpty, reason: 'nor its folder');
    });

    test('leads to a magnet, which is added', () async {
      final (url, server) = await opened(
        (_) => http.Response('', 302, headers: {'location': _sintel}),
      );
      expect(url, contains(_sintelHash));
      expect(server.given, isEmpty);
    });

    test('is no torrent where a page or nothing comes', () async {
      for (final answer in [
        http.Response('<html>', 200),
        http.Response('', 200),
        http.Response('gone', 404),
        http.Response('', 302, headers: {'location': link}),
      ]) {
        final (url, server) = await opened((_) => answer);
        expect(url, isNull);
        expect(server.given, isEmpty);
      }
    });

    // The link led the server to a magnet, and it has waited five minutes.
    test('is not asked for again where the server has got one', () async {
      var asked = 0;
      final (url, _) = await opened((_) {
        asked++;
        return http.Response('', 302, headers: {'location': _sintel});
      }, says: 504);
      expect(url, isNull);
      expect(asked, 0);
    });

    test('is asked for by Android alone, whose server is in the app', () async {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.windows]) {
        var asked = 0;
        final (url, _) = await opened((_) {
          asked++;
          return http.Response.bytes(torrent, 200);
        }, platform: platform);
        expect(url, isNull);
        expect(asked, 0);
      }
    });
  });

  test('an add turned away with no write left unanswered fails at '
      'once', () async {
    final fake = FakeTorrServer()..refuseAdds = true;
    final service = _service(fake);
    expect(await _on(fake, () => service.getStreamUrl(_sintel)), isNull);
    expect(_count(fake, 'adding'), 1);
  });

  group('the file a magnet selects', () {
    test('is its so= index', () {
      expect(selectedFileOf('$_sintel&so=2'), 2);
      expect(selectedFileOf('$_sintel&so=0,3-5'), 0);
      expect(selectedFileOf(_sintel), isNull);
    });

    test('plays, so a season pack plays the episode picked', () async {
      final fake = FakeTorrServer();
      final service = _service(fake);
      final url = await _on(fake, () => service.getStreamUrl('$_sintel&so=2'));
      expect(url, endsWith('&index=2&play'));
    });

    test('one the torrent lacks falls back to the first video', () async {
      final fake = FakeTorrServer();
      final service = _service(fake);
      final url = await _on(fake, () => service.getStreamUrl('$_sintel&so=9'));
      expect(url, endsWith('&index=1&play'));
    });
  });

  group('of several videos', () {
    /// Opens [link], and says which videos were asked about and what came of it.
    Future<(List<List<String>>, String?)> open(
      FakeTorrServer fake, {
      String link = _sintel,
      FutureOr<int?> Function(TorrentService service)? answer,
    }) async {
      final service = _service(fake);
      final asked = <List<String>>[];
      final url = await _on(
        fake,
        () => service.getStreamUrl(
          link,
          choose: (videos) async {
            asked.add([for (final v in videos) '${v.index} ${v.path}']);
            return answer?.call(service);
          },
        ),
      );
      return (asked, url);
    }

    test('one is asked for, once, and it plays', () async {
      final (asked, url) = await open(FakeTorrServer(), answer: (_) => 2);
      expect(asked, [
        ['1 Film/Film.mp4', '2 Film/Trailer.mkv'],
      ]);
      expect(url, endsWith('&index=2&play'));
    });

    test('the first file is one of them, which has no number', () async {
      final fake = FakeTorrServer()
        ..files = const [
          {'path': 'Show/E01.ts', 'length': 10},
          {'id': 1, 'path': 'Show/E02.ts', 'length': 10},
        ];
      final (asked, url) = await open(fake, answer: (_) => 0);
      expect(asked.single, ['0 Show/E01.ts', '1 Show/E02.ts']);
      expect(url, endsWith('&index=0&play'));
    });

    test('nothing is asked where the link says which', () async {
      final (asked, url) = await open(FakeTorrServer(), link: '$_sintel&so=2');
      expect(asked, isEmpty);
      expect(url, endsWith('&index=2&play'));
    });

    test('it is asked where the torrent lacks the file of the link', () async {
      final (asked, _) = await open(FakeTorrServer(), link: '$_sintel&so=9');
      expect(asked, hasLength(1));
    });

    test('nothing is asked about the only one, or about none', () async {
      final one = FakeTorrServer()
        ..files = const [
          {'path': 'Film/poster.jpg', 'length': 10},
          {'id': 1, 'path': 'Film/Film.mp4', 'length': 1000},
        ];
      final (asked, url) = await open(one);
      expect(asked, isEmpty);
      expect(url, endsWith('&index=1&play'));

      final none = FakeTorrServer()
        ..files = const [
          {'path': 'Film/readme', 'length': 10},
          {'id': 1, 'path': 'Film/feature', 'length': 1000},
          {'id': 2, 'path': 'Film/cover', 'length': 20},
        ];
      final (askedOfNone, urlOfNone) = await open(none);
      expect(askedOfNone, isEmpty);
      expect(urlOfNone, endsWith('&index=1&play'));
    });

    test('nothing plays when nobody waits for the answer any more', () async {
      final (asked, url) = await open(FakeTorrServer(), answer: (_) => null);
      expect(asked, hasLength(1));
      expect(url, isNull);
    });

    test('nothing plays from a server that ended over the question', () async {
      final (_, url) = await open(
        FakeTorrServer(),
        answer: (service) async {
          await service.stop();
          return 2;
        },
      );
      expect(url, isNull);
    });
  });
}
