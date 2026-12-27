// A stream that plays through an extension's interceptor holds its extension
// (plan NP-05): CloudStreamRuntime.holdVideo. What leaves the extension loaded
// while its stream plays, what the person does all the same, the books when
// the engine dies, and when there is nothing to hold. Each test runs the
// client's real worker isolate, with the engine played by the rig
// (cloudstream_rig.dart), and the idle time on the rig's clock. The rig's
// engine knows a handle whatever became of its extension, so what was unloaded
// is the runtime's to tell. The test binding is there for a process-wide
// engine's client, which sets the channel's handler.
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'cloudstream_rig.dart';

/// A new handle of an interceptor of the extension at [path], as the engine
/// puts one into a link.
String _handle(CloudStreamRig rig, String path) {
  final handle = 'cs3:1f.${rig.videoHandles.length + 1}';
  rig.videoHandles[handle] = path;
  return handle;
}

/// The hold of a new stream of [id]'s.
Future<CloudStreamVideoHold> _stream(
  CloudStreamRig rig,
  ExtensionId id, {
  bool endpoint = true,
}) async => (await rig.runtime.holdVideo(
  _handle(rig, rig.pathOf(id)),
  endpoint: endpoint,
))!;

/// The paths critical memory pressure unloads now: the extensions not in use.
Future<List<String>> _unloadedByPressure(CloudStreamRig rig) async {
  await rig.heardEvents();
  final unloads = rig.unloads.length;
  final collections = rig.requestsOf('gc').length;
  rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
  // It comes once the engine has answered the last unload.
  await rig.eventually(() => rig.requestsOf('gc').length > collections);
  return rig.unloads.sublist(unloads);
}

/// [id]'s extension went from under [old], a stream that hasn't ended: it
/// holds nothing of the extension's next life, and its end takes nothing from
/// a newer stream.
Future<void> _holdsNoMore(
  CloudStreamRig rig,
  ExtensionId id,
  CloudStreamVideoHold old,
) async {
  final path = rig.pathOf(id);
  await rig.loadThroughCall(id);
  expect(await _unloadedByPressure(rig), [path], reason: 'the old stream');
  await rig.loadThroughCall(id);
  final next = await _stream(rig, id);
  old.close();
  expect(await _unloadedByPressure(rig), isEmpty, reason: 'the newer stream');
  next.close();
  expect(await _unloadedByPressure(rig), [path], reason: 'no stream');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('an extension whose stream plays is not unloaded', () {
    for (final endpoint in [true, false]) {
      final through = endpoint
          ? "through the engine's endpoint"
          : 'in a player that takes the interceptor itself';

      test('by the idle tick within an hour, $through; it is ten minutes '
          'after the stream ended', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          final b = rig.register('B');
          await rig.loadThroughCall(a);
          await rig.loadThroughCall(b);
          final stream = await _stream(rig, a, endpoint: endpoint);
          await rig.time.advance(const Duration(hours: 1));
          await rig.heardEvents();
          expect(rig.unloads, [rig.pathOf(b)]);
          stream.close();
          await rig.time.advance(const Duration(minutes: 9));
          await rig.heardEvents();
          expect(rig.unloads, hasLength(1), reason: 'used until a moment ago');
          await rig.time.advance(const Duration(minutes: 1));
          await rig.heardEvents();
          expect(rig.unloads, [rig.pathOf(b), rig.pathOf(a)]);
        });
      });

      test('by the seventh extension on a weak device, $through; it is once '
          'the stream ended', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final ids = [for (final n in 'ABCDEFGH'.split('')) rig.register(n)];
          for (final id in ids.take(6)) {
            await rig.loadThroughCall(id);
          }
          final stream = await _stream(rig, ids[0], endpoint: endpoint);
          // The others are used after it, then the seventh: the one whose
          // stream plays is the least recently used.
          for (final id in ids.skip(1).take(6)) {
            await rig.loadThroughCall(id);
          }
          await rig.heardEvents();
          expect(rig.unloads, [rig.pathOf(ids[1])]);
          stream.close();
          for (final id in ids.skip(2)) {
            await rig.loadThroughCall(id);
          }
          await rig.heardEvents();
          expect(rig.unloads, [rig.pathOf(ids[1]), rig.pathOf(ids[0])]);
        });
      });

      test('by critical memory pressure, $through; it is once the stream '
          'ended', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          final b = rig.register('B');
          await rig.loadThroughCall(a);
          await rig.loadThroughCall(b);
          final stream = await _stream(rig, a, endpoint: endpoint);
          expect(await _unloadedByPressure(rig), [rig.pathOf(b)]);
          stream.close();
          expect(await _unloadedByPressure(rig), [rig.pathOf(a)]);
        });
      });
    }

    test('while one of its two streams plays; closing one twice counts '
        'once', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final first = await _stream(rig, a);
        final second = await _stream(rig, a, endpoint: false);
        first
          ..close()
          ..close();
        expect(await _unloadedByPressure(rig), isEmpty);
        second.close();
        expect(await _unloadedByPressure(rig), [rig.pathOf(a)]);
        first.close();
        second.close();
      });
    });

    test("when a link of another extension's named it, by its file's path as "
        'the engine spells it', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final asked = rig.register('A');
        // The app joins its folder and the rest so there.
        final other = rig.register('B', path: r'C:\Sky/plugins/B.cs3');
        await rig.loadThroughCall(asked);
        await rig.loadThroughCall(other);
        final stream = await rig.runtime.holdVideo(
          _handle(rig, r'C:\Sky\plugins\B.cs3'),
          endpoint: true,
        );
        expect(await _unloadedByPressure(rig), [rig.pathOf(asked)]);
        stream!.close();
        expect(await _unloadedByPressure(rig), [rig.pathOf(other)]);
      });
    });
  });

  test("a hold has the engine's endpoint when it was asked for, and none, nor "
      'does the engine start one, when it was not; neither waits for the call '
      "that has the lane's only slot", () async {
    final rig = cloudStreamRig(lane: 1);
    await rig.run(() async {
      final a = rig.register('A');
      final busy = rig.search(a);
      final search = await rig.next('search');
      final handle = _handle(rig, rig.pathOf(a));
      final through = await rig.runtime.holdVideo(handle, endpoint: true);
      final without = await rig.runtime.holdVideo(handle, endpoint: false);
      expect(through!.endpoint!.port, CloudStreamRig.videoEndpoint.port);
      final token = CloudStreamRig.videoEndpoint.token;
      // Compared here, so that no failure prints it, nor the handle.
      expect(through.endpoint!.token == token, isTrue);
      expect('${through.endpoint} $through'.contains(token), isFalse);
      expect(without!.endpoint, isNull);
      expect(
        [
          for (final FakeRequest(:params) in rig.requestsOf('video'))
            {...params, 'handle': params['handle'] == handle},
        ],
        [
          {'handle': true, 'endpoint': true},
          {'handle': true, 'endpoint': false},
        ],
      );
      search.answer({'items': <Object?>[]});
      await busy;
    });
  });

  group('what waits for its uses to end goes ahead as the last stream '
      'ends:', () {
    test("an update, whose old version's other links can still be "
        'held', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final released = <String>[];
        final listening = rig.runtime.releasedFiles.listen(released.add);
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final old = rig.pathOf(a);
        final first = await _stream(rig, a);
        rig.register('A', version: 2, path: '/p/A@2.cs3');
        await rig.loadThroughCall(a);
        final second = await rig.runtime.holdVideo(
          _handle(rig, old),
          endpoint: true,
        );
        first.close();
        await rig.heardEvents();
        expect(rig.unloads, isEmpty);
        expect(released, isEmpty);
        second!.close();
        await rig.eventually(() => released.isNotEmpty);
        expect(rig.unloads, [old]);
        expect(released, [old]);
        await listening.cancel();
      });
    });

    test('the unload of an extension that ran out of memory', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final stream = await _stream(rig, a);
        rig.engine.emit({
          'event': 'outOfMemory',
          'plugin': rig.pathOf(a),
          'where': 'thread',
          'maxMemoryMb': 512,
        });
        await rig.heardEvents();
        await rig.heardEvents();
        expect(rig.unloads, isEmpty);
        stream.close();
        await rig.heardEvents();
        expect(rig.unloads, [rig.pathOf(a)]);
      });
    });
  });

  group('what the person does still wins:', () {
    final ways =
        <String, Future<void> Function(CloudStreamRuntime, ExtensionId)>{
          'removing the extension': (runtime, id) async =>
              runtime.unregister(id),
          'reloading it': (runtime, id) => runtime.reloadAfresh(id),
          'unloading it': (runtime, id) => runtime.unload(id),
          'switching CloudStream off': (runtime, _) =>
              runtime.setEnabled(false),
        };
    for (final MapEntry(key: what, value: act) in ways.entries) {
      test('$what lets it go while its stream plays, and that stream holds '
          'nothing from then on', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          final other = rig.register('B');
          await rig.loadThroughCall(a);
          await rig.loadThroughCall(other);
          final path = rig.pathOf(a);
          final stream = await _stream(rig, a);
          await _stream(rig, a);
          await _stream(rig, other);
          await act(rig.runtime, a);
          await rig.heardEvents();
          final all = what == 'switching CloudStream off';
          expect([
            for (final request in rig.requests)
              if (request.method case 'unloadPlugin' || 'reloadPlugin')
                request.path,
          ], unorderedEquals([path, if (all) rig.pathOf(other)]));
          await rig.runtime.setEnabled(true);
          rig.register('A');
          // Its second stream holds nothing either. The other extension's still
          // does: critical memory pressure leaves that one loaded.
          await _holdsNoMore(rig, a, stream);
        });
      });

      test('$what lets go of the old version its stream plays from '
          'too', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final released = <String>[];
          final listening = rig.runtime.releasedFiles.listen(released.add);
          final a = rig.register('A');
          await rig.loadThroughCall(a);
          final old = rig.pathOf(a);
          final stream = await _stream(rig, a);
          rig.register('A', version: 2, path: '/p/A@2.cs3');
          await rig.loadThroughCall(a);
          await rig.heardEvents();
          expect(rig.unloads, isEmpty);
          await act(rig.runtime, a);
          await rig.eventually(() => released.contains(old));
          stream.close();
          await rig.heardEvents();
          expect(rig.unloads.where((path) => path == old), hasLength(1));
          await listening.cancel();
        });
      });
    }
  });

  test('an engine that dies while a stream plays takes the hold with '
      'it', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      await rig.loadThroughCall(a);
      final stream = await _stream(rig, a);
      rig.engine.die('gone');
      await rig.eventually(() => rig.reports.isNotEmpty);
      await _holdsNoMore(rig, a, stream);
      expect(rig.starts, 2);
    });
  });

  group('there is nothing to hold, and it answers null:', () {
    test('no engine runs, and none is started for it', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        expect(await rig.runtime.holdVideo('cs3:1f.1', endpoint: true), isNull);
        expect(rig.starts, 0);
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.engine.die('gone');
        await rig.eventually(() => rig.reports.isNotEmpty);
        final handle = _handle(rig, rig.pathOf(a));
        expect(await rig.runtime.holdVideo(handle, endpoint: true), isNull);
        expect(rig.starts, 1);
      });
    });

    test('CloudStream is switched off, and its engine is not asked', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final handle = _handle(rig, rig.pathOf(a));
        await rig.runtime.setEnabled(false);
        expect(await rig.runtime.holdVideo(handle, endpoint: true), isNull);
        // Not the requests themselves: they would print the handle.
        expect(rig.requestsOf('video').length, 0);
      });
    });

    test('the runtime closed, or closes while it asks; the end of a stream it '
        'held does no harm then', () async {
      final rig = cloudStreamRig(processWide: true);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        final handle = _handle(rig, path);
        final stream = await _stream(rig, a);
        rig.held.add('video');
        rig.heldUnloads.add(path);
        final asked = rig.runtime.holdVideo(handle, endpoint: true);
        await rig.eventually(() => rig.requestsOf('video').length == 2);
        final closing = rig.runtime.close();
        // The engine outlives it, and is told to unload first: it still runs.
        final unload = await rig.next('unloadPlugin');
        rig
            .requestsOf('video')
            .last
            .answer(CloudStreamRig.videoAnswerFor(path, endpoint: true));
        expect(await asked, isNull);
        unload.answer({'unloaded': true});
        await closing;
        expect(await rig.runtime.holdVideo(handle, endpoint: true), isNull);
        stream.close();
      });
    });

    test('the engine does not know the handle, is from before it could be '
        'asked, or answers what is of no use', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        final (:port, :token) = CloudStreamRig.videoEndpoint;
        rig.held.add('video');
        const refused = 'java.lang.IllegalArgumentException';
        final answers = <String, void Function(FakeRequest)>{
          'no such handle': (video) => video.fail(refused, 'unknown handle'),
          'no such method': (video) =>
              video.fail(refused, "unknown method 'video'"),
          'nothing': (video) => video.answer(null),
          'not a map': (video) => video.answer('video'),
          'no extension': (video) =>
              video.answer({'port': port, 'token': token}),
          'no path': (video) =>
              video.answer({'plugin': 7, 'port': port, 'token': token}),
          'an extension nobody registered': (video) => video.answer(
            CloudStreamRig.videoAnswerFor('/p/Other.cs3', endpoint: true),
          ),
          'no endpoint': (video) => video.answer({'plugin': path}),
          'no token': (video) => video.answer({'plugin': path, 'port': port}),
          'a port that is no number': (video) =>
              video.answer({'plugin': path, 'port': '$port', 'token': token}),
        };
        for (final MapEntry(key: what, value: answer) in answers.entries) {
          final asked = rig.runtime.holdVideo('cs3:1f.1', endpoint: true);
          answer(await rig.next('video'));
          expect(await asked, isNull, reason: what);
        }
        expect(rig.logs.any((line) => line.contains(token)), isFalse);
        expect(await _unloadedByPressure(rig), [path], reason: 'none counted');
      });
    });

    test('the engine dies before it answers', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        rig.held.add('video');
        final handle = _handle(rig, rig.pathOf(a));
        final asked = rig.runtime.holdVideo(handle, endpoint: true);
        await rig.next('video');
        rig.engine.die('gone');
        expect(await asked, isNull);
        await rig.loadThroughCall(a);
        expect(await _unloadedByPressure(rig), [rig.pathOf(a)]);
      });
    });

    test('the engine has not answered within 5 s; what it says later counts '
        'for nothing', () async {
      const bound = Duration(seconds: 5);
      final rig = cloudStreamRig(fakeFrom: bound);
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        final handle = _handle(rig, path);
        rig.held.add('video');
        final late = <void Function(FakeRequest)>[
          (video) =>
              video.answer(CloudStreamRig.videoAnswerFor(path, endpoint: true)),
          (video) => video.fail('java.lang.IllegalStateException', 'late'),
        ];
        for (final say in late) {
          var answered = false;
          final asked = rig.runtime
              .holdVideo(handle, endpoint: true)
              .whenComplete(() => answered = true);
          final video = await rig.next('video');
          expect(rig.time.pending, contains(bound));
          await rig.time.advance(bound - const Duration(milliseconds: 1));
          expect(answered, isFalse);
          await rig.time.advance(const Duration(milliseconds: 1));
          expect(await asked, isNull);
          say(video);
          await rig.heardEvents();
        }
        expect(await _unloadedByPressure(rig), [path]);
      });
    });

    test('the extension is still reloading, though the engine has not begun '
        'to', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        rig.heldLoads.add(path);
        final reloading = rig.runtime.reloadAfresh(a);
        final load = await rig.next('reloadPlugin');
        final handle = _handle(rig, path);
        expect(await rig.runtime.holdVideo(handle, endpoint: true), isNull);
        rig.answerLoad(load);
        await reloading;
        expect(await _unloadedByPressure(rig), [path]);
      });
    });

    final gone = <String, Future<void> Function(CloudStreamRig, ExtensionId)>{
      'memory pressure unloads the extension': (rig, _) async =>
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical),
      'the extension is unloaded and loaded again': (rig, id) async {
        await rig.runtime.unload(id);
        await rig.loadThroughCall(id);
      },
      'the extension is reloaded': (rig, id) => rig.runtime.reloadAfresh(id),
      'the extension is removed': (rig, id) async => rig.runtime.unregister(id),
      'the extension is removed, added and loaded again': (rig, id) async {
        rig.runtime.unregister(id);
        rig.register('A');
        await rig.loadThroughCall(id);
      },
      'an update replaces the extension': (rig, _) async =>
          rig.register('A', version: 2, path: '/p/A@2.cs3'),
      'CloudStream is switched off': (rig, _) => rig.runtime.setEnabled(false),
      'CloudStream is switched off and on': (rig, id) async {
        await rig.runtime.setEnabled(false);
        await rig.runtime.setEnabled(true);
        await rig.loadThroughCall(id);
      },
    };
    for (final MapEntry(key: what, value: act) in gone.entries) {
      test('$what while it asks', () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          await rig.loadThroughCall(a);
          final path = rig.pathOf(a);
          rig.held.add('video');
          final asked = rig.runtime.holdVideo(
            _handle(rig, path),
            endpoint: true,
          );
          final video = await rig.next('video');
          await act(rig, a);
          // What the engine said before it was told of any of that.
          video.answer(CloudStreamRig.videoAnswerFor(path, endpoint: true));
          expect(await asked, isNull);
          await rig.runtime.setEnabled(true);
          rig.register('A');
          await rig.loadThroughCall(a);
          expect(await _unloadedByPressure(rig), [path]);
        });
      });
    }
  });

  test('neither the token nor the handle is in a toString or a log line; an '
      "engine's failure is logged by its type", () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      await rig.loadThroughCall(a);
      final token = CloudStreamRig.videoEndpoint.token;
      final handle = _handle(rig, rig.pathOf(a));
      final hold = await rig.runtime.holdVideo(handle, endpoint: true);
      expect('$hold'.contains(token), isFalse);
      expect('$hold', contains(a.label));
      rig.failing['video'] = (
        'java.lang.IllegalStateException',
        "the engine's words on $handle",
      );
      expect(await rig.runtime.holdVideo(handle, endpoint: true), isNull);
      expect(
        rig.logs.where((line) => line.contains('IllegalStateException')),
        hasLength(1),
      );
      for (final secret in [token, handle, "the engine's words"]) {
        expect(rig.logs.any((line) => line.contains(secret)), isFalse);
      }
    });
  });
}
