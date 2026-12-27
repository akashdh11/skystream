// The one door to the extensions' own windows (plan 6D-4a; 6D-R9 and R11):
// what stands with each extension from the press to the end of its window and
// of the load that applies it, one press at a time, and the messages an
// extension keeps. The real runtime, with its engine played by FakeCs3Engine,
// and a presenter that shows nothing but keeps what it was given. Every
// extension here is made up.
//
// What a person types is never printed: a check that looks for it compares a
// yes or no.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart';
import 'package:skystream/common/extensions/extension_providers.dart';
import 'package:skystream/common/extensions/extension_windows.dart';

import '../../app/support/test_cloudstream.dart';
import '../../support/fake_cs3_engine.dart';

const _root = '/data/support/extensions/cloudstream';

/// What a person types, which nothing may tell.
const _typed = 'open-sesame-77';

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

ExtensionId _id(String name) =>
    ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name');

String _pathOf(String name, {int version = 1}) =>
    '$_root/plugins/a1b2c3d4e5/$name@$version.cs3';

/// A window as the app shows it: its session, and [gone], by which its overlay
/// is taken away though it stands.
final class _Shown {
  _Shown(this.session);

  final CloudStreamUiSession session;
  final gone = Completer<void>();
}

/// The door over a real runtime, with the engine as the tests play it: opens
/// wait for [opened].
final class _Rig {
  _Rig(this.engine, this.container, this.failures, this.lines);

  final FakeCs3Engine engine;
  final ProviderContainer container;
  final MemoryFailureStore failures;
  final List<String> lines;

  /// The windows shown, in order.
  final shown = <_Shown>[];

  /// What each extension's state became, in order.
  final told = <(String, ExtensionWindow)>[];

  int _screens = 0;

  CloudStreamRuntime get runtime => container.read(cloudStreamRuntimeProvider);
  ExtensionWindows get windows =>
      container.read(extensionWindowsProvider.notifier);
  ExtensionMessages get messages =>
      container.read(extensionMessagesProvider.notifier);

  ExtensionWindow stateOf(String name) =>
      container.read(extensionWindowsProvider)[_id(name)] ??
      const ExtensionWindowNone();

  /// What [name]'s state became, in order.
  List<ExtensionWindow> toldOf(String name) => [
    for (final (who, window) in told)
      if (who == name) window,
  ];

  void register(String name, {int version = 1, bool? hasSettings = true}) {
    engine.hasSettings[_pathOf(name, version: version)] = hasSettings ?? false;
    runtime.register(
      CloudStreamPluginSource(
        id: _id(name),
        name: name,
        version: '$version',
        repositoryUrl: 'https://repo.test/plugins.json',
        filePath: _pathOf(name, version: version),
        providers: [
          CloudStreamProviderInfo(
            name: name,
            mainUrl: 'https://${name.toLowerCase()}.test',
          ),
        ],
        hasSettings: hasSettings,
      ),
    );
  }

  Future<void> show(CloudStreamUiSession session) async {
    final window = _Shown(session);
    shown.add(window);
    await Future.any<void>([session.done, window.gone.future]);
  }

  /// The engine opens the window it was asked for by [method], once asked.
  Future<int> opened([String method = 'openSettings']) async {
    bool waits(FakeCs3Request request) => !request.answered;
    await engine.until(() => engine.requestsOf(method).any(waits));
    final screen = ++_screens;
    engine.requestsOf(method).lastWhere(waits).answer({'session': screen});
    return screen;
  }

  /// Opens the settings of [name], until they are shown.
  Future<CloudStreamUiSession> openSettings(String name) async {
    final before = shown.length;
    unawaited(windows.open(_id(name)));
    await opened();
    await engine.until(() => shown.length > before);
    return shown.last.session;
  }

  /// The engine says that the screen of [session] ended.
  void ends(
    CloudStreamUiSession session, {
    String reason = 'closed',
    String? error,
  }) => engine.emit({
    'event': 'uiClosed',
    'session': session.id,
    'plugin': _pathOf(session.name),
    'reason': reason,
    'actions': session.actionsSent,
    'error': ?error,
  });

  Future<void> until(bool Function() done) => engine.until(done);

  /// Lets what is under way land: for what must not happen.
  Future<void> settle() async {
    if (engine.starts > 0) await runtime.memory();
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }

  /// Whether nothing holds [name]: it goes as the device asks for memory.
  Future<void> letsGoOf(String name, {int version = 1}) async {
    final path = _pathOf(name, version: version);
    runtime.onMemoryPressure(MemoryPressureLevel.critical);
    await until(() => engine.unloads.contains(path));
  }

  int asked(String method) => engine.requestsOf(method).length;
}

_Rig _rig({bool presenter = true}) {
  final engine = FakeCs3Engine()..held.addAll(['openSettings', 'openPopups']);
  addTearDown(engine.close);
  final failures = MemoryFailureStore();
  final lines = <String>[];
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      extensionLogProvider.overrideWithValue(
        (line, {warning = false}) => lines.add(line),
      ),
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(dataDir: '$_root/engine'),
          failures: failures,
        ),
      ),
    ],
  );
  final rig = _Rig(engine, container, failures, lines);
  addTearDown(() async {
    final runtime = rig.runtime;
    container.dispose();
    await runtime.close();
    expect(lines.any((line) => line.contains(_typed)), isFalse);
  });
  container.listen(extensionWindowsProvider, (before, now) {
    for (final id in {...?before?.keys, ...now.keys}) {
      if (before?[id] == now[id]) continue;
      rig.told.add((
        id.id.split('/').last,
        now[id] ?? const ExtensionWindowNone(),
      ));
    }
  });
  if (presenter) rig.windows.showWith(rig.show);
  return rig;
}

final _loadFailed = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.loadFailed,
);
final _unexpected = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.unexpected,
);

const _opening = ExtensionWindowOpening(ExtensionWindowKind.settings);
const _open = ExtensionWindowOpen(ExtensionWindowKind.settings);
const _ending = ExtensionWindowOpen(ExtensionWindowKind.settings, ending: true);
const _cancelled = ExtensionWindowNone(ended: ExtensionWindowEnd.cancelled);

void main() {
  group('an end', () {
    // By the engine's reason: how the app calls it, and what stands after one
    // in which nothing was done.
    final ends = <String, (ExtensionWindowEnd, ExtensionWindow)>{
      'closed': (
        ExtensionWindowEnd.closed,
        const ExtensionWindowNone(ended: ExtensionWindowEnd.closed),
      ),
      'restart': (
        ExtensionWindowEnd.restart,
        const ExtensionWindowApplied(ExtensionWindowEnd.restart),
      ),
      'replaced': (
        ExtensionWindowEnd.replaced,
        const ExtensionWindowNone(ended: ExtensionWindowEnd.replaced),
      ),
      'nothing': (
        ExtensionWindowEnd.nothing,
        const ExtensionWindowFailed(
          ExtensionWindowProblem.noWindow,
          ended: ExtensionWindowEnd.nothing,
        ),
      ),
      'error': (
        ExtensionWindowEnd.stopped,
        const ExtensionWindowFailed(
          ExtensionWindowProblem.stopped,
          ended: ExtensionWindowEnd.stopped,
          words: 'it tripped',
        ),
      ),
      'unloaded': (
        ExtensionWindowEnd.unloaded,
        const ExtensionWindowNone(ended: ExtensionWindowEnd.unloaded),
      ),
      'forced': (
        ExtensionWindowEnd.forced,
        const ExtensionWindowNone(ended: ExtensionWindowEnd.forced),
      ),
    };
    for (final MapEntry(key: reason, value: (end, untouched)) in ends.entries) {
      test('$reason: told as it is, applied when something was done in it, '
          'and the extension is free after', () async {
        final rig = _rig();
        for (final acted in [false, true]) {
          final name = acted ? 'Acted' : 'Untouched';
          rig.register(name);
          final session = await rig.openSettings(name);
          expect(rig.stateOf(name), _open);
          if (acted) await session.act(2, 'click');
          final applies =
              reason == 'restart' || (acted && reason != 'unloaded');
          if (applies) rig.engine.held.add('reloadPlugin');
          if (reason == 'restart') {
            rig.engine.emit({
              'event': 'restartRequested',
              'plugin': _pathOf(name),
            });
          }
          if (reason == 'forced') {
            session.forceEnd();
          } else {
            rig.ends(
              session,
              reason: reason,
              error: reason == 'error' ? 'it tripped' : null,
            );
          }
          if (applies) {
            await rig.until(
              () => rig.stateOf(name) == ExtensionWindowApplying(end),
            );
            await rig.until(() => rig.asked('reloadPlugin') > 0);
            rig.engine.held.remove('reloadPlugin');
            rig.engine.requestsOf('reloadPlugin').last.answer({
              'providers': [
                {'name': name},
              ],
              'hasSettings': true,
            });
          }
          final after = applies && reason != 'error'
              ? ExtensionWindowApplied(end)
              : untouched;
          await rig.until(() => rig.stateOf(name) == after);
          expect(rig.toldOf(name), [
            _opening,
            _open,
            if (applies) ExtensionWindowApplying(end),
            after,
          ]);
          expect(after.ended, end);
          expect(rig.runtime.reloads(_id(name)), applies ? 1 : 0);
          await rig.letsGoOf(name);
        }
      });
    }

    test('is told at once, and the press ends when nobody shows the window any '
        'more', () async {
      final rig = _rig()..register('A');
      final gone = Completer<void>();
      final shown = <CloudStreamUiSession>[];
      rig.windows.showWith((session) async {
        shown.add(session);
        await session.done;
        await gone.future;
      });
      var ended = false;
      unawaited(rig.windows.open(_id('A')).then((_) => ended = true));
      await rig.opened();
      await rig.until(() => shown.isNotEmpty);
      rig.ends(shown.single, reason: 'error', error: 'it tripped');
      await rig.until(() => rig.stateOf('A') is ExtensionWindowFailed);
      await rig.settle();
      expect(ended, isFalse, reason: 'its page still covers what is under it');
      gone.complete();
      await rig.until(() => ended);
    });

    test('whose load fails says why in its fault and its words, never what was '
        'typed; the page takes the news away', () async {
      final rig = _rig()..register('A');
      final session = await rig.openSettings('A');
      session.type(4, _typed);
      await session.act(2, 'click');
      rig.engine.loadErrors[_pathOf('A')] = (
        'java.lang.RuntimeException',
        'no account for $_typed',
      );
      rig.ends(session);
      await rig.until(() => rig.stateOf('A') is ExtensionWindowFailed);
      final failed = rig.stateOf('A') as ExtensionWindowFailed;
      expect(failed.problem, ExtensionWindowProblem.notApplied);
      expect(failed.ended, ExtensionWindowEnd.closed);
      expect(failed.fault, _loadFailed);
      expect(failed.words, startsWith('no account for'));
      expect(failed.words!.contains(_typed), isFalse);
      expect('$failed'.contains('account'), isFalse, reason: 'no words');
      expect(rig.runtime.reloads(_id('A')), 0);
      rig.windows.seen(_id('A'));
      expect(rig.stateOf('A'), const ExtensionWindowNone());
    });

    test("by a crash that quotes what was typed doesn't tell it", () async {
      final rig = _rig()..register('A');
      final session = await rig.openSettings('A');
      await session.act(4, 'text', _typed);
      rig.ends(session, reason: 'error', error: 'not a number: $_typed');
      await rig.until(() => rig.stateOf('A') is ExtensionWindowFailed);
      final failed = rig.stateOf('A') as ExtensionWindowFailed;
      expect(failed.problem, ExtensionWindowProblem.stopped);
      expect(failed.words, startsWith('not a number'));
      expect(failed.words!.contains(_typed), isFalse);
      expect(rig.toldOf('A').join().contains('number'), isFalse);
    });

    test('that nobody hears: the window hangs, is forced, and its late word '
        'changes nothing', () async {
      final rig = _rig()..register('A');
      final session = await rig.openSettings('A');
      rig.engine.held.addAll(['uiAction', 'closeUi']);
      session.focusPage(3, forward: true);
      unawaited(session.closeAll());
      expect(rig.stateOf('A'), _ending);
      await rig.until(() => rig.asked('closeUi') == 1);
      session.forceEnd();
      const forced = ExtensionWindowNone(ended: ExtensionWindowEnd.forced);
      await rig.until(() => rig.stateOf('A') == forced);
      rig.ends(session, reason: 'error', error: 'late');
      await rig.settle();
      expect(rig.toldOf('A'), [_opening, _open, _ending, forced]);
      expect(rig.asked('reloadPlugin'), 0);
      await rig.letsGoOf('A');
    });

    test('while its extension was updated loads the new version', () async {
      final rig = _rig()..register('A');
      final session = await rig.openSettings('A');
      await session.act(2, 'click');
      rig.register('A', version: 2);
      await rig.settle();
      expect(rig.stateOf('A'), _open, reason: 'the window stays');
      expect(rig.engine.unloads, isEmpty, reason: 'it is still in use');
      rig.ends(session);
      await rig.until(
        () =>
            rig.stateOf('A') ==
            const ExtensionWindowApplied(ExtensionWindowEnd.closed),
      );
      expect(
        [
          for (final request in rig.engine.requestsOf('reloadPlugin'))
            request.params['path'],
        ],
        [_pathOf('A', version: 2)],
      );
      await rig.until(() => rig.engine.unloads.contains(_pathOf('A')));
    });

    test(
      'by the extension going, and one that goes while its window opens',
      () async {
        final rig = _rig()
          ..register('A')
          ..register('B');
        final session = await rig.openSettings('A');
        await session.act(2, 'click');
        rig.runtime.unregister(_id('A'));
        const unloaded = ExtensionWindowNone(
          ended: ExtensionWindowEnd.unloaded,
        );
        await rig.until(() => rig.stateOf('A') == unloaded);
        expect(rig.asked('reloadPlugin'), 0);

        final pressed = rig.windows.open(_id('B'));
        await rig.until(() => rig.asked('openSettings') == 2);
        rig.runtime.unregister(_id('B'));
        await rig.opened();
        await pressed;
        expect(
          rig.stateOf('B'),
          const ExtensionWindowFailed(
            ExtensionWindowProblem.notOpened,
            ended: ExtensionWindowEnd.unloaded,
          ),
        );
        expect(rig.shown, hasLength(1));

        // It comes back by itself, at the same version: loaded afresh, with
        // what was saved in the window that went.
        rig.register('A');
        expect(rig.stateOf('A'), unloaded);
        final again = await rig.openSettings('A');
        expect(rig.stateOf('A'), _open);
        expect(
          rig.engine.loads.where((path) => path == _pathOf('A')),
          hasLength(2),
        );

        // It goes while what was set in it applies.
        await again.act(2, 'click');
        rig.engine.held.add('reloadPlugin');
        rig.ends(again);
        await rig.until(() => rig.asked('reloadPlugin') == 1);
        rig.runtime.unregister(_id('A'));
        await rig.until(
          () =>
              rig.stateOf('A') ==
              const ExtensionWindowNone(ended: ExtensionWindowEnd.closed),
        );

        // One that isn't there at all, as in a start that leaves them out.
        await rig.windows.open(_id('Nobody'));
        expect(rig.stateOf('Nobody'), rig.stateOf('B'));
      },
    );
  });

  group('one press at a time', () {
    test('the same press again does nothing, while it opens and while its '
        'window stands', () async {
      final rig = _rig()..register('A');
      rig.engine.held.add('loadPlugin');
      final first = rig.windows.open(_id('A'));
      await rig.windows.open(_id('A'));
      await rig.until(() => rig.asked('loadPlugin') == 1);
      rig.engine.requestsOf('loadPlugin').single.answer({
        'providers': <Object?>[],
        'hasSettings': true,
      });
      await rig.opened();
      await rig.until(() => rig.shown.isNotEmpty);
      await rig.windows.open(_id('A'));
      await rig.settle();
      expect((rig.asked('loadPlugin'), rig.asked('openSettings')), (1, 1));
      rig.ends(rig.shown.single.session);
      await first;
      expect(rig.toldOf('A'), [
        _opening,
        _open,
        const ExtensionWindowNone(ended: ExtensionWindowEnd.closed),
      ]);
    });

    test('a press on another extension gives up the first, which still loads, '
        'and only its own window opens', () async {
      final rig = _rig()
        ..register('A')
        ..register('B');
      rig.engine.held.add('loadPlugin');
      final first = rig.windows.open(_id('A'));
      await rig.until(() => rig.asked('loadPlugin') == 1);
      rig.engine.held.remove('loadPlugin');
      unawaited(rig.windows.open(_id('B')));
      await first;
      expect(rig.stateOf('A'), _cancelled);
      expect(rig.stateOf('B'), _opening);
      await rig.opened();
      await rig.until(() => rig.stateOf('B') == _open);
      // The first's load ends only now.
      rig.engine.requestsOf('loadPlugin').first.answer({
        'providers': <Object?>[],
        'hasSettings': true,
      });
      await rig.settle();
      expect(rig.stateOf('A'), _cancelled);
      expect([for (final window in rig.shown) window.session.name], ['B']);
      expect(rig.asked('openSettings'), 1);
    });

    test('a press while the last window still applies waits for that load, and '
        'only the press is told', () async {
      final rig = _rig()..register('A');
      final session = await rig.openSettings('A');
      await session.act(2, 'click');
      rig.engine.held.add('reloadPlugin');
      rig.ends(session);
      await rig.until(() => rig.asked('reloadPlugin') == 1);
      unawaited(rig.windows.open(_id('A')));
      expect(rig.stateOf('A'), _opening);
      await rig.settle();
      expect(rig.asked('openSettings'), 1, reason: 'it still loads');
      rig.engine.requestsOf('reloadPlugin').single.answer({
        'providers': <Object?>[],
        'hasSettings': true,
      });
      await rig.opened();
      await rig.until(() => rig.stateOf('A') == _open);
      expect(rig.toldOf('A').skip(2), const [
        ExtensionWindowApplying(ExtensionWindowEnd.closed),
        _opening,
        _open,
      ]);
      expect(rig.asked('loadPlugin'), 1);
    });

    test('a window that another takes the place of ends by itself', () async {
      final rig = _rig()
        ..register('A')
        ..register('B');
      final first = await rig.openSettings('A');
      unawaited(rig.windows.open(_id('B')));
      await rig.until(() => rig.asked('openSettings') == 2);
      expect(rig.stateOf('A'), _open);
      rig.ends(first, reason: 'replaced');
      await rig.opened();
      await rig.until(() => rig.stateOf('B') == _open);
      expect(
        rig.stateOf('A'),
        const ExtensionWindowNone(ended: ExtensionWindowEnd.replaced),
      );
    });

    test('cancelled while it loads, and while it opens: it ends at once, and a '
        'window that still comes is closed unseen', () async {
      final rig = _rig()..register('A');
      rig.engine.held.add('loadPlugin');
      var pressed = rig.windows.open(_id('A'));
      await rig.until(() => rig.asked('loadPlugin') == 1);
      rig.windows.cancel(_id('B'));
      expect(rig.stateOf('A'), _opening, reason: "another's cancel");
      rig.windows.cancel(_id('A'));
      expect(rig.stateOf('A'), _opening, reason: 'told a moment later');
      await pressed;
      expect(rig.stateOf('A'), _cancelled);
      rig.engine.held.remove('loadPlugin');
      rig.engine.requestsOf('loadPlugin').single.answer({
        'providers': <Object?>[],
        'hasSettings': true,
      });

      // Pressed again right after a cancel: the new press counts.
      pressed = rig.windows.open(_id('A'));
      await rig.until(() => rig.asked('openSettings') == 1);
      rig.windows.cancel(_id('A'));
      final again = rig.windows.open(_id('A'));
      await pressed;
      expect(rig.stateOf('A'), _opening);
      rig.engine.requestsOf('openSettings').first.answer({'session': 9});
      await rig.until(() => rig.asked('closeUi') == 1);
      expect(rig.engine.requestsOf('closeUi').single.params, {
        'session': 9,
        'force': true,
      });
      rig.windows.cancel(_id('A'));
      await again;
      expect(rig.stateOf('A'), _cancelled);
      // Told at once, though the engine still opens it: the extension stays
      // until the engine has answered, and no window is left behind there.
      rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
      await rig.settle();
      expect(rig.engine.unloads, isEmpty);
      expect(rig.asked('cancel'), 0);
      rig.engine.requestsOf('openSettings').last.answer({'session': 10});
      await rig.until(() => rig.asked('closeUi') == 2);
      expect(rig.shown, isEmpty);
      await rig.letsGoOf('A');
    });

    test('leaving the page leaves a window that stands alone', () async {
      final rig = _rig()..register('A');
      final session = await rig.openSettings('A');
      rig.windows
        ..cancel(_id('A'))
        ..seen(_id('A'));
      await rig.settle();
      expect((session.closed, rig.stateOf('A')), (false, _open));
      expect(rig.asked('closeUi'), 0);
    });

    test('the app going gives up what opens', () async {
      final rig = _rig()..register('A');
      final pressed = rig.windows.open(_id('A'));
      await rig.until(() => rig.asked('openSettings') == 1);
      rig.container.invalidate(extensionWindowsProvider);
      rig.container.read(extensionWindowsProvider);
      await pressed.timeout(const Duration(seconds: 5));
      expect(rig.shown, isEmpty);
    });
  });

  group('a window nobody shows', () {
    test('is ended, whatever took its overlay away, though the engine never '
        'answers', () async {
      final rig = _rig()..register('A');
      final session = await rig.openSettings('A');
      rig.engine.held.add('closeUi');
      rig.shown.single.gone.complete();
      await rig.until(() => session.closed);
      expect(session.closedReason, 'forced');
      await rig.until(() => rig.stateOf('A') is ExtensionWindowNone);
      await rig.letsGoOf('A');
    });

    test('is ended when showing it fails, with one line of its label and the '
        "error's kind", () async {
      final rig = _rig()..register('A');
      rig.windows.showWith((_) => throw StateError('a page: $_typed'));
      final pressed = rig.windows.open(_id('A'));
      await rig.opened();
      await pressed;
      expect(
        rig.stateOf('A'),
        ExtensionWindowFailed(
          ExtensionWindowProblem.notOpened,
          ended: ExtensionWindowEnd.forced,
          fault: _unexpected,
        ),
      );
      expect(
        rig.lines,
        contains(
          '${_id('A').label}: its window could not be shown (StateError)',
        ),
      );
      await rig.letsGoOf('A');
    });

    test("isn't opened when there is nowhere to show it", () async {
      final rig = _rig(presenter: false)..register('A');
      await rig.windows.open(_id('A'));
      expect(
        rig.stateOf('A'),
        ExtensionWindowFailed(
          ExtensionWindowProblem.notOpened,
          fault: _unexpected,
        ),
      );
      expect(rig.engine.starts, 0);
      // A presenter that goes takes only itself away.
      rig.windows
        ..showWith(rig.show)
        ..showNoMoreWith((_) async {});
      unawaited(rig.windows.open(_id('A')));
      await rig.opened();
      await rig.until(() => rig.shown.isNotEmpty);
    });
  });

  group("why one doesn't open", () {
    // The engine's order: it ends the screen, then fails the opening.
    test('its extension shows nothing, as the engine tells it, for its '
        'settings and for its messages', () async {
      final rig = _rig()..register('A');
      rig.messages.kept(_id('A'), 1);
      for (final (kind, method, problem) in [
        (
          ExtensionWindowKind.settings,
          'openSettings',
          ExtensionWindowProblem.noWindow,
        ),
        (
          ExtensionWindowKind.messages,
          'openPopups',
          ExtensionWindowProblem.noMessages,
        ),
      ]) {
        rig.told.clear();
        final pressed = kind == ExtensionWindowKind.settings
            ? rig.windows.open(_id('A'))
            : rig.windows.support(_id('A'));
        await rig.until(() => rig.asked(method) == 1);
        rig.engine.emit({
          'event': 'uiClosed',
          'session': 7,
          'plugin': _pathOf('A'),
          'reason': 'nothing',
          'actions': 0,
        });
        rig.engine
            .requestsOf(method)
            .single
            .fail('java.lang.IllegalStateException', 'A@1.cs3 showed none');
        await pressed;
        expect(rig.toldOf('A'), [
          ExtensionWindowOpening(kind),
          ExtensionWindowFailed(problem, ended: ExtensionWindowEnd.nothing),
        ]);
      }
      expect(rig.shown, isEmpty);
      await rig.letsGoOf('A');
    });

    test('its extension has none, as the load tells', () async {
      final rig = _rig()..register('A', hasSettings: null);
      await rig.windows.open(_id('A'));
      expect(rig.toldOf('A'), const [
        _opening,
        ExtensionWindowFailed(ExtensionWindowProblem.noWindow),
      ]);
      expect(rig.asked('openSettings'), 0);
    });

    test("its extension doesn't load, or throws as it opens: two faults, each "
        'with its words', () async {
      final rig = _rig()
        ..register('A')
        ..register('B');
      rig.engine.loadErrors[_pathOf('A')] = ('java.lang.Error', 'it broke');
      await rig.windows.open(_id('A'));
      expect(
        rig.stateOf('A'),
        ExtensionWindowFailed(
          ExtensionWindowProblem.notOpened,
          fault: _loadFailed,
          words: 'it broke',
        ),
      );
      final pressed = rig.windows.open(_id('B'));
      await rig.until(() => rig.asked('openSettings') == 1);
      rig.engine
          .requestsOf('openSettings')
          .single
          .fail('java.lang.IllegalStateException', 'it tripped');
      await pressed;
      expect(
        rig.stateOf('B'),
        ExtensionWindowFailed(
          ExtensionWindowProblem.notOpened,
          fault: _unexpected,
          words: 'it tripped',
        ),
      );
      await rig.letsGoOf('B');
    });
  });

  group('messages (6D-R11)', () {
    test('are counted as the app is told, and none is no entry', () {
      final rig = _rig();
      final seen = <Map<ExtensionId, int>>[];
      rig.container.listen(
        extensionMessagesProvider,
        (_, now) => seen.add(now),
      );
      rig.messages
        ..kept(_id('A'), 2)
        ..kept(_id('A'), 2)
        ..kept(_id('B'), 1)
        ..kept(_id('A'), 0)
        ..kept(_id('C'), 0);
      expect(seen, [
        {_id('A'): 2},
        {_id('A'): 2, _id('B'): 1},
        {_id('B'): 1},
      ]);
    });

    test('told once the app is gone change nothing, and fail nothing', () {
      final container = ProviderContainer();
      final messages = container.read(extensionMessagesProvider.notifier)
        ..kept(_id('A'), 1);
      container.dispose();
      messages.kept(_id('A'), 0);
    });

    test('open as a window that applies nothing', () async {
      final rig = _rig()..register('A', hasSettings: null);
      rig.messages.kept(_id('A'), 1);
      unawaited(rig.windows.support(_id('A')));
      await rig.opened('openPopups');
      await rig.until(() => rig.shown.isNotEmpty);
      expect(
        rig.stateOf('A'),
        const ExtensionWindowOpen(ExtensionWindowKind.messages),
      );
      final session = rig.shown.single.session;
      await session.act(2, 'click');
      rig.ends(session);
      await rig.until(
        () =>
            rig.stateOf('A') ==
            const ExtensionWindowNone(ended: ExtensionWindowEnd.closed),
      );
      expect(rig.asked('reloadPlugin'), 0);
    });

    test('that went before the press, or while they open, are said to be gone; '
        'the first asks no engine', () async {
      final rig = _rig()..register('A');
      const gone = ExtensionWindowFailed(ExtensionWindowProblem.noMessages);
      await rig.windows.support(_id('A'));
      expect(rig.stateOf('A'), gone);
      expect(rig.engine.starts, 0);

      rig.messages.kept(_id('A'), 1);
      final pressed = rig.windows.support(_id('A'));
      await rig.until(() => rig.asked('openPopups') == 1);
      rig.messages.kept(_id('A'), 0);
      rig.engine
          .requestsOf('openPopups')
          .single
          .fail('java.lang.IllegalStateException', 'none are kept');
      await pressed;
      expect(rig.stateOf('A'), gone);
    });
  });

  test('whether an extension has settings: not known before a load tells it, '
      "read without the engine, and not of one that isn't there", () async {
    final rig = _rig()
      ..register('Known')
      ..register('Unknown', hasSettings: null);
    bool? knows(String name) =>
        rig.container.read(extensionHasWindowProvider(_id(name)));
    final heard = <bool?>[];
    rig.container.listen(
      extensionHasWindowProvider(_id('Unknown')),
      (_, now) => heard.add(now),
      fireImmediately: true,
    );
    expect(
      (knows('Known'), knows('Unknown'), knows('Nobody')),
      (true, null, null),
    );
    expect(rig.engine.starts, 0);
    await rig.runtime.load(_id('Unknown'));
    await rig.until(() => heard.length == 2);
    rig.runtime.unregister(_id('Unknown'));
    await rig.until(() => heard.length == 3);
    expect(heard, [null, false, null]);
  });

  test('a row hears of its own extension alone', () async {
    final rig = _rig()
      ..register('A')
      ..register('B');
    final heard = <ExtensionWindow>[];
    rig.container.listen(
      extensionWindowProvider(_id('B')),
      (_, now) => heard.add(now),
      fireImmediately: true,
    );
    await rig.openSettings('A');
    await rig.settle();
    expect(heard, const [ExtensionWindowNone()]);
  });

  group('the last link an extension offered', () {
    test('is kept for each until another comes, a page of a site alone', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final links = container.read(extensionLinksProvider.notifier);
      String? hostOf(String name) =>
          container.read(extensionLinksProvider)[_id(name)]?.host;
      links
        ..offered(_id('Alpha'), Uri.parse('https://help.test/one'))
        ..offered(_id('Beta'), Uri.parse('http://me:$_typed@site.test:8080/x'));
      expect((hostOf('Alpha'), hostOf('Beta')), ('help.test', 'site.test'));
      links.offered(_id('Alpha'), Uri.parse('https://other.test/two'));
      expect(hostOf('Alpha'), 'other.test');
      for (final address in ['market://details?id=x', 'mailto:a@b.test']) {
        links.offered(_id('Alpha'), Uri.parse(address));
        links.offered(_id('Gamma'), Uri.parse(address));
      }
      expect((hostOf('Alpha'), hostOf('Gamma')), ('other.test', null));
    });

    test('says its address to nobody who prints it', () {
      final link = ExtensionLink.of(Uri.parse('https://help.test/$_typed'));
      expect('$link'.contains(_typed) || '$link'.contains('help'), isFalse);
    });
  });
}
