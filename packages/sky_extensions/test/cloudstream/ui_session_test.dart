// A CloudStream plugin's screens (plan 2F-9, Ruling 2F-50): its settings, its
// kept pop-ups, and a window the person waits on, which the engine opens by
// itself. The sessions over the runtime (v2's `extension_ui_session_test.dart`,
// ported without its widgets; Android's lent page's focus and exits are plan
// 2F-11's, Ruling 2F-75), the waiting screens,
// each open screen counted in the loaded set's policy, the apply rule, a
// screen's end counted once whatever ends it (the engine's `uiClosed`, a
// removed plugin, the switch, the engine's stop, the runtime's close), and the
// kept pop-ups' titles. Each test runs the client's real worker isolate, with
// the engine played by the rig (cloudstream_rig.dart).
//
// A window's text, a field's value, typed text, a plugin's crash and a
// pop-up's title hold [_secret] wherever a log line could catch them, and
// every test's log lines are checked for it after the test.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/cloudstream/ui/cloudstream_typed_texts.dart';
import 'package:sky_extensions/src/cloudstream/ui/cloudstream_ui_link.dart';

import 'cloudstream_rig.dart';

/// What a value a log line must never carry holds.
const _secret = 'SECRET';

/// A rig on a lane of [lane], whose log lines are checked after it closed.
CloudStreamRig _rig({int lane = 1}) {
  late final CloudStreamRig rig;
  addTearDown(() {
    for (final line in rig.logs) {
      expect(line, isNot(contains(_secret)), reason: 'a log line: $line');
    }
  });
  rig = cloudStreamRig(lane: lane);
  return rig;
}

/// The engine's `uiOpened` for screen [session] of the plugin at [path].
Map<String, Object?> _opened(int session, String path) => {
  'event': 'uiOpened',
  'session': session,
  'plugin': path,
  'why': 'waiting',
};

/// The engine's `ui` for screen [session], with [windows] bottom to top.
Map<String, Object?> _ui(
  int session,
  String path,
  List<Map<String, Object?>> windows,
) => {'event': 'ui', 'session': session, 'plugin': path, 'windows': windows};

/// The engine's `uiClosed` for screen [session].
Map<String, Object?> _closed(
  int session,
  String path, {
  String reason = 'closed',
  int actions = 0,
  String? error,
}) => {
  'event': 'uiClosed',
  'session': session,
  'plugin': path,
  'reason': reason,
  'actions': actions,
  'error': ?error,
};

/// The engine's `restartRequested` from the plugin at [path].
Map<String, Object?> _restart(String path) => {
  'event': 'restartRequested',
  'plugin': path,
};

/// Every `uiAction` the engines were sent, as v2's tests wrote them.
List<String> _actions(CloudStreamRig rig) => [
  for (final request in rig.requestsOf('uiAction'))
    '${request.params['node']} ${request.params['action']} '
        '${request.params['value']}',
];

/// Every `closeUi` the engines were sent.
List<Map<String, dynamic>> _closeUis(CloudStreamRig rig) => [
  for (final request in rig.requestsOf('closeUi')) request.params,
];

/// Every `uiAction` and `closeUi` the engines were sent, in the order they
/// came, as v2's tests wrote them.
List<String> _screenRequests(CloudStreamRig rig) => [
  for (final request in rig.requests)
    if (request.method == 'closeUi')
      'closeUi ${request.params['force']}'
    else if (request.method == 'uiAction')
      '${request.params['node']} ${request.params['action']} '
          '${request.params['value']}',
];

/// The plugins of the link-level tests, by path.
final _linkPlugins = {'/p/A.cs3': csId('A'), '/p/B.cs3': csId('B')};

/// What a reload gives in the link-level tests.
const _load = CloudStreamLoad(
  version: '1',
  providers: [],
  extractors: 0,
  took: Duration.zero,
);

/// A screens' link of its own, for the link-level tests: its opens load on
/// the engine [client] gives, its plugins are [_linkPlugins], each count it
/// is told goes to [counts], each reload to [reloads], and each line to
/// [logs].
CloudStreamUiLink _uiLink(
  Cs3Client Function() client, {
  required Map<ExtensionId, int> counts,
  List<ExtensionId>? reloads,
  List<String>? logs,
}) => CloudStreamUiLink(
  load: (id) async => (
    client: client(),
    path: '/p/${id == csId('A') ? 'A' : 'B'}.cs3',
    name: id.id,
  ),
  idOf: (path) => _linkPlugins[path],
  nameOf: (path) => _linkPlugins[path]?.id,
  failureOf: (error, id) => error is ExtensionFailure
      ? error
      : ExtensionFailed(id, '${error.runtimeType}'),
  sessionOpened: (id) => counts.update(id, (n) => n + 1, ifAbsent: () => 1),
  sessionClosed: (id) => counts.update(id, (n) => n - 1),
  reloadAfresh: (id) async {
    reloads?.add(id);
    return _load;
  },
  log: logs == null ? null : (line, {warning = false}) => logs.add(line),
);

/// The waiting screens the runtime delivers, from here to the test's end.
List<CloudStreamUiSession> _waitingScreens(CloudStreamRig rig) {
  final screens = <CloudStreamUiSession>[];
  final listening = rig.runtime.waitingScreens.listen(screens.add);
  addTearDown(listening.cancel);
  return screens;
}

/// The waiting screen the engine opens as [session] for [id], once delivered
/// to [screens].
Future<CloudStreamUiSession> _waitingScreen(
  CloudStreamRig rig,
  List<CloudStreamUiSession> screens,
  ExtensionId id,
  int session,
) async {
  rig.engine.emit(_opened(session, rig.pathOf(id)));
  await rig.eventually(() => screens.any((screen) => screen.id == session));
  return screens.lastWhere((screen) => screen.id == session);
}

/// The plugins unloaded on [engine], in order.
List<String?> _unloadsOn(FakeEngine engine) => [
  for (final request in engine.requests)
    if (request.method == 'unloadPlugin') request.path,
];

/// A screen's engine as a test plays it, for a session made through its test
/// seam: each request kept as v2's tests wrote them, and [failing] failing
/// every one while it is set.
final class _FakeUiApi implements CloudStreamUiApi {
  final sent = <String>[];
  Object? failing;

  /// While set, a click waits for it once sent, as a plugin that holds its
  /// main thread holds the action.
  Future<void>? clicksWait;

  @override
  Future<void> uiAction(
    int session,
    int node,
    String action,
    Object? value,
  ) async {
    sent.add('$node $action $value');
    if (action == 'click') await clicksWait;
    if (failing case final error?) throw error;
  }

  @override
  Future<void> closeUi(int session, {required bool force}) async {
    sent.add('closeUi $force');
    if (failing case final error?) throw error;
  }
}

void main() {
  group('the session alone, through its test seam', () {
    test('firstWindows waits for the first windows, the end, or its timeout '
        "(v2's case)", () async {
      final session = CloudStreamUiSession.test(_FakeUiApi());
      var came = false;
      unawaited(session.firstWindows().then((_) => came = true));
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(came, isFalse);
      session.receive({
        'event': 'ui',
        'session': 1,
        'windows': [uiWindow('Hi', kind: 'dialog')],
      });
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(came, isTrue);
      await CloudStreamUiSession.test(_FakeUiApi())
          .firstWindows(timeout: const Duration(milliseconds: 10));
      final ending = CloudStreamUiSession.test(_FakeUiApi());
      final ended = ending.firstWindows();
      ending.receive({'event': 'uiClosed', 'session': 1, 'reason': 'nothing'});
      await ended.timeout(const Duration(seconds: 1));
    });

    test('its end is told once: a later uiClosed is ignored, and so is '
        'every event and request after it', () async {
      final api = _FakeUiApi();
      final session = CloudStreamUiSession.test(
        api,
        windows: [CloudStreamUiWindow.fromJson(uiWindow('Hi'))],
      );
      var told = 0;
      session.addListener(() => told++);
      session
        ..receive({'event': 'uiClosed', 'session': 2, 'reason': 'error'})
        ..receive({'event': 'uiClosed', 'session': 1, 'reason': 'closed'})
        ..receive({'event': 'uiClosed', 'session': 1, 'reason': 'unloaded'})
        ..receive({
          'event': 'ui',
          'session': 1,
          'windows': [uiWindow('Late')],
        })
        ..receive({'event': 'restartRequested'});
      await session.done.timeout(const Duration(seconds: 1));
      expect(session.closedReason, 'closed');
      expect(session.windows, isEmpty);
      expect(session.restartRequested, isFalse);
      expect(told, 1);
      session.type(3, 'x');
      await session.act(2, 'click');
      await session.close();
      await session.close(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(api.sent, isEmpty);
      expect(session.actionsSent, 0);
    });

    test('Close sends the text being typed before closeUi, after an earlier '
        'action too, even when the engine ends the screen at once', () async {
      final api = _FakeUiApi();
      final session = CloudStreamUiSession.test(api);
      await session.act(2, 'click');
      session.type(4, '$_secret abc');
      final closing = session.close(force: true);
      session.receive({'event': 'uiClosed', 'session': 1, 'reason': 'closed'});
      await closing;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(api.sent, ['2 click null', '4 text $_secret abc', 'closeUi true']);
      expect(session.actionsSent, 2);
    });

    test('a window that comes up as it closes is a question: it is no more on '
        'its way out, but for a force close, or asked again', () async {
      Map<String, Object?> window(String id, int node) =>
          uiWindow(id, id: id, root: node);
      final session = CloudStreamUiSession.test(_FakeUiApi());
      void shows(List<Map<String, Object?>> windows) =>
          session.receive({'event': 'ui', 'session': 1, 'windows': windows});
      shows([window('w1', 1)]);
      await session.closeAll();
      shows([window('w1', 1)]);
      expect(session.closing, isTrue, reason: 'the same window');
      shows([window('w1', 1), window('w2', 2)]);
      expect(session.closing, isFalse);

      await session.closeAll();
      shows([window('w1', 1), window('w2', 2), window('w3', 3)]);
      expect(session.closing, isTrue, reason: 'held up once');

      await session.act(3, 'click');
      await session.closeAll();
      final more = [for (var n = 1; n < 6; n++) window('w$n', n)];
      shows(more.sublist(0, 4));
      expect(session.closing, isFalse, reason: 'it was used in between');
      await session.close(force: true);
      shows(more);
      expect(session.closing, isTrue);
    });

    test('a request that fails untyped is kept as the plugin\'s failure, by '
        'its type alone; it never throws', () async {
      final api = _FakeUiApi()..failing = StateError('gone $_secret');
      final session = CloudStreamUiSession.test(api, plugin: csId('A'));
      await session.act(2, 'click');
      expect(
        session.error,
        isA<ExtensionFailed>()
            .having(
              (f) => f.message,
              'message',
              'the screen could not be reached (StateError)',
            )
            .having((f) => f.extension, 'extension', csId('A')),
      );
      api.failing = null;
      await session.close(force: true);
      expect(session.error, isNotNull, reason: 'a close clears nothing');
      await session.act(3, 'click');
      expect(session.error, isNull);
      expect(api.sent, ['2 click null', 'closeUi true', '3 click null']);
    });

    test("a page's focus goes to the engine uncounted, and focus leaving it "
        "comes back by node (v2's case; Ruling 2F-75)", () async {
      final api = _FakeUiApi();
      final session = CloudStreamUiSession.test(api, id: 5);
      addTearDown(session.dispose);
      final exits = <({int node, String direction})>[];
      session.pageExits.listen(exits.add);
      session
        ..focusPage(7, forward: false)
        ..blurPage(7)
        ..focusPage(7, forward: null);
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(api.sent, ['7 focus false', '7 blur null', '7 focus null']);
      expect(session.actionsSent, 0);
      session
        ..receive({
          'event': 'pageFocusExit',
          'session': 5,
          'node': 7,
          'direction': 'down',
        })
        ..receive({
          'event': 'pageFocusExit',
          'session': 6,
          'node': 7,
          'direction': 'up',
        })
        ..receive({'event': 'pageFocusExit', 'session': 5, 'node': 8});
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(exits, [
        (node: 7, direction: 'down'),
        (node: 8, direction: 'forward'),
      ]);
    });

    test("a page's focus waits for no action the plugin holds; once the "
        'screen has ended, no focus is sent and no exit comes', () async {
      final api = _FakeUiApi();
      final held = Completer<void>();
      api.clicksWait = held.future;
      final session = CloudStreamUiSession.test(api);
      addTearDown(session.dispose);
      final exits = <({int node, String direction})>[];
      session.pageExits.listen(exits.add);
      final clicking = session.act(2, 'click');
      session.focusPage(7, forward: true);
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(api.sent, ['2 click null', '7 focus true']);
      held.complete();
      await clicking;
      session
        ..receive({'event': 'uiClosed', 'session': 1, 'reason': 'closed'})
        ..focusPage(7, forward: true)
        ..blurPage(7)
        ..receive({'event': 'pageFocusExit', 'session': 1, 'node': 7});
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(api.sent, ['2 click null', '7 focus true']);
      expect(exits, isEmpty);
      expect(session.actionsSent, 1);
    });

    test('disposed, done completes and the session hears nothing more, '
        'without throwing', () async {
      final session = CloudStreamUiSession.test(_FakeUiApi());
      var told = 0;
      session
        ..addListener(() => told++)
        ..dispose();
      await session.done.timeout(const Duration(seconds: 1));
      await session.firstWindows().timeout(const Duration(seconds: 1));
      session
        ..receive({
          'event': 'ui',
          'session': 1,
          'windows': [uiWindow('Late')],
        })
        ..receive({'event': 'uiClosed', 'session': 1});
      expect(told, 0);
      expect(session.closedReason, 'closed', reason: 'its end still counts');
    });
  });

  group("the session, as v2's (over the runtime)", () {
    test('the first windows of a settings screen may come before the engine '
        'answers, and reach its session; its plugin loads first', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        expect((session.id, session.plugin, session.name), (1, a, 'A'));
        expect(session.windows.single.root.text, 'Early');
        expect(session.closed, isFalse);
        expect(session.closedReason, isNull);
        expect(
          [
            for (final request in rig.requests)
              if (request.method != 'hello') request.method,
          ],
          ['loadPlugin', 'openSettings'],
        );
        expect(rig.requestsOf('openSettings').single.params, {
          'path': rig.pathOf(a),
        });
        expect(rig.scheduler.calls, isEmpty, reason: 'no call on the lane');
      });
    });

    test("pageFocusExit reaches the screen it names on its own engine, and "
        "a page's focus goes to that engine uncounted: a settings screen that "
        'ends after it reloads nothing (Ruling 2F-75)', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final session = await rig.runtime.openSettings(a);
        final exits = <({int node, String direction})>[];
        session.pageExits.listen(exits.add);
        rig.engine
          ..emit({
            'event': 'pageFocusExit',
            'session': 2,
            'node': 7,
            'direction': 'up',
          })
          ..emit({
            'event': 'pageFocusExit',
            'session': 1,
            'node': 7,
            'direction': 'left',
          });
        await rig.heardEvents();
        await rig.settle();
        expect(exits, [(node: 7, direction: 'left')]);
        session
          ..focusPage(7, forward: true)
          ..blurPage(7);
        await rig.eventually(() => rig.requestsOf('uiAction').length == 2);
        expect(_actions(rig), ['7 focus true', '7 blur null']);
        expect(rig.requestsOf('uiAction').first.params['session'], 1);
        expect(session.actionsSent, 0);
        rig.engine.emit(_closed(1, path));
        await session.done.timeout(const Duration(seconds: 5));
        await rig.settle();
        expect(rig.requestsOf('reloadPlugin'), isEmpty);
      });
    });

    test("Support's screen opens like a settings one, its first windows "
        'heard however early', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final session = await rig.runtime.openPopups(a);
        expect((session.id, session.plugin), (1, a));
        expect(session.windows.single.root.text, 'Kept');
        expect(rig.requestsOf('openPopups').single.params, {
          'path': rig.pathOf(a),
        });
        expect(rig.loads, [rig.pathOf(a)], reason: 'loaded already');
      });
    });

    test('a screen the engine opened by itself is heard from its uiOpened on, '
        'and ends on uiClosed', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        final screens = _waitingScreens(rig);
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        final session = await _waitingScreen(rig, screens, a, 9);
        expect((session.id, session.plugin, session.name), (9, a, 'A'));
        expect(session.windows, isEmpty);
        rig.engine.emit(_ui(9, path, [uiWindow('$_secret Pick a server')]));
        await rig.eventually(() => session.windows.isNotEmpty);
        expect(session.windows.single.root.text, '$_secret Pick a server');
        rig.engine.emit(_closed(9, path));
        await session.done.timeout(const Duration(seconds: 5));
        expect(session.closed, isTrue);
        expect(session.closedReason, 'closed');
        expect(session.windows, isEmpty);
      });
    });

    test("other screens' events are left alone, and uiClosed closes this one "
        "with the plugin's crash", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final session = await rig.runtime.openSettings(a);
        var told = 0;
        session.addListener(() => told++);
        rig.engine
          ..emit(_ui(6, path, [uiWindow('Other')]))
          ..emit(_closed(6, path));
        await rig.heardEvents();
        expect(session.windows.single.root.text, 'Early');
        expect(session.closed, isFalse);
        expect(told, 0);
        rig.engine.emit(
          _closed(
            1,
            path,
            reason: 'error',
            error:
                'NullPointerException: '
                '$_secret',
          ),
        );
        await session.done.timeout(const Duration(seconds: 5));
        expect(
          (session.closed, session.closedReason, session.closedError),
          (true, 'error', 'NullPointerException: $_secret'),
        );
        expect(session.windows, isEmpty);
        expect(told, 1);
      });
    });

    test('its windows run bottom to top: Back closes the top one, and Close '
        'dismisses them all at once', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        rig.engine.emit(
          _ui(1, rig.pathOf(a), [
            uiWindow('Sheet'),
            uiWindow('Alert', id: 'w2', root: 11, kind: 'alert'),
          ]),
        );
        await rig.heardEvents();
        expect([for (final window in session.windows) window.id], ['w1', 'w2']);
        expect(
          [for (final window in session.windows) window.kind],
          ['sheet', 'alert'],
        );
        await session.close();
        await session.close(force: true);
        expect(_actions(rig), ['11 close null']);
        expect(_closeUis(rig), [
          {'session': 1, 'force': true},
        ]);
        expect(session.closed, isFalse, reason: 'the engine ends it');
      });
    });

    test('the actions vocabulary: each goes to the engine as uiAction with '
        "its value, and only the person's changes count", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        await session.act(2, 'click');
        await session.act(2, 'longClick');
        await session.act(3, 'check', true);
        await session.act(4, 'text', '$_secret-abc');
        await session.act(4, 'submit');
        await session.act(5, 'select', 1);
        await session.act(6, 'slide', 30);
        await session.act(7, 'focus', true);
        await session.act(7, 'blur');
        await session.act(1, 'close', 'force');
        expect(
          [for (final r in rig.requestsOf('uiAction')) r.params],
          [
            {'session': 1, 'node': 2, 'action': 'click'},
            {'session': 1, 'node': 2, 'action': 'longClick'},
            {'session': 1, 'node': 3, 'action': 'check', 'value': true},
            {
              'session': 1,
              'node': 4,
              'action': 'text',
              'value': '$_secret-abc',
            },
            {'session': 1, 'node': 4, 'action': 'submit'},
            {'session': 1, 'node': 5, 'action': 'select', 'value': 1},
            {'session': 1, 'node': 6, 'action': 'slide', 'value': 30},
            {'session': 1, 'node': 7, 'action': 'focus', 'value': true},
            {'session': 1, 'node': 7, 'action': 'blur'},
            {'session': 1, 'node': 1, 'action': 'close', 'value': 'force'},
          ],
        );
        expect(
          session.actionsSent,
          7,
          reason: "closing and a page's focus are not the person's changes",
        );
        expect(session.error, isNull);
      });
    });

    test(
      'text being typed reaches the extension before the next action',
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final session = await rig.runtime.openSettings(a);
          session.type(4, '$_secret-abc');
          await session.act(9, 'click');
          expect(_actions(rig), ['4 text $_secret-abc', '9 click null']);
          expect(session.actionsSent, 2);
        });
      },
    );

    test('text is sent once the person pauses, only the last of it', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        session
          ..type(4, '$_secret-a')
          ..type(4, '$_secret-ab');
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(_actions(rig), isEmpty);
        await Future<void>.delayed(const Duration(milliseconds: 350));
        await rig.eventually(() => _actions(rig).isNotEmpty);
        await rig.settle();
        expect(_actions(rig), ['4 text $_secret-ab']);
      });
    });

    test('Close goes at once, even while an action waits on the plugin; '
        'Back waits for it', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        rig.held.add('uiAction');
        final click = session.act(2, 'click');
        final held = await rig.next('uiAction');
        final back = session.close();
        await rig.settle();
        expect(rig.requestsOf('uiAction'), [held], reason: 'Back waits');
        await session.close(force: true);
        expect(_closeUis(rig), [
          {'session': 1, 'force': true},
        ]);
        expect(held.answered, isFalse);
        rig.held.remove('uiAction');
        held.answer({'done': true});
        await click;
        await back;
        expect(_actions(rig), ['2 click null', '1 close null']);
      });
    });

    test('Close sends the text being typed first, then closeUi, after an '
        'earlier action too', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        await session.act(2, 'click');
        session.type(4, '$_secret-abc');
        await session.close(force: true);
        expect(_screenRequests(rig), [
          '2 click null',
          '4 text $_secret-abc',
          'closeUi true',
        ]);
        expect(session.actionsSent, 2);
      });
    });

    test('with an action held by the plugin, Close still sends the text '
        'being typed before closeUi, and waits for neither', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        rig.held.add('uiAction');
        final click = session.act(2, 'click');
        final held = await rig.next('uiAction');
        session.type(4, '$_secret-abc');
        await session.close(force: true);
        expect(_screenRequests(rig), [
          '2 click null',
          '4 text $_secret-abc',
          'closeUi true',
        ]);
        expect(held.answered, isFalse, reason: 'Close did not wait for it');
        rig.held.remove('uiAction');
        for (final request in rig.requestsOf('uiAction')) {
          request.answer({'done': true});
        }
        await click;
        expect(session.actionsSent, 2);
      });
    });

    test(
      "a restart the extension asks for is noted; another plugin's is not",
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final b = rig.register('B');
          final session = await rig.runtime.openSettings(a);
          rig.engine.emit(_restart(rig.pathOf(b)));
          await rig.heardEvents();
          expect(session.restartRequested, isFalse);
          rig.engine.emit(_restart(rig.pathOf(a)));
          await rig.heardEvents();
          expect(session.restartRequested, isTrue);
        });
      },
    );

    test('a failed action is reported, typed, later ones still go, and only '
        'real actions count', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        var told = 0;
        session.addListener(() => told++);
        rig.failing['uiAction'] = (
          'java.lang.IllegalArgumentException',
          'node 3 is gone $_secret',
        );
        await session.act(3, 'click');
        expect(
          session.error,
          isA<ExtensionFailed>()
              .having((f) => f.message, 'message', 'node 3 is gone $_secret')
              .having((f) => f.extension, 'extension', a),
        );
        expect(told, 1);
        expect(
          rig.logs,
          contains(
            '${a.label}: an action on its screen failed '
            '(java.lang.IllegalArgumentException)',
          ),
        );
        rig.failing.remove('uiAction');
        await session.act(4, 'check', true);
        expect(told, 2, reason: 'the error went');
        await session.close();
        expect(_actions(rig), ['3 click null', '4 check true', '1 close null']);
        expect(session.actionsSent, 2);
        expect(session.error, isNull);
      });
    });

    test(
      'firstWindows waits for the first windows, the end, or its timeout',
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final path = rig.pathOf(a);
          rig.openWindows['openSettings'] = [];
          final first = await rig.runtime.openSettings(a);
          expect(first.windows, isEmpty);
          var came = false;
          unawaited(first.firstWindows().then((_) => came = true));
          await rig.settle();
          expect(came, isFalse);
          rig.engine.emit(
            _ui(first.id, path, [uiWindow('Hi', kind: 'dialog')]),
          );
          await rig.eventually(() => came);
          await first.firstWindows().timeout(const Duration(milliseconds: 50));
          final second = await rig.runtime.openSettings(a);
          var ended = false;
          unawaited(second.firstWindows().then((_) => ended = true));
          await rig.settle();
          expect(ended, isFalse);
          rig.engine.emit(_closed(second.id, path, reason: 'nothing'));
          await rig.eventually(() => ended);
          final third = await rig.runtime.openSettings(a);
          final watch = Stopwatch()..start();
          await third.firstWindows(timeout: const Duration(milliseconds: 50));
          expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
          expect(third.windows, isEmpty);
          expect(third.closed, isFalse);
        });
      },
    );

    test('the closed reasons: each the engine gives is kept, and none reads '
        'as closed', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        final screens = _waitingScreens(rig);
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        const reasons = [
          'closed',
          'restart',
          'replaced',
          'nothing',
          'error',
          'unloaded',
        ];
        for (var i = 0; i < reasons.length; i++) {
          await _waitingScreen(rig, screens, a, 20 + i);
          rig.engine.emit(_closed(20 + i, path, reason: reasons[i]));
        }
        final last = await _waitingScreen(rig, screens, a, 30);
        rig.engine.emit({'event': 'uiClosed', 'session': 30, 'plugin': path});
        await last.done.timeout(const Duration(seconds: 5));
        expect(
          [for (final screen in screens) screen.closedReason],
          [...reasons, 'closed'],
        );
      });
    });
  });

  group('waiting screens', () {
    test('waitingScreens delivers a session for uiOpened, and none for a '
        'settings or pop-ups screen the app opened', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final screens = _waitingScreens(rig);
        final settings = await rig.runtime.openSettings(a);
        final support = await rig.runtime.openPopups(a);
        await rig.heardEvents();
        expect(screens, isEmpty);
        final waiting = await _waitingScreen(rig, screens, a, 7);
        await rig.heardEvents();
        expect(screens, [waiting]);
        expect(waiting, isNot(anyOf(same(settings), same(support))));
      });
    });

    test('a uiOpened for a screen the app already holds is not delivered '
        'twice', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final screens = _waitingScreens(rig);
        final settings = await rig.runtime.openSettings(a);
        final path = rig.pathOf(a);
        rig.engine
          ..emit(_opened(7, path))
          ..emit(_opened(7, path))
          ..emit(_opened(settings.id, path));
        await rig.heardEvents();
        expect([for (final screen in screens) screen.id], [7]);
      });
    });

    test(
      "a cancelled person call force-closes its plugin's waiting screens "
      "alone: not its settings screen, nor another plugin's screen",
      () async {
        final rig = _rig(lane: 2);
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final b = rig.register('B');
          final screens = _waitingScreens(rig);
          final settings = await rig.runtime.openSettings(a);
          await rig.loadThroughCall(b);
          final scope = CallScope();
          final call = failureOf(rig.search(a, method: 'load', scope: scope));
          final search = await rig.next('load', path: rig.pathOf(a));
          final waitingA = await _waitingScreen(rig, screens, a, 7);
          final waitingB = await _waitingScreen(rig, screens, b, 8);
          scope.cancel();
          expect(await call, isA<ExtensionCancelled>());
          expect((await rig.next('cancel')).params, {'id': search.id});
          expect((await rig.next('closeUi')).params, {
            'session': 7,
            'force': true,
          });
          await rig.settle();
          expect(_closeUis(rig), hasLength(1));
          expect(
            (settings.closed, waitingA.closed, waitingB.closed),
            (false, false, false),
            reason: 'each ends as the engine then says',
          );
        });
      },
    );

    test("a given-up call that is no person's (a search) closes no waiting "
        'screen, which come only from person calls: the one a load of the '
        'same plugin holds stays (Ruling 2F-96)', () async {
      final rig = _rig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final screens = _waitingScreens(rig);
        final load = rig.search(a, method: 'load');
        final loading = await rig.next('load');
        final waiting = await _waitingScreen(rig, screens, a, 1);
        final scope = CallScope();
        final search = failureOf(rig.search(a, scope: scope));
        final searching = await rig.next('search');
        scope.cancel();
        expect(await search, isA<ExtensionCancelled>());
        expect((await rig.next('cancel')).params, {'id': searching.id});
        await rig.settle();
        expect(_closeUis(rig), isEmpty);
        expect(waiting.closed, isFalse);
        expect(loading.answered, isFalse, reason: 'the load runs on');
        loading.answer({'name': 'x'});
        expect(await load, {'name': 'x'});
      });
    });

    test("a given-up person call closes its plugin's waiting screens once no "
        'other person call of that plugin is in flight on that engine '
        '(Ruling 2F-96)', () async {
      final rig = _rig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final screens = _waitingScreens(rig);
        final detailsScope = CallScope();
        final details = failureOf(
          rig.search(a, method: 'load', scope: detailsScope),
        );
        await rig.next('load');
        final linksScope = CallScope();
        final links = failureOf(
          rig.search(
            a,
            method: 'loadLinks',
            priority: CallPriority.sources,
            engineBound: const Duration(seconds: 30),
            scope: linksScope,
          ),
        );
        await rig.next('loadLinks');
        final waiting = await _waitingScreen(rig, screens, a, 1);
        detailsScope.cancel();
        expect(await details, isA<ExtensionCancelled>());
        await rig.next('cancel');
        await rig.settle();
        expect(_closeUis(rig), isEmpty, reason: 'its loadLinks may hold it');
        linksScope.cancel();
        expect(await links, isA<ExtensionCancelled>());
        expect((await rig.next('closeUi')).params, {
          'session': 1,
          'force': true,
        });
        await rig.settle();
        expect(_closeUis(rig), hasLength(1));
        expect(waiting.closed, isFalse, reason: 'it ends as the engine says');
      });
    });

    test('a screen the engine opened for a plugin not registered is closed at '
        'once, and not delivered', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        final screens = _waitingScreens(rig);
        await rig.loadThroughCall(a);
        rig.engine.emit(
          _opened(5, '/data/cloudstream/plugins/gone/$_secret.cs3'),
        );
        expect((await rig.next('closeUi')).params, {
          'session': 5,
          'force': true,
        });
        await rig.heardEvents();
        expect(screens, isEmpty);
        expect(
          rig.logs,
          contains(
            'the CloudStream engine opened a screen for a plugin not '
            'registered; it was closed',
          ),
        );
      });
    });
  });

  group("in use: each open screen counts in the policy", () {
    test('an open waiting screen keeps its plugin in use, even once the call '
        'it came with has ended: the idle tick leaves it, and unloads it once '
        'the screen ends', () async {
      final rig = _rig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        final screens = _waitingScreens(rig);
        await rig.loadThroughCall(b);
        final call = rig.search(a);
        final search = await rig.next('search', path: rig.pathOf(a));
        final session = await _waitingScreen(rig, screens, a, 7);
        search.answer({'items': <Object?>[]});
        await call;
        await rig.time.advance(const Duration(minutes: 11));
        await rig.eventually(() => rig.unloads.isNotEmpty);
        await rig.settle();
        expect(rig.unloads, [rig.pathOf(b)], reason: "A's screen holds it");
        rig.engine.emit(_closed(7, rig.pathOf(a)));
        await session.done.timeout(const Duration(seconds: 5));
        await rig.time.advance(const Duration(minutes: 9));
        await rig.settle();
        expect(rig.unloads, [rig.pathOf(b)], reason: 'idle from its end');
        await rig.time.advance(const Duration(minutes: 2));
        await rig.eventually(() => rig.unloads.length == 2);
        expect(rig.unloads, [rig.pathOf(b), rig.pathOf(a)]);
      });
    });

    for (final method in ['openSettings', 'openPopups']) {
      test('$method: the screen counts from before its load ends, so nothing '
          'unloads its plugin between its load and its screen, nor while it '
          'is open; memory pressure unloads it once it ends', () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final path = rig.pathOf(a);
          rig.held.add(method);
          final opening = method == 'openSettings'
              ? rig.runtime.openSettings(a)
              : rig.runtime.openPopups(a);
          final open = await rig.next(method);
          expect(rig.loads, [path]);
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.settle();
          expect(rig.unloads, isEmpty, reason: 'between its load and screen');
          rig.engine.emit(_ui(1, path, [uiWindow('$_secret first')]));
          open.answer({'session': 1});
          final session = await opening;
          expect(session.windows.single.root.text, '$_secret first');
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.settle();
          expect(rig.unloads, isEmpty, reason: 'while it is open');
          rig.engine.emit(_closed(1, path));
          await session.done.timeout(const Duration(seconds: 5));
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.eventually(() => rig.unloads.isNotEmpty);
          expect(rig.unloads, [path]);
        });
      });
    }

    test(
      'an open that fails gives its count back and fails typed: the '
      "engine's refusal, a plugin that fails to load, and the switch off",
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A');
          final b = rig.register('B');
          rig.failing['openSettings'] = (
            'dev.akash.cs3engine.ui.EngineRefusal',
            'A.cs3 has no settings screen',
          );
          expect(
            await failureOf(rig.runtime.openSettings(a)),
            isA<ExtensionFailed>()
                .having(
                  (f) => f.message,
                  'message',
                  'A.cs3 has no settings screen',
                )
                .having((f) => f.ownWords, 'ownWords', isNull),
          );
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.eventually(() => rig.unloads.isNotEmpty);
          expect(rig.unloads, [rig.pathOf(a)], reason: 'its count is back');
          rig.loadErrors[rig.pathOf(b)] = (
            'java.lang.RuntimeException',
            'gone',
          );
          expect(
            await failureOf(rig.runtime.openPopups(b)),
            isA<ExtensionFailed>().having((f) => f.message, 'message', 'gone'),
          );
          expect(rig.requestsOf('openPopups'), isEmpty);
          await rig.runtime.setEnabled(false);
          final before = rig.requests.length;
          expect(
            await failureOf(rig.runtime.openSettings(a)),
            isA<ExtensionCancelled>(),
          );
          await rig.settle();
          expect(rig.requests, hasLength(before));
          expect(
            rig.logs.where((line) => line.contains('could not')),
            isEmpty,
            reason: 'no count given back twice',
          );
        });
      },
    );

    test('an open the engine never answers is given up at its 1-minute '
        'backstop, with no cancel for the engine; a screen that still opens is '
        'closed, and the plugin is in use until then', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        rig.held.add('openSettings');
        final opening = failureOf(rig.runtime.openSettings(a));
        var ended = false;
        unawaited(opening.then((_) => ended = true));
        final open = await rig.next('openSettings');
        await rig.time.advance(const Duration(seconds: 59));
        await rig.settle();
        expect(ended, isFalse);
        await rig.time.advance(const Duration(seconds: 1));
        expect(
          await opening,
          isA<ExtensionTimedOut>().having(
            (f) => f.after,
            'after',
            const Duration(minutes: 1),
          ),
        );
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.settle();
        expect(rig.unloads, isEmpty, reason: 'the engine still opens it');
        expect(rig.requestsOf('cancel'), isEmpty);
        open.answer({'session': 1});
        expect((await rig.next('closeUi')).params, {
          'session': 1,
          'force': true,
        });
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.isNotEmpty);
        expect(rig.unloads, [rig.pathOf(a)]);
      });
    });

    test('an open given up on holds its plugin no longer than the engine it '
        'was asked of runs', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        rig.held.add('openSettings');
        final scope = CallScope();
        final opening = failureOf(rig.runtime.openSettings(a, scope: scope));
        await rig.next('openSettings');
        scope.cancel();
        expect(await opening, isA<ExtensionCancelled>());
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        await rig.loadThroughCall(a);
        expect(rig.engine.number, 2);
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.isNotEmpty);
        expect(rig.requestsOf('closeUi'), isEmpty);
      });
    });

    // The engine's order: it ends the screen, then fails the open.
    test('an open whose screen the engine ends as showing nothing fails as '
        'that; one that fails for another reason, or beside such an end of '
        "another plugin's, doesn't", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final b = rig.register('B');
        rig.held.addAll(['openSettings', 'openPopups']);
        Future<ExtensionFailure> opened(
          String method,
          List<(ExtensionId, String)> ends,
        ) async {
          final failed = failureOf(
            method == 'openSettings'
                ? rig.runtime.openSettings(a)
                : rig.runtime.openPopups(a),
          );
          final open = await rig.next(method);
          var session = 5;
          for (final (id, reason) in ends) {
            rig.engine.emit(_closed(session++, rig.pathOf(id), reason: reason));
          }
          open.fail('java.lang.IllegalStateException', 'A.cs3 showed none');
          return failed;
        }

        for (final method in ['openSettings', 'openPopups']) {
          expect(
            await opened(method, [(a, 'nothing')]),
            isA<ExtensionShowedNothing>(),
            reason: method,
          );
        }
        for (final ends in [
          [(a, 'error')],
          [(b, 'nothing')],
          [(a, 'nothing'), (a, 'error')],
          <(ExtensionId, String)>[],
        ]) {
          expect(
            await opened('openSettings', ends),
            allOf(isA<ExtensionFailed>(), isNot(isA<ExtensionShowedNothing>())),
            reason: '$ends',
          );
        }
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.isNotEmpty);
      });
    });

    test('a plugin removed while its open awaits the engine: the screen the '
        'engine still opens is closed, the open fails cancelled, and its count '
        'is given back', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        rig.held.add('openSettings');
        final opening = failureOf(rig.runtime.openSettings(a));
        final open = await rig.next('openSettings');
        rig.runtime.unregister(a);
        await rig.eventually(() => rig.unloads.length == 1);
        open.answer({'session': 1});
        expect(await opening, isA<ExtensionCancelled>());
        expect((await rig.next('closeUi')).params, {
          'session': 1,
          'force': true,
        });
        rig.runtime.register(rig.source('A', hasSettings: true));
        await rig.loadThroughCall(a);
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.length == 2);
        expect(rig.unloads, [rig.pathOf(a), rig.pathOf(a)]);
      });
    });

    test('CloudStream switched off while an open awaits the engine: the '
        'screen the engine still opens is closed, the open fails cancelled, '
        'and its count is given back', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        rig.held.add('openSettings');
        final opening = failureOf(rig.runtime.openSettings(a));
        final open = await rig.next('openSettings');
        await rig.runtime.setEnabled(false);
        open.answer({'session': 1});
        expect(await opening, isA<ExtensionCancelled>());
        expect((await rig.next('closeUi')).params, {
          'session': 1,
          'force': true,
        });
        await rig.runtime.setEnabled(true);
        await rig.loadThroughCall(a);
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.length == 2);
        expect(rig.unloads, [rig.pathOf(a), rig.pathOf(a)]);
      });
    });
  });

  group("an open's early events", () {
    test(
      'an early uiClosed reaches the new screen too: it is born ended, '
      'its count given back, and with no change it applies nothing',
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final path = rig.pathOf(a);
          rig.held.add('openSettings');
          final opening = rig.runtime.openSettings(a);
          final open = await rig.next('openSettings');
          rig.engine
            ..emit(_ui(1, path, [uiWindow('Early')]))
            ..emit(_closed(1, path, reason: 'nothing'));
          await rig.heardEvents();
          open.answer({'session': 1});
          final session = await opening;
          expect(session.closedReason, 'nothing');
          expect(session.windows, isEmpty);
          await session.done.timeout(const Duration(seconds: 5));
          rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
          await rig.eventually(() => rig.unloads.isNotEmpty);
          expect(rig.unloads, [path]);
          expect(rig.requestsOf('reloadPlugin'), isEmpty);
        });
      },
    );

    test("an open keeps, for its screen, only the last ui of each session not "
        "yet known, that session's uiClosed and the plugin's restart: a long "
        'wait keeps a bounded amount', () async {
      final rig = _rig();
      await rig.run(() async {
        final client = await Cs3Client.start(dataDir: '/data/cs3/early');
        addTearDown(client.close);
        final counts = <ExtensionId, int>{};
        final link = _uiLink(() => client, counts: counts);
        rig.held.add('openSettings');
        final opening = link.openSettings(csId('A'));
        final open = await rig.next('openSettings');
        for (var i = 0; i < 50; i++) {
          link
            ..onEvent(client, _ui(1, '/p/A.cs3', [uiWindow('$_secret $i')]))
            ..onEvent(client, _ui(9, '/p/A.cs3', [uiWindow('$_secret $i')]))
            ..onEvent(client, _restart('/p/A.cs3'));
        }
        link
          ..onEvent(client, _closed(9, '/p/A.cs3'))
          ..onEvent(client, _closed(9, '/p/A.cs3', reason: 'error'));
        expect(link.earlyEventsKept, 4, reason: 'ui 1, ui 9, its end, restart');
        open.answer({'session': 1});
        final session = await opening;
        expect(session.windows.single.root.text, '$_secret 49');
        expect(session.restartRequested, isTrue);
        expect(session.closed, isFalse);
        expect(link.earlyEventsKept, 0);
        expect(counts, {csId('A'): 1});
        await link.close();
        expect(counts, {csId('A'): 0});
      });
    });

    test("a ui an open heard that can't be read never takes the place of one "
        'that can: the screen opens with the good windows, as a live screen '
        'keeps its last', () async {
      final rig = _rig();
      await rig.run(() async {
        final client = await Cs3Client.start(dataDir: '/data/cs3/unread');
        addTearDown(client.close);
        final link = _uiLink(
          () => client,
          counts: <ExtensionId, int>{},
          logs: rig.logs,
        );
        rig.held.add('openSettings');
        final opening = link.openSettings(csId('A'));
        final open = await rig.next('openSettings');
        final unreadable = _ui(1, '/p/A.cs3', [
          {'id': 'w1', 'kind': 'sheet'},
        ]);
        link
          ..onEvent(client, _ui(1, '/p/A.cs3', [uiWindow('$_secret good')]))
          ..onEvent(client, unreadable);
        expect(link.earlyEventsKept, 1);
        open.answer({'session': 1});
        final session = await opening;
        expect(session.windows.single.root.text, '$_secret good');
        bool unread(String line) => line.contains('could not be read');
        expect(rig.logs.where(unread), isEmpty);
        link.onEvent(client, unreadable);
        expect(
          session.windows.single.root.text,
          '$_secret good',
          reason: 'a live screen keeps its last windows',
        );
        expect(rig.logs.where(unread), hasLength(1));
        await link.close();
      });
    });

    test(
      'of what an open heard twice before its answer, the first uiClosed '
      'and the first restart win, as a live screen would keep them',
      () async {
        final rig = _rig();
        await rig.run(() async {
          final client = await Cs3Client.start(dataDir: '/data/cs3/first');
          addTearDown(client.close);
          final counts = <ExtensionId, int>{};
          final reloads = <ExtensionId>[];
          final link = _uiLink(
            () => client,
            counts: counts,
            reloads: reloads,
            logs: rig.logs,
          );
          rig.held.add('openSettings');
          final opening = link.openSettings(csId('A'));
          final open = await rig.next('openSettings');
          link
            ..onEvent(client, _ui(1, '/p/A.cs3', [uiWindow('$_secret w')]))
            ..onEvent(client, _restart('/p/A.cs3'))
            ..onEvent(client, _closed(1, '/p/A.cs3', reason: 'replaced'))
            ..onEvent(
              client,
              _closed(1, '/p/A.cs3', reason: 'error', error: '$_secret crash'),
            )
            ..onEvent(client, _restart('/p/A.cs3'));
          open.answer({'session': 1});
          final session = await opening;
          expect(session.closedReason, 'replaced');
          expect(session.closedError, isNull);
          expect(session.restartRequested, isTrue);
          expect(reloads, [
            csId('A'),
          ], reason: 'its restart applies at its end');
          expect(counts, {csId('A'): 0});
          await link.close();
        });
      },
    );
  });

  group('the apply rule', () {
    test('a settings screen that ends after the person acted reloads its '
        'plugin afresh, and the new load reaches loads', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final heard = <(ExtensionId, CloudStreamLoad)>[];
        final listening = rig.runtime.loads.listen(heard.add);
        addTearDown(listening.cancel);
        final session = await rig.runtime.openSettings(a);
        await rig.eventually(() => heard.length == 1);
        await session.act(2, 'check', true);
        rig.engine.emit(_closed(session.id, rig.pathOf(a), actions: 1));
        expect((await rig.next('reloadPlugin')).params, {
          'path': rig.pathOf(a),
          'url': 'https://repo.test/A.cs3',
        });
        await rig.eventually(() => heard.length == 2);
        expect([for (final (id, _) in heard) id], [a, a]);
        expect(heard.last.$2.hasSettings, isTrue);
        expect(
          rig.logs,
          contains('${a.label}: its settings changed, so it reloads'),
        );
      });
    });

    test('one that ends with no action reloads nothing', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        rig.engine.emit(_closed(session.id, rig.pathOf(a)));
        await session.done.timeout(const Duration(seconds: 5));
        await rig.settle();
        expect(rig.requestsOf('reloadPlugin'), isEmpty);
      });
    });

    test('a restart the plugin asked for reloads it, with no action', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final session = await rig.runtime.openSettings(a);
        rig.engine
          ..emit(_restart(path))
          ..emit(_closed(session.id, path, reason: 'restart'));
        await rig.next('reloadPlugin');
        expect((session.actionsSent, session.restartRequested), (0, true));
      });
    });

    test(
      "a screen the engine ends for a restart reloads it, the plugin's own "
      'request heard or not: that of an updated one names its old file',
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final session = await rig.runtime.openSettings(a);
          rig.engine.emit(
            _closed(session.id, rig.pathOf(a), reason: 'restart'),
          );
          await rig.next('reloadPlugin');
          expect((session.actionsSent, session.restartRequested), (0, false));
        });
      },
    );

    test(
      'a restart the plugin asks for before the engine answers its open '
      "is the screen's, and applies at its end; another plugin's is not",
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A', hasSettings: true);
          final b = rig.register('B');
          final path = rig.pathOf(a);
          rig.held.add('openSettings');
          var opening = rig.runtime.openSettings(a);
          var open = await rig.next('openSettings');
          rig.engine
            ..emit(_restart(rig.pathOf(b)))
            ..emit(_ui(1, path, [uiWindow('Early')]));
          open.answer({'session': 1});
          final first = await opening;
          expect(first.restartRequested, isFalse);
          rig.engine.emit(_closed(1, path, reason: 'replaced'));
          await first.done.timeout(const Duration(seconds: 5));
          opening = rig.runtime.openSettings(a);
          open = await rig.next('openSettings');
          rig.engine
            ..emit(_ui(2, path, [uiWindow('Early')]))
            ..emit(_restart(path));
          open.answer({'session': 2});
          final second = await opening;
          expect(second.restartRequested, isTrue);
          rig.engine.emit(_closed(2, path, reason: 'restart'));
          await rig.next('reloadPlugin');
          await rig.settle();
          expect(rig.requestsOf('reloadPlugin'), hasLength(1));
        });
      },
    );

    test('a waiting screen reloads nothing, whatever the person did', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        final screens = _waitingScreens(rig);
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        final session = await _waitingScreen(rig, screens, a, 7);
        await session.act(2, 'click');
        rig.engine
          ..emit(_restart(path))
          ..emit(_closed(7, path, reason: 'restart', actions: 1));
        await session.done.timeout(const Duration(seconds: 5));
        await rig.settle();
        expect((session.actionsSent, session.restartRequested), (1, true));
        expect(rig.requestsOf('reloadPlugin'), isEmpty);
      });
    });

    test('a pop-ups screen reloads nothing, whatever the person did', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        final path = rig.pathOf(a);
        final session = await rig.runtime.openPopups(a);
        await session.act(2, 'click');
        rig.engine
          ..emit(_restart(path))
          ..emit(_closed(session.id, path, reason: 'restart', actions: 1));
        await session.done.timeout(const Duration(seconds: 5));
        await rig.settle();
        expect((session.actionsSent, session.restartRequested), (1, true));
        expect(rig.requestsOf('reloadPlugin'), isEmpty);
      });
    });

    test("a reload that fails is logged by the plugin's label", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final session = await rig.runtime.openSettings(a);
        await session.act(2, 'click');
        rig.loadErrors[path] = ('java.lang.RuntimeException', 'it broke');
        rig.engine.emit(_closed(session.id, path, actions: 1));
        await rig.next('reloadPlugin');
        const line = 'was not reloaded after its settings changed (error)';
        await rig.eventually(() => rig.logs.any((l) => l.contains(line)));
        expect(rig.logs, contains('${a.label} $line'));
      });
    });

    test('a settings screen that ended unloaded reloads nothing: its plugin '
        'was removed, or CloudStream switched off', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final b = rig.register('B', hasSettings: true);
        final first = await rig.runtime.openSettings(a);
        await first.act(2, 'click');
        rig.runtime.unregister(a);
        expect(first.closedReason, 'unloaded');
        final second = await rig.runtime.openSettings(b);
        await second.act(2, 'click');
        await rig.runtime.setEnabled(false);
        expect(second.closedReason, 'unloaded');
        await rig.settle();
        expect(rig.requestsOf('reloadPlugin'), isEmpty);
      });
    });
  });

  group('the ways out of a screen (6D-R9, 6D-R10)', () {
    // Each end as it comes: the engine's word, or, for `forced`, ours.
    const reasons = [
      'closed',
      'restart',
      'replaced',
      'nothing',
      'error',
      'unloaded',
      'forced',
    ];
    for (final acted in [false, true]) {
      test('each end of a settings screen, ${acted ? 'after' : 'without'} an '
          'action: it says why, gives its count back, and reloads once when '
          'there is something to apply', () async {
        final rig = _rig();
        await rig.run(() async {
          for (final reason in reasons) {
            final id = rig.register('On$reason', hasSettings: true);
            final path = rig.pathOf(id);
            final session = await rig.runtime.openSettings(id);
            expect(session.reload, isNull, reason: reason);
            if (acted) await session.act(2, 'click');
            // What a listener finds as it hears of the end.
            final heard = <(String?, bool)>[];
            session.addListener(() {
              if (session.closed) {
                heard.add((session.closedReason, session.reload != null));
              }
            });
            switch (reason) {
              case 'forced':
                session.forceEnd();
              case 'restart':
                rig.engine
                  ..emit(_restart(path))
                  ..emit(_closed(session.id, path, reason: reason));
              default:
                rig.engine.emit(_closed(session.id, path, reason: reason));
            }
            await session.done.timeout(const Duration(seconds: 5));
            final applies =
                reason == 'restart' || (acted && reason != 'unloaded');
            expect(heard, [(reason, applies)]);
            await session.reload?.timeout(const Duration(seconds: 5));
            expect(rig.runtime.reloads(id), applies ? 1 : 0, reason: reason);
            expect(
              [
                for (final request in rig.requestsOf('reloadPlugin'))
                  if (request.path == path) path,
              ],
              hasLength(applies ? 1 : 0),
              reason: reason,
            );
            // Nothing uses it any more, so that it can go.
            rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
            await rig.eventually(() => rig.unloads.contains(path));
          }
        });
      });
    }

    test('closeAll closes as the author meant it, and waits for no action the '
        'plugin still holds; what was typed goes first', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        rig.held.addAll(['uiAction', 'closeUi']);
        unawaited(session.act(2, 'click'));
        session.type(4, 'typed');
        var told = 0;
        session.addListener(() => told++);
        var answered = false;
        unawaited(session.closeAll().then((_) => answered = true));
        expect((session.closing, session.closed, told), (true, false, 1));
        final close = await rig.next('closeUi');
        expect(close.params, {'session': session.id, 'force': false});
        expect(_screenRequests(rig), [
          '2 click null',
          '4 text typed',
          'closeUi false',
        ]);
        // The engine never answers it, and ends the screen: that is enough.
        rig.engine.emit(_closed(session.id, rig.pathOf(a), actions: 2));
        await session.done.timeout(const Duration(seconds: 5));
        await rig.eventually(() => answered);
        expect(session.closing, isFalse);
        await session.reload!.timeout(const Duration(seconds: 5));
        await session.closeAll();
        expect(_closeUis(rig), hasLength(1), reason: 'it has ended');
      });
    });

    test('a forced end needs no word of the engine, and its late words change '
        "nothing: the plugin's other screen still holds it", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final screens = _waitingScreens(rig);
        final settings = await rig.runtime.openSettings(a);
        final waiting = await _waitingScreen(rig, screens, a, 7);
        rig.held.addAll(['uiAction', 'closeUi']);
        // Not the person's change, and never answered.
        settings.focusPage(3, forward: true);
        var told = 0;
        settings
          ..addListener(() => told++)
          ..forceEnd();
        expect((settings.closedReason, settings.windows.length), ('forced', 0));
        expect((settings.reload, told), (null, 1));
        await settings.done.timeout(const Duration(seconds: 5));
        final close = await rig.next('closeUi');
        expect(close.params, {'session': settings.id, 'force': true});

        close.fail('java.lang.IllegalStateException', 'it hangs');
        rig.engine
          ..emit(_ui(settings.id, path, [uiWindow('Late')]))
          ..emit(_restart(path))
          ..emit(_closed(settings.id, path, reason: 'error', actions: 9))
          ..emit(_closed(settings.id, path));
        await rig.heardEvents();
        settings.forceEnd();
        expect((settings.closedReason, settings.closedError), ('forced', null));
        expect((settings.error, settings.windows.length), (null, 0));
        expect((settings.restartRequested, told), (false, 1));
        expect(settings.reload, isNull);
        expect(rig.requestsOf('reloadPlugin'), isEmpty);

        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.settle();
        expect(rig.unloads, isEmpty, reason: 'its waiting screen holds it');
        waiting.forceEnd();
        expect(waiting.reload, isNull, reason: 'a waiting screen saves none');
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.isNotEmpty);
        expect(rig.unloads, [path]);
      });
    });

    test('what was being typed as a screen is forced shut is sent, and '
        'applies', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        session
          ..type(4, 'typed')
          ..forceEnd();
        await rig.next('closeUi');
        expect(_screenRequests(rig), ['4 text typed', 'closeUi true']);
        await session.reload!.timeout(const Duration(seconds: 5));
        expect(rig.runtime.reloads(a), 1);
      });
    });

    test("a forced end with the engine's worker gone is one end too, and its "
        'reload ends', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        await session.act(2, 'click');
        // The runtime hasn't heard of it yet.
        rig.engine.crashWorker();
        session.forceEnd();
        expect(session.closedReason, 'forced');
        await session.reload!
            .then<void>((_) {}, onError: (Object _) {})
            .timeout(const Duration(seconds: 5));
        await rig.eventually(() => rig.workerErrors.isNotEmpty);
        await rig.settle();
        expect(session.closedReason, 'forced');
        // It starts again, and nothing holds it.
        await rig.runtime.load(a);
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.isNotEmpty);
      });
    });

    test('a reload that fails is a failure the screen hands on, counted '
        'nowhere', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final session = await rig.runtime.openSettings(a);
        await session.act(2, 'click');
        rig.loadErrors[path] = ('java.lang.RuntimeException', 'it broke');
        rig.engine.emit(_closed(session.id, path, actions: 1));
        await session.done.timeout(const Duration(seconds: 5));
        final failure = await failureOf(session.reload!);
        expect(failure, isA<ExtensionFailed>());
        expect(failure.message, 'it broke');
        expect(rig.runtime.reloads(a), 0);
      });
    });

    test('what was done in a screen that ended unloaded applies with the '
        "plugin's next load, which counts as a reload, once", () async {
      final rig = _rig();
      await rig.run(() async {
        for (final acted in [true, false]) {
          final a = rig.register('A', hasSettings: true);
          final session = await rig.runtime.openSettings(a);
          if (acted) await session.act(2, 'click');
          // Its file went, and is there again.
          rig.runtime.unregister(a);
          expect((session.closedReason, session.reload), ('unloaded', null));
          expect(rig.runtime.reloads(a), acted ? 0 : 1);
          rig.register('A', hasSettings: true);
          await rig.runtime.load(a);
          expect(rig.runtime.reloads(a), 1);
          rig.runtime.unregister(a);
        }
      });
    });

    test('kept pop-ups open with a scope as settings do: its cancel ends the '
        'wait while the plugin loads, and while they open', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.heldLoads.add(rig.pathOf(a));
        final loading = CallScope();
        final first = failureOf(rig.runtime.openPopups(a, scope: loading));
        final load = await rig.next('loadPlugin');
        loading.cancel();
        expect(await first, isA<ExtensionCancelled>());
        rig.answerLoad(load);

        rig.held.add('openPopups');
        final opening = CallScope();
        final second = failureOf(rig.runtime.openPopups(a, scope: opening));
        final open = await rig.next('openPopups');
        opening.cancel();
        expect(await second, isA<ExtensionCancelled>());
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        // The screen it still opens goes.
        open.answer({'session': 4});
        expect((await rig.next('closeUi')).params, {
          'session': 4,
          'force': true,
        });
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.isNotEmpty);
      });
    });

    test('what the person typed is in nothing the plugin says after: its '
        'crash, why it no longer loads, its failure row', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final session = await rig.runtime.openSettings(a);
        session.type(4, _secret);
        await session.act(2, 'click');
        rig.loadErrors[path] = (
          'java.lang.RuntimeException',
          'no account for "$_secret" there',
        );
        rig.engine.emit(
          _closed(
            session.id,
            path,
            reason: 'error',
            actions: 2,
            error: 'bad input: $_secret',
          ),
        );
        await session.done.timeout(const Duration(seconds: 5));
        bool tells(String text) => text.contains(_secret);
        expect(session.closedWords, startsWith('bad input: '));
        expect(tells(session.closedWords!), isFalse);
        final failure = await failureOf(session.reload!);
        expect(failure.message, startsWith('no account for '));
        expect(tells(failure.message), isFalse);
        await rig.eventually(() => rig.failures.rows.isNotEmpty);
        expect(
          [for (final row in rig.failures.rows) tells(row.message)],
          [false],
        );
        expect(rig.logs.any(tells), isFalse);
      });
    });

    test('what the person typed is not in why the engine stopped, which can '
        "quote any plugin's lines", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final session = await rig.runtime.openSettings(a);
        await session.act(4, 'text', _secret);
        rig.engine.die('exited with 1: no account for $_secret');
        await rig.eventually(() => rig.reports.isNotEmpty);
        expect(rig.reports.single.contains('no account for'), isTrue);
        expect(rig.reports.single.contains(_secret), isFalse);
        expect(rig.logs.any((line) => line.contains(_secret)), isFalse);
      });
    });
  });

  group('what was typed (CloudStreamTypedTexts)', () {
    test("a password counts at any length, another field's text only when it "
        'can be one: the words a person needs stay', () {
      final typed = CloudStreamTypedTexts();
      expect(typed.without('as it is'), 'as it is');
      typed
        ..note(1, 2, '3', password: false)
        ..note(1, 3, 'on', password: false)
        ..note(1, 4, 'true', password: false)
        ..note(1, 5, 'https://films.test/list?u=ann', password: false)
        ..note(1, 6, 'ann-of-green', password: false)
        ..note(1, 7, '77', password: true);
      expect(
        typed.without('HTTP 403 on Connection, true: films.test is down'),
        'HTTP 403 on Connection, true: films.test is down',
      );
      final told = typed.without('at films.test/list?u=ann: ann-of-green, 77.');
      expect(told, startsWith('at films.test'));
      expect(
        [
          for (final text in ['u=ann', 'ann-of-green', '77'])
            told.contains(text),
        ],
        [false, false, false],
      );
      expect('$typed', 'CloudStreamTypedTexts');
    });

    test('the first letters of a longer text go with it, and with the field '
        'emptied; a password shown as text stays one', () {
      final typed = CloudStreamTypedTexts()
        ..note(1, 4, 'a', password: true)
        ..note(1, 4, 'ab', password: true)
        ..note(1, 4, 'abcdef', password: true);
      expect(
        typed.without('a cab said abcdef').startsWith('a cab said '),
        isTrue,
      );
      expect(typed.without('a cab said abcdef').contains('abcdef'), isFalse);
      typed
        ..note(1, 5, '77', password: true)
        ..note(1, 5, ' ', password: true);
      expect(typed.without('77 of 77'), '77 of 77');
      typed.note(1, 5, '78', password: false);
      expect(typed.without('78 of 78').contains('78'), isFalse);
    });

    test('a field is one for a password as its window shows it', () {
      final session = CloudStreamUiSession.test(
        _FakeUiApi(),
        windows: [
          CloudStreamUiWindow.fromJson(const {
            'id': 'w1',
            'kind': 'dialog',
            'root': {
              'id': 1,
              'kind': 'column',
              'children': [
                {
                  'id': 2,
                  'kind': 'row',
                  'children': [
                    {'id': 3, 'kind': 'field', 'input': 'password'},
                  ],
                },
                {'id': 4, 'kind': 'field', 'input': 'number'},
              ],
            },
          }),
        ],
      );
      unawaited(session.act(3, 'text', '77'));
      unawaited(session.act(4, 'text', '3'));
      session.receive({
        'event': 'uiClosed',
        'session': 1,
        'reason': 'error',
        'error': 'HTTP 403 for 77',
      });
      expect(session.closedWords, 'HTTP 403 for $kRedactedPlaceholder');
    });
  });

  group("a screen's end, counted once", () {
    test('a later uiClosed for a screen already ended is ignored: the '
        "plugin's other screen still holds it", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final screens = _waitingScreens(rig);
        final settings = await rig.runtime.openSettings(a);
        final waiting = await _waitingScreen(rig, screens, a, 7);
        rig.engine
          ..emit(_closed(settings.id, path))
          ..emit(_closed(settings.id, path, reason: 'unloaded'));
        await rig.heardEvents();
        expect(settings.closedReason, 'closed');
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.settle();
        expect(rig.unloads, isEmpty, reason: 'its waiting screen holds it');
        expect(waiting.closed, isFalse);
      });
    });

    test("a removed plugin's screens end unloaded at once, whether or not the "
        "engine's uiClosed comes, and a later one is ignored", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final screens = _waitingScreens(rig);
        final settings = await rig.runtime.openSettings(a);
        final waiting = await _waitingScreen(rig, screens, a, 7);
        var told = 0;
        settings.addListener(() => told++);
        rig.runtime.unregister(a);
        expect(
          (settings.closedReason, waiting.closedReason),
          ('unloaded', 'unloaded'),
        );
        await Future.wait([settings.done, waiting.done])
            .timeout(const Duration(seconds: 5));
        expect(told, 1);
        await rig.eventually(() => rig.unloads.isNotEmpty);
        rig.engine
          ..emit(_closed(settings.id, path, reason: 'unloaded'))
          ..emit(_closed(7, path));
        await rig.heardEvents();
        expect(
          (settings.closedReason, waiting.closedReason),
          ('unloaded', 'unloaded'),
        );
        expect(told, 1);
        expect(rig.logs.where((line) => line.contains('could not')), isEmpty);
      });
    });

    test("a switched-off CloudStream's screens end unloaded at once", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final settings = await rig.runtime.openSettings(a);
        await rig.runtime.setEnabled(false);
        expect(settings.closedReason, 'unloaded');
        await settings.done.timeout(const Duration(seconds: 5));
        expect(rig.unloads, [rig.pathOf(a)]);
        rig.engine.emit(_closed(settings.id, rig.pathOf(a)));
        await rig.heardEvents();
        expect(settings.closedReason, 'unloaded');
      });
    });
  });

  group("the engine's stop and the runtime's close", () {
    test('when the engine stops, its screens end unloaded and done '
        'completes; their counts go back to zero, and nothing reaches the next '
        'engine for an old screen', () async {
      final rig = _rig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final b = rig.register('B');
        final screens = _waitingScreens(rig);
        final settings = await rig.runtime.openSettings(a);
        await settings.act(2, 'click');
        await rig.loadThroughCall(b);
        final waiting = await _waitingScreen(rig, screens, b, 7);
        rig.engine.die('engine exited with code 1');
        await Future.wait([settings.done, waiting.done])
            .timeout(const Duration(seconds: 5));
        expect(
          (settings.closedReason, waiting.closedReason),
          ('unloaded', 'unloaded'),
        );
        expect(settings.windows, isEmpty);
        await rig.loadThroughCall(a);
        await rig.loadThroughCall(b);
        final next = rig.engine;
        expect(next.number, 2);
        await settings.act(3, 'click');
        settings.type(4, '$_secret-typed');
        await settings.close();
        await settings.close(force: true);
        await waiting.close(force: true);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect([
          for (final request in next.requests) request.method,
        ], isNot(anyOf(contains('uiAction'), contains('closeUi'))));
        expect(settings.actionsSent, 1, reason: 'nothing counted after');
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => _unloadsOn(next).length == 2);
        expect(
          _unloadsOn(next),
          unorderedEquals([rig.pathOf(a), rig.pathOf(b)]),
          reason: 'no screen holds them',
        );
        expect(rig.requestsOf('reloadPlugin'), isEmpty);
      });
    });

    test("the runtime's close ends every screen unloaded, done completes, "
        'and nothing more is sent or delivered', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final screens = _waitingScreens(rig);
        final settings = await rig.runtime.openSettings(a);
        final waiting = await _waitingScreen(rig, screens, a, 7);
        final engine = rig.engine;
        await rig.runtime.close();
        expect(
          (settings.closedReason, waiting.closedReason),
          ('unloaded', 'unloaded'),
        );
        await Future.wait([settings.done, waiting.done])
            .timeout(const Duration(seconds: 5));
        final sent = engine.requests.length;
        await settings.act(2, 'click');
        await settings.close(force: true);
        await waiting.close();
        await rig.settle();
        expect(engine.requests, hasLength(sent));
        expect(await rig.runtime.waitingScreens.toList(), isEmpty);
        expect(await rig.runtime.popupTitles.toList(), isEmpty);
        expect(
          await failureOf(rig.runtime.openSettings(a)),
          isA<ExtensionCancelled>(),
        );
        expect(rig.requestsOf('reloadPlugin'), isEmpty);
      });
    });

    test("each engine's screens are its own, whatever the order of an old "
        "engine's stop and a new one's start: the new engine's screen 1 takes "
        "nothing of the old one's", () async {
      final rig = _rig();
      await rig.run(() async {
        final old = await Cs3Client.start(dataDir: '/data/cs3/old');
        addTearDown(old.close);
        final young = await Cs3Client.start(dataDir: '/data/cs3/young');
        addTearDown(young.close);
        final counts = <ExtensionId, int>{};
        final link = _uiLink(() => young, counts: counts);
        final screens = <CloudStreamUiSession>[];
        link.waitingScreens.listen(screens.add);
        link
          ..onEvent(old, _opened(1, '/p/A.cs3'))
          ..onEvent(young, _opened(1, '/p/A.cs3'))
          ..onEvent(young, _opened(1, '/p/A.cs3'));
        await rig.eventually(() => screens.length == 2);
        await rig.settle();
        expect(screens, hasLength(2), reason: 'each once');
        final [first, second] = screens;
        expect(counts, {csId('A'): 2});
        link
          ..onEvent(young, _ui(1, '/p/A.cs3', [uiWindow('young')]))
          ..onEvent(old, _ui(1, '/p/A.cs3', [uiWindow('old')]));
        expect(first.windows.single.root.text, 'old');
        expect(second.windows.single.root.text, 'young');
        link.engineStopped(old);
        expect(first.closedReason, 'unloaded');
        expect(second.closed, isFalse);
        expect(counts, {csId('A'): 1});
        link.onEvent(young, _closed(1, '/p/A.cs3'));
        expect(second.closedReason, 'closed');
        expect(counts, {csId('A'): 0});
        await link.close();
      });
    });

    test("the link's close ends every screen unloaded, once, and gives back "
        "every count, an open under way's too; nothing more is sent", () async {
      final rig = _rig();
      await rig.run(() async {
        final client = await Cs3Client.start(dataDir: '/data/cs3/ui');
        addTearDown(client.close);
        final a = csId('A');
        final b = csId('B');
        final byPath = {'/p/A.cs3': a, '/p/B.cs3': b};
        final counts = <ExtensionId, int>{};
        final reloads = <ExtensionId>[];
        final link = CloudStreamUiLink(
          load: (id) async => (
            client: client,
            path: '/p/${id == a ? 'A' : 'B'}.cs3',
            name: 'N',
          ),
          idOf: (path) => byPath[path],
          nameOf: (path) => byPath[path] == null ? null : 'N',
          failureOf: (error, id) => error is ExtensionFailure
              ? error
              : ExtensionFailed(id, '${error.runtimeType}'),
          sessionOpened: (id) =>
              counts.update(id, (n) => n + 1, ifAbsent: () => 1),
          sessionClosed: (id) => counts.update(id, (n) => n - 1),
          reloadAfresh: (id) async {
            reloads.add(id);
            return _load;
          },
        );
        final events = client.events.listen((e) => link.onEvent(client, e));
        addTearDown(events.cancel);
        await link.engineStarted(client);
        final screens = <CloudStreamUiSession>[];
        link.waitingScreens.listen(screens.add);
        link.onEvent(client, _opened(40, '/p/A.cs3'));
        await rig.eventually(() => screens.isNotEmpty);
        final waiting = screens.single;
        final settings = await link.openSettings(b);
        expect(settings.windows.single.root.text, 'Early');
        rig.held.add('openPopups');
        final opening = failureOf(link.openPopups(a));
        final open = await rig.next('openPopups');
        await settings.act(1, 'click');
        expect(counts, {a: 2, b: 1});
        await link.close();
        expect(
          (waiting.closedReason, settings.closedReason),
          ('unloaded', 'unloaded'),
        );
        await Future.wait([waiting.done, settings.done])
            .timeout(const Duration(seconds: 5));
        expect(counts, {a: 1, b: 0}, reason: 'the open under way holds one');
        open.answer({'session': 2});
        expect(await opening, isA<ExtensionCancelled>());
        expect(counts, {a: 0, b: 0});
        link.onEvent(client, _closed(40, '/p/A.cs3'));
        link.onEvent(client, _opened(41, '/p/A.cs3'));
        await settings.act(2, 'click');
        await settings.close(force: true);
        await rig.settle();
        expect(counts, {a: 0, b: 0});
        expect(screens, [waiting]);
        expect(reloads, isEmpty, reason: 'an unloaded screen applies nothing');
        expect(_actions(rig), ['1 click null']);
        expect(_closeUis(rig), isEmpty);
        expect(
          await failureOf(link.openSettings(b)),
          isA<ExtensionCancelled>(),
        );
        expect(counts, {a: 0, b: 0});
        expect(await link.waitingScreens.toList(), isEmpty);
      });
    });
  });

  group("kept pop-ups", () {
    test("what came of a pop-up is logged in the engine's own words alone: "
        'any other word logs as other', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        await rig.loadThroughCall(a);
        final path = rig.pathOf(a);
        rig.engine
          ..emit({'event': 'popupDropped', 'plugin': path, 'reason': _secret})
          ..emit({
            'event': 'popupEscaped',
            'plugin': path,
            'why': '${_secret}word',
          })
          ..emit({'event': 'popupDropped', 'plugin': path, 'reason': 'page'})
          ..emit({'event': 'popupEscaped', 'plugin': path, 'why': 'thread'});
        await rig.heardEvents();
        expect(rig.logs.where((line) => line.contains('a pop-up')), [
          '${a.label} had a pop-up dropped (other)',
          '${a.label} had a pop-up show outside the app (other)',
          '${a.label} had a pop-up dropped (page)',
          '${a.label} had a pop-up show outside the app (thread)',
        ]);
      });
    });

    test("popupTitles gives a plugin's kept pop-ups' titles as they change; a "
        "dead engine's go empty, and so do a removed plugin's", () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        final heard = <String>[];
        final listening = rig.runtime.popupTitles.listen(
          (titles) => heard.add('${titles.$1.id}: ${titles.$2.join(', ')}'),
        );
        addTearDown(listening.cancel);
        await rig.loadThroughCall(a);
        await rig.loadThroughCall(b);
        final pathA = rig.pathOf(a);
        final pathB = rig.pathOf(b);
        rig.engine
          ..emit({'event': 'popupKept', 'plugin': pathA, 'title': _secret})
          ..emit({
            'event': 'popups',
            'plugin': pathA,
            'titles': ['$_secret new', '$_secret old'],
          })
          ..emit({
            'event': 'popups',
            'plugin': pathB,
            'titles': ['$_secret b'],
          })
          ..emit({
            'event': 'popups',
            'plugin': '/elsewhere/X.cs3',
            'titles': ['x'],
          })
          ..emit({'event': 'popupDropped', 'plugin': pathA, 'reason': 'page'})
          ..emit({'event': 'popupEscaped', 'plugin': pathB, 'why': 'thread'})
          ..emit({'event': 'popups', 'plugin': pathB, 'titles': <String>[]});
        await rig.heardEvents();
        expect(heard, [
          '${a.id}: $_secret new, $_secret old',
          '${b.id}: $_secret b',
          '${b.id}: ',
        ]);
        expect(
          rig.logs,
          containsAll([
            '${a.label} kept a pop-up for its Support button',
            '${a.label} had a pop-up dropped (page)',
            '${b.label} had a pop-up show outside the app (thread)',
          ]),
        );
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => heard.length == 4);
        expect(heard.last, '${a.id}: ');
        await rig.loadThroughCall(b);
        rig.engine.emit({
          'event': 'popups',
          'plugin': pathB,
          'titles': ['$_secret again'],
        });
        await rig.heardEvents();
        rig.runtime.unregister(b);
        await rig.eventually(() => heard.length == 6);
        expect(heard.skip(4), ['${b.id}: $_secret again', '${b.id}: ']);
      });
    });
  });

  group("kept pop-ups of a plugin's old version", () {
    test(
      'go as the new one is registered: the engine names them by a file '
      "nobody has now, and what it says of that isn't the new one's",
      () async {
        final rig = _rig();
        await rig.run(() async {
          final a = rig.register('A');
          final old = rig.pathOf(a);
          final heard = <int>[];
          final listening = rig.runtime.popupTitles.listen(
            (titles) => heard.add(titles.$2.length),
          );
          addTearDown(listening.cancel);
          await rig.loadThroughCall(a);
          Map<String, Object?> kept(String path, List<String> titles) => {
            'event': 'popups',
            'plugin': path,
            'titles': titles,
          };
          rig.engine.emit(kept(old, ['one', 'two']));
          await rig.heardEvents();
          // What a load taught it: the same version, and the same file.
          rig.runtime.register(rig.source('A', extractors: 2));
          await rig.settle();
          expect(heard, [2]);
          rig.runtime.register(rig.source('A', version: 2, path: '/p/A@2.cs3'));
          await rig.eventually(() => heard.length == 2);
          rig.engine
            ..emit(kept(old, const []))
            ..emit(kept('/p/A@2.cs3', ['three']));
          await rig.heardEvents();
          expect(heard, [2, 0, 1]);
        });
      },
    );
  });

  group('logs', () {
    test("nothing logged carries a window's text, a field's value, typed "
        "text, a plugin's crash or error, a pop-up's title or a path, from "
        'any line the screens log', () async {
      final rig = _rig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        final screens = _waitingScreens(rig);
        rig.openWindows['openSettings'] = [
          {
            'id': 'w1',
            'kind': 'dialog',
            'root': {
              'id': 1,
              'kind': 'column',
              'children': [
                {'id': 2, 'kind': 'text', 'text': '$_secret title'},
                {
                  'id': 3,
                  'kind': 'field',
                  'text': '$_secret value',
                  'hint': '$_secret hint',
                  'input': 'password',
                },
              ],
            },
          },
        ];
        final settings = await rig.runtime.openSettings(a);
        settings.type(3, '$_secret typed');
        rig.failing['uiAction'] = (
          'java.lang.IllegalStateException',
          'Wrong password $_secret',
        );
        await settings.act(4, 'click');
        rig.failing.remove('uiAction');
        rig.engine.emit(
          _closed(settings.id, path, reason: 'error', error: '$_secret crash'),
        );
        await settings.done.timeout(const Duration(seconds: 5));
        await rig.next('reloadPlugin');
        final waiting = await _waitingScreen(rig, screens, a, 9);
        rig.engine
          ..emit(_ui(9, path, [uiWindow('$_secret server')]))
          ..emit({'event': 'popupKept', 'plugin': path, 'title': _secret})
          ..emit(_closed(9, path));
        await waiting.done.timeout(const Duration(seconds: 5));
        expect(
          rig.logs,
          containsAll([
            '${a.label}: an action on its screen failed '
                '(java.lang.IllegalStateException)',
            '${a.label}: its settings screen ended (error, 2 actions)',
            '${a.label}: its settings changed, so it reloads',
            '${a.label} opened a screen the person waits on',
            '${a.label} kept a pop-up for its Support button',
            '${a.label}: its waiting screen ended (closed, 0 actions)',
          ]),
        );
      });
    });
  });
}
