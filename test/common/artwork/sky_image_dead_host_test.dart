import 'dart:async';
import 'dart:io' show HttpException, RedirectException, SocketException;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show createSkyDio;
import 'package:skystream/common/artwork/sky_image_cache_manager.dart';

/// A host whose failed request held its fetch slot is left alone for a minute
/// (plan 1F, Rulings 32, 41 and 44).
///
/// `flutter_cache_manager` serves every image from one first-in, first-out queue
/// of six slots, across all hosts. Eighteen posters from a dead host, queued
/// before one poster from a live one, held the live one until all eighteen had
/// timed out: three rounds of about 31 s each at the real timeouts. After a
/// request to a host times out, with its retry, or fails in any other way but a
/// cancel after 5 s or more, the file service fails the rest of that host's
/// requests at once, so the slots go on to the images that can load. A failure
/// that is fast marks nothing: it holds a slot for no time. Time is `clock`'s,
/// and these tests move it themselves.
///
/// The hosts are `*.example`, and each says its role.
void main() {
  const url = 'https://dead.example/a.jpg';
  final t0 = DateTime(2026, 11, 4, 12);
  late _Hosts adapter;
  late SkyImageFileService images;

  /// The clock of the tests that time a request: it stands at `now`, which a
  /// host's behaviour moves on while the request is on its way.
  late DateTime now;

  setUp(() {
    adapter = _Hosts();
    images = SkyImageFileService(dio: Dio()..httpClientAdapter = adapter);
    now = t0;
  });

  /// The error of a request that times out, retry included.
  DioException timeout(RequestOptions o) => DioException.connectionTimeout(
    timeout: const Duration(seconds: 15),
    requestOptions: o,
  );

  void hostIsDead(String host) =>
      adapter.behaviour[host] = (o) => throw timeout(o);

  /// What `images.get(url)` comes to on [clock]: an answer, an error of the
  /// request, or the refusal of a host that is marked down. Whether a request
  /// went out is read from the adapter.
  Future<String> getOn(Clock clock, String url) async {
    try {
      final r = await withClock(clock, () => images.get(url));
      return 'answer ${r.statusCode}';
    } on DioException catch (e) {
      return (e.message ?? '').contains('unreachable in the last minute')
          ? 'refused ${e.type.name}'
          : 'failed ${e.type.name}';
    }
  }

  /// What `images.get(url)` comes to when the clock stands [after] past `t0`.
  Future<String> getAt(String url, [Duration after = Duration.zero]) =>
      getOn(Clock.fixed(t0.add(after)), url);

  /// What `images.get(url)` comes to on the clock that stands at `now`.
  Future<String> getNow(String url) => getOn(Clock(() => now), url);

  /// Fails each request to `dead.example` with [failure] once [took] has gone
  /// by on the clock that stands at `now`.
  void failsAfter(Duration took, Object Function(RequestOptions) failure) =>
      adapter.behaviour['dead.example'] = (o) {
        now = now.add(took);
        throw failure(o);
      };

  group('a host that timed out', () {
    test('is not asked again for a minute: its requests fail at once, with a '
        'connection error that says why, and no request goes out', () async {
      hostIsDead('dead.example');
      expect(await getAt(url), 'failed connectionTimeout');
      expect(adapter.seen, hasLength(1));
      for (final again in [
        url,
        'https://dead.example/b.jpg',
        'https://dead.example/a.jpg?w=200',
      ]) {
        expect(await getAt(again), 'refused connectionError', reason: again);
      }
      // No request went out for any of them.
      expect(adapter.seen, hasLength(1));
      // The error says which host, and for what request it was made.
      await expectLater(
        withClock(Clock.fixed(t0), () => images.get(url)),
        throwsA(
          isA<DioException>()
              .having((e) => e.type, 'type', DioExceptionType.connectionError)
              .having(
                (e) => e.message,
                'message',
                allOf(contains('dead.example'), contains('unreachable')),
              )
              .having(
                (e) => e.requestOptions.uri.toString(),
                'the request',
                url,
              ),
        ),
      );
    });

    test('is marked by its host: any path, query, scheme and port, and no '
        'other host', () async {
      hostIsDead('dead.example');
      await getAt(url);
      expect(
        [
          await getAt('http://dead.example/c.jpg'),
          await getAt('https://dead.example:8443/d.jpg?x=1#top'),
        ],
        ['refused connectionError', 'refused connectionError'],
      );
      // Another host is another host, whatever it shares of the name.
      expect(
        [
          await getAt('https://other.example/e.jpg'),
          await getAt('https://img.dead.example/f.jpg'),
          await getAt('https://dead.example.example/g.jpg'),
        ],
        ['answer 200', 'answer 200', 'answer 200'],
      );
      expect(adapter.seen, hasLength(4));
    });

    test('is tried again after 60 s, and not a moment before', () async {
      hostIsDead('dead.example');
      expect(await getAt(url), 'failed connectionTimeout');
      expect(
        await getAt(url, const Duration(seconds: 59, milliseconds: 999)),
        'refused connectionError',
      );
      expect(adapter.seen, hasLength(1));
      // At 60 s the request goes out, and fails again: the host is marked for
      // another full minute from then.
      expect(
        await getAt(url, const Duration(seconds: 60)),
        'failed connectionTimeout',
      );
      expect(adapter.seen, hasLength(2));
      expect(
        await getAt(url, const Duration(seconds: 119, milliseconds: 999)),
        'refused connectionError',
      );
      expect(
        await getAt(url, const Duration(seconds: 120)),
        'failed connectionTimeout',
      );
      expect(adapter.seen, hasLength(3));
    });

    test(
      'that answers when it is tried again is asked as any other is',
      () async {
        hostIsDead('dead.example');
        await getAt(url);
        adapter.behaviour.remove('dead.example');
        expect(await getAt(url, const Duration(seconds: 60)), 'answer 200');
        // No mark is left: the next requests go out at once, and a timeout is
        // marked afresh, from its own time.
        expect(await getAt(url, const Duration(seconds: 60)), 'answer 200');
        expect(adapter.seen, hasLength(3));
        hostIsDead('dead.example');
        expect(
          await getAt(url, const Duration(seconds: 61)),
          'failed connectionTimeout',
        );
        expect(
          await getAt(url, const Duration(seconds: 120, milliseconds: 999)),
          'refused connectionError',
        );
        expect(
          await getAt(url, const Duration(seconds: 121)),
          'failed connectionTimeout',
        );
      },
    );

    test('is cleared by an answer of any status, however late it comes: one '
        'request was on its way when another failed', () async {
      final held = Completer<int>();
      adapter.behaviour['flaky.example'] = (o) {
        if (o.path.endsWith('/slow.jpg')) return held.future;
        if (o.path.endsWith('/fails.jpg')) throw timeout(o);
        return 200;
      };
      final slow = images.get('https://flaky.example/slow.jpg');
      await pumpEventQueue();
      expect(adapter.seen, hasLength(1));
      expect(
        await getAt('https://flaky.example/fails.jpg'),
        'failed connectionTimeout',
      );
      expect(
        await getAt('https://flaky.example/next.jpg'),
        'refused connectionError',
      );
      expect(adapter.seen, hasLength(2));
      // The slow one answers, with a 404: an answer is an answer.
      held.complete(404);
      expect((await slow).statusCode, 404);
      expect(await getAt('https://flaky.example/next.jpg'), 'answer 200');
      expect(adapter.seen, hasLength(3));
    });
  });

  // A failure marks its host by the time its request held a fetch slot (1F
  // Ruling 44): a timeout, whatever its time, or any failure but a cancel that
  // took 5 s or more from its send, retry included. dio reports a connect-time
  // socket error that does not say "timed out" as a connection error, however
  // long it took (io_adapter.dart), so a lookup whose name servers never answer
  // is told by its time alone. A fast failure, of a device that is offline, a
  // refused connection or a reset, marks nothing.
  group('what marks a host', () {
    // A request that times out, after the client's own retry: it holds a fetch
    // slot for 15 s a try, which is what starves the queue (1F Rulings 32, 41).
    final timeouts = <String, Object Function(RequestOptions)>{
      'a connect timeout': (o) => DioException.connectionTimeout(
        timeout: const Duration(seconds: 15),
        requestOptions: o,
      ),
      'a send timeout': (o) => DioException.sendTimeout(
        timeout: const Duration(seconds: 15),
        requestOptions: o,
      ),
      'a receive timeout': (o) => DioException.receiveTimeout(
        timeout: const Duration(seconds: 15),
        requestOptions: o,
      ),
    };
    // Every other failure but a cancel: it marks when it took 5 s or more. A
    // lookup that fails, a connection that is refused and one that is reset fail
    // in well under a second, even with the retry, so they hold a slot for no
    // time and say nothing of the host: no network is no host down, and a blink
    // of the network is not a minute of failed posters.
    final others = <String, Object Function(RequestOptions)>{
      'a connection error': (o) => DioException.connectionError(
        requestOptions: o,
        reason: 'Connection refused',
      ),
      'a socket error': (_) => const SocketException('Failed host lookup'),
      'a connection that broke': (_) =>
          const HttpException('Connection reset by peer'),
      'a refused certificate': (o) =>
          DioException.badCertificate(requestOptions: o),
      'a redirect loop': (_) => const RedirectException('Redirect loop', []),
      'any other error': (_) => StateError('not the host'),
    };
    // A cancel is the app's, and says nothing of the host, however long it took.
    DioException cancel(RequestOptions o) =>
        DioException.requestCancelled(requestOptions: o, reason: 'cancel');

    for (final MapEntry(key: name, value: failure) in timeouts.entries) {
      test('$name marks it, whatever its time', () async {
        for (final took in [Duration.zero, const Duration(seconds: 15)]) {
          images = SkyImageFileService(dio: Dio()..httpClientAdapter = adapter);
          adapter.seen.clear();
          failsAfter(took, failure);
          expect(await getNow(url), startsWith('failed '), reason: '$took');
          expect(await getNow(url), 'refused connectionError', reason: '$took');
          expect(adapter.seen, hasLength(1), reason: '$took');
        }
      });
    }

    for (final MapEntry(key: name, value: failure) in {
      ...others,
      'a cancel': cancel,
    }.entries) {
      test('$name does not when it is fast', () async {
        adapter.behaviour['dead.example'] = (o) => throw failure(o);
        expect(await getAt(url), startsWith('failed '));
        expect(await getAt(url), startsWith('failed '));
        expect(adapter.seen, hasLength(2));
      });
    }

    // A lookup whose name servers do not answer: what dio reports for it is a
    // connection error, after as long as the lookup took.
    DioException slowLookup(RequestOptions o) => DioException.connectionError(
      requestOptions: o,
      reason: 'Failed host lookup',
      error: const SocketException('Failed host lookup'),
    );

    test('a connection error that took 5 s marks its host, for a minute from '
        'when it failed', () async {
      expect(SkyImageFileService.slowFailure, const Duration(seconds: 5));
      failsAfter(const Duration(seconds: 5), slowLookup);
      expect(await getNow(url), 'failed connectionError');
      expect(await getNow(url), 'refused connectionError');
      expect(adapter.seen, hasLength(1));
      // The request failed at 5 s past its send, and the minute runs from then.
      now = t0.add(const Duration(seconds: 64, milliseconds: 999));
      expect(await getNow(url), 'refused connectionError');
      now = t0.add(const Duration(seconds: 65));
      expect(await getNow(url), 'failed connectionError');
      expect(adapter.seen, hasLength(2));
    });

    test('a connection error that took 4.9 s does not: the host is asked '
        'again at once', () async {
      failsAfter(const Duration(seconds: 4, milliseconds: 900), slowLookup);
      expect(await getNow(url), 'failed connectionError');
      expect(await getNow(url), 'failed connectionError');
      expect(adapter.seen, hasLength(2));
    });

    for (final MapEntry(key: name, value: failure) in others.entries) {
      test('$name that took 5 s marks it too', () async {
        failsAfter(const Duration(seconds: 5), failure);
        expect(await getNow(url), startsWith('failed '));
        expect(await getNow(url), 'refused connectionError');
        expect(adapter.seen, hasLength(1));
      });
    }

    test('a cancel does not, even after 20 s', () async {
      failsAfter(const Duration(seconds: 20), cancel);
      expect(await getNow(url), 'failed cancel');
      expect(await getNow(url), 'failed cancel');
      expect(adapter.seen, hasLength(2));
    });

    test('a fast refusal and a fast reset do not: their hosts are asked again '
        'at once', () async {
      const fast = Duration(milliseconds: 300);
      for (final (host, failure) in <(String, Object Function(RequestOptions))>[
        (
          'refused.example',
          (o) => DioException.connectionError(
            requestOptions: o,
            reason: 'Connection refused',
            error: const SocketException('Connection refused'),
          ),
        ),
        (
          'reset.example',
          (_) => const SocketException('Connection reset by peer'),
        ),
      ]) {
        adapter.behaviour[host] = (o) {
          now = now.add(fast);
          throw failure(o);
        };
        expect(await getNow('https://$host/a.jpg'), startsWith('failed '));
        expect(
          await getNow('https://$host/b.jpg'),
          startsWith('failed '),
          reason: host,
        );
      }
      expect(adapter.seen, hasLength(4));
    });

    // The reviewer's probes (1F re-review), through the client the app builds,
    // one retry included: a device that is offline fails a request at once, and
    // a request that is reset on both its attempts fails as fast. Neither says
    // that the host is down, and once the network is back its next request goes.
    for (final (name, failure) in [
      ('is offline', const SocketException('Failed host lookup')),
      ('resets the connection', const HttpException('Connection reset')),
    ]) {
      test('a network that $name for one request does not keep the live host '
          'from the next', () async {
        final net = _Hosts();
        final service = SkyImageFileService(
          dio: createSkyDio(artworkHttpConfig)..httpClientAdapter = net,
        );
        net.behaviour['img.example'] = (_) => throw failure;
        await expectLater(
          service.get('https://img.example/a.jpg'),
          throwsA(isA<DioException>()),
        );
        // Both attempts were made, and the host is not marked.
        expect(net.seen, hasLength(2));
        net.behaviour.remove('img.example'); // the network is back
        final r = await service.get('https://img.example/b.jpg');
        expect([r.statusCode, net.seen.length], [200, 3]);
      });
    }

    test('an answer never does, whatever its status: a 404 or a 403 is the '
        'host talking', () async {
      const statuses = [200, 202, 304, 403, 404, 429, 500, 503];
      for (final status in statuses) {
        adapter.behaviour['dead.example'] = (_) => status;
        expect(await getAt(url), 'answer $status');
        expect(await getAt(url), 'answer $status', reason: '$status');
      }
      expect(adapter.seen, hasLength(statuses.length * 2));
    });

    test(
      'a fast failure that is no timeout leaves a mark as it was: one request '
      'was on its way when another timed out, and ends in an error of its own',
      () async {
        final held = Completer<int>();
        adapter.behaviour['dead.example'] = (o) {
          if (o.path.endsWith('/slow.jpg')) return held.future;
          throw timeout(o);
        };
        // On the clock that stands at `now`, which nothing moves: it took no
        // time at all.
        final slow = withClock(
          Clock(() => now),
          () => images.get('https://dead.example/slow.jpg'),
        ).then<Object>((_) => 'answered', onError: (Object e) => e);
        await pumpEventQueue();
        expect(await getAt(url), 'failed connectionTimeout');
        held.completeError(StateError('not the host'));
        expect(await slow, isA<DioException>());
        expect(await getAt(url), 'refused connectionError');
        expect(adapter.seen, hasLength(2));
      },
    );
  });

  // Plan 1G calls it on each change of network (1F Ruling 41): a request on a
  // network that went silent times out while the new one is already up, and the
  // host it marked is as alive as any.
  group('forgetDownHosts', () {
    test(
      'clears the mark of every host: each is asked again at once',
      () async {
        const a = 'https://a.example/1.jpg', b = 'https://b.example/1.jpg';
        hostIsDead('a.example');
        hostIsDead('b.example');
        expect(
          [await getAt(a), await getAt(b)],
          ['failed connectionTimeout', 'failed connectionTimeout'],
        );
        // The clock has not moved: both marks hold.
        expect(
          [
            await getAt('https://a.example/2.jpg'),
            await getAt('https://b.example/2.jpg'),
          ],
          ['refused connectionError', 'refused connectionError'],
        );
        expect(adapter.seen, hasLength(2));
        adapter.behaviour.clear(); // the new network is up
        images.forgetDownHosts();
        expect(
          [
            await getAt('https://a.example/2.jpg'),
            await getAt('https://b.example/2.jpg'),
          ],
          ['answer 200', 'answer 200'],
        );
      },
    );

    test('a host that times out again afterwards is marked afresh', () async {
      hostIsDead('dead.example');
      await getAt(url);
      images.forgetDownHosts();
      expect(await getAt(url), 'failed connectionTimeout');
      expect(await getAt(url), 'refused connectionError');
      expect(adapter.seen, hasLength(2));
    });

    test('with no mark to clear it does nothing', () async {
      images.forgetDownHosts();
      expect(await getAt(url), 'answer 200');
    });

    test(
      'through the cache manager, it clears the marks of its file service',
      () async {
        final cache = _cacheOver(images);
        hostIsDead('dead.example');
        expect(await getAt(url), 'failed connectionTimeout');
        expect(await getAt(url), 'refused connectionError');
        adapter.behaviour.clear();
        cache.forgetDownHosts();
        expect(await getAt(url), 'answer 200');
      },
    );

    // The case that the call is for: a request starts on a network that goes
    // silent, the connectivity change calls it, and the request times out up to
    // 15 s after, with the new network already up. A request that began before
    // the latest call never marks its host (1F Ruling 41).
    test('a request in flight when it is called times out afterwards without '
        'marking its host: the next request is sent', () async {
      final held = Completer<int>();
      late RequestOptions heldRequest;
      adapter.behaviour['flaky.example'] = (o) {
        if (o.path.endsWith('/slow.jpg')) {
          heldRequest = o;
          return held.future;
        }
        return 200;
      };
      final slow = images
          .get('https://flaky.example/slow.jpg')
          .then<Object>((_) => 'answered', onError: (Object e) => e);
      await pumpEventQueue();
      expect(adapter.seen, hasLength(1));
      images.forgetDownHosts(); // the network changed
      held.completeError(timeout(heldRequest)); // the old network times out
      expect(
        await slow,
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.connectionTimeout,
        ),
      );
      expect(await getAt('https://flaky.example/next.jpg'), 'answer 200');
      expect(adapter.seen, hasLength(2));
    });

    test('a request that began after it was called and times out marks its '
        'host, and an older one that times out later leaves that mark as it '
        'was', () async {
      final held = Completer<int>();
      late RequestOptions heldRequest;
      adapter.behaviour['flaky.example'] = (o) {
        if (o.path.endsWith('/old.jpg')) {
          heldRequest = o;
          return held.future;
        }
        throw timeout(o);
      };
      final old = images
          .get('https://flaky.example/old.jpg')
          .then<Object>((_) => 'answered', onError: (Object e) => e);
      await pumpEventQueue();
      images.forgetDownHosts();
      expect(
        await getAt('https://flaky.example/new.jpg'),
        'failed connectionTimeout',
      );
      expect(
        await getAt('https://flaky.example/again.jpg'),
        'refused connectionError',
      );
      held.completeError(timeout(heldRequest));
      expect(await old, isA<DioException>());
      // The mark is the new request's, from t0: it was not renewed by the old
      // one, and it lapses at 60 s after t0.
      expect(
        await getAt(
          'https://flaky.example/again.jpg',
          const Duration(seconds: 60),
        ),
        'failed connectionTimeout',
      );
    });

    // A lookup on the network that went away can fail slowly as well as time
    // out: the forget covers it the same way (1F Ruling 44).
    test('a slow failure that was in flight when it was called does not mark '
        'its host either', () async {
      final held = Completer<int>();
      late RequestOptions heldRequest;
      adapter.behaviour['flaky.example'] = (o) {
        if (o.path.endsWith('/slow.jpg')) {
          heldRequest = o;
          return held.future;
        }
        return 200;
      };
      final slow = withClock(
        Clock(() => now),
        () => images.get('https://flaky.example/slow.jpg'),
      ).then<Object>((_) => 'answered', onError: (Object e) => e);
      await pumpEventQueue();
      images.forgetDownHosts(); // the network changed
      now = now.add(const Duration(seconds: 10)); // the old lookup took 10 s
      held.completeError(
        DioException.connectionError(
          requestOptions: heldRequest,
          reason: 'Failed host lookup',
          error: const SocketException('Failed host lookup'),
        ),
      );
      expect(
        await slow,
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.connectionError,
        ),
      );
      expect(await getNow('https://flaky.example/next.jpg'), 'answer 200');
      expect(adapter.seen, hasLength(2));
    });

    test('each call covers the requests in flight at it: one that began before '
        'the second call does not mark either', () async {
      final held = Completer<int>();
      late RequestOptions heldRequest;
      adapter.behaviour['flaky.example'] = (o) {
        if (o.path.endsWith('/slow.jpg')) {
          heldRequest = o;
          return held.future;
        }
        return 200;
      };
      images.forgetDownHosts();
      final slow = images
          .get('https://flaky.example/slow.jpg')
          .then<Object>((_) => 'answered', onError: (Object e) => e);
      await pumpEventQueue();
      images.forgetDownHosts(); // a second change, with a request in flight
      held.completeError(timeout(heldRequest));
      expect(await slow, isA<DioException>());
      expect(await getAt('https://flaky.example/next.jpg'), 'answer 200');
    });

    test('an answer from a request that began before it was called still '
        'clears a mark', () async {
      final held = Completer<int>();
      adapter.behaviour['flaky.example'] = (o) {
        if (o.path.endsWith('/old.jpg')) return held.future;
        if (o.path.endsWith('/new.jpg')) throw timeout(o);
        return 200;
      };
      final old = images.get('https://flaky.example/old.jpg');
      await pumpEventQueue();
      images.forgetDownHosts();
      expect(
        await getAt('https://flaky.example/new.jpg'),
        'failed connectionTimeout',
      );
      expect(
        await getAt('https://flaky.example/next.jpg'),
        'refused connectionError',
      );
      held.complete(404); // the old request is answered
      expect((await old).statusCode, 404);
      expect(await getAt('https://flaky.example/next.jpg'), 'answer 200');
    });

    test('a manager whose file service is not a SkyImageFileService does '
        'nothing, and does not throw', () {
      final cache = _cacheOver(_OtherFileService());
      expect(cache.forgetDownHosts, returnsNormally);
    });
  });

  group('through the cache manager', () {
    test('the refusal is the load\'s failure, as any other error of the '
        'client is, and the file is not asked for', () async {
      hostIsDead('dead.example');
      final cache = _cacheOver(images);
      await expectLater(
        cache.getFileStream(url),
        emitsInOrder([
          emitsError(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.connectionTimeout,
            ),
          ),
          emitsDone,
        ]),
      );
      await expectLater(
        cache.getFileStream('https://dead.example/b.jpg'),
        emitsInOrder([
          emitsError(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.connectionError,
            ),
          ),
          emitsDone,
        ]),
      );
      expect(adapter.seen, hasLength(1));
    });

    // The reviewer's probe (1F final review): 18 posters from a host that
    // never answers, queued before one poster from a live host, through the
    // client the app builds (`createSkyDio(artworkHttpConfig)`: one retry).
    // Every dead attempt waits `stall` of real time and then fails as a connect
    // timeout does, standing in for the 15 s of the real client.
    test('dead posters queued ahead of a live one do not hold it up: it starts '
        'after the first dead round, not after all of them', () async {
      final probe = _DeadHostAdapter(const Duration(milliseconds: 20));
      final cache = _cacheOver(
        SkyImageFileService(
          dio: createSkyDio(artworkHttpConfig)..httpClientAdapter = probe,
        ),
      );
      addTearDown(cache.dispose);
      final dead = [
        for (var i = 0; i < 18; i++)
          cache
              .getFileStream('https://dead.example/p$i.jpg')
              .drain<void>()
              .then<void>((_) {}, onError: (Object _) {}),
      ];
      final first = await cache
          .getFileStream('https://live.example/home.jpg')
          .first;
      expect(first, isA<FileInfo>());
      // Six slots of the first round each tried twice, the retry included.
      // Without the mark, the live image waits for all 18 posters, 36 attempts,
      // and 31 or more of them are made before it starts.
      expect(
        probe.deadAttemptsBeforeLive,
        lessThanOrEqualTo(12),
        reason: 'the live image waited for more than one dead round',
      );
      await Future.wait(dead);
      // And the posters behind the first round never went out at all.
      expect(probe.deadAttempts, 12);
    }, timeout: const Timeout(Duration(seconds: 30)));
  });
}

/// A cache manager over [service], keeping nothing on disk.
SkyImageCacheManager _cacheOver(FileService service) =>
    SkyImageCacheManager.storedIn(
      repo: NonStoringObjectProvider(),
      fileSystem: MemoryCacheSystem(),
      fileService: service,
    );

/// An adapter in which each host does what the test says: a function of the
/// request that answers with a status or throws. A host that is not in
/// [behaviour] answers 200 with a body of three bytes, as an image server does.
class _Hosts implements HttpClientAdapter {
  final behaviour = <String, FutureOr<int> Function(RequestOptions)>{};
  final seen = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? requestBody,
    Future<void>? cancel,
  ) async {
    seen.add(o);
    final status = await (behaviour[o.uri.host]?.call(o) ?? 200);
    return ResponseBody(
      Stream.value(Uint8List.fromList(const [1, 2, 3])),
      status,
      headers: {
        'content-type': ['image/jpeg'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The reviewer's probe adapter: `dead.example` never answers, so each attempt
/// waits [stall] and fails as a connect timeout does; any other host answers at
/// once.
class _DeadHostAdapter implements HttpClientAdapter {
  _DeadHostAdapter(this.stall);

  final Duration stall;
  int deadAttempts = 0;

  /// How many attempts at the dead host had started when the first request to
  /// any other host arrived.
  int? deadAttemptsBeforeLive;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? requestBody,
    Future<void>? cancel,
  ) async {
    if (o.uri.host == 'dead.example') {
      deadAttempts++;
      await Future<void>.delayed(stall);
      throw DioException.connectionTimeout(timeout: stall, requestOptions: o);
    }
    deadAttemptsBeforeLive ??= deadAttempts;
    return ResponseBody(
      Stream.value(Uint8List.fromList(const [1, 2, 3])),
      200,
      headers: {
        'content-type': ['image/jpeg'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// A file service that is not the app's: a cache manager over it has no marks to
/// forget.
class _OtherFileService extends FileService {
  @override
  Future<FileServiceResponse> get(String url, {Map<String, String>? headers}) =>
      throw UnimplementedError('nothing is fetched');
}
